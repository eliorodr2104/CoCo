# DMG window

The Finder window people see when they open the CoCo disk image. `scripts/build-dmg.sh` picks up
everything in this folder.

| File | Role |
| --- | --- |
| `layout.env` | Window size, icon size and icon positions. The only place to change them. |
| `generate-background.swift` | Draws the background from `layout.env`. No dependencies. |
| `background.tiff` | The result, 1x and 2x in one file. Committed, so CI does not redraw it. |
| `apply-layout.applescript` | Sets up the Finder window on the mounted volume. |

## Design

The onboarding horizon on Graphite, dark: two wells stand on the line, and a path gathers light on
its way to Applications.

- Colors: `ThemeGraphiteSurface` `#111113` to `ThemeGraphiteGround` `#050506`, lit by
  `OnboardingLight` `#DCE4F5`.
- Wells follow the `CoCoRadii` nesting rule around the body of a macOS app icon.
- **The light under the line is functional.** Over a background picture, Finder draws icon names in
  near-black, in Dark Mode too (checked on macOS 27.3). On plain Graphite they would disappear. Keep
  the names at 4.5:1 or better when changing the light or the positions.
- Keep the bottom 40 pt empty: newer title bars and Finder's path bar cover part of it.

## Regenerate

After changing `layout.env` or the drawing:

```sh
swift packaging/dmg/generate-background.swift
```

It also writes `background@1x.png` and `background@2x.png` for inspection; git ignores them.

## When the final logo arrives

Nothing here contains a logo. Finder draws the icon of `CoCo.app` itself, so adding the icon to the
app is enough. Then build a DMG and check that:

- the icon's silhouette sits evenly inside its well (`wellRadius` in the generator);
- a very dark icon still separates from the well's face;
- `OnboardingLight`, a cool white, still suits the logo's colors.
