# Branding

Logo © CosmicMara, used with permission. Not under the app's code licence
(the PolyForm Noncommercial licence in `LICENSE` covers the code only).

## Source

`Tortotrack-logo-v2.png` in the main checkout root (500×500 px, opaque,
hand-drawn by the owner: the shell from above as a clock face, used from
v0.7). The original drawings stay on the owner's machine and are git-ignored
(`/Tortotrack-logo*.png`); only the generated icons are committed. All icons
come from `tools/make_icons.py` (Pillow + numpy, LANCZOS resampling), which
never modifies the source.

## Crop maths

- Background: solid RGB (32,32,31) = `#20201F`.
- The script measures the bounding box of the drawing (x 24–474, y 46–463)
  and centres every icon on its middle, (249.0, 254.5).
- Legacy and Linux icons: 5 % margin beside the longer side (crop 500 px).
- Adaptive icon: the point farthest from the centre (267 px) touches the 66 dp
  safe circle, so no launcher mask can cut into the drawing.

## Outputs

| File | Size | Note |
| --- | --- | --- |
| `assets/branding/logo_centered.png` | 1024 | master; **upscaled** from a 536 px native crop |
| `android/.../mipmap-*/ic_launcher.png` | 48–192 | legacy icon, opaque |
| `android/.../drawable-*/ic_launcher_foreground.png` | 108–432 | adaptive foreground; crop = central 66 of 108 dp |
| `android/.../drawable-*/ic_launcher_monochrome.png` | 108–432 | Android 13+ themed icon: white shell silhouette on transparent, same canvas as the foreground |
| `linux/runner/resources/app_icon.png` | 256 | window icon |

The monochrome layer is made from `logo_centered.png` (so
`python3 tools/make_icons.py <repo> <preview-dir> --mono-only` works without
the source file): every pixel more than 20 (sum of |ΔRGB|) away from
`#20201F` is shell, enclosed holes are filled, and bright inner details (more
than 15 px inside the outline) are cut out, so the plates, the hand and the
ticks stay visible.

No shipped density PNG is upscaled. The 1024 master is the only file above the
native 536 px. A Play/F-Droid listing icon (512 px) would also be slightly
upscaled.

## Redraw/export recommendation

Export the logo at **1024×1024 px** (or as SVG) on the `#20201F` background,
with the drawing centred. For an adaptive-icon foreground the
1024 canvas is the full 108 dp layer, and the safe zone is the centred 66 dp
circle: keep all important content inside a circle of **626 px diameter**
(66/108 of the canvas). Launchers may cut away anything outside it.
Leave the signature out of the icon export.

The logo is not used inside the app, so it is not registered under
`flutter: assets:` in `pubspec.yaml`.
