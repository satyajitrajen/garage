# GARAGI design reference (adopted for NT Garage)

Source: `garagi-reference.png`

## Tokens

| Token | Value | Use |
|-------|--------|-----|
| Primary | `#E31E24` | CTAs, active nav, selected chips, brand |
| Primary dark | `#C41820` | Pressed |
| Primary soft | `#FDECEC` | Soft selected / icon washes |
| Background | `#FFFFFF` | Screens |
| Surface / card | `#FFFFFF` | Cards, sheets |
| Tile soft | `#F3F3F3` | Icon tiles, inputs |
| Text | `#1A1A1A` | Headings / body |
| Text secondary | `#6B6B6B` | Captions |
| Text muted | `#9A9A9A` | Hints, inactive nav |
| Border | `#E8E8E8` | Hairlines |

## Shape

- Cards / tiles: **16**
- Buttons: **14**
- Inputs: **14**
- Icon tiles: **16**
- Sheets: **24**
- Soft card shadow: `0 4 16 @ 4%`

## Components

- **Primary CTA**: full-width red, white bold label, ~52px tall (CONTINUE style).
- **Bottom nav**: edge-to-edge white bar, red icon+label when active, grey when idle (no filled pill).
- **Filter chips**: rounded rect; selected = red fill + white text.
- **Icon tiles**: soft grey square + red outline icon.
- **Lists**: white rows, light border, optional red trailing action.

IA stays workshop ops (jobs / customers / bills). Visual language follows this reference.

## Premium mock (2026-11)

See `premium-mock-reference.jpg`. Applied in-app:

- Soft canvas background `#F6F6F7`, lifted white cards
- Home: brand header, red-wash hero greeting, Start work, money tiles
- Jobs / Customers / Bills: card rows, due chips, colored KPI tiles
- Profile: hero identity banner + workshop tools grid
- Shared helpers: `lib/widgets/premium_widgets.dart`
