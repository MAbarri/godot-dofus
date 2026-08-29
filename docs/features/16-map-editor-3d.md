# 16 — 3D Map Editor (`tools/map-editor-3d/`)

## What this covers
The Three.js-based interactive 3D map editor — a companion/rewrite of the
original DOM/canvas `tools/map-editor/` that paints terrain, spawns, mobs,
NPCs, decorations, ramps and lights directly in a 3D viewport.

---

## Key files

```
tools/map-editor-3d/
  index.html               — page shell (viewport + sidebar panels)
  app.js                   — all editor logic (~1900 lines: state, tools, JSON import/export)
  scene.js                 — Three.js scene setup (OrbitControls, GLTFLoader, water meshes,
                             ramp surface posing)
tools/map-editor/decoration_packs.js   — shared decoration pack manifest (imported)
tools/map-editor/rotate-map.js         — shared isSquareMap()/rotateMap() helpers (imported)
tools/map-editor/npc-look-picker.js    — shared NPC sprite picker widget (imported)
tools/map-editor/light-presets.js      — shared light preset definitions (imported)
tools/shared/fs-store.js               — shared project-root directory handle
```

Served at `localhost:3000/map-editor-3d` (rewrite in `tools/serve.json`,
linked from the admin hub as **🧊 3D Maps Editor**). Imports shared helpers
from `/map-editor/*`, so both editors must stay reachable under `serve`.

---

## Capabilities

Same underlying map JSON as the 2D editor and the game (schema documented in
`data/models/world/exploration/map_layouts.gd` header):

- **Terrain painting** — height brush / gap tool on the 3D grid, with live
  mesh geometry matching `ProceduralTacticsArena.FLOOR_COLORS`.
- **Ramps** — place ramp cells (`row`, `col`, `dir` north/south/east/west,
  `from`/`to` heights); surfaces are posed in 3D via `scene.js`.
- **Combat spawn tiles** — combat mode dims terrain; click to assign up to
  8 numbered player-spawn and 8 enemy-spawn tiles per side.
- **Mobs** — each mob gets a roster of ≤8 enemy types picked from
  `enemy_types.json` (kept in sync by hand with
  `data/models/world/stats/mob/*.tres`).
- **NPCs** — place NPCs with name/info/dialogue/sprite using the shared NPC
  look picker (`npc-look-picker.js`), including `starts_combat` /
  `combat_roster` fields for dialogue-triggered fights.
- **Decorations** — grid-snapped props/floor overlays from
  `decoration_packs.js`; previews load through `resPathToBlobUrl`.
- **Lights** — night lantern entries using shared presets from
  `light-presets.js` (map JSON `lights[]`, consumed by the day/night cycle —
  see `12-day-night-cycle.md`).
- **Map rotation** — reuses `rotate-map.js` from the 2D editor.
- **Enemy level range** — header **Lv min** / **Lv max** (same fields as the
  2D editor) write `level_min` / `level_max` for combat scaling.

---

## Relationship to `tools/map-editor/`

Both editors produce the identical JSON schema. The 2D editor remains the
original tool (DOM grid + a Three.js preview pane via `preview3d.js`);
the 3D editor is an immersive rewrite where the viewport *is* the canvas.
Shared logic (decoration packs, rotation, NPC looks, light presets, fs-store)
lives in `/map-editor/*.js` and `/shared/fs-store.js` and must not be moved
without updating imports in both editors.

---

## Save workflow

Uses the shared `FileSystemDirectoryHandle` (see `06-dev-tooling.md`):
first use → pick the repo root folder; afterwards writes go straight into
`data/models/world/exploration/maps/{x}_{y}.json`. No hot-reload — restart
the game scene to see changes.
