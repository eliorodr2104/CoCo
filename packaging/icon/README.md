# CoCo icon

A code editor without its window, straight on the icon: line numbers, indented code, and a caret on the
active line. The sparks on the bottom left stand for AI.

| Path | Role |
| --- | --- |
| `../../CoCo/AppIcon.icon` | The chosen icon (variant R), wired directly into the Xcode target. Opens in Icon Composer. |
| `layers/` | The same artwork as loose SVGs, to import by hand. |
| `variants/` | Variants P and Q, as Icon Composer documents. Their SVGs are in `Assets/`. |
| `generate-preview.swift` | Draws the documents and previews. Needs Xcode and Icon Composer. |

Change the script, not the files it generates. Once the icon is tuned by hand in Icon Composer, save it
elsewhere or stop running the script, which overwrites `AppIcon.icon`.

## The supercircle rule

The rule is the app's own (`CoCoRadii`): `.continuous` corners, and **inner radius = outer radius - padding**.

- **R = 266**, the macOS icon mask on the 1024 canvas. It is not documented: it was measured on `ictool`'s
  output. Of all radii, a `.continuous` rounded rectangle of 266 fits best, within 1.5 units. A pure
  superellipse misses by about 20, a circular corner by about 28.
- **p** is the margin between the icon's edge and the editor, the same on all four sides.
- **r = R - p** is the radius of the cage, the square the editor fills. It is not drawn.

The parts of the editor touch the cage on all four sides, so its center is exactly (512, 512). The script
stops if a variant is off center, does not fill its cage, or if the distance between the cage and the icon's
edge strays more than 3% from p. The sparks are not counted: they overlap the corner on purpose.
`construction-grid.png` shows it.

## Variants

All three have six lines: five of code and a short closing one.

| Variant | Content | p | r | Cage |
| --- | --- | --- | --- | --- |
| P, editor only | Thin lines (34), divider, active band | 192 | 74 | 640 |
| Q, essential | Thin lines (32), no divider, no band | 218.67 | 47.33 | 586.67 |
| **R, editor (chosen)** | Lines of 42.67 on whole pixels at 32 px, divider, active band | 170.67 | 95.33 | 682.67 |

**R is the choice:** pixel-aligned lines of `cell / 2` (42.67) with the sharpest readability at 32 px, matching the concentric cage `p = 170.67` (`r = R - p = 95.33`) with the divider and active band clearly reading as a code editor. P is lighter with more margin; Q omits the divider and band.

## Geometry

The canvas is 1024 x 1024 and full-bleed: the system cuts the squircle, so the SVGs hold no mask, shadow
or blur. The grid is 12 x 12, with cells of 85.33. `actool` draws the body of a 16 px icon on 12 x 12 px,
so one cell is one pixel at 16 px and two at 32 px.

| Layer (R) | Content | Position, in cells |
| --- | --- | --- |
| `00-backdrop.svg` | Silver gradient | Full canvas |
| `01-divider.svg` | Thin divider, 8 wide | x 4, y 2 to 10 |
| `02-active-band.svg` | Band behind the active line | x 2 to 10, y 4.625 to 5.875 |
| `03-numbers.svg` | Quiet numbers | x 2.5 to 3, rows 2.25 and 3.75 |
| `04-code.svg` | Quiet lines | Rows 2.25, 3.75, 6.75, 8.25 and 9.75 |
| `05-active-line.svg` | The active number and its line | Row 5.25 |
| `06-caret.svg` | The caret, 26 wide | x 8.8, 0.9 high |
| `07-sparks.svg` | The big spark, 276 x 344, and a small one | (2.75, 9.25) and (1.1, 7.1) |

Code starts at x 5, and one cell is one step of indentation. The big spark stands where the last numbers would be, on the bottom-left corner.

**Small sizes.** At 32 px the lines, their indentation, the active line and the spark read; the numbers are
faint. At 16 px only the spark and the active line stand out, and the other lines melt into one shape, more
so in Light. There is no separate drawing for 16 px.

## Import by hand

`../../CoCo/AppIcon.icon` already holds these settings. To start from the SVGs instead, make a new macOS document in
Icon Composer, drag in `01` to `07` and put them in four groups, from the front:

| Group | Layers | Specular | Translucency | Shadow (depth) |
| --- | --- | --- | --- | --- |
| Sparks | `07` | On | 20% | Neutral 50% |
| Active line | `06`, `05` | On | 10% | Neutral 30% |
| Code | `04`, `03` | Off | Off | None |
| Guides | `02`, `01` | On | 50% | None |

Lighting is Individual in every group. Turn Liquid Glass off for `01` to `04`: they are printed on the icon.
Use the document's background instead of `00-backdrop.svg`, so the
system can adapt it. A fill replaces the SVG's color, which is the light one:

| Layer | Light | Dark | Mono (Clear, Tinted) |
| --- | --- | --- | --- |
| Divider | `#B4BDCE` | `#3F4452` | `#5C5C5C` |
| Active band | `#EBEFF6` | `#2D313C` | `#484848` |
| Numbers | `#98A3B8` | `#6B7385` | `#888888` |
| Code | `#717D98` | `#A3ACBF` | `#B8B8B8` |
| Active line (`OnboardingLight`) | `#4A5570` | `#DCE4F5` | `#E6E6E6` |
| Caret, sparks | `#2C3447` | `#FFFFFF` | `#FFFFFF` |
| Background | `#EEF1F6` to `#B3BBCB` | `#26272C` to `#08080A` | Automatic |

## Regenerate

```sh
swift packaging/icon/generate-preview.swift
```

Previews go to `/private/tmp/coco-logo-preview`, or to the folder given as an argument. Icon Composer's
`ictool` renders the glass, and `actool` the 16 and 32 px sizes. The script stops if `actool` rejects a variant.

Two previews are approximations: `ictool` fills Clear icons with flat gray, while macOS shows the
wallpaper through them; and the names in the DMG picture are drawn by the script, not by Finder.
