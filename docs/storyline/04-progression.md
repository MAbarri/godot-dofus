# Progression — Act 1

## Player flow

1. **Start Game** → ship intro (image + conversation, Continue). See [05-intro-sequence.md](05-intro-sequence.md).
2. Intro ends → exploration `0_0` (port). Rhovan walks. War-band is the later palace roster, not extra wanderers on the dock.
3. Talk. Walk east through the gates toward `1_0`.
4. Cross `1_0` (center). More silence. No combat required.
5. Enter `2_0` (palace). Talk to the General (NPC). Dialogue finishes → palace combat starts on this map.
6. Prologue fight (see below). Forced defeat.
7. Short after-fight line: the General orders Rhovan thrown in the graveyards.
8. Act 1 ends. Load graveyard map (Act 2). Do **not** send the player back to `0_0` as a normal combat loss.

## Palace combat (scripted)

**Player (8):** Rhovan, 3 King Soldiers, 2 King Guards, 2 King Archers.

**General (8):** General, 2 King Guards, 2 King Soldiers, 2 King Archers, 1 King Priest.

(Original enemy list was 10. Trimmed to the 8-spawn cap. One priest is enough to *show* Domi Reversi; two would be flavor if we later raise the cap.)

### Turns 1–3

Normal tactics. The player is allowed to kill. This is the last time the war-band feels like *his*.

### Turn 4 — Domi Reversi

The remaining King Priest casts **Domi Reversi** (“home reversed”): Rhovan’s still-living soldiers change allegiance mid-fight and attack him.

This spell does not exist in the current `DAMAGE / HEAL / SHIELD` system. It is a **story effect**:

- After the priest’s cast, surviving player pawns except Rhovan are treated as enemies (same parent as the General’s side).
- Then either Rhovan is overwhelmed, or the fight is cut to the defeat scene once the conversion plays.

Do not make this a hidden skill-check. The player should feel the floor drop, not wonder if they misclicked.

### Defeat

Battle-results can show the loss. Then the General’s order, then graveyard. Act 1 complete.

## Not implemented yet (engine)

- Mid-combat allegiance flip
- Turn-4 story trigger
- Defeat routing to a new map instead of `0_0`
- Act 1 roster (soldiers) vs Act 2 roster (named companions)
- NPC dialogue rewrite to match this beat sheet

Story is canon. Systems follow when we start Act 1 implementation.
