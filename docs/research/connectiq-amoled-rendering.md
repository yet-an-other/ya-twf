# Connect IQ 454x454 AMOLED rendering, memory, and AOD constraints

Research note for [issue #4](https://github.com/yet-an-other/ya-twf/issues/4). Every number and API rule below comes from Garmin's official Connect IQ documentation at `developer.garmin.com/connect-iq/`, the local Connect IQ System 9 SDK `connectiq-sdk-lin-9.3.1-2026-12-07-7ab200325`, and device config files under `~/.Garmin/ConnectIQ/Devices/`.

## Executive summary and architecture blockers

Five hard limits bound how Core Elements, shaped Slots, and shape-adapting Tiles can render on 454x454 round AMOLED watches.

1. **Resolution mismatch in the current project scope.** Only `epix2pro51mm` is 454x454 in the Epix Gen 2 line. Both `epix2` and `epix2pro47mm` have 416x416 screens. By contrast, `fenix847mm` covers both the 47mm and 51mm Fenix 8 AMOLED watches at 454x454. Map #1 needs an explicit choice: drop 47mm Epix Gen 2 models from v1, or add a 416x416 layout scale.
2. **Hard 128 KiB watchface heap and separate 3 MiB shared graphics pool.** All 16 round 454x454 AMOLED targets cap the foreground watchface heap at 131,072 bytes and the background service at 65,536 bytes. Bitmaps, custom fonts, and `BufferedBitmap` pixel buffers live outside the heap in a 3 MiB shared graphics pool, or 4 MiB on Venu 3, where the OS can evict unlocked buffers.
3. **Rectangular clipping only and no native gradients.** `Dc.setClip` accepts only an axis-aligned rectangle. Non-rectangular Slots such as outer arcs and circular dials cannot use clip masks. `Toybox.Graphics` has no gradient fill API, so shading requires pre-baked PNG or YUV bitmaps, `BitmapTexture` fills, or 32-bit `0xAARRGGBB` translucent shapes.
4. **Anti-aliasing breaks paletted `BufferedBitmap` caches.** Calling `Dc.setAntiAlias(true)` or drawing any anti-aliased font onto a paletted `BufferedBitmap` throws `Graphics.InvalidPaletteException`. Any anti-aliased off-screen cache must use full 16-bit or 32-bit color, costing 403 KiB to 805 KiB per full-screen 454x454 buffer out of a shared 3 MiB pool.
5. **AMOLED Always-On Display enforces a 10% total luminance cap and has no 1 Hz partial updates.** `WatchFace.onPartialUpdate` is unavailable on every AMOLED device. Low-power AOD updates run strictly once per minute via `onUpdate(dc)` and must stay under 10% total screen luminance on CIQ 5.0+ devices, or the firmware turns the display off until the next wrist gesture.

## Device targets, memory ceilings, and the graphics pool

### Resolution check on Fenix 8 and Epix Gen 2

Garmin's [Compatible Devices](https://developer.garmin.com/connect-iq/compatible-devices/) table and the local `compiler.json` files show a screen size split across the watches named in Map #1.

| Manifest ID | Marketing models | Resolution | Display | API level | Fits 454x454 v1 |
| --- | --- | --- | --- | --- | --- |
| `fenix847mm` | Fenix 8 47mm / 51mm, Tactix 8 47mm / 51mm, Quatix 8 47mm / 51mm | 454x454 | AMOLED 16-bit | 6.0.3 | Yes |
| `fenix8pro47mm` | Fenix 8 Pro 47mm / 51mm / MicroLED, Quatix 8 Pro 47mm / 51mm | 454x454 | AMOLED 16-bit | 6.0 | Yes |
| `epix2pro51mm` | Epix Pro Gen 2 51mm, D2 Mach 1 Pro, Tactix 7 AMOLED Edition | 454x454 | AMOLED 16-bit | 5.2.0 | Yes |
| `epix2` | Epix Gen 2, Quatix 7 Sapphire | 416x416 | AMOLED 16-bit | 5.2.0 | No, 416x416 |
| `epix2pro47mm` | Epix Pro Gen 2 47mm, Quatix 7 Pro | 416x416 | AMOLED 16-bit | 5.2.0 | No, 416x416 |
| `epix2pro42mm` | Epix Pro Gen 2 42mm | 390x390 | AMOLED 16-bit | 5.2.0 | No, 390x390 |
| `fenix843mm` | Fenix 8 43mm | 416x416 | AMOLED 16-bit | 6.0.3 | No, 416x416 |
| `fenix8solar47mm` | Fenix 8 Solar 47mm | 260x260 | MIP 64-color | 6.0.3 | No, MIP |
| `fenix8solar51mm` | Fenix 8 Solar 51mm, Tactix 8 Solar 51mm | 280x280 | MIP 64-color | 6.0.3 | No, MIP |

Sources: [Compatible Devices](https://developer.garmin.com/connect-iq/compatible-devices/), local SDK `doc/docs/Device_Reference/Overview.html`, and `~/.Garmin/ConnectIQ/Devices/<id>/compiler.json`.

This mismatch matters before layout geometry locks in ticket #5. Fenix 8 47mm and 51mm share one manifest target, `fenix847mm`, because both ship with a 1.4-inch 454x454 panel. The 47mm Epix Gen 2 and Epix Pro 47mm ship with a 1.3-inch 416x416 panel.

### Complete 454x454 round AMOLED target list in SDK 9.3.1

Connect IQ SDK 9.3.1 defines 16 round 454x454 AMOLED manifest targets. Every single one exposes 65,536 colors, 16 bits per pixel, a 131,072-byte watchface heap, and a 65,536-byte background heap. `fenix9pro51mm` stepped up to 466x466 and is excluded here.

| Manifest ID | Device name | API level | Watchface heap | Background heap | Graphics pool | Launcher icon |
| --- | --- | --- | --- | --- | --- | --- |
| `fenix847mm` | Fenix 8 47/51mm, Tactix 8 47/51mm, Quatix 8 47/51mm | 6.0 | 128 KiB | 64 KiB | 3 MiB | 65x65 |
| `fenix8pro47mm` | Fenix 8 Pro 47/51mm / MicroLED, Quatix 8 Pro 47/51mm | 6.0 | 128 KiB | 64 KiB | Not local | 65x65 |
| `fenix947mm` | Fenix 9 47/51mm | 6.0 | 128 KiB | 64 KiB | 3 MiB | 65x65 |
| `fenix9pro47mm` | Fenix 9 Pro 47mm | 6.0 | 128 KiB | 64 KiB | 3 MiB | 65x65 |
| `epix2pro51mm` | Epix Pro Gen 2 51mm, D2 Mach 1 Pro, Tactix 7 AMOLED | 5.2 | 128 KiB | 64 KiB | 3 MiB | 60x60 |
| `fr965` | Forerunner 965 | 5.2 | 128 KiB | 64 KiB | 3 MiB | 65x65 |
| `fr970` | Forerunner 970 | 6.0 | 128 KiB | 64 KiB | Not local | 65x65 |
| `fr57047mm` | Forerunner 570 47mm | 6.0 | 128 KiB | 64 KiB | Not local | 65x65 |
| `venu3` | Venu 3 | 5.2 | 128 KiB | 64 KiB | 4 MiB | 70x70 |
| `venu445mm` | Venu 4 45mm, D2 Air X15 | 6.0 | 128 KiB | 64 KiB | Not local | 65x65 |
| `approachs7047mm` | Approach S70 47mm | 5.1 | 128 KiB | 64 KiB | 3 MiB | 70x70 |
| `approachs7247mm` | Approach S72 47mm | 6.0 | 128 KiB | 64 KiB | Not local | 65x65 |
| `descentmk351mm` | Descent Mk3i 51mm | 5.1 | 128 KiB | 64 KiB | 3 MiB | 60x60 |
| `d2mach2` | D2 Mach 2 | 6.0 | 128 KiB | 64 KiB | Not local | 65x65 |
| `d2mach2pro` | D2 Mach 2 Pro | 6.0 | 128 KiB | 64 KiB | Not local | 65x65 |
| `marq3` | MARQ Gen 3 series | 6.0 | 128 KiB | 64 KiB | Not local | 65x65 |

Locally installed `simulator.json` configs verify 3,145,728 bytes for Fenix 8, Fenix 9, Epix Pro 51mm, Forerunner 965, Approach S70 47mm, and Descent Mk3i 51mm, and 4,194,304 bytes for Venu 3. Targets marked "Not local" were checked against SDK 9.3.1 `Device_Reference` HTML rather than downloaded device packages. All 16 targets run API level 5.1 or higher, so setting `minApiLevel="5.1.0"` or `"5.0.0"` covers the whole 454x454 round AMOLED fleet without pre-CIQ 4 compatibility code.

Sources: [Compatible Devices](https://developer.garmin.com/connect-iq/compatible-devices/), [Device Reference](https://developer.garmin.com/connect-iq/device-reference/), local SDK `doc/docs/Device_Reference/*.html`, and `~/.Garmin/ConnectIQ/Devices/<id>/{compiler,simulator}.json`.

### How allocations count against app heap vs graphics pool

Connect IQ 4.0 split runtime memory into two separate regions on modern watches: the per-app heap and a device-wide graphics resource pool.

- **What consumes the 128 KiB watchface heap.** Compiled Monkey C code, global and static variables, the call stack, runtime objects, Arrays and Dictionaries, loaded string and `jsonData` resources, the `Rez` symbol table, and small `Graphics.ResourceReference` wrapper handles. Monkey C uses reference counting, so circular references leak heap memory unless broken with `Object.weak()`.
- **What lives in the 3 MiB shared graphics pool.** Loaded bitmap resources via `BitmapReference`, custom BMFont resources via `FontReference`, and off-screen `BufferedBitmap` pixel data via `BufferedBitmapReference`. The watch shares this pool across apps and system graphics, so a watchface cannot assume it owns all 3 MiB.
- **Resource scoping for the 64 KiB background service.** Every `<bitmap>`, `<font>`, `<string>`, and `<jsonData>` entry adds runtime table overhead. Resources default to `scope="foreground"`, which keeps them out of the 64 KiB background process. Strings used only in Garmin Connect Mobile settings should carry `scope="settings"` to keep them out of both foreground and background heaps.
- **Code space relief on System 7 and System 8.** API 5.0+ opcodes shrink compiled code by roughly 20% to 30%, and the compiler resolves `has` checks at compile time to drop dead branches. On devices supporting System 8 extended code space, including `fenix847mm`, `epix2pro51mm`, `fr965`, and `venu3`, decorating cold functions or modules with `(:extendedCode)` moves their bytecode into demand-paged 4 KiB pages, declared as `codePageSize: 4096` in `compiler.json`, outside the 128 KiB heap up to 16 MiB total. Keep hot `onUpdate` drawing code out of `:extendedCode` because paging in a cold page adds latency. Some targets such as `approachs7047mm`, `descentmk351mm`, `fr57047mm`, and `fr970` have had compiler or firmware gaps where `:extendedCode` is ignored and code falls back into normal heap. Design the watchface to fit inside 128 KiB without relying on `:extendedCode`, and keep `:extendedCode` as a fallback for cold formatting or config parsing.

Sources: [Core Topics: Graphics](https://developer.garmin.com/connect-iq/core-topics/graphics/), [Core Topics: Resources](https://developer.garmin.com/connect-iq/core-topics/resources/), [Objects, Modules, and Memory](https://developer.garmin.com/connect-iq/monkey-c/objects-and-memory/), [Annotations](https://developer.garmin.com/connect-iq/monkey-c/annotations/), [A Whole New World of Graphics with Connect IQ 4](https://forums.garmin.com/developer/connect-iq/b/news-announcements/posts/a-whole-new-world-of-graphics-with-connect-iq-4), [Welcome to System 7](https://forums.garmin.com/developer/connect-iq/b/news-announcements/posts/welcome-to-system-7), [Garmin Bug Report: Extended code space](https://forums.garmin.com/developer/connect-iq/i/bug-reports/extended-code-space-extendedcode-is-not-supported-for-some-of-the-newest-devices), and local SDK `samples/ExtendedCodeSpace/manifest.xml`.

## Drawing, clipping, buffering, and font constraints

### Clipping is rectangular only

`Dc.setClip(x, y, width, height)` restricts drawing to one axis-aligned rectangle, and `Dc.clearClip()` removes it. `Dc` has no circular, rounded-rectangle, polygon, or alpha-mask clipping API.

For Slot and Tile rendering, this splits Slots into two groups:

- **Rectangular card and compact-metric Slots.** Calling `dc.setClip(slot.x, slot.y, slot.w, slot.h)` before invoking a Tile stops stray sparkline points or wide text strings from bleeding into neighbor Slots, then `dc.clearClip()` restores full-screen drawing. Pair this with `Graphics.fitTextToArea()` when truncating long labels.
- **Curved arc, dial, and rounded-corner Slots.** `setClip` only bounds their outer bounding box. Rounded card backgrounds work by drawing `fillRoundedRectangle` first and keeping inner Tile content inside an inset safe rectangle. Outer rim arcs and circular dial Slots must compute exact angular and radial bounds in code, or render through a masked bitmap texture.

Sources: [Toybox.Graphics.Dc](https://developer.garmin.com/connect-iq/api-docs/Toybox/Graphics/Dc.html) and [Toybox.Graphics](https://developer.garmin.com/connect-iq/api-docs/Toybox/Graphics.html).

### Off-screen buffering with `Graphics.createBufferedBitmap`

On CIQ 4.0+ devices, allocate off-screen buffers with `Graphics.createBufferedBitmap(options)`, which returns a `Graphics.BufferedBitmapReference` backed by the graphics pool. The older `new Graphics.BufferedBitmap(options)` constructor is deprecated.

Three lifecycle rules determine whether static layer caching pays off:

1. **Lazy allocation and silent eviction.** Pool memory allocates when you call `ref.get()`. While the returned `BufferedBitmap` stays in scope, it is locked in the pool. Once that strong reference leaves scope, the graphics pool can purge it whenever another resource needs room. Unlike static `BitmapResource` assets, purged `BufferedBitmap` pixel data is never restored automatically. Always check `bitmap.isCached()` after `ref.get()`, and re-render the layer if it returns `false`.
2. **Hard failure when over-locking.** If locked buffers and loaded resources exceed free graphics pool space, `get()`, `getWidth()`, or `getHeight()` throws `Graphics.OutOfGraphicsMemoryException`.
3. **Paletted buffers forbid anti-aliasing and anti-aliased fonts.** Calling `dc.setAntiAlias(true)` or calling `dc.drawText()` with an anti-aliased font, which covers most built-in fonts on AMOLED watches, throws `Graphics.InvalidPaletteException` on any `BufferedBitmap` created with `:palette`.

Because AMOLED cards, arcs, and typography look jagged without anti-aliasing, any cached layer with anti-aliased shapes or text must omit `:palette` and pay full color depth.

| Buffer configuration | Bits per pixel | 454x454 full-screen cost | 200x100 wide card Slot cost | Anti-aliasing allowed |
| --- | --- | --- | --- | --- |
| 4-color `:palette` | 2 bpp | ~50 KiB | ~5 KiB | No |
| 16-color `:palette` | 4 bpp | ~101 KiB | ~10 KiB | No |
| 256-color `:palette` | 8 bpp | ~201 KiB | ~20 KiB | No |
| Full RGB565, no palette | 16 bpp | ~403 KiB | ~39 KiB | Yes |
| Full color + `ALPHA_BLENDING_FULL` | 32 bpp | ~805 KiB | ~78 KiB | Yes |

Pixel math follows Garmin's bit-depth table in [How Do I Optimize Bitmaps?](https://developer.garmin.com/connect-iq/connect-iq-faq/how-do-i-optimize-bitmaps/), calculated as `width * height * bpp / 8` plus minor header overhead. Avoid `:alphaBlending => Graphics.ALPHA_BLENDING_PARTIAL`. Garmin warns that drawing pixels that are neither fully opaque nor fully transparent onto an `ALPHA_BLENDING_PARTIAL` buffer produces inconsistent results between real devices and the simulator.

The practical ceiling is low. Developers hit the graphics pool limit at roughly three full-screen full-color buffers on 416x416 Epix Pro 47mm with the same 3 MiB pool. For this watchface, keep at most one full-screen cache for static chrome, or cache individual expensive Slots at Slot dimensions instead of full-screen dimensions, and draw lightweight Slots directly on `onUpdate(dc)`.

Sources: [Core Topics: Graphics](https://developer.garmin.com/connect-iq/core-topics/graphics/), [Toybox.Graphics](https://developer.garmin.com/connect-iq/api-docs/Toybox/Graphics.html), [Toybox.Graphics.BufferedBitmap](https://developer.garmin.com/connect-iq/api-docs/Toybox/Graphics/BufferedBitmap.html), [Toybox.Graphics.BufferedBitmapReference](https://developer.garmin.com/connect-iq/api-docs/Toybox/Graphics/BufferedBitmapReference.html), [Toybox.Graphics.OutOfGraphicsMemoryException](https://developer.garmin.com/connect-iq/api-docs/Toybox/Graphics/OutOfGraphicsMemoryException.html), [Toybox.Graphics.Dc](https://developer.garmin.com/connect-iq/api-docs/Toybox/Graphics/Dc.html), and [Garmin Forums: Design pattern for drawing views in advance](https://forums.garmin.com/developer/connect-iq/f/discussion/408291/design-pattern-for-drawing-views-in-advance-to-improve-responsiveness).

### Drawing calls, alpha blending, and the absence of gradients

All 454x454 AMOLED targets declare `alphaBlendingSupport: true`, `enhancedGraphicSupport: true`, and packed `png`, `jpg`, and `yuv` bitmap formats in `compiler.json`. `Toybox.Graphics.Dc` exposes 33 methods in SDK 9.3.1, with these hard limits:

- **Anti-aliasing via `Dc.setAntiAlias`.** Off by default on every `onUpdate(dc)` call. Call `dc.setAntiAlias(true)` at the start of high-power rendering for smooth arcs, lines, circles, rounded rectangles, and polygons.
- **Arcs via `Dc.drawArc`.** Stroke-only; there is no `fillArc`. Set arc thickness with `Dc.setPenWidth(px)`. Angles run counter-clockwise from 3 o'clock: `0` is 3 o'clock, `90` is 12 o'clock, `180` is 9 o'clock, and `270` is 6 o'clock, paired with `ARC_COUNTER_CLOCKWISE` or `ARC_CLOCKWISE`. Two traps break gauge Tiles if missed: all numeric arguments truncate toward zero to integers, and passing `degreeStart == degreeEnd` draws a full 360-degree circle instead of nothing. Guard zero-sweep arcs with an explicit skip check. Endpoints have flat caps; draw `fillCircle` dots at the start and end coordinates if a Slot needs rounded arc caps.
- **Polygons via `Dc.fillPolygon` and sparklines.** There is no `Dc.drawPolygon` outline call. `fillPolygon(pts)` enforces a hard maximum of **64 points** per call. Wide card sparklines should stroke their series with `Dc.drawLine` segments and, if rendering a shaded area fill under the line, downsample to at most 62 data samples plus two baseline corner points, or split the fill into adjacent polygons.
- **Cards and dials.** `drawRoundedRectangle`, `fillRoundedRectangle`, `drawCircle`, `fillCircle`, `drawEllipse`, `fillEllipse`, and `drawLine` are built in and obey `setPenWidth`.
- **Alpha channels and blend modes via `Dc.setFill`, `Dc.setStroke`, and `Dc.setBlendMode`.** Unlike `Dc.setColor(fg, bg)` which accepts 24-bit `0xRRGGBB`, `setFill` and `setStroke` accept 32-bit `0xAARRGGBB` colors built with `Graphics.createColor(a, r, g, b)` or a `Graphics.BitmapTexture`, and override `setColor` for shape fills and strokes. `Dc.drawText` ignores `setFill` and `setStroke` and obeys only `setColor`. Blend modes `BLEND_MODE_SOURCE_OVER`, the default, and `BLEND_MODE_SOURCE`, aliased as `BLEND_MODE_NO_BLEND` and supported only for bitmap draws, work on all targets. `BLEND_MODE_MULTIPLY` and `BLEND_MODE_ADDITIVE` require an onboard GPU.
- **No native gradients.** Neither `Toybox.Graphics` nor `Dc` provides linear or radial gradient shaders. If card Slots or Core Elements need gradients or glows, pre-bake them as PNG or YUV bitmaps and either blit them directly or pass them as a `Graphics.BitmapTexture` to `Dc.setFill()` or `Dc.setStroke()`. Use `packingFormat="png"` for crisp UI assets with alpha, keeping in mind that PNG decodes slower than `default` or `yuv` if evicted and reloaded from the graphics pool.
- **Bitmap tinting and transforms via `Dc.drawBitmap2`.** Supported on all 454x454 AMOLED targets. Supports sprite-sheet sub-cropping with `:bitmapX`, `:bitmapY`, `:bitmapWidth`, and `:bitmapHeight`, runtime `:tintColor` recoloring of grayscale icons, `FILTER_MODE_POINT` or `FILTER_MODE_BILINEAR` filtering, and 2D `Graphics.AffineTransform` rotation, scaling, and shearing. One grayscale icon sheet tinted per Tile state avoids shipping duplicate colored PNGs.

Sources: [Toybox.Graphics.Dc](https://developer.garmin.com/connect-iq/api-docs/Toybox/Graphics/Dc.html), [Toybox.Graphics](https://developer.garmin.com/connect-iq/api-docs/Toybox/Graphics.html), [Core Topics: Graphics](https://developer.garmin.com/connect-iq/core-topics/graphics/), [Core Topics: Resources](https://developer.garmin.com/connect-iq/core-topics/resources/), and local `~/.Garmin/ConnectIQ/Devices/<id>/compiler.json`.

### Custom bitmap fonts vs scalable vector fonts and curved text

Curved text along outer arc Slots works natively on every 454x454 AMOLED device through `Dc.drawRadialText()` and `Dc.drawAngledText()`, both added in API 4.2.1. `RADIAL_TEXT_DIRECTION_CLOCKWISE` draws upright labels along the top rim, and `RADIAL_TEXT_DIRECTION_COUNTER_CLOCKWISE` draws upright labels along the bottom rim.

The catch is that **`drawRadialText` and `drawAngledText` accept only `Graphics.VectorFont`**. Custom BMFont resources and `Graphics.FONT_*` constants do not work with them.

Inspecting `simulator.json` and `Device_Reference/*.html` across the 454x454 AMOLED fleet uncovers three typography hazards:

1. **System `FONT_*` pixel heights and backing engines vary across 454x454 devices.** On `fenix847mm`, `fr965`, and `venu3`, built-in `FONT_*` constants are TrueType fonts. On `epix2pro51mm`, `approachs7047mm`, and `descentmk351mm`, they are pre-rendered bitmap fonts. As a result, `Graphics.getVectorFont({:font => Graphics.FONT_TINY, :scale => 0.8})` returns `null` on `epix2pro51mm` even though it runs API 5.2. Pixel heights also diverge on the same 454x454 canvas:

| Font constant | `fenix847mm` | `epix2pro51mm` | `fr965` | `venu3` |
| --- | --- | --- | --- | --- |
| `FONT_XTINY` | 37 px, Roboto TTF | 33 px, Roboto Cond bitmap | 37 px, Roboto TTF | 35 px, Roboto TTF |
| `FONT_TINY` | 47 px, Roboto TTF | 45 px, Roboto Cond bitmap | 47 px, Roboto TTF | 45 px, Roboto TTF |
| `FONT_SMALL` | 53 px, Roboto TTF | 50 px, Roboto Cond bitmap | 53 px, Roboto TTF | 50 px, Roboto TTF |
| `FONT_MEDIUM` | 61 px, Roboto TTF | 59 px, Roboto Cond bitmap | 61 px, Roboto TTF | 58 px, Roboto TTF |
| `FONT_LARGE` | 71 px, Roboto TTF | 64 px, Roboto Cond bitmap | 71 px, Roboto TTF | 67 px, Roboto TTF |
| `FONT_NUMBER_MILD` | 113 px, Rajdhani | 95 px, Bionic bitmap | 103 px, Roboto | 89 px, Yantramanav |
| `FONT_NUMBER_THAI_HOT` | 210 px, Rajdhani | 182 px, Bionic bitmap | 176 px, Roboto | 197 px, Yantramanav |

2. **Fenix 8 and Fenix 9 scale system fonts dynamically.** Their `simulator.json` configs set `fontScaling: {fontScaleMin: 0.8, fontScaleMax: 1.35}`. When a user enables Large Fonts on a Fenix 8, system `FONT_*` glyphs expand up to 1.35x and overflow fixed Slot boxes unless the watchface uses fixed pixel sizes or reacts to `AppBase.onEnhancedReadabilityModeChanged()` and `onDeviceSettingChanged(:fontScale)`.
3. **Scalable vector font face names are not uniform across devices.** Comparing the `ww` font sets in `simulator.json` shows four incompatible rosters: `fenix847mm` and `fenix947mm` ship `RobotoRegular`, `RobotoMedium`, `RobotoItalic`, `RobotoCondensedRegular`, `RobotoCondensedBold`, `BionicBold`, and `BionicMedium`, with no `Swiss721`; `epix2pro51mm`, `approachs7047mm`, and `descentmk351mm` ship `RobotoCondensedRegular`, `RobotoCondensedBold`, `BionicBold`, `Swiss721Regular`, and `Swiss721Bold`, with no `RobotoRegular` or `RobotoMedium`; `fr965` ships `RobotoRegular`, `RobotoItalic`, `RobotoCondensedRegular`, `RobotoCondensedBold`, and `BionicBold`; and `venu3` ships only `RobotoRegular` and `YantramanavRegular`, lacking `RobotoCondensed*`, `BionicBold`, and `Swiss721*`.

Always pass a fallback array to `:face` in `Graphics.getVectorFont({:face => ["RobotoCondensedBold", "RobotoRegular", "Swiss721Bold"], :size => px})`, cache the resulting `VectorFont` objects once in `onLayout` or `initialize`, and null-check the return value before drawing.

**Trade-off for this watchface.** Use custom anti-aliased BMFonts, declared with `antialias="true"` and `filter="..."` in `resources.xml`, for the large Core Element clock digits and primary Slot values. BMFonts guarantee identical glyph metrics across all 16 devices, ignore Fenix 8 system font scaling, reside in the graphics pool rather than app heap, and blit much faster than vector fonts. Reserve `Graphics.getVectorFont` for curved arc Slot labels drawn with `drawRadialText` where BMFonts are rejected, and cache static curved labels or limit the number of `drawRadialText` calls per frame. Developer measurements show that heavy `VectorFont` sizing and drawing inside `onUpdate` runs noticeably slower than bitmap fonts and can trip the watchdog when overused.

Sources: [Core Topics: Graphics](https://developer.garmin.com/connect-iq/core-topics/graphics/), [Core Topics: Resources](https://developer.garmin.com/connect-iq/core-topics/resources/), [Toybox.Graphics.Dc](https://developer.garmin.com/connect-iq/api-docs/Toybox/Graphics/Dc.html), local SDK `doc/docs/Device_Reference/{fenix847mm,epix2pro51mm,fr965,venu3}.html`, local SDK `samples/TrueTypeFonts/source/DeviceSettingChangedManager.mc`, `~/.Garmin/ConnectIQ/Devices/<id>/simulator.json`, [Garmin Forums: How to use getVectorFont](https://forums.garmin.com/developer/connect-iq/f/discussion/406764/how-to-use-getvectorfont-font-and-scale), and [Garmin Forums: XTINY font not tiny enough](https://forums.garmin.com/developer/connect-iq/f/discussion/415345/xtiny-font-not-tiny-enough).

### `onUpdate()` cadence, watchdog ceiling, and draw-time budget

A `WatchUi.WatchFace` runs in two update regimes:

- **High-power mode.** Triggered on wrist raise or return from another app, lasting roughly 10 seconds. The system calls `onUpdate(dc)` once per second. Timers and animations are allowed.
- **Low-power mode.** Entered after `onEnterSleep()`. The system calls `onUpdate(dc)` once per minute at the top of the minute. Timers and animations are stopped.

Redraw the entire screen on every `onUpdate(dc)` call rather than assuming previous framebuffer pixels persist.

Connect IQ does not publish a fixed millisecond cap for `onUpdate(dc)`. The 20 ms to 30 ms average limit applies only to MIP `onPartialUpdate(dc)`. Instead, `onUpdate(dc)` faces two bounds:

1. **Bytecode watchdog.** Every locally inspected 454x454 AMOLED `simulator.json` sets `watchdogCount: 240000`. The VM counts executed bytecode instructions within one callback without returning to the VM, and exceeding that count kills the watchface with `Watchdog Tripped`.
2. **Battery drain and frame latency.** High-power mode executes `onUpdate(dc)` every second while the user checks the watch, and AOD executes it 1,440 times per day. Per-frame sinks to keep out of `onUpdate(dc)` include `Application.loadResource()` calls, `Graphics.getVectorFont()` lookups, `Storage.getValue()` disk reads, per-pixel `drawPoint` loops, and uncached `drawRadialText` calls. Profile real draw times on hardware by compiling with `-k`, loading `/GARMIN/APPS/LOGS/<appname>.PRF` into the Simulator Profiler, and checking total and average microseconds per Slot.

Sources: [Toybox.WatchUi.WatchFace](https://developer.garmin.com/connect-iq/api-docs/Toybox/WatchUi/WatchFace.html), [Exceptions and Errors](https://developer.garmin.com/connect-iq/monkey-c/exceptions-and-errors/), [Core Topics: Profiling](https://developer.garmin.com/connect-iq/core-topics/profiling/), and local `~/.Garmin/ConnectIQ/Devices/<id>/simulator.json`.

## AMOLED Always-On Display and burn-in protection

### Why `onPartialUpdate` is unavailable on AMOLED

`WatchFace.onPartialUpdate(dc)` is absent from every AMOLED device in Garmin's API tables; only MIP watches such as `fenix8solar47mm` and `fenix7` list it under Supported Devices. MIP displays can scan and refresh a narrow band of pixel rows at 1 Hz on minimal power, whereas AMOLED panels are emissive and disallow 1 Hz updates in sleep mode.

Architectural consequence: **no live seconds counter, sweeping seconds hand, or 1 Hz heart rate updates in AOD.** Show seconds or live metrics only in high-power mode, and hide them cleanly on `onEnterSleep()`.

Sources: [Toybox.WatchUi.WatchFace](https://developer.garmin.com/connect-iq/api-docs/Toybox/WatchUi/WatchFace.html) and [How Do I Make a Watch Face for AMOLED Products?](https://developer.garmin.com/connect-iq/connect-iq-faq/how-do-i-make-a-watch-face-for-amoled-products/).

### Evolution of AMOLED burn-in enforcement rules

Garmin's docs mix older Venu text with newer System 7 updates, which often misleads developers. Cross-checking Garmin's FAQ, API reference, UX Entry Points, SDK changelog, and System 7 announcement establishes three generations:

| Generation | Representative watches | Enforced AOD rule in low-power mode | Enforcement action | Primary source |
| --- | --- | --- | --- | --- |
| Gen 1, CIQ 3.1 to 3.3 | Original Venu, Venu Sq | At most 10% of pixels non-black AND no single pixel on for more than 3 minutes | Display shuts off until wrist gesture | [AMOLED FAQ](https://developer.garmin.com/connect-iq/connect-iq-faq/how-do-i-make-a-watch-face-for-amoled-products/), [DeviceSettings](https://developer.garmin.com/connect-iq/api-docs/Toybox/System/DeviceSettings.html) |
| Gen 2, CIQ 4.x | Venu 2, Epix Gen 2 on CIQ 4 | At most 10% of screen pixels non-black; 3-minute hard pixel cutoff removed | Display shuts off until wrist gesture | Local SDK `doc/docs/Readme/History.html`, [Entry Points](https://developer.garmin.com/connect-iq/articles/user-experience-guidelines/Entry_Points.html) |
| Gen 3, CIQ 5.0+ / System 7+ | All 16 454x454 AMOLED targets, including Fenix 8 and Epix Pro 51mm | Less than **10% of total screen luminance** | Display shuts off until wrist gesture | [Welcome to System 7](https://forums.garmin.com/developer/connect-iq/b/news-announcements/posts/welcome-to-system-7), [AMOLED FAQ](https://developer.garmin.com/connect-iq/connect-iq-faq/how-do-i-make-a-watch-face-for-amoled-products/), local `History.html` |

All 16 454x454 round AMOLED targets run API 5.1 or higher, placing every v1 target in **Generation 3, the 10% total screen luminance rule**.

Under the 10% luminance rule:

- Pure black `0x000000` draws zero power and contributes 0% luminance.
- Darker muted colors contribute less luminance than full white `0xFFFFFF`, allowing slightly more lit area than the older binary 10% pixel-count cap.
- Garmin's [Watch Faces UX Guidelines](https://developer.garmin.com/connect-iq/user-experience-guidelines/watch-faces/) still advise avoiding large amounts of pure white and bright blue in AOD, favoring dimmed light gray, thin stroke weights, and minimal static graphics.
- Keep an explicit margin well below 10%, targeting 6% to 7% worst-case luminance, so wide digits like `20:08` or dense Tile strings never push a frame across the shutoff threshold.

### Detecting AOD state accurately

Every 454x454 AMOLED target sets `screenProtectionSupport: true` in `simulator.json` and exposes four APIs:

- `System.getDeviceSettings().requiresBurnInProtection`, added in API 3.0.12, is a boolean property, not a method despite a typo in Garmin's FAQ snippet. It returns `true` permanently on AMOLED watches whether awake or asleep. Use it only to identify AMOLED hardware, never to test whether the watch is currently asleep.
- `WatchFace.onEnterSleep()` and `WatchFace.onExitSleep()`, available since API 1.0, are the primary callbacks for flipping an `isAwake` boolean flag on watchfaces.
- `System.getDisplayMode()`, added in API 5.0 and supported on all 454x454 AMOLED targets, returns `System.DISPLAY_MODE_HIGH_POWER` = 0, `System.DISPLAY_MODE_LOW_POWER` = 1, or `System.DISPLAY_MODE_OFF` = 2.
- `AppBase.onDisplayModeChanged()`, added in API 5.1 and supported on all 454x454 AMOLED targets, notifies the app when display mode changes.

Combine them defensively inside `onUpdate(dc)`. If `System.getDisplayMode()` returns `DISPLAY_MODE_OFF`, return early without drawing. Render the AOD layout whenever `!isAwake || displayMode == System.DISPLAY_MODE_LOW_POWER`. That prevents both stale high-power frames on sleep entry and wasted draws while the screen is off. Garmin's FAQ code snippet omits `()` on `System.getDisplayMode()` and omits a `break` after `DISPLAY_MODE_LOW_POWER`, so do not copy that example verbatim.

Sources: [Toybox.System.DeviceSettings](https://developer.garmin.com/connect-iq/api-docs/Toybox/System/DeviceSettings.html), [Toybox.WatchUi.WatchFace](https://developer.garmin.com/connect-iq/api-docs/Toybox/WatchUi/WatchFace.html), [Toybox.System](https://developer.garmin.com/connect-iq/api-docs/Toybox/System.html), and [Toybox.Application.AppBase](https://developer.garmin.com/connect-iq/api-docs/Toybox/Application/AppBase.html).

### Pixel-shift and redraw patterns for AOD

Even though CIQ 5.0+ devices no longer enforce the original Venu 3-minute per-pixel shutoff, OLED emitters still age unevenly if bright static strokes stay pinned in place all day. Standard Connect IQ AOD patterns are:

- **Minimal dimmed layout.** Render only Core Elements in AOD, such as thin or hollow clock digits, date, and optionally one or two essential dimmed metrics, over a pure `#000000` background. Hide card fills, thick outer progress arcs, sparklines, and decorative chrome in AOD.
- **Minute-based pixel shift.** Garmin's [Watch Faces UX Guidelines](https://developer.garmin.com/connect-iq/user-experience-guidelines/watch-faces/) recommend shifting static elements up to **4 pixels in any direction every minute** while in AOD. A deterministic offset keyed off `clockTime.min` across a small table within `[-4, +4]` px spreads subpixel wear without looking jumpy.
- **Avoid full-screen checkerboard masks unless needed.** Older Venu watchfaces overlaid alternating 1-pixel black checkerboards or 3-phase diagonal masks to beat the 3-minute rule. On CIQ 5.0+ luminance-based devices, thin typography plus dimmed colors and a small minute shift give cleaner readability at lower luminance without shimmer.

### Simulator heat-map verification

Verify AOD compliance in the Connect IQ Simulator using two built-in checks:

1. **Live Always-On check.** Switch the simulator to **Settings > Display Mode > Always On**. If any frame exceeds 10% total luminance, the simulator displays a warning dialog reading `Screen update will be shutoff due to display luminance exceeding 10% of maximum display luminance in low power mode`, sets `Burn-in State: YES`, and shuts the display off.
2. **24-hour Screen Heat Map simulation.** Open **File > View Screen Heat Map**, titled `Screen Burn-in Simulation`, and click **Start**. The simulator fast-forwards through all 1,440 minutes of a 24-hour cycle and reports live and peak `Luminance Usage` plus pixel heat distribution. Always run this check with worst-case Tile strings populated and across wide digit times such as `20:08` and `18:58`, on both `fenix847mm` and `epix2pro51mm`.

Sources: [How Do I Make a Watch Face for AMOLED Products?](https://developer.garmin.com/connect-iq/connect-iq-faq/how-do-i-make-a-watch-face-for-amoled-products/) and local SDK `doc/docs/Readme/History.html`.

## Direct implications for Core Elements, Slots, and Tiles

- **Core Elements.** Use custom anti-aliased BMFonts filtered to required glyphs for clock digits so metrics match across Fenix 8 and Epix Pro 51mm and ignore Fenix 8 system font scaling. Give Core Elements a dedicated low-luminance AOD renderer with a 1-minute `[-4, +4]` px shift and pure `#000000` background.
- **Shaped Slots.** Apply rectangular `Dc.setClip` around compact metric and wide card Slots before delegating to a Tile. Keep outer arc and circular dial Slots inside analytic geometry bounds, guard zero-sweep `drawArc` calls against the `start == end` full-circle trap, and cap sparkline area `fillPolygon` point counts at 64.
- **Shape-adapting Tiles.** Supply icons as grayscale PNG sprites tinted via `Dc.drawBitmap2(:tintColor)`. If curved arc Slots display text via `Dc.drawRadialText`, resolve a cached `VectorFont` with a cross-device `:face` fallback list of `RobotoCondensedBold`, `RobotoCondensedRegular`, `RobotoRegular`, and `Swiss721Regular`, and never re-create fonts inside `onUpdate`. In AOD, drop heavy card backgrounds and sparklines so total luminance stays safely under 7%.
- **Layer caching.** Do not allocate multiple full-screen anti-aliased `BufferedBitmap` objects; each costs ~403 KiB to ~805 KiB out of a shared 3 MiB pool. Draw lightweight Slots directly on `onUpdate`, or cache at most one static chrome buffer with `isCached()` rebuild checks.
