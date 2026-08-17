extends SceneTree

func _initialize() -> void:
	var ok := true
	var paths := [
		"res://assets/textures/vfx/cast_melee.png",
		"res://assets/textures/vfx/cast_magic.png",
		"res://assets/textures/vfx/impact_slash.png",
		"res://assets/textures/vfx/impact_burst.png",
		"res://assets/textures/vfx/impact_heal.png",
		"res://assets/textures/vfx/proj_arrow.png",
		"res://assets/textures/vfx/proj_arrow-single.png",
	]
	for p in paths:
		var tex: Texture2D = load(p) as Texture2D
		if tex == null:
			printerr("FAIL load texture: ", p)
			ok = false
			continue
		var cell: int = maxi(tex.get_height(), 1)
		var cols: int = maxi(int(tex.get_width() / cell), 1)
		print("OK  ", p, "  ", tex.get_width(), "x", tex.get_height(), "  cols=", cols)

	var melee := SpellFxSprite.new()
	if not melee.configure("res://assets/textures/vfx/cast_melee.png", false):
		printerr("FAIL configure cast_melee")
		ok = false
	else:
		if melee.hframes != 4:
			printerr("FAIL cast_melee hframes=", melee.hframes, " expected 4")
			ok = false
		else:
			print("OK  SpellFxSprite cast_melee hframes=4")
		melee.free()

	var arrow := SpellFxSprite.new()
	if not arrow.configure("res://assets/textures/vfx/proj_arrow.png", true):
		printerr("FAIL configure proj_arrow")
		ok = false
	else:
		print("OK  SpellFxSprite proj_arrow hframes=", arrow.hframes)
		arrow.free()

	var cases := [
		["res://data/models/world/spells/knight_slash.tres", SpellResource.VfxDelivery.INSTANT, "res://assets/textures/vfx/cast_melee.png", ""],
		["res://data/models/world/spells/archer_shot.tres", SpellResource.VfxDelivery.PROJECTILE, "res://assets/textures/vfx/cast_melee.png", "res://assets/textures/vfx/proj_arrow.png"],
		["res://data/models/world/spells/cleric_heal.tres", SpellResource.VfxDelivery.INSTANT, "res://assets/textures/vfx/cast_magic.png", ""],
		["res://data/models/world/spells/thunder_bolt.tres", SpellResource.VfxDelivery.PROJECTILE, "res://assets/textures/vfx/cast_magic.png", "res://assets/textures/vfx/proj_arrow.png"],
	]
	for c in cases:
		var spell: SpellResource = load(c[0]) as SpellResource
		if spell == null:
			printerr("FAIL load spell: ", c[0])
			ok = false
			continue
		if not spell.has_vfx():
			printerr("FAIL has_vfx: ", spell.spell_name)
			ok = false
			continue
		if spell.vfx_delivery != c[1]:
			printerr("FAIL delivery: ", spell.spell_name)
			ok = false
			continue
		if spell.caster_vfx != c[2]:
			printerr("FAIL caster_vfx: ", spell.spell_name)
			ok = false
			continue
		if spell.projectile_vfx != c[3]:
			printerr("FAIL projectile_vfx: ", spell.spell_name)
			ok = false
			continue
		print("OK  ", spell.spell_name, "  delivery=", spell.vfx_delivery)

	if ok:
		print("\nAll spell VFX tests PASSED")
		quit(0)
	else:
		printerr("\nSome spell VFX tests FAILED")
		quit(1)
