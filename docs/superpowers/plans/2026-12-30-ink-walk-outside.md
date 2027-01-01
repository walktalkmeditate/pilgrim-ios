# The walk outside the app: build plan

**Spec:** `docs/superpowers/specs/2026-12-30-ink-walk-outside-design.md`
**Status:** Approved by the owner on 2026-12-30. Steps 1 to 8 are built on both, on
local branches. Step 0 was answered on the locked simulator: the feet step, and scenes roll if the next one lies ready one update before. Step 9 is
under way. Tried on an iPhone SE and on the OnePlus on 2026-12-31 with pretend walks, see the end

**Rules:** iPhone and Android together, step by step. With Ink off nothing changes outside the app but steps 1, 6 and 7, and a test holds that.
Failing test first. Only made-up walks in fixtures. Nothing of it may keep a walk from being recorded: whatever fails here leaves today's tile.

**Branches:** `chore/no-pause` first, one pull request per phone. Then `feat/ink-walk-outside` on both, one pull request per phone.

What decides is kept as plain values without a screen (`InkScroll`: scene, place, light, lights on the trail, visitor, from the walk's numbers alone), so
both phones share the same tests. The tile only draws what it is told. New fields of the tile's state are left out when empty, so today's tiles and
their tests stay as they are.

| # | Step | Tasks | Proof |
|---|---|---|---|
| 0 | Will it work? | iPhone SE: can the feet step within the two seconds, and can a scene roll in, on the locked screen with a painted picture from the shared folder? Android: the picture in the notification on the OnePlus and on Android 9, 200 updates in a row | Filmed on both phones before anything is built on it. If the feet do not step, they glide. If a scene cannot roll, it fades |
| 1 | No pause | Remove what pauses a walk, keep what reads saved pauses | All tests. A walk that was paused while Android updated goes on |
| 2 | The scroll | `InkScroll` as plain values. The scenes in the app's painter, with mist at the edges, in all lights and papers | Fixtures shared by both phones: 0 to 40 km, miles, long sitting, speaking for an hour, Honor, Seek, northern and southern half. Both edges of every scene are mist |
| 3 | On the Lock Screen | Shared folder for one walk, painting ahead, the tile, the light of the day, the visitor | A walk of two hours in the simulator: updates counted against today's, memory of the widget, no picture larger than the tile. With Ink off the tile is today's, byte for byte in its state |
| 4 | Coming home | Saved, thrown away, archived, app closed by the system, phone restarted | A test for each. Nothing is left on the Lock Screen after 30 minutes, and no picture in the folder |
| 5 | Island and watch | Small, held open, narrow, smallest, watch | Pictures of each state from the simulators, light and dark |
| 6 | Long days | A new tile after eight hours | Test with a clock that can be moved. Never two tiles at once |
| 7 | One touch to set off | Control and Quick Settings tile | From the locked phone, with the app closed, during a walk, before the app was ever set up |
| 8 | Android | Notification with the scene, coming home | As steps 3 and 4, on the OnePlus. Updates no more than today |
| 9 | The whole | Fresh review of both, all tests, both phones side by side, screen readers, large text, a real walk by the owner | Differences listed. Then the pull requests, each on the owner's word |

Step 0 decides how much moves, so the owner hears its result before step 3 is built.

## What the real phones showed (2026-12-31)

**iPhone SE, iOS 18.** Two things the simulator never says:

- A picture that is larger than the tile is shown as plain gray. The scenes are 1000 pixels wide, the tile there is 710. The tile now reads each
  picture as large as it is seen, which counts for the watch as well.
- An update whose pictures take more than about two megabytes is dropped without a word, and the tile stays as it was. 2.15 MB was too much. A
  picture from a JPEG file is kept as that JPEG, 60 to 120 KB. Any other is kept four times as large. So what is made smaller stays a JPEG. The
  fullest update, a Seek at its clearing, comes to about 1.7 MB. That is counted from its parts, not measured on a phone.

After that, seen on its Lock Screen: the feet step, the next scene rolls in with a deer, sitting by the lake a few seconds after sitting down, the
greeting at the house, and a touch opens the app and takes the tile away.

**iPhone 16e, a real walk with build 122.** After more than twenty minutes with the screen off, the next scene slid in from the right over plain
blue. The system leaves out updates while the screen is off. If the one that rolls is among them, the new scene still glided to its place, but
the old one was gone already. Now a scene glides only if the scene before it was the last one seen, and otherwise it is simply there. Made to
happen on the simulator by leaving out those updates, and filmed before and after. Two things to know: of two animations on one view the inner
one counts, and the walker can have only one, or two faint walkers fade into each other.

**OnePlus, Android 17.** The scene folded and unfolded, sitting by the lake with the crane, the Quick Settings tile, and no notification left after
leaving the walk.

**Not tried on a phone:** the start control on the iPhone, the watch, a tile after eight hours, screen readers, very large text, the battery on a long
walk, and on Android finishing a walk with its "Home" notification, which would have saved a pretend walk.
