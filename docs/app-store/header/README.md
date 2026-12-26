# Store header, search picture, film and banner

The top of the App Store page, what stands beside Pilgrim in search, and Google Play's preview video and banner. All are painted with Emaki's own brush, like the storyboard below them.

```bash
./make.sh          # everything
./make.sh film     # only one of: header, search, film, play, tall, banner
```

It all lands in `out/`, at the sizes the stores take.

| | Size | Kept clear of cropping |
|---|---|---|
| Header film, and its still | 3840 x 1646 | 1646 x 661 at 1097, 493 |
| Search | 3840 x 2560 | 2168 x 1030 at 836, 765 |
| Google Play film | 2560 x 1440 | |
| Tall film | 1440 x 2560 | |
| Google Play banner | 1024 x 500 | the middle, where Google puts its play button |

**The film** is one walk in 20 seconds. It starts on the finished painting, which is also the poster frame. The painting washes away, and the walker brings it back: walking raises the mountains, talking sends up birds, sitting still finds the lake. Then the moon rises and the words return. It ends where it began, so it loops with no seam. Apple allows 5 to 30 seconds.

**The Google Play film** (`play`) tells the same walk in 30 seconds, as long as Google plays by itself, with the app beside it: the phone walks into Santiago, records, writes down the words, breathes, and inks the painting in. Google Play takes a YouTube link, public or unlisted, with ads off, and asks to see the app within ten seconds. YouTube cannot swap a video behind its link, so a new film needs a new link.

**The tall film** (`tall`) is the same 30 seconds for a phone held upright, with the app below the scene. pilgrimapp.org shows it on phones, and it suits Shorts, Reels and TikTok. The website keeps smaller copies of both in pilgrim-landing, `assets/film`, with their first frames and the walker cut out of the ink. `site.sh` makes them; a new film also means new numbers for where the walker stands in its `js/film.js`.

`play-phone.mp4` is what the phone shows. `phone.py` cuts it from recordings of an emulator, always with made-up walks and with sharing with the collective off:

- `home.mp4`, `talk.mp4`, `sit.mp4` and `inking.mp4`, from `adb shell screenrecord --size 1072x2392`, under Android's demo mode. The painting inks itself in only once for each walk.
- `steps/`, the walk as 177 screenshots, one after each `geo fix` of 3 meters and a second for the map to settle. A recording of it jerks as soon as the computer has anything else to do.
- `summary.png`, `words.png` and `painting.png`, screenshots. `words.png` is `3.png` of the storyboard in pilgrim-android.

Its sound comes from `sound.py`, which makes every footstep, bird, drop and bell itself and times them from `film.py`. No recordings: if YouTube matches one to somebody's claim, Google may stop showing the film. Google plays the film muted, so it has to work without sound too.

**The banner** is what covers the film until it plays. Its moon is empty and its words stand aside, because the play button sits in the middle.

**The search picture** is the same walk at one glance, with the same traveler three times, as real picture scrolls do it.

- `lake.js` is the sky, water and moonlight, from the "Still water" scene. `figure.js` is the walker, able to step and sit.
- `header.js` and `search.js` place things, 2,560 wide. `header.js` knows four places: the header, the two films with the app in them, and the banner.
- `film.js` takes a picture apart into layers, `plates.py` keeps them, and `film.py` lays them together. All the timing is at the top of `film.py`, and `film.py play 7.5 12` makes stills of single moments.

Apple reviews these apart from the app, so they can change without a new version. The words say "Your walks" and not "Every walk", because a painting is a month of them.
