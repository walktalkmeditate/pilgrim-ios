# App Store header and search pictures

The top of the product page, and what stands beside Pilgrim in search. Both are painted with Emaki's own brush, like the storyboard below them.

```bash
./make.sh          # everything
./make.sh film     # only one of: header, search, film
```

It all lands in `out/`, at the sizes App Store Connect takes.

| | Size | Kept clear of cropping |
|---|---|---|
| Header film, and its still | 3840 x 1646 | 1646 x 661 at 1097, 493 |
| Search | 3840 x 2560 | 2168 x 1030 at 836, 765 |

**The film** is one walk in 20 seconds. It starts on the finished painting, which is also the poster frame. The painting washes away, and the walker brings it back: walking raises the mountains, talking sends up birds, sitting still finds the lake. Then the moon rises and the words return. It ends where it began, so it loops with no seam. Apple allows 5 to 30 seconds.

**The search picture** is the same walk at one glance, with the same traveler three times, as real picture scrolls do it.

- `lake.js` is the sky, water and moonlight, from the "Still water" scene. `figure.js` is the walker, able to step and sit.
- `header.js` and `search.js` place things. They paint 2,560 wide, two thirds of the final size.
- `film.js` takes the header apart into layers, `plates.py` keeps them, and `film.py` lays them together. All the timing is at the top of `film.py`, and `film.py 7.5 12` makes stills of single moments.

Apple reviews these apart from the app, so they can change without a new version. The words say "Your walks" and not "Every walk", because a painting is a month of them.
