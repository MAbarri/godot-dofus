class_name TacticsControls
extends Control
## Handles UI elements and player controls for the Tactics systems
## 
## Resource Interface: [TacticsControlsResource] -- Service: [TacticsControlsService]

signal battle_results_closed
signal npc_dialogue_finished(data: Dictionary)

#region: --- Props ---
## Resource containing control-related data and settings
@export var controls: TacticsControlsResource = load("res://data/models/view/control/tactics/control.tres")
## Resource containing camera-related data and settings
@export var t_cam: TacticsCameraResource = load("res://data/models/view/camera/tactics/camera.tres")
## Resource containing participant-related data and settings
@export var participant: TacticsParticipantResource = load("res://data/models/world/combat/participant/participant.tres")
## Resource containing arena-related data and settings
@export var arena: TacticsArenaResource = load("res://data/models/world/combat/arena/arena.tres")

## Currently selected pawn
var curr_pawn: TacticsPawn = null
## Service handling control logic
var serv: TacticsControlsService
## Last pawn whose spells were built into the spell grid (avoids per-frame rebuilds)
var _hotbar_pawn: TacticsPawn = null
## True while in exploration mode (HUD shows empty placeholder layout)
var _exploration_mode: bool = false
## Reference to the session-wide InventoryService (fetched from root Main at _ready)
var _inv_service: InventoryService = null
var _open_npc_data: Dictionary = {}

## Total spell grid slots — 8×2 landscape or 4×4 portrait, always 16
const SPELL_GRID_COLS_LANDSCAPE: int = 8
const SPELL_GRID_COLS_PORTRAIT: int  = 4
const SPELL_GRID_SLOTS: int = 16

## HUDBar height as a fraction of the viewport's shorter dimension (landscape)
const HUD_HEIGHT_LANDSCAPE: float = 148.0
## HUDBar height as a fraction of viewport height in portrait (1/5)
const HUD_HEIGHT_PORTRAIT_RATIO: float = 0.30

## Texture for Xbox controller layout
@onready var layout_xbox: Texture2D = load("res://assets/textures/ui/labels/controls-ui-xbox.png")
## Texture for PC controls layout
@onready var layout_pc: Texture2D = load("res://assets/textures/ui/labels/controls-ui.png")
## Node for capturing mouse clicks
@onready var input_capture: InputCapture = $InputCapture
## The 6×2 spell grid container
@onready var spell_hotbar: GridContainer = %GridContainer
## The CharacterInfo PanelContainer (drives stats_panel.gd)
@onready var stats_panel: Control = %CharacterInfo
#endregion

#region: --- Processing ---
func _ready() -> void:
	serv = TacticsControlsService.new(controls, t_cam, participant, arena, input_capture)
	serv.setup(self)

	# Connect static action buttons
	%Cancel.pressed.connect(_player_wants_to_cancel)
	%EndTurn.pressed.connect(_player_wants_to_end_turn)
	%Surrender.pressed.connect(_player_wants_to_surrender)
	%Inventory.pressed.connect(_player_wants_to_open_inventory)

	# Connect inventory panel signals
	%InventoryPanel.item_use_requested.connect(_player_wants_to_use_item)
	%InventoryPanel.equipment_changed.connect(_on_inventory_equipment_changed)
	%DialoguePanel.dialogue_finished.connect(_on_dialogue_finished)
	%BattleResultsPanel.closed.connect(_on_battle_results_closed)
	%DebugLightingBtn.pressed.connect(_on_toggle_lighting_pressed)

	# Resolve the session-wide InventoryService from the root scene node
	var main: Node = get_tree().get_root().get_child(0)
	if main and main.get("inventory_service") is InventoryService:
		_inv_service = main.inventory_service

	# Connect the legacy Debug_next_turn action via controls.actions if it still exists
	# (kept for backward-compatibility with any hotkey that may call it)
	if controls.actions.has("Debug_next_turn"):
		# No scene node for it anymore — skip gracefully
		pass

	# Initialise to exploration mode (nothing loaded yet)
	set_hud_mode(true)
	# Apply correct bar height for current window size
	_update_hud_height()
	# Also listen for viewport resize via signal (more reliable than NOTIFICATION on Control)
	get_tree().root.size_changed.connect(_update_hud_height)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED or what == NOTIFICATION_RESIZED:
		_update_hud_height()

## Adjusts HUDBar height, spell grid columns, font sizes and button heights
## based on whether the window is portrait or landscape.
func _update_hud_height() -> void:
	if not is_node_ready():
		return
	var win_size: Vector2 = Vector2(
		DisplayServer.window_get_size().x,
		DisplayServer.window_get_size().y
	)
	var hud: Control = %HUDBar
	var is_portrait: bool = win_size.y > win_size.x

	if is_portrait:
		var bar_h: float = floor(win_size.y * HUD_HEIGHT_PORTRAIT_RATIO)
		hud.offset_top = -bar_h
		spell_hotbar.columns = SPELL_GRID_COLS_PORTRAIT
		# Scale fonts and button sizes to the larger bar
		_set_hud_scale(bar_h, true)
	else:
		hud.offset_top = -HUD_HEIGHT_LANDSCAPE
		spell_hotbar.columns = SPELL_GRID_COLS_LANDSCAPE
		_set_hud_scale(HUD_HEIGHT_LANDSCAPE, false)


## Applies font sizes, button min-heights and label font sizes to fit the bar.
func _set_hud_scale(bar_h: float, is_portrait: bool) -> void:
	# Action buttons — fill the bar height evenly across 4 buttons + gaps
	var btn_h: int = int((bar_h - 16.0) / 4.0)
	var btn_font: int = clamp(int(btn_h * 0.3), 10, 20)
	for btn: Button in [%Cancel, %EndTurn, %Surrender, %Inventory]:
		btn.custom_minimum_size = Vector2(0, btn_h)
		btn.add_theme_font_size_override("font_size", btn_font)

	# CharacterInfo labels — scale with bar height
	var name_font: int  = clamp(int(bar_h * 0.11), 13, 22)
	var small_font: int = clamp(int(bar_h * 0.09), 11, 18)
	var bar_thick: int  = clamp(int(bar_h * 0.06), 8, 16)
	%NameLabel.add_theme_font_size_override("font_size", name_font)
	%HealthText.add_theme_font_size_override("font_size", small_font)
	%ShieldLabel.add_theme_font_size_override("font_size", small_font)
	%ResourceLabel.add_theme_font_size_override("font_size", small_font)
	%HealthBar.custom_minimum_size = Vector2(80, bar_thick)

func _physics_process(delta: float) -> void:
	serv.physics_process(delta, self)

func _input(event: InputEvent) -> void:
	serv.handle_input(event)
#endregion

#region: --- Public API ---
## Switches the HUD between combat mode and exploration mode.[br]
## In exploration mode all sections are empty/disabled (placeholder layout).[br]
## In combat mode the normal turn-driven visibility logic resumes.
func set_hud_mode(is_exploration: bool) -> void:
	_exploration_mode = is_exploration
	t_cam.is_exploration = is_exploration
	if TacticsCamera.serv:
		TacticsCamera.serv.zoom.restore_baseline_zoom()
	if is_exploration:
		_hotbar_pawn = null
		_populate_empty_spell_grid()
		stats_panel.clear_pawn()
		_set_action_buttons_combat(false)
		_set_action_button_labels_exploration()
	else:
		_populate_empty_spell_grid()
		_set_action_buttons_combat(false)
		_set_action_button_labels_combat()


## Sets the cursor shape to 'move'
func set_cursor_shape_to_move() -> void:
	CursorService.set_cursor_shape_to_move()


## Sets the cursor shape to 'arrow'
func set_cursor_shape_to_arrow() -> void:
	CursorService.set_cursor_shape_to_arrow()


## Moves the camera based on input
func move_camera(delta: float) -> void:
	serv.move_camera(delta)


## Retrieves an action button node by name from the Actions panel.
## Kept for backward-compatibility with any call sites that use get_act().
func get_act(action: String = "") -> Button:
	match action:
		"EndTurn":         return %EndTurn
		"Cancel":          return %Cancel
		"Surrender":       return %Surrender
		_:                 return %Cancel


## Checks if the mouse is hovering over a UI element
func is_mouse_hovering_ui_elem() -> bool:
	return serv.is_mouse_hovering_ui_elem(self)


## Drives the HUD state based on whether there is an actionable pawn.[br]
## Called every frame during the player's combat turn via [TacticsControlsResource] signal.
## Now only populates/clears content — visibility of the bar itself never changes.
func set_actions_menu_visibility(v: bool, p: Variant = null) -> void:
	var pawn: TacticsPawn = null
	if p != null and is_instance_valid(p) and p is TacticsPawn:
		pawn = p
	serv.set_actions_menu_visibility(v, pawn, self)
	var caster: TacticsPawn = participant.curr_pawn if is_instance_valid(participant.curr_pawn) else null
	if v and caster and caster.can_act():
		if caster != _hotbar_pawn:
			_hotbar_pawn = caster
			_rebuild_spell_hotbar(caster)
		else:
			_refresh_spell_hotbar_states(caster)
		_set_action_buttons_combat(true)
	elif not v and p == caster:
		_hotbar_pawn = null
		_populate_empty_spell_grid()
		_set_action_buttons_combat(false)


## Gets the 3D position of the mouse in the game world
func get_3d_canvas_mouse_position(collision_mask: int) -> Object:
	return serv.get_3d_canvas_mouse_position(collision_mask, self)


## Selects a pawn for the player
func select_pawn(player: TacticsPlayer) -> void:
	serv.select_pawn(player, self)


## Initiates the process of selecting a new location for the pawn
func select_new_location() -> void:
	serv.select_new_location(self)


## Initiates the process of selecting a pawn to attack
func select_pawn_to_attack() -> void:
	serv.select_pawn_to_attack(self)


## Updates the character info panel for [param pawn].[br]
## Pass [code]null[/code] to clear.
func update_stats_preview(pawn: Variant = null) -> void:
	stats_panel.update_for_pawn(pawn)
#endregion

#region: --- Spell grid ---
## Builds exactly SPELL_GRID_SLOTS buttons: spells first, then consumable items,
## then empty placeholders to fill any remaining slots.
func _rebuild_spell_hotbar(pawn: TacticsPawn) -> void:
	_clear_spell_hotbar()
	var spells: Array = pawn.stats.spells
	var consumables: Array[ItemResource] = _inv_service.get_available_consumables() if _inv_service else []
	var slot: int = 0

	# Real spell buttons
	for i: int in range(spells.size()):
		if slot >= SPELL_GRID_SLOTS:
			break
		var btn: Button = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical   = Control.SIZE_EXPAND_FILL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		var spell: SpellResource = spells[i]
		if spell.icon != "" and ResourceLoader.exists(spell.icon):
			btn.icon = load(spell.icon)
		btn.text     = spell.spell_name
		btn.disabled = not pawn.can_cast_spell(spell)
		btn.pressed.connect(_player_wants_to_cast.bind(spell))
		spell_hotbar.add_child(btn)
		slot += 1

	# Consumable item buttons (after spells, up to remaining slots)
	for item: ItemResource in consumables:
		if slot >= SPELL_GRID_SLOTS:
			break
		var qty: int = _inv_service.get_quantity(item)
		var btn: Button = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical   = Control.SIZE_EXPAND_FILL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		if item.icon != "" and ResourceLoader.exists(item.icon):
			btn.icon = load(item.icon)
		btn.text     = "%s ×%d" % [item.item_name, qty]
		btn.disabled = (qty <= 0 or (pawn.res.ap_current < item.ap_cost))
		btn.pressed.connect(_player_wants_to_use_item.bind(item))
		spell_hotbar.add_child(btn)
		slot += 1

	# Empty placeholder slots
	while slot < SPELL_GRID_SLOTS:
		var btn: Button = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical   = Control.SIZE_EXPAND_FILL
		btn.text         = ""
		btn.disabled     = true
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spell_hotbar.add_child(btn)
		slot += 1


## Refreshes disabled states of spell slots and qty/disabled of consumable slots.
## Rebuilds if a stack was depleted (consumable button count no longer matches).
func _refresh_spell_hotbar_states(pawn: TacticsPawn) -> void:
	var btns: Array = spell_hotbar.get_children()
	var spells: Array = pawn.stats.spells
	var consumables: Array[ItemResource] = _inv_service.get_available_consumables() if _inv_service else []
	var offset: int = spells.size()
	var current_consumable_btns: int = 0
	for i: int in range(offset, btns.size()):
		if btns[i].mouse_filter == Control.MOUSE_FILTER_IGNORE:
			break
		current_consumable_btns += 1
	if current_consumable_btns != consumables.size():
		_rebuild_spell_hotbar(pawn)
		return
	for i: int in range(mini(btns.size(), spells.size())):
		btns[i].disabled = not pawn.can_cast_spell(spells[i])
	for j: int in range(consumables.size()):
		var idx: int = offset + j
		if idx >= btns.size():
			break
		var item: ItemResource = consumables[j]
		var qty: int = _inv_service.get_quantity(item)
		btns[idx].text = "%s ×%d" % [item.item_name, qty]
		btns[idx].disabled = (qty <= 0 or pawn.res.ap_current < item.ap_cost)


## Fills all SPELL_GRID_SLOTS with empty disabled placeholder buttons.
func _populate_empty_spell_grid() -> void:
	_clear_spell_hotbar()
	for i: int in range(SPELL_GRID_SLOTS):
		var btn: Button = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical   = Control.SIZE_EXPAND_FILL
		btn.text         = ""
		btn.disabled     = true
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spell_hotbar.add_child(btn)


## Removes all dynamically-built spell grid buttons.
func _clear_spell_hotbar() -> void:
	for child: Node in spell_hotbar.get_children():
		child.queue_free()
#endregion

#region: --- Action buttons ---
## Enables/disables the combat action buttons (Cancel, EndTurn).
## Surrender is always disabled (no logic yet).
## Inventory is always enabled when an InventoryService is available.
func _set_action_buttons_combat(enabled: bool) -> void:
	%Cancel.disabled  = not enabled
	%EndTurn.disabled = not enabled
	%Surrender.disabled = true
	%Inventory.disabled = _inv_service == null


## Sets action button labels for combat mode.
func _set_action_button_labels_combat() -> void:
	%Cancel.text   = "Cancel"
	%EndTurn.text  = "End Turn"
	%Surrender.text = "Surrender"
	%Inventory.text = "Inventory"


## Sets action button labels for exploration mode (placeholder).
func _set_action_button_labels_exploration() -> void:
	%Cancel.text    = "Btn1"
	%EndTurn.text   = "Btn2"
	%Surrender.text = "Btn3"
	%Inventory.text = "Inventory"
#endregion

#region: --- Handlers ---
func _player_wants_to_cast(spell: SpellResource) -> void:
	serv.player_wants_to_cast(spell)

func _on_toggle_lighting_pressed() -> void:
	%LightingTuner.toggle()


func _player_wants_to_cancel() -> void:
	serv.player_wants_to_cancel()

func _player_wants_to_end_turn() -> void:
	serv.player_wants_to_end_turn()

func _player_wants_to_skip_turn() -> void:
	serv.player_wants_to_skip_turn()

func _player_wants_to_attack() -> void:
	serv.player_wants_to_attack()

## Stub — no logic yet. Surrender button visual only.
func _player_wants_to_surrender() -> void:
	pass

## Opens or closes the inventory popup panel.
func _player_wants_to_open_inventory() -> void:
	if %InventoryPanel.visible:
		%InventoryPanel.close()
	else:
		var default_hero: String = ""
		if participant.curr_pawn:
			default_hero = participant.curr_pawn.expertise.to_lower()
		%InventoryPanel.open(_inv_service, not _exploration_mode, default_hero)


func open_npc_dialogue(data: Dictionary) -> void:
	if %DialoguePanel.visible:
		return
	if %InventoryPanel.visible:
		%InventoryPanel.close()
	_open_npc_data = data.duplicate(true)
	%DialoguePanel.open(data)


func is_dialogue_open() -> bool:
	return %DialoguePanel.visible


func open_battle_results(summary: Dictionary) -> void:
	if %InventoryPanel.visible:
		%InventoryPanel.close()
	if %DialoguePanel.visible:
		%DialoguePanel.close()
	%BattleResultsPanel.open(summary)


func is_battle_results_open() -> bool:
	return %BattleResultsPanel.visible


func _on_battle_results_closed() -> void:
	battle_results_closed.emit()


func _on_dialogue_finished(reward_item_path: String) -> void:
	var data: Dictionary = _open_npc_data
	_open_npc_data = {}
	if reward_item_path != "" and _inv_service and ResourceLoader.exists(reward_item_path):
		var item: ItemResource = load(reward_item_path) as ItemResource
		if item:
			_inv_service.add_item(item, 1)
	npc_dialogue_finished.emit(data)

## Handles a consumable use request from the inventory panel or hotbar.
func _player_wants_to_use_item(item: ItemResource) -> void:
	serv.player_wants_to_use_item(item, _inv_service)

## Handles an equip/unequip change made from the inventory panel.
## Pushes the change onto a live, already-spawned pawn (if any) so combat
## stats and the spell hotbar reflect it immediately, without waiting for
## the next spawn.
func _on_inventory_equipment_changed(hero_id: String) -> void:
	var pawn: TacticsPawn = _find_live_pawn(hero_id)
	if not pawn:
		return
	pawn.recompute_stats(_inv_service)
	if pawn == participant.curr_pawn:
		_hotbar_pawn = null  # force a full hotbar rebuild next frame (spells may have changed)
		stats_panel.update_for_pawn(pawn)

## Searches the whole scene tree for a live player-side [TacticsPawn] whose
## expertise matches [param hero_id] (case-insensitive). Returns null if that
## hero isn't currently spawned (e.g. in exploration mode, or dead/not in this fight).
func _find_live_pawn(hero_id: String) -> TacticsPawn:
	for node: Node in get_tree().get_root().find_children("*", "TacticsPawn", true, false):
		var pawn: TacticsPawn = node as TacticsPawn
		if pawn and pawn.get_parent() is TacticsPlayer and pawn.expertise.to_lower() == hero_id:
			return pawn
	return null
#endregion
