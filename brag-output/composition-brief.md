# Hyperframes Composition Brief: Zaman

## Objective and output

Create the polished, 22-second landscape launch film specified in `brag-output/brag-plan.md`. Paths in this brief are relative to the repository root. Output a 1920×1080, 30 fps H.264 MP4 at `brag-output/brag.mp4`, plus a full-size JPEG poster at `brag-output/brag.jpg`. This request authorizes completing the render; preview review is part of internal validation, not an additional approval gate.

## Source material

- Project root: `/Users/danyal/Danyal/Work/Online/Zaman`.
- Read: `README.md`, `Zaman/Views/MenuBarPopupView.swift`, `Zaman/Views/SettingsView.swift`, `Zaman/Models/PrayerModels.swift`, `scripts/zaman-assets.svg`, and `scripts/zaman-menubar.svg`.
- Existing icon: `Zaman/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png`.
- The actual app is SwiftUI, not a website. Recreate its recognizable popup and settings interaction in HTML from the source; do not invent a web dashboard.
- Previous UI test screenshots are useful for layout only. Their late-night Fajr and inconsistent fixture date make them unsuitable as final promotional imagery.
- Required copy: “Zaman”, “Prayer times. Right in your menu bar.”, “One click. Your next prayer.”, “Your city. Your preferences.”, “Prayer times, a glance away.”, “Free & open source · macOS 15+”, and `github.com/Danyal-Faheem/Zaman`.

## Creative direction

Quiet, confident, warm. Deep teal, gold, generous typography, and focused product interaction. Use the storyboard as the creative contract: 0–4s hook, 4–10s popup, 10–17s city selection, 17–22s brand/CTA. Keep headline and UI simultaneously readable. No unrelated illustration, fictional testimonials, App Store claims, or exaggerated reliability promises.

## Product portrayal

Use authentic labels and hierarchy from the SwiftUI source. Recreated example timings must be plausible and identified as illustrative; do not present them as an API response or a live location reading. A Dubai example around noon can highlight Dhuhr in 12 minutes. Iqama values, if included, must be presented as personal estimates, never mosque schedules. City selection may show a simulated London search using the real Settings controls. No narration or voice generation.

## Palette and type

- Teal `#0D4548`, gold `#E5B75A`, background `#082B2D`, primary text `#F7F4EB`.
- Recreated native UI uses charcoal, white, and source prayer accents. Meet the current Hyperframes contrast gate without losing the brand character.
- Use a local system sans-serif font stack and locally served assets.

## Audio

Copy only the chosen audio from `.agents/skills/brag/assets/` into `brag-output/composition/assets/`. Use the vol-12 music bed and its existing cue JSON. Start quietly, stay understated, and fade out during the last two seconds. Exact SFX selection/timing belongs to the composition implementation; choose two or three quiet, low high-frequency-risk cues matching visible interactions.

Optional cue targets: 10.93s for Settings and 17.47s for the brand reveal. Follow Hyperframes' own audio-reactive guidance to extract data and gently modulate an existing lighting treatment; document and skip this only if extraction is unavailable. Readability takes priority over beat alignment.

## Hyperframes workflow

Read the current `hyperframes-core`, `hyperframes-animation`, `hyperframes-creative`, `hyperframes-keyframes`, and `hyperframes-cli` domain skills. Do not enter the generic Hyperframes interview or replace this storyboard with its standard promo workflow.

Create the composition in `brag-output/composition/` using current native conventions. Copy runtime dependencies locally when appropriate and keep dependency/build caches out of Git. Run `hyperframes check` with all checks enabled and resolve every error. Review representative snapshots and a rendered contact sheet, render at high quality, inspect media metadata and audio, then select a settled, independently shareable poster frame and replace only frame zero of the MP4 with it. Preserve timing, frame count, and audio. Record reproducible commands and validation in `brag-output/validation.md`.
