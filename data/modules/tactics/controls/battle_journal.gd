class_name BattleJournal
extends RefCounted

const MAX_LINES: int = 80

static var _lines: Array[String] = []
static var _listeners: Array[Callable] = []


static func listen(cb: Callable) -> void:
	if not _listeners.has(cb):
		_listeners.append(cb)


static func add(line: String) -> void:
	if line.strip_edges() == "":
		return
	_lines.insert(0, line)
	while _lines.size() > MAX_LINES:
		_lines.remove_at(_lines.size() - 1)
	_notify()


static func add_used(actor: String, action: String) -> void:
	add("%s Used %s" % [_bold(actor), _bold(action)])


static func add_ap(cost: int) -> void:
	add("-%d AP" % cost)


static func add_damage(
		target: String,
		amount: int,
		damage_type: SpellResource.DamageType = SpellResource.DamageType.PHYSICAL,
		source: String = ""
	) -> void:
	if amount <= 0:
		return
	var colored: String = "[color=#%s][b]-%d[/b][/color]" % [_hex(_damage_color(damage_type)), amount]
	var line: String = "%s %s" % [_bold(target), colored]
	if source != "":
		line += " (%s)" % source
	add(line)


static func add_heal(target: String, amount: int) -> void:
	if amount <= 0:
		return
	add("%s [color=#%s][b]+%d HP[/b][/color]" % [_bold(target), _hex(CombatFloatText.COLOR_HEAL), amount])


static func add_shield(target: String, amount: int) -> void:
	if amount <= 0:
		return
	add("%s [color=#%s][b]+%d shield[/b][/color]" % [_bold(target), _hex(CombatFloatText.COLOR_SHIELD), amount])


static func add_convert(target: String) -> void:
	add("%s [color=#%s][b]converted[/b][/color]" % [_bold(target), _hex(CombatFloatText.COLOR_DEBUFF)])


static func add_turn_finished() -> void:
	add("[b]Turn finished[/b]")


static func clear() -> void:
	if _lines.is_empty():
		return
	_lines.clear()
	_notify()


static func text() -> String:
	return "\n".join(_lines)


static func _bold(value: String) -> String:
	return "[b]%s[/b]" % value


static func _hex(color: Color) -> String:
	return color.to_html(false)


static func _damage_color(damage_type: SpellResource.DamageType) -> Color:
	match damage_type:
		SpellResource.DamageType.EARTH:
			return CombatFloatText.COLOR_EARTH
		SpellResource.DamageType.FIRE:
			return CombatFloatText.COLOR_FIRE
		SpellResource.DamageType.WATER:
			return CombatFloatText.COLOR_WATER
		SpellResource.DamageType.AIR:
			return CombatFloatText.COLOR_AIR
		_:
			return CombatFloatText.COLOR_PHYSICAL


static func _notify() -> void:
	for cb: Callable in _listeners:
		if cb.is_valid():
			cb.call()
