# Ink, water and home screen: build plan

**Spec:** `docs/superpowers/specs/2026-12-29-ink-water-and-home-design.md`
**Status:** All three steps are built on both phones, on local branches `feat/ink-water-home`, reviewed once each, and tried on an iPhone SE and a
OnePlus. Open: the wallpaper's moving air, a day of battery on each phone, a real walk with a sitting, and the App Group for store builds

**Rules:** iPhone and Android together. With Ink off nothing changes, and a test holds that. Failing test first. Only made-up walks in
fixtures. Measured on the iPhone SE and the OnePlus. One branch and pull request per phone.

## Step 1: sit by your own water

| # | Task | Proof |
|---|---|---|
| 1 | Choosing the lake: closest round walk, else the latest, else the pond | Tests: no walks, only streams, archived walks, no location, across the date line |
| 2 | Painting the place at every hour and on all three papers | Fixtures shared by both phones |
| 3 | The breath as plain values: how open the moon is and where the ring is, for a rhythm and a moment | Tests for all seven rhythms, voice slowing, a rhythm changed while sitting |
| 4 | The screen with Ink on, in a view of its own beside today's. Meditation intervals untouched | Existing meditation tests pass unchanged. Done, swipe away and leaving the app each record one sitting |
| 5 | The water settling, as plain values over ten minutes, and the painting that follows the light | Tests: when a new painting is wanted, never two on the way at once |
| 6 | What falls every five minutes, and the end | Tests for the moments. Reduced motion shows none |
| 7 | Half an hour of sitting on both phones | Memory flat, no timer or layer left afterward, battery noted |

## Step 2: the widget

| # | Task | Proof |
|---|---|---|
| 1 | App Group on iPhone, and the shared folder with its edition check | A deleted walk leaves no picture behind |
| 2 | The three compositions without moon and walker, in six lights | Fixtures shared by both phones |
| 3 | The day as plain values: which light, which moon, where the walker is, for any hour | Tests: polar day and night, new moon, a clock change, both hemispheres |
| 4 | The widget on iPhone, in tinted and clear too, and on Android | Screenshots side by side at five hours. iPhone widget memory under its limit |
| 5 | Without Ink, or before the first painting, the widget has the land that comes with the app (`PilgrimWidget/Plain`, `assets/ink_plain`) | Tests; an old note and an update replayed in the simulator |
| 6 | The ring, the footprints during a walk, the lantern of another year and the steps at the hour | A walk that crashes or is discarded brings the walker back. Tapping the lantern opens its walk |
| 7 | The row in Settings and its card | Screenshots, screen readers |

## Step 3: the Android wallpaper

| # | Task | Proof |
|---|---|---|
| 1 | The service: paints away from the main thread, draws only while visible | Test counts frames: none when hidden, none two seconds after waking |
| 2 | The walker's steps, the ring, the colors | Tests, then a look on the OnePlus |
| 3 | The button in Settings, preview and confirmation | Tried on the OnePlus. The owner's current wallpaper is changed only with their word |
| 4 | From sky to land, along the valley and the night light | Late frames counted on the OnePlus, unlocking tried there with and without a separate lock screen picture |
| 5 | A day of use | Battery share noted |

Then a review of the whole, both full test suites, screenshots of both phones side by side, and a look together before any pull request.
