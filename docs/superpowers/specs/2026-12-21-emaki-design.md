# Emaki: a painting for every moon

**Date:** 2026-12-21
**Status:** Spec and look approved 2026-12-22. Adjusted afterwards to match what was painted, and again when plan 2 was tried on real walks; those changes are marked
**Repos:** pilgrim-ios only. Android ports later from the same fixtures. Worker and viewer untouched.

## 1. What this is

Each moon, new moon to new moon, becomes one ink painting. Every walk adds
something to it. When the moon ends the painting is finished, sealed, and
hung beside the others in a scroll called the **Emaki** (絵巻, picture
scroll).

A seal is one walk. An etegami is one walk, sent to someone. The Emaki is
the only place where walks meet each other.

**Success looks like this:** a walker sees their finished moon and sends it
to someone unprompted, and can say what in it is theirs ("that lake is my
Sunday loop").

### Decisions already made

| Decision | Choice |
|---|---|
| Who draws it | Code on the device. No image service, no network |
| Style | One artist's hand, always. No style picker |
| Variety | Twelve scenes, chosen by the month's walks |
| Rarity | A few moons break the rules. The app never announces that this can happen |
| Routes | The shape of a route is painted, as water. No map, place names or compass direction |
| Lake and visitor | Both in the first version |

### Evidence so far

A throwaway JavaScript study painted ten real moons from an export of 46
full and 234 archived walks, with nothing chosen by hand. It taught us:

- Archived walks can be most of a history, so they must carry the picture.
- Height must be measured against the walker's own highest day. The biggest
  climb in that export was 95 m.
- Months with few full walks look empty unless the horizon drops.
- Colour alone is not variety. Five of the ten moons looked alike.
- The scene rules in section 4 gave those ten moons six different scenes,
  with no scene twice in a row. Rain, snow, wind and Honor walks were absent
  from that export, or nearly so, and those scenes are untested.
- A place-matching rule like the one in section 5 found one place walked
  eight times.

The scene study then painted all twelve scenes, and a trial of the Swift brush
matched it exactly for sky and mountains. Not yet shown: speed on an iPhone.

## 2. Principles

1. **Never random.** The same walks paint the same picture. Chance is seeded
   and only decides brush wobble and small placement.
2. **Later walks never repaint a finished moon.** Every comparison ("your
   highest day") uses only walks up to that moon's end.
3. **Released means released.** Archiving or deleting a walk removes its
   shape from the painting and from every cached image.
4. **Every mark is somebody.** Tapping any part names the walk behind it.
5. **No scores.** No progress bar, streak, percentage or "3 more walks to
   finish". An empty moon still hangs.
6. **Few voices.** Everything has a place to appear, but a painting shows at
   most three accents (section 6). Restraint is what keeps it beautiful.

## 3. What each walk gives

### From the walk

| Data | In the painting |
|---|---|
| Route shape | Water. Where a scene has lakes, a loop is a round lake and any other walk a long, narrow one. Where it has a river, the walk's own line |
| Speed along the route | Width of the water. It pools where you lingered |
| Climb, against your highest day so far | The height of that walk's mountain, in High range |
| Elevation profile | The outline of that mountain |
| Distance | Size of its land and water |
| Meditation | Stillness: the far range is mirrored, in Still water and Lake country |
| Talking | Birds. Past 30 minutes, a whole flock turning together |
| Photos kept with the walk | Wildflowers in the photos' own colours |
| Mark: transformative | A red tree |
| Mark: peaceful | A pine grove |
| Mark: extraordinary | Gold leaf in the mist, once a moon |
| Seek arrival | A blossoming tree |
| Honor arrival | A gate |
| Waypoints | Small standing stones |
| Weather | Rain, snow, haze, or wind leaning the trees |
| Temperature and humidity | Warmth of the paper, thickness of the mist |

*Changed by real walks.* A walk counts as a loop when its ends come within 35%
of its longer side and it goes around at least 12% of its frame. When a walk
ends near where it began, its stream follows only the way out. Drawn whole, it
would lose its shape and run straight.

### From the sky at that hour

| Data | In the painting |
|---|---|
| Sun height while walking | Sky colour, from day to gold to dusk to night |
| Walking after dark (sun below −6°) | A lantern |
| Season and hemisphere | The ground pigments |
| Solstice or equinox walked on the day | The sky band takes that turning's existing colour |
| Winter solstice | The darkest sky of the year |
| Supermoon | A larger moon |
| Meteor shower, walked that night, in a painting dark enough for stars | Falling stars |

*Changed by the scene study.* The equinox no longer moves the horizon, because
each scene now depends on where its horizon sits. Climb and meditation show
only in the scenes that have room for them. In every scene, released walks
raise the far hills, and each scene has its own places for the red tree,
blossoming tree, grove, gate, gold, stones, flowers, birds and lanterns. In
One great tree the great tree itself turns red, blossoms or becomes a pine.

### From the zodiac

Drawn only when **Celestial awareness** is on, and following the walker's
tropical or sidereal setting.

| Data | In the painting |
|---|---|
| Zodiac sign of that moon's full moon | Its constellation, as unlabelled stars in a night sky |
| Strongest element across the month's walks | A slight tint in the ground pigment: fire red, earth ochre, air pale blue, water indigo |

Turning the setting off repaints every moon without these two. This is the
one choice that changes finished moons. Eclipses, turnings and
supermoons are astronomy and always appear.

### From archived walks

Only date, distance, duration, talking and meditation time survive. The date
still counts: an eclipse, a solstice or equinox, or a night of falling stars
stays in the painting. Each
archived walk raises the far mountains by one ridge. Its hour is still
known, so a night walk still leaves a lantern there. Sun height for an
archived walk uses the nearest walk in time that still has a location, up to
the end of that moon, or else the first one after it. It falls back to the
clock hour if there is none.

> What you keep deepens the water. What you release raises the mountains.

## 4. The twelve scenes

The scene decides composition: where the horizon sits, what dominates, how
much paper stays bare. The things in section 3 then take their places in it.

| Scene | Comes from | What dominates |
|---|---|---|
| High range | Many archived walks, or a big climb | Mountains rising up the page |
| Lake country | Loops | Several lakes with pine islands |
| River valley | Long walks that aren't loops | One river from the hills to your feet |
| Night of lanterns | Walks after dark | Deep sky, points of light |
| One great tree | Very few full walks | A single tree and open paper |
| Still water | Much meditation | A low horizon and its reflection |
| Reeds in wind | Windy walks | Tall reeds, all leaning |
| Bridge in rain | Rainy walks | Slanting rain, a small bridge |
| Snowfield | Snowy walks | White ground, dark sky |
| Flower meadow | Many photos | Wildflowers close to the eye |
| Avenue of gates | Honor walks and pilgrimage stages | Gates receding into cedars |
| The great flock | Much talking | A huge sky, a turning flock |

**Choosing.** Each scene scores the month's amount against a minimum. Below
the minimum it scores zero. Above it, the score is the amount divided by
what is typical for this walker in earlier moons, so a scene appears when a
month is unusual *for you*. Last moon's scene cannot win again, and the two
before it are multiplied by 0.8. The highest score wins. One great tree only
counts when no other scene reaches 1. If every scene scores zero, it is One
great tree. Ties go to the order of the table.

*Changed by the scene study.* The first rule gave the tree four of ten real
moons. This one gives it three, uses seven scenes, and never repeats
back to back.

*Changed by real walks.* Talking and sitting on released walks no longer call
for The great flock or Still water, because nothing in those scenes can be
painted from them. With that, and matching that finds more shared places, the
same ten moons give the tree four times and still use seven scenes. A night of
lanterns always takes the height of its night walks' sun, so it is always dark.

**No two alike.** A scene is a way of composing, not a fixed layout. Peaks,
bends, lakes, the bridge and the flock's path move from moon to moon. The
great tree is also a different tree:

| Season | Tree |
|---|---|
| Spring | Blossom or willow |
| Summer | Broadleaf, pine or willow |
| Fall | Maple or ginkgo |
| Winter | Bare, or pine under snow |

**When it settles.** At the new moon, from all of the moon's walks. Until
then the scene is chosen again after each walk, so a painting in progress can
turn into something else. We tested settling at the full moon instead: on the
real export it used fewer scenes, repeated them back to back, and called a
ten-walk month nearly empty.

**Remembering it.** When a moon settles, its scene goes into a small ledger
file with the brush version. So does everything else that was decided for it:
the visitor, the number of walks, the height of the sun in whole degrees, the
hemisphere, the kind of great tree, and accents there was no room for. Later
archiving then removes shapes from a finished painting and nothing else. A mark
given to an old walk later still shows. The ledger holds no route, date or
text. If it is lost, scenes are worked out again.

*Added by the last review.* The ledger also remembers every walk of a finished
moon by its random id, with its lake and whether it was after dark, along with
the rule-break, the falling stars and the visit count. Each walk so keeps its
own seat. When one is archived, its lake, lantern or gate goes and the others
stay where they were. Whatever is drawn for one walk has its own stream of
chance, so nothing drawn after it moves. Two things still pass on: the river or
stream of the longest walk becomes the next walk's, and ground or flowers that
the archived walk covered may show again.

**Walks from before the Emaki.** Every moon since the first walk is decided the
first time the Emaki runs, oldest first, even though each is painted only when
someone scrolls to it. Otherwise a walk archived in between could change an old
moon's scene. Archiving its own walk sends a visitor away, and no other comes.
Archiving other walks never does. If a moon has more walks than the ledger says,
or one the ledger does not know, some were imported since, and that moon is
decided again.

### Moons that break the rules

At most one applies, in this order. The scene underneath still holds.

| When | What changes |
|---|---|
| You walked on the day of a total or partial lunar eclipse | Gold ink on black paper, copper moon |
| A second full moon falls in one calendar month | The whole painting in blues, after the all-blue prints called *aizuri-e* |
| No walks at all | Bare paper, sky and moon |

The app says nothing about these beforehand, in release notes or settings.

## 5. The lake you return to

Two full walks are the same place when at least 60% of each one's path lies
within about 50 m of the other. A walk along part of a longer one is a
different place. Matching runs on the device from routes the
app already holds.

All walks at one place in a moon share **one** body of water. It grows with
the number of visits up to that moon, on the step numbers cairns already use:

| Visits | The water |
|---|---|
| 1 | Pale |
| 3 | Deeper colour |
| 7 | Lotus leaves |
| 12 | Lotus in flower |
| 42 | A heron |
| 77 | A small boat |
| 108 | The moon lies in it, whatever the hour |

The lake appears in Lake country, One great tree, High range and The great
flock, which have room for it. The other scenes keep the route as a river or
path, or show none.

A lake is one place, whatever its walks earned. It shows one of them, in the
order red tree, blossom, gate, grove, and the rest stand on the far shore.

Only one lake per painting shows its stage: the most visited. Archived walks
have no route, so they do not count here. If archiving lowers a lake's
count, the lake gets younger. That is honest and needs no explanation in the
app.

## 6. The visitor

At most one animal per moon. It comes for the month's most unusual walk,
measured against the walker's own past, and it stands near that walk's
water. There is no visitor when nothing was unusual, and none before the
walker has ten walks.

| Unusual because | Visitor |
|---|---|
| Latest night | Owl |
| Earliest dawn | Hare |
| Longest sit | Crane |
| Farthest walk | Wild goose |
| Greatest climb | Mountain goat |
| Most talking | Crow |
| Rain | Frog |
| Snow | Fox |
| Wind | Kite (the bird) |
| Hottest | Dragonfly |
| Coldest | Deer |
| Somewhere far from every other walk | Turtle |

"Unusual" means beyond every earlier walk on that measure. Nights run from
noon to noon, so a walk at 1 a.m. is later than one at 11 p.m. "Far" is the
distance to the nearest earlier walk, and must be over 50 km. If several
qualify, the one that beats its old mark by the largest proportion wins. The
first of its kind, such as the first walk in snow, counts as half again as much.
Small amounts never count: under 5 minutes of sitting or talking, 2 km, 30 m of
climb, or 5 m/s of wind. Heat counts from 25 °C and cold below 5 °C. Hours are
read from the sun where the walk was, so travel never changes a finished moon.

**Three accents.** The accents are the visitor, gold leaf, red tree,
blossoming tree, gate, flock and meteors. When more than three are due,
the rarest in this walker's history stay. Everything else in section 3 is
ground, and is always painted. What a scene is made of, such as the flock in
The great flock, does not count as an accent.

The small pilgrim in the red hat is always there, beside the newest walk.

## 7. Where it lives

**Walk summary.** One card near the end, before sharing: this moon's
painting, with today's walk inking itself in once. With Reduce Motion on, it
fades in. Opening an older walk shows its moon with that walk's part lit and
the rest under light mist. Tapping the card opens the scroll at that moon.

*Settled in plan 3.* The walk inks in first, alone on the paper, and then the
moon arrives around it. It waits until the card is in view. A walk that owns
nothing in its painting lights all of it. A mark or photo added on the same
screen is painted in at once. A summary opened from the scroll has no card.

**The scroll.** The Goshuin sheet gains a second page, *Seals | Emaki*.
Moons sit side by side, newest first on screen, scrolling back in time. Each
shows its moon name and number of walks. Tapping a painting opens it full
screen. Tapping something in it shows the date and distance of that walk,
with a way to open it. An archived ridge says "A walk you released" and
its date, and opens nothing.

*Settled in plan 3.* The large painting is a page inside the sheet, reached with
a zoom, so opening a walk closes one sheet and not two. A list button offers the
same walks as touching does.

**Sharing.** A finished or unfinished moon shares as one still image, with
the seal when finished and the moon's name in small type. No statistics. The
seal is a red square with 歩, "to walk".

**The first time.** Everyone's past moons are painted already. The first
opening of the scroll starts at the present and invites scrolling back. No
badge, no notification.

## 8. How it is built

Four parts, each usable and testable alone.

| Part | Job | Depends on |
|---|---|---|
| `EmakiIngredients` | Turns walks, photos and sky into plain values for one moon | CoreStore models, `LunationCalendar`, `CelestialCalculator`, `AstronomicalEvents` |
| `EmakiComposer` | Chooses scene, rule-break, lake, visitor and accents, and places everything. Pure | Ingredients only |
| `EmakiPainter` | Turns a composition into pixels. Pure | Composition only |
| `EmakiStudio` | Runs one painting at a time, caches images, keeps the ledger, purges | The three above |

- **No database migration.** Everything comes from walks already stored.
- **Painting** happens in a pixel buffer at 1000 × 1500, with pigments
  multiplied the way washes darken paper. Core Graphics draws small shapes.
- **Water and ridges in a painting carry their walk's id**, in a small
  low-resolution map used for tapping and for lighting one walk.
- **Brush version.** Any change that alters pixels raises it. Finished moons
  keep the version they were sealed with, so every shipped version stays in
  the app. After a lost ledger they use the newest.
- **Eclipses and supermoons** before 2026 are not in the app's tables, so older
  moons show neither.
- **Cache key:** moon, brush version, celestial setting, and a fingerprint
  of everything in its composition, since visits and animals also depend on
  earlier moons. A change in any of these paints again.
- **Pictures are files** in the Caches folder, one for each moon, with the map
  used for tapping in front of the picture. A folder makes it plain that
  nothing is left after a moon is forgotten.

### Resource safety

- One painting at a time, off the main thread, on a utility-priority actor.
- Never during an active walk or meditation. Work in progress stops when a
  walk begins.
- Past moons are painted when scrolled to, plus one neighbour each side.
- The working buffer (about 18 MB) is freed after each painting.
- No timers and no repeating animation. The reveal runs once.
- Target: under 2 seconds a painting on an iPhone SE (3rd generation).

### Privacy

- Nothing leaves the phone unless the walker shares an image.
- Archiving, deleting or replacing a walk removes that moon's cached images
  in the same step that removes the walk's other files, only after the
  database change succeeds. `deleteAll` clears every image and the ledger.
- A painting begun before a walk was archived, and finished after, is never
  kept. Neither is a ledger or a picture made ready to share.
- Route shapes are turned to their longest axis, so compass direction is
  lost.
- Photo colours are read on the device. Only the colour values are cached,
  and they go when the photo or walk goes. Other photos keep theirs. If photo
  access is taken away, the flowers are hidden and come back with it.

### When something is missing

| Missing | Then |
|---|---|
| Route under 20 points or 100 m | A small reed bank, no water |
| Altitude | No hill |
| Weather | No weather in the painting |
| Wind on walks saved before the wind fix | Stored as 0. Condition "wind" still leans the trees |
| Photo deleted from the library | No flowers from it |
| Painting fails | The card is hidden. The rest of the summary is unaffected |

### Accessibility

Each painting has a spoken description built from its composition, such as
"Beaver Moon. Night of lanterns. Twenty-one walks. A lake below low hills."
Moons in the scroll are buttons with names. Tappable parts are also offered
as a list of walks.

## 9. Testing

- **Composer:** fixed ingredients give a fixed scene, lake stage, visitor
  and accents. One test per scene, per visitor and per rule-break.
- **Never repaint:** adding later walks leaves an earlier moon's composition
  identical.
- **Released:** after archiving, no composition value or cached file from
  that walk's route remains. Extends `ArchivedWalkPrivacyTests`.
- **Painter:** small reference images compared with a tolerance, because
  floating-point results can differ slightly between chips.
- **Edges:** a moon with no walks, one walk, 60 walks, only archived walks,
  walks in both hemispheres, a walk crossing the new moon.
- **Speed and memory:** measured on a real iPhone SE and iPhone 16e.
- **By eye:** the scene study below, then all scenes on a real device in
  light and dark.

## 10. Order of work

1. **Scene study.** All twelve scenes, the lake stages, the visitors and the
   rule-breaks in the JavaScript prototype, on sample data and the real
   export. **Stop here for approval of the look.** A scene that isn't
   beautiful is redrawn or dropped before any Swift is written.
2. Painter, with reference images. Speed checked on a real phone early. (Moved
   ahead of the ingredients, because speed could still change the design.)
3. Ingredients and composer, with tests.
4. Studio: cache, ledger, purging.
5. Walk summary card and the scroll.
6. Sharing, accessibility, device pass.

## 11. Not in the first version

- A film of the painting making itself
- A home screen widget
- Titles from the walker's own words
- One long scroll for a whole pilgrimage
- Horizons that join from moon to moon
- Carrying brush versions inside `.pilgrim` exports
- Android
