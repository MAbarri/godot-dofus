class_name GameSaveService
extends RefCounted

const DEFAULT_PATH: String = "user://game_save.json"
const VERSION: int = 1

var path: String


func _init(save_path: String = DEFAULT_PATH) -> void:
	path = save_path


func exists() -> bool:
	return FileAccess.file_exists(path)


func delete() -> void:
	if not exists():
		return
	DirAccess.remove_absolute(_absolute(path))


func write_dict(data: Dictionary) -> bool:
	var payload: Dictionary = data.duplicate(true)
	payload["version"] = VERSION
	var file: FileAccess = FileAccess.open(_absolute(path), FileAccess.WRITE)
	if file == null:
		push_error("GameSaveService: could not write %s" % path)
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true


func read_dict() -> Dictionary:
	if not exists():
		return {}
	var file: FileAccess = FileAccess.open(_absolute(path), FileAccess.READ)
	if file == null:
		push_error("GameSaveService: could not open %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		return parsed
	return {}


func _absolute(save_path: String) -> String:
	if save_path.begins_with("res://") or save_path.begins_with("user://"):
		return ProjectSettings.globalize_path(save_path)
	return save_path
