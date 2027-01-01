# Embedding an API credential in the watch face

Research note, 2026-12-21. Question: can `ya-twf` authenticate to WatchCluster with a built-in API key, so users never type `wcKey`, while making the key hard to extract and reuse from other apps?

Path aliases used below:

- `SDK/` = `~/.Garmin/ConnectIQ/Sdks/connectiq-sdk-lin-9.3.1-2026-12-07-7ab200325/` (offline Connect IQ 9.3.1 docs and tools).
- `WC@4a193e3/` = `https://github.com/Laverlin/WatchCluster/blob/4a193e3756ddbbc9041d90a980c01e3bf7995d5f/` (backend at the commit read for this note).

## TL;DR

- **No. A key built into a Connect IQ app can't be kept secret.** The `.iq` and `.prg` files are signed, not encrypted. String constants are readable with plain `strings`. `monkeyc` has no obfuscation option. The standards (RFC 6749, RFC 8252, RFC 6819, OWASP) all say a secret shipped inside a distributed app must be treated as public.
- **In this project the key would leak even faster.** The repo is public. CI publishes the signed `.iq` and per-device `.prg` files on GitHub Releases. The user-editable `wcUrl` setting would also send the key to any HTTPS server the user types in.
- **Connect IQ has no app or device attestation.** Nothing like Play Integrity or App Attest exists, so the server can't tell the real watch face from a script that copies its requests. `uniqueIdentifier` is reported by the client and can be faked.
- **What works:** treat a built-in key as an app identifier, not a secret, and limit what a leaked key is worth on the server. That means per-device and per-IP limits, rejecting requests without `did`, caching, accepting several keys so you can rotate them, and monitoring. If abuse ever shows up, add per-install registration so each install gets its own token that can be revoked. That's the realistic ceiling here. See [Recommendation](#recommendation-judgement).
- **Today's `wcKey` is no more secret.** The server checks one global token that every user is given ([below](#current-setup)). It's just less discoverable.

## Current setup

- **Watch side.** `WatchClusterService.planRequest()` reads the token from `wc_cfg.t` (the `wcKey` setting). It sends the token as the `apiToken` query parameter to `wc_cfg.u` (the `wcUrl` setting). The only URL check is `https://` plus a non-empty host (`source/data/WatchClusterService.mc`, `planRequest` and `_isValidHttpsUrl`). Telemetry `did` = `DeviceSettings.uniqueIdentifier` goes with it (`docs/architecture.md`, "WatchCluster wire contract").
- **Server side.**
  - Authentication: `TokenAuthenticationHandler` compares the `apiToken` query value with a single configured `ApiToken` string ([`WC@4a193e3/IB.WatchCluster.Api/Infrastructure/TokenAuthenticationHandler.cs#L31-L34`](https://github.com/Laverlin/WatchCluster/blob/4a193e3756ddbbc9041d90a980c01e3bf7995d5f/IB.WatchCluster.Api/Infrastructure/TokenAuthenticationHandler.cs#L31-L34)). That string comes from one Kubernetes secret, `AUTH_TOKEN` (`WC@4a193e3/deploy/argo-watchface/base/deployment-api.yaml#L55`).
  - Logging: a failed check logs the full query string, which includes the token (`...TokenAuthenticationHandler.cs#L46`).
  - Authorization and throttling: the endpoint is `[Authorize]` with `[RequestRateFactory(KeyField = "did", Seconds = 5)]` (`WC@4a193e3/IB.WatchCluster.Api/Controllers/YaFaceController.cs#L51-L55`).
  - Throttle details: the throttle is a static in-process `MemoryCache` (`.../Infrastructure/RequestRateLimit.cs#L18`). It **does nothing when `did` is missing or empty** (`#L50`).
  - Ingress: the Traefik `IngressRoute` has no rate-limit middleware (`WC@4a193e3/deploy/argo-watchface/base/ingress.yaml`).

## 1. Can a secret in a Connect IQ app stay secret?

### What a `.prg` / `.iq` contains

- **Signed, not encrypted.** "Apps must be signed to run on a Garmin device… The Monkey C tool will automatically sign your app based on your key. Your apps will run at the Developer privilege level. Apps signed by the app store run at the Trusted privilege level. The content of their object store will be encrypted and unreadable from the Connect IQ developer tools." The developer key "must be a RSA 4096 bit private key" (`SDK/doc/docs/Core_Topics/Security.html`, "Developer Keys" and "Running on Device"). Encryption is promised for the object store (Storage), not for the program.
- **PRG layout.** The SDK's own PRG reader lists these section types: `HEADER ENTRY_POINTS PERMISSIONS DATA CODE … SETTINGS SYMBOLS STRING_RESOURCE_SYMBOLS APP_UNLOCK APP_STORE_SIGNATURE DEVELOPER_SIGNATURE DEBUG …`. It has no encryption section (`SDK/bin/monkeybrains.jar`, class `com.garmin.connectiq.common.prgreader.PrgReader$PrgSectionType`). String constants live in `DATA` as length-prefixed bytes (`…prgreader.data.Stringdef`).
- **Checked on this project's public release (v0.18.24).**
  - The `.iq` is a 7-Zip archive. It holds `manifest.xml`, `manifest.sig2`, `dev_key.pub`, and, for each part number, `ya-twf.prg`, `debug.xml` and `*-settings.json`.
  - `strings` on `006-B4775-00/ya-twf.prg` prints `apiToken` and `https://ivan-b.com/watch-api/v2/YAFace`.
  - `debug.xml` maps bytecode addresses to source file, line and symbol, for example `source/data/WatchClusterService.mc`. It's there even though `make release` builds with `-O 2z -r` (`Makefile`, `RELEASE_FLAGS`).
- **Compiler options.** `monkeyc` 9.3.1 offers `-O` (levels 0 to 3, `p`, `z`) and `-r` ("Do not include debug information in PRG"). It has **no obfuscation or encryption option** (`monkeyc --help`; `SDK/doc/docs/Monkey_C/Compiler_Options.html`).
- **Properties are no better than code constants.** "An app property is a key and value that is built into the app at compile time" (`SDK/doc/docs/Core_Topics/Properties_and_App_Settings.html`, "Properties"). A property that has a setting also ships its default in `settings.json`. The v0.18.24 `.iq` shows `"key": "wcUrl" … "defaultValue": "https://ivan-b.com/watch-api/v2/YAFace"`. A visible setting would also show the value to the user in Garmin Connect.
- **Third-party parsers exist.** They show that PRG parsing is possible; they are not authorities:
  - [pzl/ciqdb](https://github.com/pzl/ciqdb) "takes an already-compiled `.prg` or `.iq` file… and parses it."
  - [anvilsecure/garmin-ciq-app-research](https://github.com/anvilsecure/garmin-ciq-app-research) ships `ciq.ksy` (a Kaitai format spec) and `ciqpy`. `ciqpy` modifies PRGs and "automatically computes a new valid signature so that the modified PRG file can be run on the watch."
- **Store-side encryption is unverified for watch faces.** The audio content provider FAQ says "Apps and audio files are encrypted using AES-128" (`SDK/doc/docs/Connect_IQ_FAQ/How_Do_I_Create_an_Audio_Content_Provider.html`). The SDK 3.2.3/3.2.4 changelog says "Add app encryption support for app types other than audio content provider" (`SDK/doc/docs/Readme/History.html`). No document says the store encrypts watch faces per device. Even if it did, the VM must decrypt the code to run it, and the key still goes out in every request.

### Getting the binary

- **Sideloading is documented:** "Copy the generated PRG files to your device's GARMIN/APPS directory" (`SDK/doc/docs/Connect_IQ_Basics/Your_First_App.html`, "Side Loading an App").
- **This project publishes its binaries.** `release.yml` runs `gh release create/upload` with the `.iq` and every per-device `.prg` (`.github/workflows/release.yml`, "Publish GitHub Release"). The v0.18.24 release lists all five assets. The source is public under MIT.
- **Store-installed apps:** whether a user can copy them off a fēnix 8 or 9 over MTP is **unverified**. Non-authoritative forum posts say newer devices keep PRGs in a hidden folder ([forum thread 6589](https://forums.garmin.com/developer/connect-iq/f/discussion/6589/is-it-safe-to-put-sensitive-information-e-g-credentials-in-application-bundle)). No Garmin statement was found.

### What the standards say

- **RFC 6749 §2.1:** public clients are "incapable of maintaining the confidentiality of their credentials (e.g., clients executing on the device used by the resource owner, such as an installed native application…)". For native apps, "It is assumed that any client authentication credentials included in the application can be extracted." The same section adds that "dynamically issued credentials such as access tokens or refresh tokens can receive an acceptable level of protection" ([rfc6749#section-2.1](https://www.rfc-editor.org/rfc/rfc6749#section-2.1)).
- **RFC 8252 §8.5:** "Secrets that are statically included as part of an app distributed to multiple users should not be treated as confidential secrets, as one user may inspect their copy and learn the shared secret." Servers that still require one "MUST treat the client as a public client… and not accept the secret as proof of the client's identity" ([rfc8252#section-8.5](https://www.rfc-editor.org/rfc/rfc8252#section-8.5)).
- **RFC 6819 §5.3.1:** "A secret, burned into the source code of the application or an associated resource bundle, cannot be protected from reverse engineering. Secondly, such secrets cannot be revoked, since this would immediately put all installations out of work" ([rfc6819#section-5.3.1](https://www.rfc-editor.org/rfc/rfc6819#section-5.3.1)).
- **OWASP Mobile Top 10 2023, M1 Improper Credential Usage:** "Hardcoded credentials can be easily discovered by attackers… Always avoid using hardcoded credentials in your mobile app's code or configuration files" ([M1](https://owasp.org/www-project-mobile-top-10/2023-risks/m1-improper-credential-usage)).
- **OWASP MASWE-0004 "Sensitive Data Hardcoded in the App Package"** (maps to MASVS-STORAGE-1) recommends:
  - "Restrict Unavoidable Hardcoded Secrets… with the minimum required permissions and restrictions".
  - Short-lived dynamic tokens.
  - Obfuscation only as a last resort: "These techniques deter but do not prevent extraction and must not replace the mitigations above" ([MASWE-0004](https://github.com/OWASP/maswe/blob/main/weaknesses/MASVS-STORAGE/MASWE-0004.md), "Mitigations").
- **MASVS-RESILIENCE:** "Anti-tampering or obfuscation techniques must not be used as a substitute for proper security architecture" ([11-MASVS-RESILIENCE.md](https://github.com/OWASP/masvs/blob/master/Document/11-MASVS-RESILIENCE.md)). MASWE-0059 adds: "Obfuscation does not prevent reverse engineering, but it raises its cost" ([MASWE-0059](https://github.com/OWASP/maswe/blob/main/weaknesses/MASVS-RESILIENCE/MASWE-0059.md)).

## 2. Transport and client identity

- **Proxied by the phone.** "Monkey C exposes a high level APIs to allow calls to basic web services through Garmin Connect Mobile via the Communications.makeWebRequest()… The JSON calls are converted to serialized Monkey C data and sent across the BLE pipe" (`SDK/doc/docs/Core_Topics/HTTPS.html`, "JSON REST Requests via Mobile Proxy"). `makeWebRequest` "can be used when connected to WiFi or a mobile device over Bluetooth" (`SDK/doc/Toybox/Communications.html`, `makeWebRequest`). So TLS starts at the phone app, and the user owns the phone.
- **Who can see the request:**
  - On Android, apps targeting API 24 and higher don't trust user-added CAs by default. Only "apps targeting Android 6.0 (API level 23) and lower also trust the user-added CA store by default" ([Android Network Security Config](https://developer.android.com/privacy-and-security/security-config), "Customize trusted CAs"). Casual proxy interception of Garmin Connect is therefore likely blocked. A rooted or instrumented phone isn't blocked. Garmin Connect's actual trust and pinning settings are **unverified**.
  - The easier path in this project: point `wcUrl` at your own HTTPS server, and the watch sends the token there in the query string (`planRequest` uses `cfg["u"]` with no host allow-list).
- **No Garmin-added identity.** Neither the SDK docs nor the API declarations describe any header, signature or app identifier that Garmin adds to proxied requests. What User-Agent Garmin Connect sends is **unverified**. Any header the app sets comes from app code, so a script can copy it.
- **No attestation API.** Searching `SDK/bin/api.mir` (all 9.3.1 API declarations) for `purchase|licens|entitle|attest|integrity|unlock` finds only `AppBase.isTrial`. OWASP describes the missing capability: app attestation lets "a backend assess whether requests come from a recognized app instance", for example Play Integrity or App Attest ([MASWE-0056](https://github.com/OWASP/maswe/blob/main/weaknesses/MASVS-RESILIENCE/MASWE-0056.md)). Connect IQ has no equivalent.

## 3. What Connect IQ does offer

| Feature | API level | Fact | Use here |
| --- | --- | --- | --- |
| `Toybox.Cryptography` | 3.0.0 | Includes:<br>• `Hash` (SHA-1, SHA-256, MD5)<br>• `HashBasedMessageAuthenticationCode`, where "HASH_SHA256 is the only supported algorithm in Connect IQ 3.x"<br>• `CipherBasedMessageAuthenticationCode`<br>• `Cipher` (AES-128/256, ECB/CBC)<br>• `KeyPair` (secp224r1, secp256r1)<br>• `KeyAgreement` (ECDH)<br>• `randomBytes()`<br>No signing or verification (ECDSA) API (`SDK/doc/Toybox/Cryptography.html` and class pages). All four target products are in its supported-devices list. No permission is needed: there is no Cryptography entry in `SDK/bin/projectInfo.xml` `<appPermissions>`. The module isn't marked `disableBackground` in `SDK/bin/api.mir`, unlike `Timer` or `Attention`, so it should load in the background service. Not tested on a device. | HMAC request signing. ECDH per-install key agreement. Random per-install secrets. |
| `StringUtil.convertEncodedString` | 3.0.0 | Converts between plain text, hex, Base64 and `ByteArray` (`SDK/doc/Toybox/StringUtil.html`). | Encoding signatures and tokens. |
| `DeviceSettings.uniqueIdentifier` | 2.4.1 | "The value is unique for every app, but is stable on a device across uninstall and reinstall" (`SDK/doc/Toybox/System/DeviceSettings.html`). | An install ID for rate limits and binding. The client reports it, so it identifies an install but doesn't prove anything. |
| `Communications.makeOAuthRequest` / `Authentication.makeOAuthRequest` | 1.3.0 / 3.3.0 | "A notification will trigger on the phone, that when clicked, provides a web view… If the user grants permission to the app…" (`SDK/doc/Toybox/Authentication.html`). "The user will receive a phone notification… where they can enter their log in information" (`SDK/doc/docs/Core_Topics/Authenticated_Web_Services.html`). | **Needs user action.** Whether it works from a watch face's background service is **unverified**. The Communications module lists Background but not Watch Face foreground under "App Types". |
| Trials and store purchase | 2.3.0 | "The app trials feature is not supported for watch faces." The unlock server API is a store-to-developer callback (`SDK/doc/docs/Core_Topics/Trial_Apps.html`). `isTrial()` is a local flag (`SDK/doc/Toybox/Application/AppBase.html`). The monetization docs (`SDK/doc/docs/Monetization/*`) describe no runtime or server purchase verification. | Nothing usable. |
| `Application.Storage` vs Properties | 2.4.0, background from 3.2.0 | Storage data "is only available to the application and is not accessible by the end user" (`SDK/doc/docs/Core_Topics/Persisting_Data.html`). For store-signed apps the object store is encrypted (`Security.html`). Properties are compiled in, as covered in §1. | Store **server-issued** tokens in Storage. Don't ship secrets as Properties. |
| Background limits | n/a | fēnix 8 47mm: Background memory limit 65536 bytes (`SDK/doc/docs/Device_Reference/fenix847mm.html`). Services are killed if they don't exit within 30 s. Temporal events fire at most every 5 min (`SDK/doc/docs/Core_Topics/Backgrounding.html`). | Any extra crypto or request step must fit the existing ~48 KiB background budget (`docs/architecture.md`, memory budgets). |

## 4. Patterns compared

The attacker is assumed to have the `.prg` (from GitHub Releases) and, if needed, a rooted or instrumented phone. The cost and effort columns are judgement, not measurements.

| Pattern | What it protects | What the attacker still does | Attacker effort | Watch-side cost | Server-side cost |
| --- | --- | --- | --- | --- | --- |
| A. Plain built-in key (CI-injected, not committed) | Nothing beyond keeping it out of git history | Runs `strings` on the PRG and calls the API from curl | Minutes | Trivial. Add a stamp step like the existing version stamp. | None. Accepting a list of keys allows rotation. |
| B. Obfuscated, split or XOR'd key | Stops `strings` | Reads the decode routine in the same PRG (with `debug.xml` symbol names to guide them). Or captures the decoded key via `wcUrl` unless the key is bound to one host. | Minutes to hours | Small | None |
| C. HMAC-SHA256 over method + path + query + timestamp, with the secret built in | Replay of captured requests outside the time window. Keeps the secret out of URLs and logs. | Pulls the key bytes from the PRG and reimplements roughly 20 lines of signing code | Hours | API 3.0.0 crypto plus string building in the background service. Est. 1 to 2 KB code (**unverified**; measure with `--build-stats`). Watch clock must be within the allowed skew. | Verify the signature and the time window. Optional nonce cache. |
| D. Per-install registration, trust on first use (TOFU) | Per-install revocation and quotas. Rotating `did` costs a registration. Credential is in encrypted Storage, not the binary. Can add C or ECDH on top. | Registers as many fake installs as the registration limits allow, using the extracted app key | Minutes to start; volume is capped server-side | One extra request and one wake, a new Storage key, re-registration on 401. The current rule is at most one GET per wake (ADR-0002). | New endpoint plus a token store (Postgres is already deployed), revocation, and limits on registration |
| E. RFC 8628 device grant, or OAuth through the phone | Ties each credential to a real user account | Uses their own account, subject to per-account limits | High | Needs a one-time user action, a code shown on the watch face, and polling | A full authorization server plus user accounts |
| F. Server-side controls (applies to A–E) | Limits what any leaked credential is worth | Stays under the limits | n/a | None | Low to moderate |
| Status quo: user-entered `wcKey` | Same as A: one global token | Any user who was given the token shares it, or anyone reads it off their own setting | Minutes | n/a | n/a |

Notes:

- **C and D build on RFC 7591, which describes per-instance credentials:** "each deployed instance of a piece of client software will dynamically register… This can be useful for native clients, which cannot maintain the secrecy of a client secret value packaged with the software, but which may be able to maintain the secrecy of a per-instance client secret" ([rfc7591#appendix-A.4.1](https://www.rfc-editor.org/rfc/rfc7591#appendix-A.4.1)). With open registration, anyone can register ([§A.1.1](https://www.rfc-editor.org/rfc/rfc7591#appendix-A.1.1)). That's the trust-on-first-use (TOFU) trade-off.
- **E needs the user once:** the client "instructs them to visit the URI in a user agent on a secondary device… and enter the user code" ([rfc8628#section-3.3](https://www.rfc-editor.org/rfc/rfc8628#section-3.3)). That conflicts with "no user action".
- **Token placement:** "the high likelihood that the URL containing the access token will be logged" is why query-string tokens "SHOULD NOT be used" when a header is possible ([rfc6750#section-2.3](https://www.rfc-editor.org/rfc/rfc6750#section-2.3)). `makeWebRequest` accepts `:headers` (`Communications.html`), and its docs say an `Authorization` value "can be set as the 'Authorization' header for makeWebRequest()" (`generateSignedOAuthHeader`).
- **Server-side tools:** Traefik's RateLimit middleware supports `average`, `burst`, `period` and a `sourceCriterion` by IP or header ([Traefik RateLimit](https://doc.traefik.io/traefik/middlewares/http/ratelimit/)). Requests arrive from users' phones, so per-IP limits are coarse because of carrier NAT (judgement).

## Recommendation (judgement)

The endpoint is read-only. It returns weather, a place name and an FX rate for coordinates the caller supplies, and holds no per-user data. A leaked key therefore gives an attacker a free proxy to your paid upstream APIs (weather providers, geocoding, TwelveData). It exposes no other user's data. Size the protection to that.

1. **Ship a built-in app key and treat it as public.** Inject it in CI from a GitHub secret, next to the version stamp, so it never lands in git. Expect anyone to read it from the released PRG.
2. **Send it only to the production host.** Use the built-in key only when the resolved URL is the default `ivan-b.com` endpoint. Keep `wcKey` as an optional override for the dev host or custom servers. This is hygiene: it closes the zero-effort `wcUrl` route. If you also want to raise the bar from `strings` to "root a phone or reverse the PRG", stop attaching `.prg` and `.iq` files to public GitHub Releases. That's a distribution trade-off, not a security boundary.
3. **Move the token to a header** such as `Authorization: Bearer …`, and stop logging the query string on 403. Use a constant-time compare.
4. **Make leaks cheap on the server.** This is the part that actually limits damage:
   - Reject requests with a missing or malformed `did`.
   - Add a per-`did` daily quota on top of the 5-second throttle.
   - Add a Traefik per-IP limit and a global ceiling.
   - Keep the throttle state shared if the API runs more than one replica.
   - Keep the upstream caches (24 h location, 90 min FX).
   - Alert on spikes in distinct `did`s per day.
5. **Plan for rotation.** Let the server accept a small set of valid keys. Ship a new key in a release, then retire the old one once most installs have updated. This avoids the "put all installations out of work" problem in RFC 6819 §5.3.1.
6. **Skip obfuscation and HMAC with a built-in secret.** They add code to the 64 KiB background service without changing what a determined attacker can do.
7. **Escalate only if monitoring shows abuse.** The next step is per-install registration (pattern D): `did` plus the app key buys a random server-issued token kept in `Storage`, sent as a header or used as an HMAC key. That gives revocation and quotas per install. It still doesn't prove the request comes from the genuine app. Nothing on Connect IQ can.

## Open questions

- Does the Connect IQ Store encrypt watch-face PRGs per device, and can users copy store-installed PRGs off a fēnix 8 or 9 over MTP? Unverified; only non-authoritative forum posts exist.
- What User-Agent or other headers does Garmin Connect add to proxied `makeWebRequest` calls? Does it pin certificates or trust user CAs? Unverified; log a test request to find out.
- Does `Authentication.makeOAuthRequest` work from a watch face's background service? Unverified.
- How much memory do `Cryptography` HMAC, ECDH and key-pair objects use in the background? Unverified; measure in the simulator and with `--build-stats`.
- Is `uniqueIdentifier` always 40 hex characters, as in the doc example `ac915d42…`? Needed to validate `did`; unverified across devices.
- Is `Application.Storage` wiped on uninstall? This decides how re-registration behaves for pattern D, since `did` survives a reinstall. Unverified.
- Is there any server-verifiable Connect IQ purchase or entitlement API outside the SDK docs? None was found.
