# Brag Plan: Zaman

## Product and creative angle

Zaman is a native macOS menu-bar app for Islamic prayer times. A small, familiar interaction—clicking the menu bar—opens a useful daily prayer schedule. The film makes that interaction the hero, rather than promising that software can replace personal practice.

## Planning rubric

1. **What is the app?** Prayer times, next-prayer countdowns, and optional Adhan/Iqama notifications in the Mac menu bar.
2. **Most impressive claim:** Prayer times are a glance away, with either automatic location or a chosen city.
3. **Visual hook:** The existing gold mosque icon on deep teal, resolving into a menu-bar item and its compact schedule.
4. **Actual UI to show:** Recreate the current `MenuBarPopupView` and the location section of `SettingsView`, using their labels, hierarchy, and controls. Use the real app icon and menu-bar SVG. Recreated schedules are clearly marked as illustrative.
5. **Shortest satisfying video:** 22 seconds; four scenes, with enough settled time to read each headline.
6. **Tone:** Polished. A quiet, warm product film, with restrained movement and no parody.
7. **Audio:** Low, steady music, two or three soft interaction accents; no narration requested or generated.
8. **Share caption:** “Zaman puts prayer times in your Mac’s menu bar. Choose automatic location or a saved city, see what’s next, and set the reminders that suit you.”
9. **User flow:** Menu-bar glance → click to reveal the next prayer and daily schedule → open Settings and choose a fixed city.

## Format and visual identity

- Landscape, 1920×1080, 30 fps, 22 seconds.
- Brand teal: `#0D4548`; gold: `#E5B75A`, from `scripts/zaman-assets.svg`.
- Film background: `#082B2D`, a darker shade of the brand teal. Primary text: `#F7F4EB`.
- Native UI: charcoal panels, clear white text, system-style typography, and the existing per-prayer color accents.
- Typeface: locally available macOS system sans-serif; no remote font dependency.
- Keep source product panels recognizable. Avoid generic dashboard cards, invented features, mock ratings, fabricated adoption figures, App Store badges, or notification guarantees.

## Storyboard

### Scene 1 — A glance — 0–4 seconds

Headline: **“Prayer times. Right in your menu bar.”**

A large, elegant menu-bar crop carries the real mosque symbol and a short prayer countdown. The existing Zaman icon provides an immediate brand anchor. The headline enters quickly and holds; no typing effect or busy desktop.

Sequential/interaction: The icon and countdown arrive as one coherent menu-bar element.
Audio intent: Soft opening music, one restrained reveal accent if useful.
Transition: A smooth move into the app interaction.

### Scene 2 — One click — 4–10 seconds

Headline: **“One click. Your next prayer.”**

A cursor clicks the menu-bar item. The current app's popup opens with Zaman, Dubai / Asia/Dubai, Next prayer, Dhuhr, a 12-minute countdown, and six daily timing rows. Dhuhr is highlighted; Sunrise is a timing row, not a prayer. Show a credible illustrative schedule, not the automated test fixture's deliberately time-shifted schedule. A small readable “Illustrative schedule” caption clarifies the demo. Do not invent a date or Hijri date.

Sequential/interaction: Cursor click → popup opens → next-prayer emphasis. Keep the complete schedule settled long enough to scan.
Audio intent: One quiet click matched to the visible interaction.
Transition: The settings gear leads naturally into the next view.

### Scene 3 — Your city — 10–17 seconds

Headline: **“Your city. Your preferences.”**

Recreate the real Settings location section: Automatic / Fixed, Search any city, and a saved-city label. Show Fixed selected, type “London”, then select “London, United Kingdom”; the saved city becomes London. A nearby, source-faithful Prayer calculation section shows Method, Asr, and High latitude controls. The supporting line is **“Automatic location or a city you choose.”**

Sequential/interaction: Search text appears → one result arrives → cursor selects it → saved-city label updates. No simulated travel, OS permission dialog, or claim of an actual live geolocation event.
Audio intent: A sparse selection click; no sound on every character.
Transition: Calm crossfade into the brand outro.

### Scene 4 — Zaman — 17–22 seconds

The real app icon and **Zaman** settle prominently.

Tagline: **“Prayer times, a glance away.”**

Footer: **“Free & open source · macOS 15+”**

CTA: **“github.com/Danyal-Faheem/Zaman”**

Sequential/interaction: Brand reveal, then the short tagline and link. Hold the complete end card for at least three seconds.
Audio intent: Music fades gently over the last two seconds; no voice or religious audio samples.

## Audio direction and cue guidance

- Music: bundled `happy-beats-business-moves-vol-12-by-ende-dot-app.mp3`, a steady, clean bed, at approximately 0.16–0.20 gain.
- Cue preset read: `.agents/skills/brag/assets/music/cues/happy-beats-business-moves-vol-12-by-ende-dot-app.music-cues.md`; estimated tempo 109.96 BPM.
- Optional major locks: settings reveal near 10.93s; logo reveal near 17.47s. Preserve the scene durations and reading time if a cue conflicts.
- Sequential events may use beats near 12.02, 13.11, and 14.20s; captions must remain visible after each action.
- Audio-reactive treatment: a barely perceptible change in the existing teal lighting or product-panel presence, using the Hyperframes extraction workflow. No equalizer, strobe, floating particles, or heavy pulse.
- SFX: two or three low-risk, warm or balanced cues selected after animation timing exists; follow the bundled SFX analysis.
- Restraint: music supports the product; it must not create urgency around prayer or overpower the calm visual tone.

## Delivery

Render `brag.mp4`, select a settled hero/end-card frame for `brag.jpg`, and bake that still into frame zero without changing duration or audio. Include one canonical caption in `share-copy.txt`, the editable composition, and validation evidence. No publishing or social posting is requested.
