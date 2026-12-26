# App Store header and search pictures

The top of the product page, and the picture beside Pilgrim in search. Both are the same night lake, so a tap in search opens the view wide, and the storyboard below carries on from it.

```bash
./make.sh          # both
./make.sh header   # only one
```

The PNGs land in `out/`, without an alpha channel, at the sizes App Store Connect takes.

| Picture | Size | Kept clear of cropping |
|---|---|---|
| Header | 3840 x 1646 | 1646 x 661 at 1097, 493 |
| Search results | 3840 x 2560 | 2168 x 1030 at 836, 765 |

- `lake.js` is the sky, the water and the moonlight, from Emaki's own "Still water" scene.
- `header.js` and `search.js` place the land. They paint 2,560 wide, two thirds of the final size.
- `header.html` and `search.html` hold the words, and the phone.
- `screen.png` is the app itself, showing a painting of made-up walks. `EmakiPathTests` takes it as `emaki_2_whole`.

The lake outside the phone meets the one inside. If the screen is retaken and its horizon moves, move `hz` in `search.js` with it.

Apple reviews these apart from the app, so they can change without a new version. The header says "Your walks" and not "Every walk", because a painting is a month of them.
