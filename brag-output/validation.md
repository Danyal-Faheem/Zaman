# Zaman launch film validation

Composition: `composition/index.html`

- `NPM_CONFIG_CACHE=/private/tmp/zaman-hyperframes-npm-cache npx --offline hyperframes check`
  - Lint: 0 errors, 0 warnings
  - Runtime: 0 errors, 0 warnings
  - Layout: 0 issues across 9 samples
  - Motion: 0 errors, 0 warnings
  - Contrast: 81/81 WCAG AA checks pass
- Boundary snapshots at 9.95s, 10.0s, 10.05s, 16.9s, 17.0s, and 17.05s confirm that scene overlaps keep content visible through both transitions.
- `NPM_CONFIG_CACHE=/private/tmp/zaman-hyperframes-npm-cache npx --offline hyperframes render --quality delivery --output ../brag.mp4`
  - 1920x1080, 30 fps, 22.000s, 660 frames, H.264 + AAC
  - begin-frame capture, hardware GPU; render completed in 21.1s
- Poster: extracted from the settled brand card at 20.8s, then overlaid onto frame 0 while copying the original audio stream.
- Final `ffprobe`: 1920x1080, 30/1, 660 video frames, 22.000s video and audio.
- Frame-zero poster check: extracted frame 0 is 1920x1080 and matches `brag.jpg` (ImageMagick RMSE 0.0131 after encode).
- Audio check: the music bed uses native `data-automation` volume points at 0.18 through 20s and fades to 0 by 22s; measured mean volume falls from -31.0dB at 18s to -39.8dB at 21s.

Asset credits: the mosque mark and menu-bar symbol are recreated from Zaman's checked-in `scripts/zaman-assets.svg` and `scripts/zaman-menubar.svg`. GSAP 3.14.2 is vendored under `composition/vendor/` with the upstream standard-license URL in its header and README. Music is `happy-beats-business-moves-vol-12-by-ende-dot-app.mp3` supplied by the local Brag skill assets. Interface SFX are supplied by the local Brag skill assets; their separate licensing notice was not included in the source bundle.
