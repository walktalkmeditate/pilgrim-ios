# The Journal wakes: build plan

**Spec:** `docs/superpowers/specs/2026-12-30-ink-journal-wakes-design.md`
**Status:** Steps 1 to 6 are built on both phones on 2026-12-30, on local branches. Step 7 is under way: review, all tests, the two phones. Then the
owner tries it. Decided on the way: the sign of a solstice is a word over the painting, because the phones write it differently. An Android encoder
may leave out a picture or two, so up to three in a hundred may be missing from the file

**Rules:** iPhone and Android together, step by step. With Ink off nothing changes, and a test holds that. Failing test first. Only made-up
walks in fixtures. Every clock ends by itself, and one player for each kind of sound. Measured on the iPhone SE and the OnePlus.

**Branches:** `feat/ink-journal-wakes` on both phones, on top of `feat/ink-water-home` (pull requests #146 and #351). Those two are reviewed
once more and merged first, with the owner's word. Then one pull request per phone for this.

What decides is kept as plain values without a screen (`InkStroll`, `InkSamePlace`, `InkAsking`, `InkSounds`, `InkFilm`), so both phones share
the same tests. The iPhone's land controller has 600 lines already, so gestures and moving go into a file of their own.

| # | Step | Tasks | Proof |
|---|---|---|---|
| 0 | Will it work? | Android: writes a film from drawn pictures on the OnePlus and on the oldest emulator (Android 9). iPhone: a player that keeps to the silent switch beside those that do not | Both tried before anything is built on them. If Android's encoder does not take drawn pictures, OpenGL is the way |
| 1 | Turnings | Sun, light and sign in the page's painting. The line on the day itself | Fixtures shared by both phones, on all three papers, both hemispheres. Sign never on words or on what a walk left. Pages without a turning stay as they are, byte for byte |
| 2 | The stroll | Six pictures of the greeting. Hold, greet, walk, slow down, stop. Voices with their limit. The look back and its three hints | Tests for every way it can stop, each leaving no clock, no player and no wakeful screen behind. A touch still opens a walk, a pull still scrolls. Ten minutes on both phones: memory flat, late frames counted |
| 3 | The same water | Hold, rings, answers at the edge, glide, mist when it is far | Tests: one walk, two, a hundred from one place, streams, archived walks in between. The place agrees with the painting's own count |
| 4 | Quiet sound | Which sound where, as plain values. One player, fades, the phone's own silence | Tests for each condition that keeps it silent. Never two players. Soundscape of a meditation and voices of a walk untouched. Loudness compared by ear with the study |
| 5 | Ask the land | Lantern on the branch, dusk, the line, lights, the sentence, the way there and back | Tests: accents, capitals, Japanese, no hit, 500 walks in under a tenth of a second on the SE. Large text and keyboard on the SE's small screen. The word is in no file and no log |
| 6 | The film | The way through the year as plain values. Shown in the app, then written to a file. The light in the window | Same moment, same picture on both phones. Years with 1, 3 and 13 moons. Leaving in the middle leaves no file behind. An archived walk deletes the film as it does the picture. Time to write it noted |
| 7 | The whole | Fresh review of both, all tests, both phones side by side, screen readers, reduced motion, large text | Differences listed. Then the owner tries it before any pull request |

Steps 1 to 3 can be tried on a phone alone, so the owner sees them first.
