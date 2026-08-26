extends Node
## A placeholder script that is meant to be replaced by your own level loader system

#region: --- Props ---
## The current instance of the TacticsLevel
var level_instance: TacticsLevel

## Shared party inventory service — loaded once at startup, held here so all
## subsystems can access it via [code]Main.inventory_service[/code] (or via the
## autoload alias once a save system exists).
var inventory_service: InventoryService = InventoryService.new()
var progress_service: ProgressService = ProgressService.new()
var hotbar_service: HotbarService = HotbarService.new()

## The current instance of the ExplorationLevel
var exploration_instance: ExplorationLevel
## The (x, y) coordinates of the currently loaded exploration map
var exploration_coords: Vector2i = Vector2i.ZERO

## Reference to the World node
@onready var world: Node3D = $World
@onready var start_story_btn: Button = $UI/MapSelector/Buttons/StartStory
@onready var demo_map: Button = $UI/MapSelector/Buttons/LoadMap0
## Reference to the exploration demo map button
@onready var demo_exploration_map: Button = $UI/MapSelector/Buttons/LoadExploration0
## Reference to the orientation-toggle debug button
@onready var toggle_orientation_btn: Button = $UI/MapSelector/Buttons/ToggleOrientation
@onready var skip_time_btn: Button = $UI/SkipTimeBtn
@onready var debug_orientation_btn: Button = $UI/DebugOrientationBtn
@onready var debug_lighting_btn: Button = $UI/DebugLightingBtn
@onready var day_night_cycle: DayNightCycle = $DayNightCycle
## Reference to the top-left map-coordinate label (exploration mode only)
@onready var map_coords_label: Label = $UI/MapCoordsLabel
## Reference to the center-screen victory/defeat feedback label
@onready var outcome_label: Label = $UI/OutcomeLabel
## Reference to the top-right compass widget (exploration mode only)
@onready var compass = $UI/Compass
@onready var minimap: ExplorationMinimap = $UI/Minimap
## Reference to the TacticsCamera node, used to wire the compass pivot
@onready var tactics_camera: TacticsCamera = $Camera/TacticsCamera
## Reference to the persistent TacticsControls HUD node
@onready var tactics_controls: TacticsControls = $TacticsControls
@onready var background_quad: MeshInstance3D = $BackgroundQuad
@onready var prelude: PreludePanel = $UI/PreludePanel
@onready var exploration_music: ExplorationMusic = $ExplorationMusic
#endregion

#region: --- Processing ---
## Called when the node enters the scene tree for the first time
func _ready() -> void:
	inventory_service.load_or_default()
	progress_service.load_or_default()
	hotbar_service.load_or_default()
	start_story_btn.grab_focus()
	compass.t_pivot = tactics_camera.t_pivot
	minimap.t_pivot = tactics_camera.t_pivot
	var hud: Control = tactics_controls.get_node_or_null("HUDBar") as Control
	if hud:
		hud.resized.connect(_reposition_debug_buttons)
	get_tree().root.size_changed.connect(_reposition_debug_buttons)
	get_tree().root.size_changed.connect(_scale_menu_ui)
	tactics_controls.visibility_changed.connect(_reposition_debug_buttons)
	debug_lighting_btn.pressed.connect(_on_debug_lighting_pressed)
	tactics_controls.surrender_requested.connect(_on_surrender_requested)
	tactics_controls.visible = false
	_set_debug_chrome_visible(not _is_handheld())
	call_deferred("_reposition_debug_buttons")
	call_deferred("_scale_menu_ui")

## Handles global debug shortcuts (F9 = toggle orientation)
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_toggle_orientation"):
		_toggle_orientation()
#endregion

#region: --- Signals ---
func _on_start_story_pressed() -> void:
	$UI/MapSelector.visible = false
	_set_parchment_background(false)
	tactics_controls.visible = false
	map_coords_label.visible = false
	compass.visible = false
	minimap.visible = false
	prelude.play()
	_set_debug_chrome_visible(false)


func _on_prelude_finished() -> void:
	load_exploration_map(Vector2i.ZERO)
	_set_debug_chrome_visible(not _is_handheld())


## Called when the Load Map 0 button is pressed
func _on_load_map_0_pressed() -> void:
	load_level("test") # Load the test level

## Called when the Explore Map 0 button is pressed
func _on_load_exploration_0_pressed() -> void:
	load_exploration_map(Vector2i.ZERO) # Load exploration map (0, 0), leader appears on its "spawn_default" tile

## Called when the "Combat Test (0,0)" button is pressed.[br]
## TEMPORARY debug entry point for Phase 2 manual verification (see
## docs/features/phase-2-combat-unification.md) -- there is no party/save system yet, so
## this uses the same hardcoded placeholder player roster real mob encounters also use
## (see [method _default_test_player_roster]), plus a fixed test enemy roster.
func _on_load_combat_test_0_pressed() -> void:
	var placeholder_enemy_roster: Array[StatsResource] = [
		load("res://data/models/world/stats/mob/skeleton.tres"),
		load("res://data/models/world/stats/mob/skeleton_cpn.tres"),
	]
	load_combat_map(Vector2i.ZERO, _default_test_player_roster(), placeholder_enemy_roster)

## Called when the current exploration map's leader walks onto a mob's tile.[br]
## There is no party/save system yet, so this uses a fixed placeholder player roster (see
## [method _default_test_player_roster]) -- the same one the "Combat Test" debug button
## uses. The enemy roster comes from the mob itself.
##
## @param roster: The mob's enemy-type ids (e.g. ["skeleton", "skeleton_mage"])
func _on_exploration_mob_encountered(roster: Array) -> void:
	var enemy_roster: Array[StatsResource] = []
	for enemy_id: String in roster:
		var path: String = "res://data/models/world/stats/mob/%s.tres" % enemy_id
		if ResourceLoader.exists(path):
			enemy_roster.append(load(path))
		else:
			push_error("main: unknown enemy type id '%s' in mob roster" % enemy_id)
	
	load_combat_map(exploration_coords, _default_test_player_roster(), enemy_roster)

## Called when the current exploration map requests a transition to a neighboring map
##
## @param map_delta: The (x, y) offset of the neighboring map to load
## @param entry_direction: The edge of the new map the leader should appear on
## @param edge_fraction: Normalised 0..1 fraction of where along the shared edge the
##   crossing happened; passed straight through to the new map for tile matching
func _on_exploration_transition_requested(map_delta: Vector2i, entry_direction: String, edge_fraction: float) -> void:
	load_exploration_map(exploration_coords + map_delta, entry_direction, edge_fraction)

## Called once a [CombatLevel] detects one side has no living pawns left.[br]
## Win -> shows a brief "Victory!" message, then returns to the same exploration map the
## player left (generic "spawn_default" placement, not the exact spot they left from --
## see docs/features/phase-3-mobs-and-encounters.md).[br]
## Lose -> shows a brief "Defeat..." message, then reloads the exploration map at (0, 0).[br]
## The mob that triggered this fight is NOT removed/marked-defeated either way -- walking
## into it again will start another fight. This is a deliberate, temporary simplification.
##
## @param player_won: Whether the player's team was the one left standing
func _on_combat_ended(player_won: bool) -> void:
	var summary: Dictionary = {}
	if level_instance is CombatLevel:
		summary = (level_instance as CombatLevel).collect_battle_results(player_won, inventory_service, progress_service)
	tactics_controls.open_battle_results(summary)
	await tactics_controls.battle_results_closed
	if player_won:
		load_exploration_map(exploration_coords)
	else:
		load_exploration_map(Vector2i.ZERO)


func _on_surrender_requested() -> void:
	if level_instance is CombatLevel:
		(level_instance as CombatLevel).surrender()
#endregion

#region: --- Methods ---
## Unloads the current level instance
func unload_level() -> void:
	if is_instance_valid(level_instance):
		level_instance.queue_free()
	level_instance = null
	day_night_cycle.frozen = false

## Loads the current level instance -- clears existing level in the process
##
## @param level_name: The name of the level to load
func load_level(level_name: String) -> void:
	unload_exploration() # Levels & exploration maps are mutually exclusive
	unload_level() # Unload the current level
	var level_path: String = "res://assets/maps/level/%s_level.tscn" % level_name # Construct the level path
	world.add_child(level_instance) # Add the new level to the World node
	$UI/MapSelector.visible = false
	_set_parchment_background(false)
	tactics_controls.visible = true
	exploration_music.stop()

## Loads a procedurally-generated combat map at the given coordinates, using the same
## terrain JSON as exploration (see [ExplorationMapLayouts]) and the map's
## [code]combat_spawns[/code] tile assignments (see [CombatSpawnService]).[br]
## Does nothing (and logs a debug message) if no map file exists at those coordinates.
##
## @param coords: The (x, y) coordinates of the map to fight on
## @param player_roster: The player team's units for this fight
## @param enemy_roster: The enemy team's units for this fight
func load_combat_map(coords: Vector2i, player_roster: Array[StatsResource], enemy_roster: Array[StatsResource]) -> void:
	var map_path: String = "%s%d_%d.json" % [ExplorationMapLayouts.MAPS_DIR, coords.x, coords.y]
	if not FileAccess.file_exists(map_path):
		DebugLog.debug_nospam("combat_missing_map", map_path) # No map at these coordinates -- ignore
		return
	
	unload_exploration() # Levels & exploration maps are mutually exclusive
	unload_level() # Unload the current level
	var template_path: String = "res://assets/maps/level/combat_level_template.tscn"
	var instance: CombatLevel = load(template_path).instantiate() # Load and instantiate the combat template
	instance.get_node("TacticsArena").map_coords = coords # Which map's terrain/spawns to use (set before entering the tree)
	instance.player_roster = player_roster
	instance.enemy_roster = enemy_roster
	instance.combat_ended.connect(_on_combat_ended) # Listen for the fight's outcome
	level_instance = instance
	world.add_child(level_instance) # Add the new level to the World node
	$UI/MapSelector.visible = false # Hide the map selector UI
	_set_parchment_background(false)
	tactics_controls.curr_pawn = null
	tactics_controls.set_hud_mode(false)
	tactics_controls.visible = true
	compass.visible = true
	_layout_header_ui()
	day_night_cycle.frozen = true
	exploration_music.stop()

## Unloads the current exploration map instance
func unload_exploration() -> void:
	if is_instance_valid(exploration_instance): # Check if the exploration instance is valid
		exploration_instance.queue_free() # Free the current exploration instance
	exploration_instance = null # Reset the exploration instance variable
	map_coords_label.visible = false
	compass.visible = false
	minimap.visible = false
	_set_parchment_background($UI/MapSelector.visible)

## Loads the exploration map at the given coordinates -- clears existing level/exploration map in the process.[br]
## Does nothing (and logs a debug message) if no map file exists at those coordinates.[br][br]
## Called two ways:[br]
## - Directly (e.g. from a menu button), with no [param entry_direction] -- the leader appears on
##   the map's "spawn_default" tile.[br]
## - From a border transition, with an [param entry_direction] and [param edge_fraction] -- the
##   leader appears on the best-matching tile along that edge (fraction-based, map-size independent).
##
## @param coords: The (x, y) coordinates of the map to load
## @param entry_direction: Which edge of the new map the leader is entering from (empty = use spawn_default)
## @param edge_fraction: Normalised 0..1 fraction of where along the shared edge the crossing happened
func load_exploration_map(coords: Vector2i, entry_direction: String = "", edge_fraction: float = 0.5) -> void:
	var map_path: String = "%s%d_%d.json" % [ExplorationMapLayouts.MAPS_DIR, coords.x, coords.y]
	if not FileAccess.file_exists(map_path):
		DebugLog.debug_nospam("exploration_missing_map", map_path) # No map at these coordinates -- ignore the transition
		return
	
	unload_level() # Levels & exploration maps are mutually exclusive
	unload_exploration() # Unload the current exploration map
	exploration_coords = coords
	var template_path: String = "res://assets/maps/exploration/exploration_level_template.tscn"
	exploration_instance = load(template_path).instantiate()
	exploration_instance.get_node("TacticsArena").map_coords = coords
	exploration_instance.initial_entry_direction = entry_direction # Tell it which edge to enter from (if any)
	exploration_instance.initial_edge_fraction = edge_fraction
	exploration_instance.hud = tactics_controls # Wire HUD so UI clicks don't reach the 3D map
	exploration_instance.transition_requested.connect(_on_exploration_transition_requested) # Listen for further transitions
	exploration_instance.mob_encountered.connect(_on_exploration_mob_encountered) # Listen for mob encounters
	world.add_child(exploration_instance) # Add the new map to the World node
	$UI/MapSelector.visible = false # Hide the map selector UI
	map_coords_label.text = "Map  (%d, %d)" % [coords.x, coords.y]
	map_coords_label.visible = true
	compass.visible = true
	minimap.visible = true
	minimap.refresh(coords)
	tactics_controls.set_hud_mode(true)
	tactics_controls.visible = true
	_set_parchment_background(false)
	day_night_cycle.frozen = false
	exploration_music.start()


## Returns the player team used everywhere combat can be triggered.[br]
## Reads from [code]data/models/world/stats/player_roster.json[/code] if it exists
## (editable in the browser Characters Editor).  Falls back to the 3-hero default
## (Archer / Chemist / Cleric) if the file is absent or unreadable.[br]
## [returns] Ordered list of StatsResource for the player team
func _default_test_player_roster() -> Array[StatsResource]:
	const ROSTER_PATH: String = "res://data/models/world/stats/player_roster.json"
	const FALLBACK: Array[String] = ["archer", "chemist", "cleric"]

	var ids: Array[String] = []

	if FileAccess.file_exists(ROSTER_PATH):
		var file: FileAccess = FileAccess.open(ROSTER_PATH, FileAccess.READ)
		if file:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			file.close()
			if parsed is Dictionary and parsed.has("heroes") and parsed["heroes"] is Array:
				for id: Variant in parsed["heroes"]:
					if id is String:
						ids.append(id)

	if ids.is_empty():
		ids.assign(FALLBACK)

	var roster: Array[StatsResource] = []
	for id: String in ids:
		var path: String = "res://data/models/world/stats/hero/%s.tres" % id
		if ResourceLoader.exists(path):
			roster.append(load(path))
		else:
			push_warning("main: player_roster.json references unknown hero '%s' — skipping" % id)

	if roster.is_empty():
		push_error("main: player roster is empty after loading — check player_roster.json")

	return roster


func _set_parchment_background(enabled: bool) -> void:
	if background_quad:
		background_quad.visible = enabled


func _on_toggle_orientation_pressed() -> void:
	_toggle_orientation()


func _on_skip_time_pressed() -> void:
	day_night_cycle.skip_forward()


func _on_debug_lighting_pressed() -> void:
	tactics_controls.toggle_lighting_tuner()


func _is_handheld() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("ios") or OS.has_feature("android")


func _set_debug_chrome_visible(show: bool) -> void:
	debug_orientation_btn.visible = show
	skip_time_btn.visible = show
	debug_lighting_btn.visible = show


func _reposition_debug_buttons() -> void:
	var hud_h: float = 0.0
	if tactics_controls.visible:
		var hud: Control = tactics_controls.get_node_or_null("HUDBar") as Control
		if hud:
			hud_h = hud.size.y
	const GAP := 8.0
	const BTN_H := 32.0
	const STACK := 4.0
	debug_orientation_btn.offset_bottom = -(hud_h + GAP)
	debug_orientation_btn.offset_top = debug_orientation_btn.offset_bottom - BTN_H
	skip_time_btn.offset_bottom = debug_orientation_btn.offset_top - STACK
	skip_time_btn.offset_top = skip_time_btn.offset_bottom - BTN_H
	debug_lighting_btn.offset_bottom = skip_time_btn.offset_top - STACK
	debug_lighting_btn.offset_top = debug_lighting_btn.offset_bottom - BTN_H


func _scale_menu_ui() -> void:
	var buttons: Node = $UI/MapSelector/Buttons
	if buttons is VBoxContainer:
		(buttons as VBoxContainer).add_theme_constant_override("separation", TacticsControls.ui_font(10))
	for child: Node in buttons.get_children():
		if child is Button:
			var btn: Button = child
			btn.add_theme_font_size_override("font_size", TacticsControls.ui_font(18))
			btn.custom_minimum_size = TacticsControls.ui_size(Vector2(280, 52))
			btn.add_theme_constant_override("icon_max_width", TacticsControls.ui_font(40))
	outcome_label.add_theme_font_size_override("font_size", TacticsControls.ui_font(56))
	_layout_header_ui()


func _layout_header_ui() -> void:
	var portrait: bool = TacticsControls.is_portrait_layout()
	var pad: float = TacticsControls.header_edge_pad()
	var gap: float = 14.0 if portrait else 8.0
	var compass_size: float = TacticsControls.header_compass_size()
	var minimap_size: float = 168.0 if portrait else 120.0
	var coords_h: float = 44.0 if portrait else 28.0
	var coords_w: float = 280.0 if portrait else 208.0
	map_coords_label.offset_left = pad
	map_coords_label.offset_top = pad
	map_coords_label.offset_right = pad + coords_w
	map_coords_label.offset_bottom = pad + coords_h
	map_coords_label.add_theme_font_size_override("font_size", 26 if portrait else 18)
	compass.offset_top = pad
	compass.offset_bottom = pad + compass_size
	compass.offset_right = -pad
	compass.offset_left = -pad - compass_size
	compass.apply_size(compass_size)
	minimap.offset_top = pad
	minimap.offset_bottom = pad + minimap_size
	minimap.offset_right = compass.offset_left - gap
	minimap.offset_left = minimap.offset_right - minimap_size
	minimap.apply_size(minimap_size)


## Swaps the window width and height, simulating a device rotation.[br]
## Works at any time -- during menus, exploration, or combat -- and causes all
## anchored UI to reflow immediately via the canvas_items stretch mode.[br]
## Bound to Ctrl+O (see [code]debug_toggle_orientation[/code] input action) and also
## exposed as a persistent "⟳ Orientation" button pinned to the bottom-left corner of
## the screen at all times (menu, exploration, and combat).
func _toggle_orientation() -> void:
	var win: Window = get_window()
	var sz: Vector2i = win.size
	win.size = Vector2i(sz.y, sz.x)


## Briefly shows a centered message (e.g. "Victory!"/"Defeat...") over the game, then
## hides it again. Awaited by callers that want to show it before transitioning maps.
## [param text: The message to display
func _show_outcome_message(text: String) -> void:
	outcome_label.text = text
	outcome_label.visible = true
	await get_tree().create_timer(1.5).timeout
	outcome_label.visible = false
#endregion
