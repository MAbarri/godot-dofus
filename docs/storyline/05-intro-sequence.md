# Opening sequence — ship to port

Before the player can walk `0_0`, **Start Game** plays a short illustrated conversation, then drops them on the dock.

## Layout

Not the existing NPC dialogue box (that sits above the HUD). This is a full-screen **intro scene**:

- **Landscape:** image on the left, speaker + line + Continue on the right.
- **Portrait:** image on top, conversation underneath (same Continue). The game already flips HUD by orientation; this screen should too.

Each Continue advances **one beat**: new line, and optionally a new image. Last Continue closes the intro, hides this UI, loads exploration `0_0`, and Rhovan can move.

HUD, compass, minimap stay off until the map is live.

## Beats

Art is `prelude-1` through `prelude-7`. Narration has no speaker. The joke of Act 1 is the silence *after* this noise.

1. World map. Narration: the Twin Crown prospered under the king; Rhovan led the conquest across the seas.
2. Battlefield toast at dusk. Narration: the prince as living legend, who fought in the mud with his men.
3. The fleet at sunset. Narration: four years against the Bronze Shield; the war-band turns for home to celebrate.
4. Deck celebration. King Guard toasts the Twin Crown and the prince who brought them home.
5. Close on the men. King Guard: the king will have emptied the cellars; a feast is waiting.
6. Ship at dusk. King Archer: horns, the capital on its feet. Rhovan: he has waited years to hear his father’s voice.
7. The capital on the river. King Soldier: harbor lights, they expect a crowd. Rhovan: “Where is everyone?”
8. Cut to playable `0_0`.

Speakers can be unnamed war-band (“King Guard”, “King Archer”) plus Rhovan. Named companions stay out.

## Data

Author as JSON (same idea as map NPC dialogue), e.g. `data/models/world/story/intro_ship.json`:

```json
{
  "beats": [
    {
      "speaker": "King Guard",
      "text": "To the Twin Crown — and to the prince who brought us home.",
      "image": "res://assets/textures/ui/story/intro_ship_toast.png"
    }
  ]
}
```

Missing images can fall back to a portrait crop of Rhovan / a soldier sprite until scene art exists.

## After the last beat

`main.gd` loads `0_0` the same way **Load Exploration** does today. The intro is the new Start Game path; the debug map-selector buttons can stay for development.

Skip (hold / a small Skip control) is worth having for replays. First play should not auto-skip.
