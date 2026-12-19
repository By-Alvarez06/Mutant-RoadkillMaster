extends Node

## Autoload singleton responsible for loading and validating JSON balance configs.

const VEHICLES_PATH: String = "res://data/vehicles.json"
const TRACK_CONFIG_PATH: String = "res://data/track_config.json"
const CONTROLS_CONFIG_PATH: String = "res://data/controls_config.json"

var _vehicles_by_id: Dictionary = {}
var _vehicle_ids: Array[StringName] = []
var _default_vehicle_id: StringName = &"car01"
var _track_config: Dictionary = {}
var _controls_config: Dictionary = {}
var _loaded: bool = false


func _ready() -> void:
	reload_all()


## Loads all JSON data files from res://data/ and validates top-level schemas.
func reload_all() -> void:
	_vehicles_by_id.clear()
	_vehicle_ids.clear()
	_track_config.clear()
	_controls_config.clear()
	_loaded = false

	var vehicles_root: Dictionary = _load_json_dict(VEHICLES_PATH)
	var track_root: Dictionary = _load_json_dict(TRACK_CONFIG_PATH)
	var controls_root: Dictionary = _load_json_dict(CONTROLS_CONFIG_PATH)

	if vehicles_root.is_empty() or track_root.is_empty() or controls_root.is_empty():
		push_error("DataManager: Failed to load one or more required JSON configs.")
		return

	if not _validate_vehicles(vehicles_root):
		return
	if not _validate_track_config(track_root):
		return
	if not _validate_controls_config(controls_root):
		return

	_track_config = track_root
	_controls_config = controls_root
	_loaded = true


func is_loaded() -> bool:
	return _loaded


func get_default_vehicle_id() -> StringName:
	return _default_vehicle_id


func get_all_vehicle_ids() -> Array[StringName]:
	return _vehicle_ids.duplicate()


func get_vehicle_data(vehicle_id: StringName) -> Dictionary:
	if _vehicles_by_id.has(vehicle_id):
		return _vehicles_by_id[vehicle_id]
	if _vehicles_by_id.has(_default_vehicle_id):
		push_warning("DataManager: Unknown vehicle_id '%s', falling back to '%s'." % [vehicle_id, _default_vehicle_id])
		return _vehicles_by_id[_default_vehicle_id]
	return {}


func get_track_config() -> Dictionary:
	return _track_config


func get_controls_config() -> Dictionary:
	return _controls_config


func _load_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("DataManager: Missing config file at '%s'." % path)
		return {}

	var raw_text: String = FileAccess.get_file_as_string(path)
	if raw_text.is_empty():
		push_error("DataManager: Empty config file at '%s'." % path)
		return {}

	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_error("DataManager: Root JSON must be an Object in '%s'." % path)
		return {}

	return parsed as Dictionary


func _validate_vehicles(root: Dictionary) -> bool:
	if not root.has("vehicles") or not (root["vehicles"] is Array):
		push_error("DataManager: vehicles.json missing 'vehicles' array.")
		return false

	_default_vehicle_id = StringName(str(root.get("default_vehicle_id", "car01")))
	var list: Array = root["vehicles"] as Array
	for item: Variant in list:
		if not (item is Dictionary):
			push_error("DataManager: Vehicle entry must be Dictionary.")
			return false
		var v: Dictionary = item as Dictionary
		var v_id: StringName = StringName(str(v.get("id", "")))
		if v_id == &"" or not v.has("speed_grades") or not v.has("dimensions"):
			push_error("DataManager: Invalid vehicle entry '%s'." % v_id)
			return false
		_vehicles_by_id[v_id] = v
		_vehicle_ids.append(v_id)

	if _vehicle_ids.is_empty():
		push_error("DataManager: vehicles.json contains 0 vehicles.")
		return false

	return true


func _validate_track_config(root: Dictionary) -> bool:
	var required: Array[String] = [
		"road_width",
		"straight_chunk_length",
		"corner_chunk_size",
		"chunks_ahead",
		"chunks_behind",
		"floating_origin_threshold",
		"corner_constants",
		"fog",
		"pool_prewarm",
		"level_sequence",
	]
	for key: String in required:
		if not root.has(key):
			push_error("DataManager: track_config.json missing required key '%s'." % key)
			return false
	return true


func _validate_controls_config(root: Dictionary) -> bool:
	var required: Array[String] = ["vehicle_handling", "tilt", "keyboard", "swipe", "camera"]
	for key: String in required:
		if not root.has(key):
			push_error("DataManager: controls_config.json missing required key '%s'." % key)
			return false
	return true
