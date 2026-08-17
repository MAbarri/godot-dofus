extends SceneTree

func _initialize() -> void:
	var ok := true
	if ProgressService.xp_to_next(0) != 20:
		printerr("FAIL xp_to_next(0) got ", ProgressService.xp_to_next(0))
		ok = false
	else:
		print("OK  xp_to_next(0)=20")
	if ProgressService.xp_to_next(1) != 56:
		printerr("FAIL xp_to_next(1) got ", ProgressService.xp_to_next(1))
		ok = false
	else:
		print("OK  xp_to_next(1)=56")

	var svc: ProgressService = ProgressService.new()
	svc.progress = PartyProgressResource.new()
	var r1: Dictionary = svc.add_xp("archer", 10)
	if int(r1["level_after"]) != 0 or int(r1["xp_after"]) != 10:
		printerr("FAIL partial xp: ", r1)
		ok = false
	else:
		print("OK  +10 XP stays Lv 0")
	var r2: Dictionary = svc.add_xp("archer", 10)
	if int(r2["level_after"]) != 1 or int(r2["xp_after"]) != 0 or int(r2["level_before"]) != 0:
		printerr("FAIL level up: ", r2)
		ok = false
	else:
		print("OK  +10 more XP levels 0→1")
	var r3: Dictionary = svc.add_xp("chemist", 0)
	if int(r3["xp_gained"]) != 0 or int(r3["level_after"]) != 0:
		printerr("FAIL zero grant: ", r3)
		ok = false
	else:
		print("OK  0 XP grant is a no-op")

	var skel: StatsResource = load("res://data/models/world/stats/mob/skeleton.tres")
	if skel == null or skel.xp_reward != 12:
		printerr("FAIL skeleton xp_reward")
		ok = false
	else:
		print("OK  skeleton xp_reward=", skel.xp_reward)

	var empty: Dictionary = { "heroes": {} }
	var path: String = ProjectSettings.globalize_path(ProgressService.PROGRESS_PATH)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(empty, "\t"))
		file.close()

	if ok:
		print("\nAll XP progress tests PASSED")
		quit(0)
	else:
		printerr("\nSome XP progress tests FAILED")
		quit(1)
