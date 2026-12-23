# App Store storyboard

Eight screenshots that make one picture scroll: one walk, from moonset at dawn to lanterns at night. Real picture scrolls show the same traveler again and again in one landscape, and so does this. The marks mean what they mean in Emaki: talking is a flock of birds, stillness is a lake.

```bash
./make.sh   # writes PNGs for the 6.9", 6.5" and 6.3" sizes into out/, and the JPEGs here
```

- `paint.js` is the landscape. A page is 1,000 wide, and things that cross two pictures stand on the thousands.
- `board.html` holds the words and the phones.
- `screens/` holds the app screens, all of made-up walks. Pictures 1 to 6 are light and 7 and 8 are dark.

To retake the screens, set the simulator to light or dark and run `ScreenshotTests`. `test06` and `test07` take the ones only this uses. `TEST_RUNNER_WALK_SECONDS=240` makes the walk long enough to draw a path, and `xcrun simctl location <device> start` can lead it along a route from open-pilgrimages.

Phones and words stay clear of the edges, because the App Store leaves gaps between pictures.
