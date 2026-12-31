# The walk outside the app: build plan

**Spec:** `docs/superpowers/specs/2026-12-30-ink-walk-outside-design.md`
**Status:** Approved by the owner on 2026-12-30. Steps 1 to 8 are built on both, on
local branches. Step 0 was answered on the locked simulator: the feet step, and scenes roll if the next one lies ready one update before. Step 9 is
under way; a real iPhone and the OnePlus are still to be tried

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
