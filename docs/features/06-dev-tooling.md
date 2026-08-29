# 06 — Dev Tooling

## What this covers
The browser-based admin toolset: the admin hub, map editor, and spell editor.
How to run them, how they interact with the Godot project, and the serve.json
routing setup.

---

## Running the tools

```bash
cd tools/
serve          # starts at localhost:3000
```

Requires `serve` installed globally (`npm install -g serve`). Must use
**Chrome or Edge** for the Spell Editor (File System Access API requirement).

`localhost:3000` redirects to the admin hub automatically.

---

## serve.json routing

`tools/serve.json`:
```json
{
  "rewrites": [
    { "source": "/",            "destination": "/admin/index.html" },
    { "source": "/spell-editor","destination": "/spell-editor/index.html" },
    { "source": "/map-editor",  "destination": "/map-editor/index.html" },
    { "source": "/admin",       "destination": "/admin/index.html" }
  ],
  "headers": [{ "source": "**/*", "headers": [{ "key": "Cache-Control", "value": "no-cache" }] }]
}
```

**Important**: `serve`'s rewrite rules serve content **at the source URL
without redirecting** (i.e., the browser stays at `/spell-editor`, not
`/spell-editor/`). This means all CSS/JS references in each `index.html`
must use **absolute paths** (`/spell-editor/style.css`, not `style.css`),
otherwise the browser resolves them from `/` (root) and gets 404s. All three
tools' `index.html` files use absolute paths for their assets.

---

## Admin hub (`tools/admin/index.html`)

Landing page with five cards:
- **🗺 Maps Editor** → `/map-editor/index.html`
- **🧊 3D Maps Editor** → `/map-editor-3d/index.html` (see `16-map-editor-3d.md`)
- **✨ Spells Editor** → `/spell-editor/index.html`
- **🧙 Characters Editor** → `/character-editor/index.html` (see `07-character-editor.md`)
- **🗡️ Items Editor** → `/item-editor/index.html`

All editors share the project-root `FileSystemDirectoryHandle` from
`tools/shared/fs-store.js` (see "Shared project-root handle" below).

---

## Map Editor (`tools/map-editor/`)

### Purpose
Design exploration maps: paint terrain, place mobs, assign combat spawn tiles,
and paint decorations — all in one browser tool. Exports a JSON file you drop
into `data/models/world/exploration/maps/`.

### Key files
```
tools/map-editor/
  index.html               — UI (header, grid, sidebar panels)
  style.css                — styles
  app.js                   — all logic (state machine, JSON import/export, paint tools)
  decoration_models.json   — manifest of all 351 paintable decorations
  enemy_types.json         — manifest of all enemy types for mob rosters
  icons/                   — decoration preview icons
```

### JSON fetch paths
`app.js` fetches manifests at startup:
```js
fetch("/map-editor/enemy_types.json")
fetch("/map-editor/decoration_models.json")
```
These are absolute paths (required because `serve`'s rewrite serves the page
at `/map-editor` without trailing slash, so relative paths resolve from root).

### Decoration icon paths
Icon paths in `decoration_models.json` are relative (e.g.
`"icons/decorations/floor.png"`). `app.js` prefixes `/map-editor/` when
building `<img src>` and CSS `background-image` values:
```js
btn.innerHTML = `<img src="/map-editor/${model.icon}" ...>`;
```

Header **Lv min** / **Lv max** (next to X/Y) write `level_min` / `level_max`
into the map JSON. Enemies on that map roll a combat level in the range;
default is `1`/`1`.

### Save workflow
Click **Export JSON** → browser downloads the file. Drop it into
`data/models/world/exploration/maps/` in the Godot project. No hot-reload —
restart the game scene to pick up changes.

---

## Spell Editor (`tools/spell-editor/`)

### Purpose
Create, edit, and manage `SpellResource` `.tres` files directly on disk using
the File System Access API. No download/drag workflow — writes go straight to
the Godot project.

### Key files
```
tools/spell-editor/
  index.html               — two-panel UI (sidebar list + edit form)
  style.css                — dark-themed styles (matches admin aesthetic)
  app.js                   — all logic (FS API, .tres parser/serializer, form)
```

### How to use

1. Open `localhost:3000/spell-editor` in Chrome or Edge
2. Click **📂 Open Spells Folder** — grant access to `data/models/world/spells/`
3. All `*.tres` files load into the sidebar automatically
4. Click a spell card to open its edit form
5. Edit any field — **💾 Save to Disk** writes the `.tres` file directly
6. **＋ New Spell** creates a blank spell; on save, a new `.tres` file is created
7. **🗑 Remove from List** — soft-deletes from session only; file is untouched

### .tres parser
`parseTres(text)` reads `[resource]` key=value lines for the fixed
`SpellResource` schema. String values are unquoted; booleans → native JS
booleans; numbers → JS numbers.

### .tres serializer
`serializeTres(spell)` generates valid Godot `.tres` text matching the
exact template used for all 21 existing spell files:

```
[gd_resource type="Resource" script_class="SpellResource" load_steps=2 format=3]

[ext_resource type="Script" uid="uid://cp26xmvmk3vuh"
  path="res://data/models/world/spells/spell_res.gd" id="1_spell"]

[resource]
script = ExtResource("1_spell")
spell_name = "Shot"
icon = ""
ap_cost = 7
...
```

The `uid://cp26xmvmk3vuh` UID is the Godot-assigned UID of `spell_res.gd`
(from its `.uid` sidecar file). It is hardcoded in `app.js` as
`SPELL_SCRIPT_UID`. If `spell_res.gd` is ever deleted and recreated, this UID
will change and must be updated in `app.js`.

### Icon workflow
The spell editor provides an icon file picker (`accept="image/png"`) that:
1. Creates a local blob URL for a **preview only** — not written to disk
2. Auto-fills the `res://` path field as
   `res://assets/textures/ui/icons/spells/<filename>`

You must manually copy the PNG file into
`assets/textures/ui/icons/spells/` in the Godot project for it to actually
work in-game. Godot imports those PNGs normally (there is **no** `.gdignore`
in that folder — one was mistakenly added once and removed).

### Deletion behavior
"Remove from List" hides the spell from the current session but does NOT delete
the file. This is intentional — real deletion will be wired to a backend API
in a future iteration. Reload the page to restore the spell from disk.

### Browser requirement
The File System Access API (`showDirectoryPicker()`) is only available in
Chrome and Edge. Safari and Firefox do not support it. A warning banner
is shown if the browser doesn't support it.

---

## Spell icon storage convention

Icons go in: `assets/textures/ui/icons/spells/`
Godot `res://` path: `res://assets/textures/ui/icons/spells/<filename>.png`

No `.gdignore` in that folder — Godot imports the PNGs normally.
`SpellResource.icon` holds the full `res://` path string (same convention
as `StatsResource.sprite`).

---

## Regenerating decoration_models.json

If new decoration models are added to either pack, regenerate the manifest
with the Python script that was originally used (not committed — recreate
from the pattern: enumerate `.glb` files in each asset folder, assign category
based on filename prefix, write JSON with `id`, `label`, `category`, `pack`,
`icon` fields). Then restart the `serve` server to pick up the new manifest.

---

## Updates — session 2

### Shared project-root handle (`tools/shared/fs-store.js`)

All three browser tools now share a single `FileSystemDirectoryHandle` stored
in IndexedDB. Key exports:

- **`getOrPickReadyDir(subPath)`** — call this from a button click handler.
  Tries to silently reuse the stored root handle + re-confirm permission; falls
  back to `showDirectoryPicker()` only when no handle is stored or the stored
  one is stale. If the picked folder does not contain `subPath`, clears the
  stored handle and throws a descriptive error ("Wrong folder selected —
  please pick the top-level project folder…").
- **`resPathToBlobUrl(resPath)`** — converts any `res://` path to a `blob:`
  URL by reading the file through the stored root handle. Returns `null` on
  any error. Used in both editors to preview spell icons and character sprites
  without a server.

**First use:** click "Load Spells" / "Load Characters" → pick the repo root
(the folder containing `data/`, `tools/`, `assets/`, `project.godot`). All
tools share that stored handle — pick once, works everywhere.

### Spell editor updates

- Button renamed **"📂 Load Spells"** (was "Open Spells Folder").
- Auto-navigates to `data/models/world/spells/` via the shared handle.
- "↩ Change Folder…" button clears the stored handle.
- Spell icon previews (from `SpellResource.icon` `res://` paths) now display
  in both the sidebar cards and the form preview box via `resPathToBlobUrl`.
- Fixed a pre-existing `replaceChild` DOM crash that was triggered the first
  time any spell had a non-empty icon (node was never in the DOM before swap).

### Character editor (`tools/character-editor/`)

New tool — full details in `docs/features/07-character-editor.md`.
- Auto-loads via shared fs-store handle.
- Character sprite previews render from `res://` paths via `resPathToBlobUrl`.
- Spell slot widget shows spell icons inline.

### serve.json routing

Added `/character-editor` rewrite entry alongside existing map/spell entries.
Current full routing list (see `tools/serve.json`): `/` → admin hub,
`/spell-editor`, `/map-editor`, `/map-editor-3d`, `/character-editor`,
`/item-editor`.

---

## Updates — session 3

### Map editor additions (`tools/map-editor/`)

- **`npc-look-picker.js`** — shared NPC sprite picker widget (also imported
  by the 3D editor). Backed by `tools/map-editor/npc_sprites.json`.
- **`light-presets.js`** — shared night-lantern light presets
  (`LIGHT_PRESETS`, `LIGHT_LIFT_STEP`, `clampLightLift`, `makeLightEntry`)
  for authoring map `lights[]` entries consumed by the day/night cycle.
- **`rotate-map.js`** — shared map rotation helpers (`isSquareMap`,
  `rotateMap`), used by both editors.

### 3D Map Editor (`tools/map-editor-3d/`)

New Three.js interactive editor — full details in
`docs/features/16-map-editor-3d.md`. Imports the shared modules above from
`/map-editor/*`; do not move those files without updating imports in both
editors.
