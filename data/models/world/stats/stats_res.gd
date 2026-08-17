class_name StatsResource
extends Resource
## The attributes of a game actor.

#region Properties
## Override name for the actor
@export var override_name: String = ""
## Expertise of the actor
@export var expertise: String = ""

@export_category("Init")
## Strategy type of the actor
@export_enum("Tank", "Flank", "Physical", "Distance", "Support") var strategy: int
## Current level of the actor (authored template; hero combat level comes from ProgressService)
@export var level: int = 1
## XP granted to each player hero when this enemy is defeated in a won fight. Heroes ignore this.
@export var xp_reward: int = 0
## Path to the actor's sprite
@export_file("*.png") var sprite: String = "res://assets/textures/actor/"

#region Base Stats
@export_category("Base")
## Movement range (tiles). Used for jump-height calculation and legacy exploration range.
@export var movement: int = 3
## Jump height, calculated as half of movement
@export var jump: float = movement / 2.0
## Maximum health of the actor
@export var max_health: int = 5
## Maximum Movement Points per turn. Cost: 1 MP per tile stepped.
@export var mp_max: int = 6
## Maximum Action Points per turn. Cost: spell.ap_cost AP per cast.
@export var ap_max: int = 15
## Spells available to this class. Listed in the order shown on the hotbar.
@export var spells: Array[SpellResource] = []
#endregion

#region Loot (mobs)
@export_category("Loot")
## Items this enemy can drop on defeat. Each entry rolls independently against
## the matching [member loot_chances] percentage. Empty = no drops.
## Heroes ignore this table.
@export var loot_items: Array[ItemResource] = []
## Drop chance per [member loot_items] entry, 0–100. Independent rolls (not weighted).
## Must stay the same length as [member loot_items]; extras on either side are ignored.
@export var loot_chances: Array[float] = []
#endregion

#region Offensive Stats
@export_category("Offensive")
## How far you can project your basic attack.
@export var attack_range: int = 1
## Attack power of the actor
@export var attack_power: int = 1
#endregion


#region Methods
## Calculates and sets the jump height based on movement
func set_jump() -> void:
	jump = floor(movement / 2.0)


## Display name used in HUD / battle results (override_name, else expertise).
func get_display_name() -> String:
	var n: String = override_name.strip_edges()
	if n != "":
		return n
	n = expertise.strip_edges()
	if n != "":
		return n
	return "Unknown"


## Rolls this enemy's loot table. Each [member loot_items] entry is an independent
## [member loot_chances] percent chance (0 = never, 100 = always). Returns the items
## that dropped; an empty table yields an empty array.
func roll_loot(rng: RandomNumberGenerator = null) -> Array[ItemResource]:
	var gen: RandomNumberGenerator = rng
	if gen == null:
		gen = RandomNumberGenerator.new()
		gen.randomize()
	var result: Array[ItemResource] = []
	var n: int = mini(loot_items.size(), loot_chances.size())
	for i: int in n:
		var item: ItemResource = loot_items[i]
		if item == null:
			continue
		var chance: float = clampf(loot_chances[i], 0.0, 100.0)
		if gen.randf() * 100.0 < chance:
			result.append(item)
	return result
#endregion
