# WatchCluster backend API contract

Primary source: `https://github.com/Laverlin/WatchCluster` at commit `ee0e68a3423d169f016b0ca5d129d6745e4c230e` (2025-08-23, .NET 6). The repository has no `README.md`. Every fact below comes from the C# server code, unit tests, Bruno HTTP files, and Kubernetes manifests.

WatchCluster exposes one watchface endpoint, `GET /watch-api/v2/YAFace` (internally `GET /api/v2/YaFace`). It fans a query-string request out over Kafka to three worker services (reverse geocoding, weather, and currency exchange) and returns one aggregated JSON object of roughly 670 bytes. It has no endpoints for layout, `Slot` definitions, `Tile` assignments, or `Core Element` configuration.

## Endpoints and routing

### Active watchface endpoint

| Layer | Method and path | Source |
|---|---|---|
| Public production (Hetzner Traefik + nginx) | `GET https://ivan-b.com/watch-api/v2/YAFace` | `deploy/argo-watchface/overlays/hetzner/kustomization.yaml:22`, `deploy/argo-watchface/base/configmap-nginx.yaml:57-61` |
| Public dev (Proxmox Traefik + nginx) | `GET https://watch.bdgn.me/watch-api/v2/YAFace` | `deploy/argo-watchface/overlays/proxmox/kustomization.yaml:22`, `deploy/argo-watchface/base/configmap-nginx.yaml:57-61` |
| Kestrel backend | `GET /api/v2/YaFace` (or `/api/v2.0/YaFace`) | `IB.WatchCluster.Api/Controllers/YaFaceController.cs:19-20,51` |

Traefik routes `PathPrefix('/watch-api')` over TLS (`websecure`) to the nginx sidecar on port 8080 (`deploy/argo-watchface/base/ingress.yaml:7-16`). Nginx proxies `/watch-api/` to `http://watch-server/api/` (`deploy/argo-watchface/base/configmap-nginx.yaml:57-61`), which matches the Bruno client definitions in `bruno/YA-WatchFace/watchface.bru:8` and `bruno/YA-WatchFace/watchface copy.bru:8`. ASP.NET Core route matching is case-insensitive (`YaFace` and `YAFace` both match).

### Legacy and non-watchface endpoints

- `GET /garminapi/wf-service/` proxies to `/api/v1/YAFace/` (`deploy/argo-watchface/base/configmap-nginx.yaml:48-53`). `YaFaceController` declares `[ApiVersion("1.0", Deprecated = true), ApiVersion("2.0")]` (`YaFaceController.cs:20`), and `Program.cs:121` defaults unspecified versions to `1.0`, but `YaFaceController.Get` only maps to `2.0` (`YaFaceController.cs:51`). Any v1 request fails with HTTP 400 (`UnsupportedApiVersion`).
- `GET /health/ready` and `GET /health/live` expose Kubernetes health checks (`IB.WatchCluster.Api/Program.cs:152-157`, proxied under `/health` in `configmap-nginx.yaml:69-71`).
- `YaSailController` (`IB.WatchCluster.Api/Controllers/YaSailController.cs`), `RouteStorageController` (`IB.WatchCluster.Api/Controllers/RouterStorageController.cs`), and the Go services under `IB.YasDataApi/` serve an unrelated sailing route application and are marked `[Obsolete]` in the .NET API.

### Query parameters

All inputs travel in the URL query string. `WatchRequest` is compiled in `IB.WatchCluster.Abstract` with `<Nullable>warnings</Nullable>` (`IB.WatchCluster.Abstract/IB.WatchCluster.Abstract.csproj:5`), so ASP.NET Core `[ApiController]` does not mark string query parameters as implicitly required.

| Query param | C# property (`WatchRequest.cs`) | Type | Required | Behavior and constraints |
|---|---|---|---|---|
| `apiToken` | Checked in `TokenAuthenticationHandler` (`Program.cs:106`, `appsettings.json:7`) | `string` | Yes | Static shared API token. Missing or wrong value returns HTTP 403. |
| `lat` | `Lat` (`WatchRequest.cs:23-25`) | `decimal?` | Conditional | WGS84 latitude in decimal degrees. Omitting either `lat` or `lon` skips both `location` and `weather` (`GeoapifyService.cs:55-56`, `WeatherService.cs:38-39`). Non-numeric input returns HTTP 400. Persisted in Postgres as `numeric(18,12)` (`dump.sql:165`). |
| `lon` | `Lon` (`WatchRequest.cs:30-32`) | `decimal?` | Conditional | WGS84 longitude in decimal degrees. Same rules as `lat`. |
| `did` | `DeviceId` (`WatchRequest.cs:37-38`) | `string` | Recommended | Garmin unique device ID (40-char hex in `test.http:4`). Keys the 5-second rate limit (`YaFaceController.cs:55`, `RequestRateLimit.cs:48-54`) and 24-hour location cache (`GeoapifyService.cs:75`). `DbSink` substitutes `"unknown"` if omitted (`SinkService.cs:73`). |
| `dn` | `DeviceName` (`WatchRequest.cs:64-65`) | `string` | No | Device model string (examples: `fenix6spro`, `unknown`). Stored in Postgres `DeviceInfo` on first insert (`SinkService.cs:74`). |
| `av` | `Version` (`WatchRequest.cs:44-45`) | `string` | No | Watchface app version (example: `0.10.17`). Telemetry only. |
| `fw` | `Framework` (`WatchRequest.cs:50-52`) | `string` | No | Watch firmware version (examples: `19.20`, `28.2`). Telemetry only. |
| `ciqv` | `CiqVersion` (`WatchRequest.cs:57-59`) | `string` | No | Connect IQ runtime version (examples: `3.2.6`, `3.4.5`). Telemetry only. |
| `wp` | `WeatherProvider` (`WatchRequest.cs:76-77`) | `string` | No | Parsed case-insensitively with `Enum.TryParse<WeatherProvider>` (`WeatherService.cs:43`): `OpenWeather` (`0`), `DarkSky` (`1`), `AppleDarkSky` (`2`). Omitted or unparseable non-numeric strings default to `OpenWeather`. `DarkSky` routes to `AppleDarkSky` (`WeatherService.cs:48-49`). Unknown numeric strings (such as `99`) return `weather.status.statusCode = -1` (`WeatherService.cs:51`). |
| `wapikey` | `DarkskyKey` (`WatchRequest.cs:70-71`) | `string` | No | Dead parameter. The legacy `RequestDarkSky` call is commented out at `WeatherService.cs:47`. |
| `bc` | `BaseCurrency` (`WatchRequest.cs:79-81`) | `string` | Conditional | Base ISO-4217 currency code (example: `EUR`). Case-sensitive in cache key (`CurrencyExchangeService.cs:47`) and upstream URLs. |
| `tc` | `TargetCurrency` (`WatchRequest.cs:83-85`) | `string` | Conditional | Target ISO-4217 currency code (example: `USD`). If `bc` or `tc` is missing, or `bc == tc`, exchange lookup is skipped (`CurrencyExchangeService.cs:41-45`). |

`WatchRequest.RequestId` (`WatchRequest.cs:18-20`) is overwritten unconditionally with `Request.HttpContext.TraceIdentifier` inside `YaFaceController.Get` (`YaFaceController.cs:64-65`), so clients cannot supply it.

## Request and response JSON schemas

### Request body

None. `GET /watch-api/v2/YAFace` takes no request body.

### Serialization rules

`Program.cs:95` calls `builder.Services.AddControllers()` without custom `JsonOptions`. ASP.NET Core 6 therefore uses `System.Text.Json` web defaults:

- Properties with `[JsonPropertyName]` use their declared wire name; unannotated properties serialize in `camelCase` (`RequestId` becomes `"requestId"`, `RemoteSource` becomes `"remoteSource"`).
- C# enums serialize as integers (`RequestStatusCode` is `-1`, `0`, or `1`).
- `null` properties are included in the output, never omitted.
- Output is compact JSON with no indentation.
- `JavaScriptEncoder.Default` escapes non-ASCII characters as 6-byte `\uXXXX` sequences on the wire.

### `WatchResponse` schema (HTTP 200)

Defined across `BaseApiResponse.cs`, `WatchResponse.cs`, `LocationInfo.cs`, `WeatherInfo.cs`, `ExchangeRateInfo.cs`, and `RequestStatus.cs`.

#### Top-level object

| JSON key | C# property | Type | Unit or format | Notes and source |
|---|---|---|---|---|
| `requestId` | `WatchResponse.RequestId` | `string` | Kestrel `TraceIdentifier` (~22 chars) | Unannotated property serialized in camelCase (`WatchResponse.cs:13`). |
| `serverVersion` | `BaseApiResponse.ServerVersion` | `string` | `1.0.YYDDD.N-stable` (CI) or `1.0.0.0-dev-local` | From `AssemblyInformationalVersionAttribute` (`BaseApiResponse.cs:13-15`, `SolutionInfo.cs:11-18`, `.github/workflows/main-build.yml:30,41`). |
| `ref-interval` | `WatchResponse.RefInterval` | `int` | Integer (`15` in prod, `20` in `appsettings.json`, `40` class default) | Overwritten from `ApiConfiguration.RefreshInterval` (`YaFaceController.cs:116`, `deployment-api.yaml:48-49`). See cadence notes below. |
| `location` | `WatchResponse.LocationInfo` | `object` | `LocationInfo` | Always non-null on HTTP 200 (`CollectorHandler.cs:27,35-37`). |
| `weather` | `WatchResponse.WeatherInfo` | `object` | `WeatherInfo` | Always non-null on HTTP 200 (`CollectorHandler.cs:28,35-37`). |
| `exchange` | `WatchResponse.ExchangeRateInfo` | `object` | `ExchangeRateInfo` | Always non-null on HTTP 200 (`CollectorHandler.cs:29,35-37`). |

#### `location` (`LocationInfo`)

Wired to `GeoapifyService` in `IB.WatchCluster.ServiceHost/Program.cs:95-99` (`AzureMapService` and `VirtualEarthService` remain in the codebase but are not registered).

| JSON key | Type | Unit or format | Notes and source |
|---|---|---|---|
| `requestId` | `string \| null` | Kestrel `TraceIdentifier` | Leaked unannotated property (`LocationInfo.cs:29`). `null` on partial collector timeout. |
| `cityName` | `string \| null` | `"<locality>, <country>"` | `GeoapifyService.cs:128-139` picks the first string property among `city`, `town`, `village`, `hamlet`, `municipality`, `suburb`, `county`, `state`, appends `", "`, and appends `country`. No length limit and no `lang=en` query parameter (`ServiceHost/appsettings.json:21`), so localized non-ASCII strings appear. Returns `null` with `statusCode: 1` when Geoapify returns `features: []` (`GeoapifyService.cs:124`). |
| `status` | `object` | `RequestStatus` | Per-worker execution status (`LocationInfo.cs:41-42`). |

#### `weather` (`WeatherInfo`)

| JSON key | Type | Unit or range | Notes and source |
|---|---|---|---|
| `requestId` | `string \| null` | Kestrel `TraceIdentifier` | Leaked unannotated property (`WeatherInfo.cs:17`). `null` on partial collector timeout. |
| `weatherProvider` | `string \| null` | `"AppleDarkSky"` or `"OpenWeather"` | Actual provider that ran (`WeatherService.cs:116,152,197,234`). Requesting `wp=DarkSky` still returns `"AppleDarkSky"`. `null` when skipped or failed. |
| `icon` | `string \| null` | Closed 10-value string set or `null` | Mapped in `WeatherService.cs:78-114` (`AppleDarkSky`) and `WeatherService.cs:198-206` (`OpenWeather`). Values: `"clear-day"`, `"clear-night"`, `"cloudy"`, `"fog"`, `"partly-cloudy-day"`, `"partly-cloudy-night"`, `"rain"`, `"snow"`, `"sleet"` (`AppleDarkSky` only), `"wind"` (`AppleDarkSky` only). Unmapped Apple WeatherKit codes yield `null`, including `"Haze"` at night because line 82 maps `"Haze1"` without `"Haze0"`. Unknown OpenWeather codes default to `"clear-day"` (`WeatherService.cs:224`). |
| `precipProbability` | `number` (`decimal`) | `0` to `1` fraction | `AppleDarkSky` reads `forecastHourly.hours[0].precipitationChance` (`WeatherService.cs:148-150`). `OpenWeather` never sets this field, so it is always `0` (`WeatherService.cs:227-236`). |
| `temperature` | `number` (`decimal`) | Degrees Celsius (`C`) | Both Apple WeatherKit and OpenWeather (`units=metric`) return Celsius (`WeatherService.cs:139,232`). |
| `windSpeed` | `number` (`decimal`) | Meters per second (`m/s`) | Apple WeatherKit km/h is multiplied by `0.277778M` (`WeatherService.cs:151`), which can leave 7+ decimal digits on the wire. OpenWeather `units=metric` already returns `m/s` (`WeatherService.cs:233`). |
| `humidity` | `number` (`decimal`) | `0` to `1` fraction | Apple WeatherKit returns `0..1` directly (`WeatherService.cs:139`). OpenWeather `0..100` integer percentage is divided by `100` (`WeatherService.cs:229`). |
| `pressure` | `number` (`decimal`) | **hPa (mbar)** | Server doc bug. `WeatherInfo.cs:59` says `"in mm"`, yet neither `RequestAppleDarkSky` (`WeatherService.cs:139`) nor `RequestOpenWeather` (`WeatherService.cs:231`, `OpenWeatherTest.cs:29` with `1034`) converts from hPa/mbar to mmHg. Treat wire values as hPa. |
| `status` | `object` | `RequestStatus` | Per-worker execution status (`WeatherInfo.cs:67-68`). |

#### `exchange` (`ExchangeRateInfo`)

Wired to `TwelveData` (primary) and `ExchangeHost` (fallback) in `IB.WatchCluster.ServiceHost/Program.cs:105-110`. `CurrencyConverter.cs` is unused.

| JSON key | Type | Unit or range | Notes and source |
|---|---|---|---|
| `requestId` | `string \| null` | Kestrel `TraceIdentifier` | Leaked unannotated property (`ExchangeRateInfo.cs:17`). Cached `ExchangeRateInfo` objects are stored by reference (`CurrencyExchangeService.cs:60`) and mutated with `result.RequestId = message.Key` in `ProcessingService.cs:47`, so concurrent hits on the same pair can race on this inner field. |
| `exchangeRate` | `number` (`decimal`) | `1 bc = exchangeRate tc` | `0` when skipped, failed, or missing in upstream JSON (`TwelveData.cs:24`, `ExchangeHost.cs:25`). |
| `remoteSource` | `string` | `""`, `"TwelveData"`, or `"ExchangeHost"` | Leaked unannotated property (`ExchangeRateInfo.cs:32`). |
| `status` | `object` | `RequestStatus` | Per-worker execution status (`ExchangeRateInfo.cs:29-30`). |

#### `status` (`RequestStatus`)

| JSON key | Type | Values and meaning | Source |
|---|---|---|---|
| `statusCode` | `int` | `-1` (`Error`), `0` (`HasNotBeenRequested`), `1` (`Ok`) | `RequestStatus.cs:34-35,50-66` |
| `errorDescription` | `string \| null` | `.NET HttpStatusCode` enum name (such as `"Unauthorized"`, `"TooManyRequests"`), `"Internal Server Error"`, or `null` | `RequestStatus.cs:27,40-41`, `WeatherService.cs:60` |
| `errorCode` | `int` | Upstream HTTP status code, `500` on caught `WeatherService` exception, or `0` | `RequestStatus.cs:28,46-47`, `WeatherService.cs:59` |

#### Example `WatchResponse`

```json
{
  "requestId": "0HNF6P1A2B3C4:00000001",
  "location": {
    "requestId": "0HNF6P1A2B3C4:00000001",
    "cityName": "Vienna, Austria",
    "status": { "statusCode": 1, "errorDescription": null, "errorCode": 0 }
  },
  "weather": {
    "requestId": "0HNF6P1A2B3C4:00000001",
    "weatherProvider": "AppleDarkSky",
    "icon": "partly-cloudy-day",
    "precipProbability": 0.15,
    "temperature": 18.42,
    "windSpeed": 3.89,
    "humidity": 0.62,
    "pressure": 1013.25,
    "status": { "statusCode": 1, "errorDescription": null, "errorCode": 0 }
  },
  "exchange": {
    "requestId": "0HNF6P1A2B3C4:00000001",
    "exchangeRate": 1.08425,
    "status": { "statusCode": 1, "errorDescription": null, "errorCode": 0 },
    "remoteSource": "TwelveData"
  },
  "ref-interval": 15,
  "serverVersion": "1.0.25235.142-stable"
}
```

### Payload sizes in bytes

Measured from exact compact `System.Text.Json` web-default output (including nulls and leaked `requestId`/`remoteSource` fields):

| Scenario | Wire size (UTF-8 bytes) | Notes |
|---|---|---|
| Minimal 200 (no `lat`/`lon`, no `bc`/`tc`) | 600 B | All three sub-objects still serialize with default zeros and nulls. |
| Typical 200 (all 3 `Ok`, `"Vienna, Austria"`) | 673 B | Baseline case for watchface background memory planning. |
| Worst-case ASCII 200 (~100-char city/country, full decimals, error descriptions) | 839 B | Includes long `windSpeed` decimal expansion and HTTP status error names. |
| Worst-case non-ASCII 200 (46-char Cyrillic city/country) | 914 B | Default `\uXXXX` escaping inflates each non-ASCII code point to 6 bytes. An extreme 80-char non-ASCII `cityName` reaches ~1,100 to 1,200 B. |
| Error 403 (`ErrorResponse`) | 129 B | Missing `Content-Type` header. |
| Error 429 (`ErrorResponse`) | 142 B | Includes `Retry-After: 5` header. |
| Error 503 (`ErrorResponse`) | 202 B | Includes 32-char `traceId`. |
| Error 400 (`ValidationProblemDetails`, bad `lat`/`lon`) | ~350 to 500 B | Standard ASP.NET Core `application/problem+json`. |
| Error 404 (nginx `error404.html`) | ~764 B | HTML, not JSON (`deploy/argo-watchface/base/configmap-homeroot.yaml:55-96`). |

All watchface JSON responses stay around 0.6 to 1.2 KB, well within Garmin Connect IQ background process heap limits.

## Authentication and client identification

### Authentication mechanism

WatchCluster uses a single shared static token passed as a query parameter, configured via `ApiConfiguration.AuthSettings` (`AuthSettings.cs:8-27`, `appsettings.json:5-9`):

- Scheme name: `TokenSchema`
- Query parameter name: `apiToken`
- Secret value: injected from Kubernetes secret `watchface/AUTH_TOKEN` (`deploy/argo-watchface/base/deployment-api.yaml:55-59`; local default `"test-token"` in `appsettings.json:8`)

There is no `Authorization` header, no bearer token, no OAuth flow, and no per-user credential. `AddSwaggerExtension.cs:14-18` confirms `ParameterLocation.Query` with `SecuritySchemeType.ApiKey`.

In `TokenAuthenticationHandler.cs:29-42`, a missing `apiToken` returns `AuthenticateResult.NoResult()` and a mismatched `apiToken` returns `AuthenticateResult.Fail("Invalid auth token.")`. Because `YaFaceController.Get` carries `[Authorize]` (`YaFaceController.cs:51`), both cases invoke `HandleChallengeAsync` (`TokenAuthenticationHandler.cs:44-52`), which calls `ForbidAsync` and returns **HTTP 403 Forbidden** (never 401).

Two operational hazards live in `TokenAuthenticationHandler.cs:44-52`:

1. **Missing `Content-Type` header on 403.** `HandleChallengeAsync` calls `Response.WriteAsync(JsonSerializer.Serialize(...))` without setting `Response.ContentType = "application/json"`.
2. **Token in URL query string.** Putting the secret in the query string exposes it to proxy logs, and line 46 explicitly logs `Request.QueryString` on failed auth. Clients must only call WatchCluster over `https://`.

### Client identification

Clients identify themselves through unauthenticated telemetry query parameters (`did`, `dn`, `av`, `fw`, `ciqv`). Only `did` affects server behavior:

- `RequestRateLimit` uses `did` to throttle repeated requests (`YaFaceController.cs:55`, `RequestRateLimit.cs:48-54`).
- `GeoapifyService` keys its 24-hour reverse-geocode cache as `loc-{did}` (`GeoapifyService.cs:75`).
- `DbSink` calls Postgres function `add_device(device_id, device_name)` to upsert into `DeviceInfo` (`SinkService.cs:71-76`, `dump.sql:101-136`).

## Polling cadence, caching, rate limits, and errors

### Polling cadence

Every `200 OK` response carries `"ref-interval"` populated from `ApiConfiguration.RefreshInterval` (`YaFaceController.cs:116`):

- Production Kubernetes deployment: `15` (`deploy/argo-watchface/base/deployment-api.yaml:48-49`)
- `appsettings.json`: `20` (`IB.WatchCluster.Api/appsettings.json:4`)
- C# property default: `40` (`WatchResponse.cs:37`, `ApiConfiguration.cs:27`)

WatchCluster source code does not state the unit in a comment (`WatchResponse.cs:34` only writes `interval for next refresh`). In Garmin Connect IQ, background temporal events have a 5-minute platform minimum, and values of `15`, `20`, and `40` match minutes.

### HTTP cache headers and server-side caches

`/api/v2/YaFace` sends **no HTTP caching headers** (no `Cache-Control`, `ETag`, `Last-Modified`, or `Expires`). Only the healthcheck endpoints emit `Cache-Control: no-store, no-cache` (`HealthcheckWriter.cs:17,30`). Responses through nginx include `Access-Control-Allow-Origin: *` (`configmap-nginx.yaml:25`), and ASP.NET Core API versioning adds `api-supported-versions` and `api-deprecated-versions` headers (`Program.cs:122`).

Inside the cluster, each worker uses a process-local `MemoryCache` (and both `hetzner` and `proxmox` overlays run **2 replicas** of `watchface-location`, `watchface-weather`, and `watchface-exchange`, splitting in-memory caches across pods; `overlays/hetzner/kustomization.yaml:40-50`, `overlays/proxmox/kustomization.yaml:40-50`):

| Worker | Cache TTL | Cache key | Notes and source |
|---|---|---|---|
| `LocationInfo` (`GeoapifyService`) | 24 hours | `loc-{did}` | Requires exact `decimal` equality (`locationCache.Latitude == lat && locationCache.Longitude == lon`); any change removes the entry and hits Geoapify (`GeoapifyService.cs:75-92`). |
| `ExchangeRateInfo` (`CurrencyExchangeService`) | 90 minutes | `er-{bc}-{tc}` | Case-sensitive. Cached only when `statusCode == 1 && exchangeRate != 0` (`CurrencyExchangeService.cs:47-62`). Primary `TwelveData` has a Polly circuit breaker (opens for 1 hour after 2 errors or zero rates) that falls back to `ExchangeHost` (`CurrencyExchangeService.cs:85-118`). |
| `WeatherInfo` (`WeatherService`) | None | None | Every request with `lat` and `lon` makes a live upstream HTTP call (`WeatherService.cs:42-52`). |

### Rate limits

`YaFaceController.Get` applies `[RequestRateFactory(KeyField = "did", Seconds = 5)]` (`YaFaceController.cs:55`). `RequestRateLimit.cs:41-78` enforces at most 1 request per 5 seconds per `(did, requestPath)` in a static `MemoryCache` on the single `watchface-api` replica.

- **Throttled requests.** Exceeding the limit returns HTTP `429 Too Many Requests`, header `Retry-After: 5`, and `ErrorResponse` JSON (`RequestRateLimit.cs:65-73`).
- **Missing `did` bypass.** If `did` is omitted or empty, `RequestRateLimit` returns early without throttling (`RequestRateLimit.cs:50-51`).

### Timeouts and partial responses

`YaFaceController.Get` publishes `WatchRequest` to Kafka topic `watch-request` (`Topics.cs:7`) and waits in `CollectorHandler.GetCollectedMessages` on `watch-response` (`Topics.cs:8`) for 3 messages matching `requestId` or a **15-second timeout**, whichever happens first (`CollectorHandler.cs:16-22`).

- **All 3 workers reply in time.** Returns HTTP 200 with each worker's own `status`.
- **1 or 2 workers reply within 15 seconds.** Returns HTTP 200, and every missing sub-object is filled with `new T { RequestStatus = new RequestStatus(RequestStatusCode.Error) }` (`statusCode: -1`, `errorCode: 0`, `errorDescription: null`, `requestId: null`; `CollectorHandler.cs:35-37`).
- **0 workers reply within 15 seconds.** `WatchResponse.RequestId` stays `null`, which fails the `watchResponse.RequestId != requestId` check in `YaFaceController.cs:109-114` and throws `ApiException(503, "Server Error: temporarily unable to process request")`.
- **Kafka publish fails.** `YaFaceController.cs:100-103` throws `ApiException(503, "Server Error: Unable deliver message to the queue")`.

### Error response shapes

`WatchCluster` returns **three different error formats** depending on which layer rejects the request:

| HTTP status | Trigger | Body shape | Content-Type and headers | Source |
|---|---|---|---|---|
| `400` | Bad `lat`/`lon` model binding | ASP.NET Core `ValidationProblemDetails` (`type`, `title`, `status`, `traceId`, `errors`) | `application/problem+json` | `[ApiController]` default (`YaFaceController.cs:17`, `Program.cs:95`) |
| `400` | Wrong or unsupported API version (such as `/v1/YAFace`) | `ErrorResponse` (`statusCode`, `statusMessage` = error code, `description`, `traceId: null`, `serverVersion`) | `application/json` | `VersioningErrorProvider.cs:12-23`, `Program.cs:123` |
| `403` | Missing or invalid `apiToken` | `ErrorResponse` (`statusCode: 403`, `statusMessage: null`, `description: "Unauthorized access"`, `traceId: null`, `serverVersion`) | **No `Content-Type` header set** | `TokenAuthenticationHandler.cs:44-52` |
| `404` | Unknown path | Static HTML (`error404.html`), intercepted by nginx | `text/html` | `configmap-nginx.yaml:23,29-33`, `configmap-homeroot.yaml:55-96` |
| `429` | >1 request per 5s for the same `did` | `ErrorResponse` (`statusCode: 429`, `statusMessage: null`, `description: "Too many requests, retry after 5"`, `traceId: null`, `serverVersion`) | `application/json`, `Retry-After: 5` | `RequestRateLimit.cs:65-73` |
| `500` / `503` | `ApiException` (Kafka failure, 15s total timeout) or unhandled exception | `ErrorResponse` (`statusCode`, `statusMessage`: `"API Exception"` or `"Internal Server Error"`, `description`, `traceId`, `serverVersion`) | `application/json` | `ExceptionHandlerMiddleware.cs:37-64` |

`ErrorResponse` wire schema (`ErrorResponse.cs:8-30`, `BaseApiResponse.cs:13-15`):

```json
{
  "statusCode": 503,
  "statusMessage": "API Exception",
  "description": "Server Error: temporarily unable to process request",
  "traceId": "4bf92f3577b34da6a3ce929d0e0e4736",
  "serverVersion": "1.0.25235.142-stable"
}
```

## Layout, Slot, and Tile configuration endpoints

WatchCluster exposes **no endpoints** for watchface layout, `Slot` geometry, `Tile` assignments, `Core Element` settings, or remote user preferences. Across the entire repository, the only active watchface endpoint is `GET /api/v2/YaFace`, which is a read-only aggregator for reverse-geocoded location, current weather, and one currency exchange pair.

For `ya-twf`, all `Slot`-to-`Tile` bindings, `Tile` parameters (`bc`, `tc`, `wp`), and the `apiToken` secret must live on-device in Connect IQ app settings (`settings.xml` / `properties.xml`). The Data Layer consumes WatchCluster strictly for those three external feeds and reads all watch metrics (battery, heart rate, steps, Body Battery, barometer, notifications) from on-device Connect IQ APIs.

## Garmin Connect IQ assumptions and Data Layer constraints

WatchCluster was built specifically for a Garmin Connect IQ watchface background service (`System.ServiceDelegate`). Its design encodes several concrete constraints that the `ya-twf` Data Layer and `Tile` contracts must respect:

1. **One aggregated GET per background wake, no in-wake retries.** Combining location, weather, and FX into one ~673-byte response suits Connect IQ background RAM limits. However, the 15-second collector timeout (`CollectorHandler.cs:21`) consumes half of Connect IQ's ~30-second background execution budget. Do not retry failed calls inside the same background wake; wait for the next temporal event.
2. **Inspect HTTP status before reading the response body.** Because HTTP 403 lacks a `Content-Type` header (`TokenAuthenticationHandler.cs:48-51`) and HTTP 404 returns HTML (`configmap-nginx.yaml:23`), Connect IQ `Communications.makeWebRequest` with `HTTP_RESPONSE_CONTENT_TYPE_JSON` can reject the body or pass `null` data even when a response arrived. Classify `403`, `429`, `404`, and `5xx` from `responseCode` first rather than expecting a parsed `ErrorResponse` dictionary.
3. **One FX pair per request, throttled to 1 request per 5 seconds.** `WatchRequest` accepts a single `bc`/`tc` pair, and `RequestRateLimit` enforces a 5-second cooldown per `did`. Fetching two distinct FX pairs in one background wake requires sleeping past the rate limit and doubles timeout risk. Keep v1 backend FX to a single configured pair (or defer multi-pair rotation across wakes).
4. **Round GPS coordinates before requesting.** `GeoapifyService.cs:78` compares cached `lat` and `lon` with exact `decimal` equality. Raw watch GPS jitter in the 5th or 6th decimal place busts the 24-hour cache on every poll. Rounding coordinates to 3 or 4 decimal places (~11 to 110 m) in the Data Layer keeps location cache hits working.
5. **Convert all weather units on the watch, and ignore the `in mm` comment.** Wire units are fixed: `temperature` in Celsius, `windSpeed` in m/s, `humidity` and `precipProbability` as `0..1` fractions, and `pressure` in **hPa (mbar)** (not mmHg, despite `WeatherInfo.cs:59`). The Data Layer must convert these according to watch system units.
6. **Handle partial HTTP 200 failures per domain.** A 200 response can have `location.status.statusCode == 1` while `weather.status.statusCode == -1` (provider failure or 15-second partial timeout). The Data Layer must check each section's `status.statusCode` independently, updating only sections with `statusCode == 1` and preserving last-known-good cached values (with per-domain timestamps) for sections that return `-1` or `0`.
7. **Handle nullable weather `icon`, zero `precipProbability` on OpenWeather, and unbounded non-ASCII `cityName`.** Weather `Tile`s need a fallback glyph when `icon` is `null` or unrecognized (for example, `"Haze"` at night on `AppleDarkSky`), and must recognize that `OpenWeather` never populates `precipProbability`. Location `Tile`s must truncate or ellipsize arbitrary-length `"<locality>, <country>"` strings to fit their `Slot` and tolerate non-ASCII Unicode characters (or strip/fallback if custom bitmap fonts are ASCII-only).
8. **Skip unused backend domains via query omission.** Sending `lat` and `lon` always triggers both `GeoapifyService` and an uncached upstream weather call (`WeatherService`). If no `Slot` holds a weather or location `Tile` (or the watch has no position fix), omit `lat` and `lon` so both workers return `statusCode: 0` immediately. If no `Slot` holds an FX `Tile`, omit `bc` and `tc`. If no `Slot` needs any WatchCluster feed, skip the background HTTP request completely.
9. **Manage freshness locally and honor `ref-interval`.** WatchCluster sends no HTTP caching headers and no observation timestamps inside `WatchResponse`. The Data Layer must stamp each successful domain update with local `Time.now()` to drive stale states, and schedule the next background temporal event from `ref-interval` (clamped to Connect IQ's 5-minute minimum).
