class_name SpellResource
extends Resource
## Data definition for a single spell/ability that a pawn can cast.
##
## Spells are the only way a pawn performs offensive, healing, or shielding
## actions in combat.  Each class carries a list of [SpellResource]s
## (assigned via [member StatsResource.spells]).  At runtime, the dynamic
## spell hotbar builds one button per spell and routes the cast through the
## generic spell-cast stage machine.

## Who the spell is allowed to target.
enum TargetType {
	ENEMIES_ONLY,    ## Only tiles occupied by enemy pawns
	SELF_ONLY,       ## Only the caster's own tile (range checks bypassed)
	SELF_AND_TEAM,   ## Caster and allied pawns
	EVERYONE,        ## Any occupied tile regardless of faction
}

## What the spell does when it lands.
enum EffectType {
	DAMAGE,  ## Deals damage (optionally steals HP)
	HEAL,    ## Restores health to the target
	SHIELD,  ## Adds a damage-absorbing shield to the target
}

enum VfxDelivery {
	INSTANT,
	PROJECTILE,
}

## Display name shown on the hotbar button
@export var spell_name: String = "Unnamed Spell"
## Icon shown on the hotbar button  (res:// path to a .png)
@export_file("*.png") var icon: String = ""
## Action-Point cost to cast this spell
@export_range(1, 99) var ap_cost: int = 7
## Minimum tile distance (BFS hops) to a valid target.
## 0 means the caster's own tile is a valid target.
@export_range(0, 20) var min_range: int = 1
## Maximum tile distance (BFS hops) to a valid target
@export_range(1, 20) var max_range: int = 1
## Whether this spell requires an unobstructed line of sight.
## Currently stubbed (always passes) -- reserved for a future LOS system.
@export var requires_line_of_sight: bool = false
## Who this spell can be cast on
@export var target_type: TargetType = TargetType.ENEMIES_ONLY
## What this spell does on impact
@export var effect_type: EffectType = EffectType.DAMAGE

# --- Damage effect fields (used when effect_type == DAMAGE) ---
## Base damage dealt to the target
@export_range(0, 999) var damage: int = 0
## How much HP the caster recovers equal to (or capped at) this amount per hit.
## 0 = no lifesteal.  Independent of [member damage] so it can be tuned separately.
@export_range(0, 999) var life_steal_amount: int = 0

# --- Heal effect fields (used when effect_type == HEAL) ---
## How much HP the spell restores on the target
@export_range(0, 999) var heal_amount: int = 0

# --- Shield effect fields (used when effect_type == SHIELD) ---
## How many shield points are added to the target.
## Shield absorbs incoming damage before health is reduced.
## Stacks additively; does not decay over time.
@export_range(0, 999) var shield_amount: int = 0

## Maximum number of times this spell can be cast in a single turn.
## Defaults to 1.  The cast counter is reset at the start of each turn
## alongside AP and MP.
@export_range(1, 10) var max_casts_per_turn: int = 1

@export var vfx_delivery: VfxDelivery = VfxDelivery.INSTANT
@export_file("*.png") var caster_vfx: String = ""
@export_file("*.png") var impact_vfx: String = ""
@export_file("*.png") var projectile_vfx: String = ""
@export_range(1.0, 40.0) var projectile_speed: float = 8.0


func has_vfx() -> bool:
	return not caster_vfx.is_empty() or not impact_vfx.is_empty() or not projectile_vfx.is_empty()
