# Ink study

Sketches behind `docs/superpowers/specs/2026-12-28-ink-path-journal-design.md`. Throwaway code, kept because the measurements in it are the look.

- `path.js`, `journal.js` (with `walks.js`), `walk.js`: Path, the Journal and one opened walk, painted with the brush in `../emaki`. Sheets are 1000 x 2173 and 1000 x 5700, with the engine's page size and edge shading changed as in `docs/app-store/storyboard/make.sh`.
- `live.js`: everything that moves.
- `Pages.swift.txt`: the Journal as one long painting seen through pages, on the app's own brush. It ran on an iPhone SE. It needs `EmakiCanvas.top`, added to every `y` that is given to the noise.

All walks in here are made up.
