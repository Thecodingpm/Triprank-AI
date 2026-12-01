# Car markers

Drop a car image here to make it selectable as the live-map / replay vehicle
marker (Settings → Car Marker). No code changes needed — just add the file
and fully restart the app (a hot reload won't pick up a new file; the asset
list is only re-read at startup).

Requirements for each image:
- PNG with a transparent background.
- Top-down view, car facing "up" (north) — it gets rotated to match the
  direction of travel, so a side-view photo will look wrong once rotated.
- Roughly square, e.g. 160x160–256x256. Larger files just slow down loading.
- Only properly licensed images: something you made, generated, or sourced
  under a license that allows commercial use (e.g. Kenney.nl's CC0 packs).
  Never an asset extracted from someone else's app.

The filename becomes the display name in the picker (underscores/hyphens
become spaces), e.g. `golden_gt.png` shows up as "Golden Gt".
