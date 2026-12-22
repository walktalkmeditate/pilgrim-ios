# Emaki reference brush

The approved look of the Emaki, as JavaScript. The Swift painter is translated
from these files and checked against pictures they made. It is not shipped.

All months here are made up. No real walk belongs in this folder.

| File | Holds |
|---|---|
| `engine.js` | Paper, pigment, sky, ridges, trees |
| `compose.js` | Season and sky colors, shared marks |
| `scenes.js` | The twelve scenes and the rule-breaking finishes |
| `dress.js` | What a walk leaves in any scene, zodiac stars |
| `marks.js` | Visitors and the returning lake |
| `months.js`, `cases.js`, `adapter.js` | Made-up months and the fixture list |

To make the fixtures again (needs Node, Chrome and ImageMagick):

```bash
node cases.js && ./render.sh              # every picture
node cases.js && ./render.sh turning-fall # only the ones named
```

Change a picture only when the look is meant to change. Finished moons keep
the brush they were painted with, so a new look is a new brush version.

Three things are only in the Swift painter, and no fixture needs them: it paints
only the way out of a walk that ends at home, it paints one lake for each place,
and it leaves the seat of an archived walk empty.
