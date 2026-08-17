extends SceneTree

func _initialize() -> void:
	var ok := true
	var missing: ImageTexture = ExplorationMinimap.bake_thumb(Vector2i(77, 77))
	if missing != null:
		printerr("FAIL missing map should not bake")
		ok = false
	else:
		print("OK  missing map bakes nothing")

	var plateau: ImageTexture = ExplorationMinimap.bake_thumb(Vector2i(-1, 0))
	if plateau == null:
		printerr("FAIL -1_0 bake")
		ok = false
	else:
		var img: Image = plateau.get_image()
		if img.get_width() != 10 or img.get_height() != 10:
			printerr("FAIL -1_0 size ", img.get_width(), "x", img.get_height())
			ok = false
		else:
			print("OK  -1_0 is 10x10")
		var high: Color = img.get_pixel(0, 0)
		var low: Color = img.get_pixel(6, 0)
		if not _same8(high, ProceduralTacticsArena.FLOOR_COLORS[3]):
			printerr("FAIL height 3 color ", high)
			ok = false
		else:
			print("OK  high tile uses FLOOR_COLORS[3]")
		if not _same8(low, ProceduralTacticsArena.FLOOR_COLORS[0]):
			printerr("FAIL height 0 color ", low)
			ok = false
		else:
			print("OK  low tile uses FLOOR_COLORS[0]")

	var origin: ImageTexture = ExplorationMinimap.bake_thumb(Vector2i.ZERO)
	if origin == null:
		printerr("FAIL 0_0 bake")
		ok = false
	else:
		var img0: Image = origin.get_image()
		var mob: Color = img0.get_pixel(8, 13)
		if not _same8(mob, Color(0.9, 0.18, 0.18, 1)):
			printerr("FAIL mob pixel ", mob)
			ok = false
		else:
			print("OK  0_0 mob is red")
		var npc: Color = img0.get_pixel(8, 4)
		if not _same8(npc, Color(0.35, 0.55, 0.9, 1)):
			printerr("FAIL npc pixel ", npc)
			ok = false
		else:
			print("OK  0_0 npc is blue")

	var again: ImageTexture = ExplorationMinimap.bake_thumb(Vector2i(-1, 0))
	if again != plateau:
		printerr("FAIL cache miss")
		ok = false
	else:
		print("OK  thumbs are cached")

	if ok:
		print("\nAll minimap thumb tests PASSED")
		quit(0)
	else:
		printerr("\nSome minimap thumb tests FAILED")
		quit(1)


func _same8(a: Color, b: Color) -> bool:
	return abs(a.r - b.r) < 0.02 and abs(a.g - b.g) < 0.02 and abs(a.b - b.b) < 0.02
