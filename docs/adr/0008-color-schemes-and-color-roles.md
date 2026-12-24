# Compile Color Schemes at build time and draw by Color Role

A maintainer should be able to change a Color Scheme without editing any renderer. We keep each scheme in one TOML file and generate its backdrops, settings entry and Monkey C assignments together. Committing these outputs keeps Python out of normal watchface builds.

Drawing code reads named Color Roles such as `Colors.gaugeLow`. Two purposes can share a shade in Classic and differ elsewhere, so a renderer must use the underlying data, never a color comparison, to decide what to draw. Backdrop colors stay in the images because drawing code needs only the finished bitmap.

## Considered Options

- An array loaded from JSON cost about the same memory in the trial, but left drawing code referring to colors by index. An object cost another 0.7 KiB and an array filled by code cost another 1.7 KiB.
- Keeping the lookup in ordinary code cost 6.6 KB for eight schemes. Only setup and settings changes need it, so `ColorSchemes` uses `(:extendedCode)`. The drawing path reads ordinary variables initialized to Classic.

## Consequences

A new Color Role needs an entry in the generator and a value in every active scheme. A new scheme needs no drawing code. Both the color and backdrop lookups default to Classic for unknown IDs, including those saved before a scheme was retired.
