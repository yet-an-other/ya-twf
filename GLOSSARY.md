# Watchface

A configurable Garmin watchface made of fixed screen regions that display on-device and server-supplied data.

## Language

**Slot**:
A fixed, shaped region on the watchface screen that holds a single configurable visual element.
_Avoid_: Block, zone, region

**Slot Archetype**:
One of the five fixed Slot shape classes (`Banner`, `ArcGauge`, `CompactMetric`, `WideCard`, `CircularDial`) that determines how a Tile adapts its layout to a Slot.
_Avoid_: Slot type, layout template, shape class

**Tile**:
A configurable visual element that renders data inside a Slot and adapts its presentation to that Slot's shape.
_Avoid_: Widget, complication, module

**Slot Binding**:
The choice of which **Tile** occupies a **Slot**, or whether to leave it empty. The same **Slot** can give different **Tiles** different drawing bounds.
_Avoid_: Slot mapping, Tile assignment

**Core Element**:
A fixed visual piece drawn directly by the watchface outside the Slot system, such as the primary clock, battery arc, or connection status.
_Avoid_: System widget, system tile, fixed widget

**Color Scheme**:
A named, predefined set of colors for the whole face: the backdrop, every **Core Element** and every **Tile**. Layout, shapes, country flags and weather condition pictures are the same in every Color Scheme.
_Avoid_: Theme, palette, skin

**Color Role**:
A purpose that a color serves on the face, such as the clock minutes or the low end of a gauge. Every **Color Scheme** assigns one color to each Color Role. Two purposes stay separate Color Roles even where their colors match.
_Avoid_: Color constant, color token, swatch

**Data Feed**:
A named source of normalized on-device or server-supplied data that a Tile declares demand for.
_Avoid_: Data source, provider, metric key, subscription

**WatchCluster Sync Result**:
The outcome of the last completed request to the current WatchCluster server, or unknown if no such request has finished. A valid, successful response counts as a success even if every requested **Data Feed** reports an error.
_Avoid_: Data freshness

**Connection Status**:
The **Core Element** that shows both the watch's current connection to the phone and the **WatchCluster Sync Result**. The two can change independently.
_Avoid_: Bluetooth status
