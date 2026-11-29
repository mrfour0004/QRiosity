---
name: appstore-screenshots
description: Produce designed App Store screenshots (6.9-inch, 1320x2868, zh-Hant and en) for QRiosity from the current build. Use when the user asks to create, update, or regenerate App Store / marketing screenshots.
---

# App Store Screenshots

Two-stage pipeline: capture real app screens in the simulator with seeded demo data, then compose
marketing layouts in HTML and render them with headless Chrome.

```
scripts/
  ScreenshotSeed.swift   hosted unit test: wipes the store and inserts demo records and labels
  ScreenshotTour.swift   UI test: navigates the app and attaches raw screenshots
  capture.sh             installs the two tests temporarily, runs them per language, exports PNGs
  render.py              builds the 5 marketing layouts and renders them to PNG
```

## Requirements

- Xcode with an iOS simulator whose runtime satisfies the **test targets'** deployment target
  (the test targets can require a newer iOS than the app). `capture.sh` picks the newest-runtime
  `iPhone 18 Pro Max`; override with `SIM=<udid>` or `DEVICE_NAME=...`. Use a 6.9-inch device so raw
  captures are 1320x2868.
- Google Chrome at `/Applications/Google Chrome.app` (for rendering). No Python packages needed.

## Steps

1. Choose a temporary working folder outside the repo (e.g. `/tmp/qriosity-shots` or the
   conversation artifact directory), `OUT`, for raw simulator captures and intermediate HTML.
2. Capture raw screens (about 3 minutes; seeds data, so it erases app data in that simulator):
   ```sh
   zsh .agents/skills/appstore-screenshots/scripts/capture.sh "$OUT"        # zh and en
   ```
   This writes `$OUT/raw_<lang>/NN-name.png`. Confirm the tests reported `passed` and view a few raw
   images (downscale with `sips -Z 900`) before rendering, in case the UI changed.
3. Render and copy the final PNGs into `Screenshots/`:
   ```sh
   python3 .agents/skills/appstore-screenshots/scripts/render.py --raw "$OUT" --out "$OUT"
   cp "$OUT"/appstore_zh/*.png Screenshots/zh-Hant/
   cp "$OUT"/appstore_en/*.png Screenshots/en/
   ```
   Final files: `Screenshots/zh-Hant/01.png ... 05.png` and `Screenshots/en/01.png ... 05.png`
   (1320x2868, no alpha, ready for App Store Connect).
4. Review every output image (downscaled) for clipped sheets, wrapped orphan words, and pop-out
   crops that no longer line up.
5. Verify the repo is unchanged: `git status --short` should show nothing new. `capture.sh` restores
   `project.pbxproj` and deletes the temporary test files on exit; if it was killed, do it manually.

## Raw screens produced by the tour

| File | Screen | Used in |
|---|---|---|
| `01-history` | History list | 1 |
| `02-detail-wifi` | Wi‑Fi QR detail sheet | 2 |
| `04-detail-boarding` / `05-detail-parcel` | Aztec / Code 128 detail sheets | 3 |
| `06-collected` / `07-collected-travel` | Collected, all / Travel filter | 4 |
| `10-new-label` | New Label editor with icon grid | 5 |
| `03-label-selection`, `08-manage-labels`, `09-scan` | Spare | – |

## When the app changes

- **UI text or navigation changed**: update the element lookups in `ScreenshotTour.swift`. It finds
  elements by localized title (`t(en, zh)`) and accessibility identifiers (`labelTitle`,
  `symbol-<name>`). Check `Resources/Localizable.xcstrings` for current zh-Hant strings.
- **Model changed**: update `ScreenshotSeed.swift` (`CodeRecord`, `CodeLabel`, `LabelStore.setLabels`).
  Seeded titles must match what the tour taps.
- **Layout shifted**: pop-out crops in `render.py` use raw-pixel rectangles
  (`crop(src, x, y, w, h, scale, radius, style)`) on the 1320x2868 capture; re-measure them.
- **Copy**: edit `COPY` in `render.py`. Keep subtitles to one or two balanced lines.

## Known limits

- The simulator has no camera, so the Scan tab is blank; real scanning shots need a device.
- Widgets are not captured (they must be added to the Home Screen manually).
- Preview thumbnails come from picsum.photos (network needed) and are generic photos.
- The UI test target has no synchronized folder, so `capture.sh` adds `ScreenshotTour.swift` to the
  target's membership exception list in `project.pbxproj`. If the project structure changes and the
  anchor `QRiosityUITests.swift,` disappears, the script stops with an error; adjust the patch.
