# Progression — Act 1

## Player flow

1. **Start Game** → ship intro (image + conversation, Continue). See [05-intro-sequence.md](05-intro-sequence.md).
2. Intro ends → exploration `0_0` (port). Rhovan walks. War-band is the later palace roster, not extra wanderers on the dock.
3. Talk. Walk east through the gates toward `1_0`.
4. Cross `1_0` (center). More silence. No combat required.
5. Enter `2_0` (palace). Talk to the General (NPC). Dialogue finishes → palace combat starts on this map.
6. Prologue fight (see below). Fair defeat after the allegiance flip.
7. Act 1 ends. Load graveyard map `-2_0` next to the `grave-border` decoration. Rhovan is level 1. A waking cutscene plays, then Act 2 exploration starts. Do **not** send the player back to `0_0` as a normal combat loss.

## Palace combat (scripted)

**Player (8):** Rhovan, 3 King Soldiers, 2 King Guards, 2 King Archers.

**General (8):** General, 2 King Guards, 2 King Soldiers, 2 King Archers, 1 King Priest.

Rhovan enters this fight at **level 45**. After the loss he is reset to **level 1**.
The General's team rolls **40–50** from `2_0.json` `level_min`/`level_max`
(character-editor kits stay level 1; combat scales a duplicate). The war-band
is scaled to **level 40**.

(Original enemy list was 10. Trimmed to the 8-spawn cap.)

### Turns 1–3

Normal tactics. The player is allowed to kill. This is the last time the war-band feels like *his*.

### Turn 4 — Domi Reversi

A prelude-style cutscene plays (`palace_reversi.json`, art `domi-reversi-1`–`4`). The General ends the game, names the dead king, and casts **Domi Reversi**. Rhovan sees his own men turn. Then surviving player pawns except Rhovan change allegiance and attack him.

This is a **story effect**, not a normal single-target cast:

- Combat freezes for the conversation.
- After it, living player pawns except Rhovan are treated as enemies (same parent as the General’s side).
- Combat **continues**. Rhovan must lose fairly (HP to 0). The fight is not cut while he is still alive.

Do not make this a hidden skill-check. The player should feel the floor drop, not wonder if they misclicked.

### Defeat

Battle-results can show the loss. Then graveyard `-2_0`, spawn beside `grave-border`, waking cutscene (`graveyard_wake.json`, art `graveyard-1`–`3`), Act 2. Act 1 complete.

## Engine status

Implemented: Act 1 war-band roster on `2_0`, round-4 cutscene + mass flip, fair-loss routing to `-2_0`, Rhovan 45 → 1, waking cutscene.

Not implemented yet:

- Companion recruitment (Lysara / Varek / Brug)

Story is canon. Recruitment is the next gap.
