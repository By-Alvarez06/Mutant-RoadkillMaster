extends Node

## Autoload singleton responsible for loading and validating JSON balance configs.

const VEHICLES_PATH: String = "res://data/vehicles.json"
const TRACK_CONFIG_PATH: String = "res://data/track_config.json"
const CONTROLS_CONFIG_PATH: String = "res://data/controls_config.json"
const OBSTACLES_PATH: String = "res://data/obstacles.json"
const MUTANTS_PATH: String = "res://data/mutants.json"
const WEAPONS_PATH: String = "res://data/weapons.json"
const POWERUPS_PATH: String = "res://data/powerups.json"
const ECONOMY_PATH: String = "res://data/economy.json"
const MISSIONS_PATH: String = "res://data/missions.json"
const VISUAL_CONFIG_PATH: String = "res://data/visual_config.json"

var _vehicles_by_id: Dictionary = {}
var _vehicle_ids: Array[StringName] = []
var _default_vehicle_id: StringName = &"car01"
var _track_config: Dictionary = {}
var _controls_config: Dictionary = {}
var _obstacles_config: Dictionary = {}
var _mutants_config: Dictionary = {}
var _mutants_by_id: Dictionary = {}
var _mutant_ids: Array[StringName] = []
var _weapons_config: Dictionary = {}
var _powerups_config: Dictionary = {}
var _economy_config: Dictionary = {}
var _missions_config: Dictionary = {}
var _visual_config: Dictionary = {}
var _loaded: bool = false


func _ready() -> void:
	reload_all()


## Loads all JSON data files from res://data/ and validates top-level schemas.
func reload_all() -> void:
	_vehicles_by_id.clear()
	_vehicle_ids.clear()
	_track_config.clear()
	_controls_config.clear()
	_obstacles_config.clear()
	_mutants_config.clear()
	_mutants_by_id.clear()
	_mutant_ids.clear()
	_weapons_config.clear()
	_powerups_config.clear()
	_economy_config.clear()
	_missions_config.clear()
	_visual_config.clear()
	_loaded = false

	var vehicles_root: Dictionary = _load_json_dict(VEHICLES_PATH)
	var track_root: Dictionary = _load_json_dict(TRACK_CONFIG_PATH)
	var controls_root: Dictionary = _load_json_dict(CONTROLS_CONFIG_PATH)
	var obstacles_root: Dictionary = _load_json_dict(OBSTACLES_PATH)
	var mutants_root: Dictionary = _load_json_dict(MUTANTS_PATH)
	var weapons_root: Dictionary = _load_json_dict(WEAPONS_PATH)
	var powerups_root: Dictionary = _load_json_dict(POWERUPS_PATH)
	var economy_root: Dictionary = _load_json_dict(ECONOMY_PATH)
	var missions_root: Dictionary = _load_json_dict(MISSIONS_PATH)
	var visual_root: Dictionary = _load_json_dict(VISUAL_CONFIG_PATH)

	if vehicles_root.is_empty() or track_root.is_empty() or controls_root.is_empty() or obstacles_root.is_empty() or mutants_root.is_empty() or weapons_root.is_empty() or powerups_root.is_empty() or economy_root.is_empty() or missions_root.is_empty() or visual_root.is_empty():
		push_error("DataManager: Failed to load one or more required JSON configs.")
		return

	if not _validate_vehicles(vehicles_root):
		return
	if not _validate_track_config(track_root):
		return
	if not _validate_controls_config(controls_root):
		return
	if not _validate_obstacles_config(obstacles_root):
		return
	if not _validate_mutants_config(mutants_root):
		return
	if not _validate_weapons_config(weapons_root):
		return
	if not _validate_powerups_config(powerups_root):
		return
	if not _validate_economy_config(economy_root):
		return
	if not _validate_missions_config(missions_root):
		return
	if not _validate_visual_config(visual_root):
		return

	_track_config = track_root
	_controls_config = controls_root
	_obstacles_config = obstacles_root
	_mutants_config = mutants_root
	_weapons_config = weapons_root
	_powerups_config = powerups_root
	_economy_config = economy_root
	_missions_config = missions_root
	_visual_config = visual_root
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


func get_obstacles_config() -> Dictionary:
	return _obstacles_config


func get_mutants_config() -> Dictionary:
	return _mutants_config


func get_all_mutant_ids() -> Array[StringName]:
	return _mutant_ids.duplicate()


func get_mutant_data(mutant_id: StringName) -> Dictionary:
	if _mutants_by_id.has(mutant_id):
		return _mutants_by_id[mutant_id]
	push_warning("DataManager: Unknown mutant_id '%s'." % mutant_id)
	return {}


func get_weapons_config() -> Dictionary:
	return _weapons_config


func get_powerups_config() -> Dictionary:
	return _powerups_config


func get_in_car_weapon_level(level: int) -> Dictionary:
	return _get_level_entry(_weapons_config.get("in_car_levels", []) as Array, level)


func get_on_car_weapon_level(level: int) -> Dictionary:
	return _get_level_entry(_weapons_config.get("on_car_levels", []) as Array, level)


func get_nitrogen_level(level: int) -> Dictionary:
	return _get_level_entry(_powerups_config.get("nitrogen_levels", []) as Array, level)


func get_shock_level(level: int) -> Dictionary:
	return _get_level_entry(_powerups_config.get("shock_levels", []) as Array, level)


func get_coin_bag_amount(level: int) -> int:
	var entry: Dictionary = _get_level_entry(_powerups_config.get("coin_bag_levels", []) as Array, level)
	return int(entry.get("coins", 50))


func get_repair_kit_level(level: int) -> Dictionary:
	return _get_level_entry(_powerups_config.get("repair_kit_levels", []) as Array, level)


func get_economy_config() -> Dictionary:
	return _economy_config


func get_missions_config() -> Dictionary:
	return _missions_config


func get_visual_config() -> Dictionary:
	return _visual_config


func get_biome_visual(biome_id: StringName) -> Dictionary:
	var biomes: Dictionary = _visual_config.get("biomes", {}) as Dictionary
	var key: String = String(biome_id)
	if biomes.has(key) and biomes[key] is Dictionary:
		return biomes[key] as Dictionary
	return biomes.get("city", {}) as Dictionary


func get_vehicle_visual_profile(vehicle_id: StringName) -> Dictionary:
	var profiles: Dictionary = _visual_config.get("vehicle_profiles", {}) as Dictionary
	var key: String = String(vehicle_id)
	if profiles.has(key) and profiles[key] is Dictionary:
		return profiles[key] as Dictionary
	return profiles.get("car01", {}) as Dictionary


func get_quality_preset(preset_id: StringName) -> Dictionary:
	var presets: Dictionary = _visual_config.get("quality_presets", {}) as Dictionary
	var key: String = String(preset_id)
	if presets.has(key) and presets[key] is Dictionary:
		return presets[key] as Dictionary
	return presets.get("medium", {}) as Dictionary


func get_vehicle_economy(vehicle_id: StringName) -> Dictionary:
	var target: String = String(vehicle_id)
	for entry_var: Variant in (_economy_config.get("vehicles", []) as Array):
		var d: Dictionary = entry_var as Dictionary
		if str(d.get("id", "")) == target:
			return d
	return {}


func get_upgrade_tree_config(tree_id: StringName) -> Dictionary:
	var target: String = String(tree_id)
	for entry_var: Variant in (_economy_config.get("upgrade_trees", []) as Array):
		var d: Dictionary = entry_var as Dictionary
		if str(d.get("id", "")) == target:
			return d
	return {}


func get_item_config(item_id: StringName) -> Dictionary:
	var target: String = String(item_id)
	for entry_var: Variant in (_economy_config.get("items", []) as Array):
		var d: Dictionary = entry_var as Dictionary
		if str(d.get("id", "")) == target:
			return d
	return {}


func _get_level_entry(levels: Array, level: int) -> Dictionary:
	if levels.is_empty():
		return {}
	var idx: int = clampi(level - 1, 0, levels.size() - 1)
	return levels[idx] as Dictionary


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


func _validate_obstacles_config(root: Dictionary) -> bool:
	var required: Array[String] = ["collision", "pool_prewarm", "types", "difficulty_progression", "patterns"]
	for key: String in required:
		if not root.has(key):
			push_error("DataManager: obstacles.json missing required key '%s'." % key)
			return false
	return true


func _validate_mutants_config(root: Dictionary) -> bool:
	var required: Array[String] = ["settings", "perfect_rewards", "drag_attack_levels", "start_ground_mutants", "special_spawns", "mutants", "wave_tiers"]
	for key: String in required:
		if not root.has(key):
			push_error("DataManager: mutants.json missing required key '%s'." % key)
			return false
	var list: Array = root["mutants"] as Array
	for item: Variant in list:
		if not (item is Dictionary):
			push_error("DataManager: Mutant entry must be Dictionary.")
			return false
		var m: Dictionary = item as Dictionary
		var m_id: StringName = StringName(str(m.get("id", "")))
		if m_id == &"" or not m.has("archetype") or not m.has("max_hp"):
			push_error("DataManager: Invalid mutant entry '%s'." % m_id)
			return false
		_mutants_by_id[m_id] = m
		_mutant_ids.append(m_id)
	if _mutant_ids.is_empty():
		push_error("DataManager: mutants.json contains 0 mutants.")
		return false
	return true


func _validate_weapons_config(root: Dictionary) -> bool:
	var required: Array[String] = ["bullet_pool_size", "bullet_speed", "bullet_lifetime", "in_car_levels", "on_car_levels"]
	for key: String in required:
		if not root.has(key):
			push_error("DataManager: weapons.json missing required key '%s'." % key)
			return false
	if (root["in_car_levels"] as Array).size() < 6 or (root["on_car_levels"] as Array).size() < 6:
		push_error("DataManager: weapons.json must define 6 levels for in_car and on_car weapons.")
		return false
	return true


func _validate_powerups_config(root: Dictionary) -> bool:
	var required: Array[String] = ["energy_meter", "roulette_weights", "collectibles", "nitrogen_levels", "shock_levels", "coin_bag_levels", "repair_kit_levels", "super_bomb", "game_feel"]
	for key: String in required:
		if not root.has(key):
			push_error("DataManager: powerups.json missing required key '%s'." % key)
			return false
	return true


func _validate_economy_config(root: Dictionary) -> bool:
	var required: Array[String] = ["starter_profile", "vehicles", "upgrade_trees", "items", "revive"]
	for key: String in required:
		if not root.has(key):
			push_error("DataManager: economy.json missing required key '%s'." % key)
			return false
	return true


func _validate_missions_config(root: Dictionary) -> bool:
	if not root.has("missions") or not (root["missions"] is Array):
		push_error("DataManager: missions.json missing 'missions' array.")
		return false
	if (root["missions"] as Array).size() < 24:
		push_error("DataManager: missions.json must contain at least 24 missions.")
		return false
	return true


func _validate_visual_config(root: Dictionary) -> bool:
	var required: Array[String] = ["biomes", "damage_smoke", "vehicle_profiles", "quality_presets"]
	for key: String in required:
		if not root.has(key):
			push_error("DataManager: visual_config.json missing required key '%s'." % key)
			return false
	return true
