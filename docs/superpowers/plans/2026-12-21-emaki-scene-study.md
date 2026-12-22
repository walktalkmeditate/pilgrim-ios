# Emaki scene study plan

**Goal:** Paint every scene, lake stage, visitor and rule-breaking moon in the
JavaScript prototype, so the look can be approved before any Swift is written.

**Spec:** `docs/superpowers/specs/2026-12-21-emaki-design.md`, section 10 step 1.

**Output:** pictures and a decision. The prototype is throwaway and stays out
of this repository. The Swift plan is written afterwards, from the scenes that
were approved.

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
- [ ] **6. Owner's review.** Each scene is kept, redrawn or dropped.
- [ ] **7. Fixtures.** Save the ingredients and compositions of the approved
      set as JSON, for the Swift and Android tests.

Steps 1 to 5 were judged by eye on contact sheets. Each scene was also painted
in two seasons and times of day it was not designed for. Honor, wind, rain and
snow months were not in the real export, so those four scenes have only been
seen with made-up walks.

Then write `emaki-ios.md`, the Swift plan.
