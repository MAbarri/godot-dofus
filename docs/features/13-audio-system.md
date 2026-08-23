# 13 — Audio System

## What this covers
Runtime audio: exploration music playlist with crossfading, the global SFX
player (UI clicks + footsteps), and how buses are resolved. There is **no**
audio manager resource/service — both players are plain nodes under `Main`.

---

## Key files

```
data/modules/audio/exploration_music.gd      — ExplorationMusic node (music playlist)
data/modules/audio/sfx_player.gd             — SfxPlayer node (static singleton, SFX pool)
assets/scene/main.tscn                       — ExplorationMusic + SfxPlayer nodes
assets/soundtracks/capital-{1,2,3}.mp3       — exploration playlist tracks
assets/soundtracks/road-to-capital.mp3       — prelude cutscene track (see 14-story-pipeline.md)
assets/sfx/ui/click{1..5}.ogg                — UI click set
assets/sfx/footsteps/footstep{00..09}.ogg    — footstep set
```

---

## Buses: soft references only

No `.tres` bus layout for Music/SFX ships with the project (the repo-root
`default_bus_layout.tres` exists but Music/SFX buses are not relied upon).
Both players resolve buses defensively:

```gdscript
player.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
```

So adding a `Music` / `SFX` bus in the Audio panel is optional — without one,
everything plays on Master.

---

## ExplorationMusic (`exploration_music.gd`)

Single `AudioStreamPlayer` cycling through a hardcoded 3-track MP3 playlist
(`capital-1/2/3.mp3`). Public API is just `start()` and `stop()`.

- **Track advance** — two paths: the `finished` signal (track ends naturally)
  and a `_process()` check that starts a crossfade when the playback position
  comes within `FADE_SEC` (1.5s) of the end.
- **Crossfade** — tweens `volume_db` to −80 dB over 1.5s, swaps stream, fades
  back in. A generation counter (`_fade_gen`) invalidates stale awaits so a
  rapid `stop()` during a fade can't resurrect playback.
- MP3 streams are forced to `loop = false` at load; looping is achieved by
  the advance logic instead.

### Lifecycle (wired in `data/main.gd`)
- `start()` when an exploration map finishes loading.
- `stop()` when leaving exploration (combat load, level unload, etc.).

The prelude cutscene does **not** use this player — it has its own
`AudioStreamPlayer` (`%Music`, looped `road-to-capital.mp3`) inside
`PreludePanel`.

---

## SfxPlayer (`sfx_player.gd`)

Static-singleton pattern (**not** an autoload — there are no autoloads in
this project):

```gdscript
static var instance: SfxPlayer   # set in _ready(), cleared in _exit_tree()

static func play_ui_click() -> void
static func play_footstep() -> void
```

- **8-player round-robin pool** of `AudioStreamPlayer`s on the SFX bus.
- **Random pitch jitter**: clicks ±2%, footsteps −6%..+6%; never repeats the
  same sample index twice in a row.
- **Footstep throttle**: at most one footstep per 280 ms
  (`STEP_GAP_MSEC`) regardless of call rate.

### Auto-hooking every button

In `_ready()` it connects to `get_tree().node_added` and walks the existing
tree once, attaching `play_ui_click` to every `BaseButton.pressed`. Buttons
are marked with meta `"sfx_click_hooked"` so they're never hooked twice.
Consequence: **any new BaseButton gets click sounds for free** — do not add
manual click-sound calls for regular buttons.

---

## Gotchas

- Missing files push an error (`push_error`) at load but don't crash — sets
  degrade gracefully.
- `ExplorationMusic.start()/stop()` are `await`-able (they await fades) but
  callers fire-and-forget them; ordering relies on `_active` flags rather
  than call sequencing.
