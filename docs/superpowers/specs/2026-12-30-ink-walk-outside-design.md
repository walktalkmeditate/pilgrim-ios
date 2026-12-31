# Ink: the walk outside the app

**Date:** 2026-12-30
**Status:** Approved by the owner on 2026-12-30, after the moving study
**Ships in:** 2.3.0 with Ink, iPhone and Android together
**Builds on:** `2026-12-29-ink-water-and-home-design.md` (the shared folder, the lights, the walker) and the land of `2026-12-28-ink-path-journal-design.md`
**Study:** "Pilgrim, you walk and they walk", a private page. Scenes, sizes, mist and words are taken from it

## The rule

**You walk, and they walk.** What is seen outside the app during a walk is the walk, and nothing asks for anything. No new numbers, no new
buttons on it, no sound, no vibration. With Ink off everything outside the app stays as it is, apart from sections 7 and 8.

## 1. The scroll

| Part | Decision |
|---|---|
| Form | An old picture scroll. One tile is one scene, 1000 wide and 431 high, painted by the app's own brush |
| Length | One scene is one kilometer, or one mile for those who measure in miles. Where the walker stands in it is how much of it they have walked |
| Moving | With each update they take a few steps, for at most two seconds. Between updates everything is still. Updates come as they do today, after 15 meters or 15 seconds, so the scroll costs no more of them |
| Rolling on | At the end of a scene the scroll rolls on to the next. Mist lies at both edges of every scene, so no seam is seen |
| Scenes | The house to begin with. Then hills with a tree in the season's colors, a still lake, pines, a stone lantern. Not the walker's own lakes: anybody can see a locked screen Never the same one twice in a row. Season and snow as on Path |
| The moon | Tonight's, in its place in the sky, as on the widget |
| Words | Time and distance, small, at the upper left. On an Honor walk and a Seek also what stands there today ("~0.5 mi to go", "close") |

## 2. They do what you do

- **Meditating:** the scroll rolls to the water, and they sit down beside it. A ring goes over the lake with each update.
- **Speaking:** a small red light stays on the trail where it was. At most twelve in one scene. They are gone with the scene.
- **Honor:** the last kilometer or mile has the red gate in it, and they come to it as the walker does. Off the way they stand still.
- **Seek:** the clearing lies in mist, and the mist thins with the same steps of distance as today. The scene never tells a direction.

## 3. The day goes by

The scenes are painted in the lights the widget already has, from noon to night, by the sun where the walk is. When the next light begins, the
scene goes over into it. Phones that are set to dark keep their dark paper all day.

## 4. Somebody by the trail

Once on a walk, in its second or third scene, an animal waits beside the trail: hare, fox, crane, deer. Which one and where comes from the
walk itself, so it is the same if the tile is made again. It is gone in the next scene. Nothing tells of it, neither the app nor a screen reader, and
nobody can collect them. A short walk may have none.

## 5. Coming home

When a walk is saved the scroll rolls back to the house. They take off their hat, the time and the distance stand still, and it stays for 30
minutes. A touch opens the finished walk, and then it is gone. A walk that is thrown away leaves at once, as today, and so does every walk
with Ink off. If that walk is archived or deleted in the meantime, the tile goes, too.

## 6. Dynamic Island, watch, StandBy

- **Small:** the red hat instead of Apple's figure, and the number that stands there today. The hat sits on a white robe while meditating, and has a
  red light while speaking.
- **Held open:** the same scene by night, fading into the black. Time, distance and what stands there today.
- **Apple Watch:** the same scene in the Smart Stack, with larger words. There is no watch app.
- **StandBy:** the system enlarges the tile by itself.

## 7. Long days

Apple ends a tile after eight hours. Then the app begins a new one the next time it is opened during the walk, with the same scene. This is for
everybody, with Ink on or off.

## 8. One touch to set off

A control for Control Center, the Lock Screen and the Action button, and a Quick Settings tile on Android: the hat, "Walk". It opens the app where
the walk begins, with everything ready. It does not start by itself, because a pocket could press it. If a walk is on already it opens that. For
everybody, with Ink on or off.

## 9. Android

- The notification of a walk shows the same scene under one line of words. Its buttons stay: Waypoint and Finish.
- Android does not move pictures in a notification. The walker stands a little further on with each update, and a scene follows another
  without rolling.
- Where a phone hides private notifications, the locked screen shows what it shows today, without the picture.
- Coming home is a second, quiet notification for 30 minutes, which can be swept away.
- Android 16 has a chip in the status bar for such things, but it takes no pictures. The scene is worth more. The chip is not used.

## 10. No pause

The iPhone never had a pause that anybody could reach, and on Android only a button in the notification did it. Both are gone. Walks that
were saved with a pause keep it, with the same times as before. An own pull request for each phone, before this one.

## Limits

- **Battery:** no update more than today. One scene is painted for each kilometer or mile, and one when the light changes, in about a second.
  Nothing is painted with the screen of the app hidden and the battery saver on; then the scenes there are go around again.
- **Private:** the scenes show no map, no route and no words of the walker. All of it stays on the phone. Pictures of a walk are deleted when
  its tile goes.
- **Screen readers** hear time, distance and what the walker does, in one sentence. The scene is not described.
- **Reduced motion, and screens that are always on:** no steps and no rolling. The picture changes softly.
- **Neither of the owner's iPhones has a Dynamic Island.** It is checked in the simulator, and the watch as well.

## Left out

More buttons on the tile, because a pocket presses them. Steps, pace and height. Words from the walker's intention, which others could read. A
picture of the route. Animals that can be collected.
