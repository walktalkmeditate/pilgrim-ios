# Emaki scene study plan

**Goal:** Paint every scene, lake stage, visitor and rule-breaking moon in the
JavaScript prototype, so the look can be approved before any Swift is written.

**Spec:** `docs/superpowers/specs/2026-12-21-emaki-design.md`, section 10 step 1.

**Output:** pictures and a decision. The prototype is throwaway. A trimmed copy
is kept in `docs/superpowers/reference/emaki/` because the Swift and Android
painters are translated from it.

## Rules

- Nothing here touches the app, the database or the network.
- Real walks are painted only on the owner's Mac. Anything shared as a page
  uses made-up walks.
- Scenes are composed from ingredients (section 3 of the spec), never from
  hand-placed positions, so an approved scene can be ported.

## Steps

- [x] **1. Twelve scenes** on made-up months, one per scene.
      Pass: with names hidden, no two could be mistaken for each other, and
      each works at thumbnail size.
- [x] **2. Rule-breaking moons:** eclipse, blue moon, no walks.
- [x] **3. The returning lake** at 1, 3, 7, 12, 42, 77 and 108 visits.
      Pass: each step is visibly richer than the last.
- [x] **4. Twelve visitors.** Pass: each is recognisable without its name.
- [x] **5. The real export,** ten moons, scenes chosen by the spec's rule.
      Pass: no month looks empty or cluttered, and neighbours differ.
- [x] **6. Owner's review.** Each scene is kept, redrawn or dropped.
      All twelve kept, 2026-12-22.
- [x] **6b. What each walk leaves.** The approved scenes had no place for gold
      leaf, the red and blossoming trees, gates, stones, birds or, in six of
      them, released walks. Each scene now has places for them. Months without
      these marks paint as they did before.
- [x] **7. Fixtures.** Save the ingredients and compositions of the approved
      set as JSON, for the Swift and Android tests. 77 cases, each with a
      100 x 150 picture, in `UnitTests/Fixtures/Emaki/`.

Steps 1 to 5 were judged by eye on contact sheets. Each scene was also painted
in two seasons and times of day it was not designed for. Honor, wind, rain and
snow months were not in the real export, so those four scenes have only been
seen with made-up walks.

The Swift plan follows in three parts, starting with
`2026-12-22-emaki-1-brush.md`.
