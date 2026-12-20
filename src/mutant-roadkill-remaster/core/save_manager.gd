extends Node

## Atomic JSON save profile manager with schema versioning, checksum verification, and .bak fallback.

const SCHEMA_VERSION: int = 1
const CHECKSUM_SALT: String = "MRR_OFFLINE_SAVE_V1"

var _save_path: String = "user://save_profile.json"
var _profile: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		_save_path = "user://headless_test_profile.json"
		reset_to_defaults(false)
		return
	load_profile()


func set_save_path(path: String) -> void:
	_save_path = path


func get_save_path() -> String:
	return _save_path


func load_profile() -> bool:
	var loaded: Dictionary = _try_read_and_verify(_save_path)
	if loaded.is_empty():
		var bak_path: String = _save_path + ".bak"
		if FileAccess.file_exists(bak_path):
			loaded = _try_read_and_verify(bak_path)
			if not loaded.is_empty():
				push_warning("SaveManager: Restored profile from backup '%s'." % bak_path)
				_profile = _migrate_and_sanitize(loaded)
				save_profile()
				apply_settings_to_systems()
				EventBus.profile_updated.emit()
				return true

		_profile = _build_default_profile()
		apply_settings_to_systems()
		EventBus.profile_updated.emit()
		return false

	_profile = _migrate_and_sanitize(loaded)
	apply_settings_to_systems()
	EventBus.profile_updated.emit()
	return true


func save_profile() -> bool:
	if _profile.is_empty():
		_profile = _build_default_profile()

	var payload_json: String = _canonical_json(_profile)
	var envelope: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"checksum": _compute_checksum(payload_json),
		"data": _profile,
	}
	var raw_text: String = JSON.stringify(envelope, "\t")

	var tmp_path: String = _save_path + ".tmp"
	var f_tmp: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if f_tmp == null:
		push_error("SaveManager: Failed to open tmp save path '%s'." % tmp_path)
		return false
	f_tmp.store_string(raw_text)
	f_tmp.flush()
	f_tmp.close()

	var abs_save: String = ProjectSettings.globalize_path(_save_path)
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_bak: String = abs_save + ".bak"

	if FileAccess.file_exists(_save_path):
		if FileAccess.file_exists(_save_path + ".bak"):
			DirAccess.remove_absolute(abs_bak)
		DirAccess.rename_absolute(abs_save, abs_bak)

	var err: Error = DirAccess.rename_absolute(abs_tmp, abs_save)
	if err != OK:
		# Direct fallback if rename across directories failed
		var f_direct: FileAccess = FileAccess.open(_save_path, FileAccess.WRITE)
		if f_direct == null:
			return false
		f_direct.store_string(raw_text)
		f_direct.flush()
		f_direct.close()
	return true


func reset_to_defaults(write_disk: bool = true) -> void:
	_profile = _build_default_profile()
	if write_disk:
		save_profile()
	apply_settings_to_systems()
	EventBus.profile_updated.emit()


func get_sc() -> int:
	return int(_profile.get("sc", 0))


func get_stars() -> int:
	return int(_profile.get("stars", 0))


func get_best_distance() -> float:
	return float(_profile.get("best_distance_meters", 0.0))


func get_total_runs() -> int:
	return int(_profile.get("total_runs", 0))


func get_total_kills() -> int:
	return int(_profile.get("total_kills", 0))


func add_sc(amount: int) -> void:
	if amount == 0:
		return
	_profile["sc"] = maxi(0, int(_profile.get("sc", 0)) + amount)
	save_profile()
	EventBus.profile_updated.emit()


func spend_sc(amount: int) -> bool:
	if amount <= 0 or get_sc() < amount:
		return false
	_profile["sc"] = get_sc() - amount
	save_profile()
	EventBus.profile_updated.emit()
	return true


func add_stars(amount: int) -> void:
	if amount <= 0:
		return
	_profile["stars"] = int(_profile.get("stars", 0)) + amount
	save_profile()
	EventBus.profile_updated.emit()


func record_run_result(dist_m: float, coins_earned: int, kills: int) -> bool:
	var prev_best: float = get_best_distance()
	var is_new_best: bool = dist_m > prev_best
	if is_new_best:
		_profile["best_distance_meters"] = dist_m
	_profile["sc"] = maxi(0, get_sc() + maxi(0, coins_earned))
	_profile["total_kills"] = get_total_kills() + maxi(0, kills)
	_profile["total_runs"] = get_total_runs() + 1
	save_profile()
	EventBus.profile_updated.emit()
	return is_new_best


func is_vehicle_unlocked(vehicle_id: StringName) -> bool:
	var list: Array = _profile.get("unlocked_vehicles", []) as Array
	return list.has(String(vehicle_id))


func get_unlocked_vehicles() -> Array:
	return (_profile.get("unlocked_vehicles", []) as Array).duplicate()


func get_equipped_vehicle_id() -> StringName:
	return StringName(str(_profile.get("equipped_vehicle_id", "car01")))


func equip_vehicle(vehicle_id: StringName) -> bool:
	if not is_vehicle_unlocked(vehicle_id):
		return false
	_profile["equipped_vehicle_id"] = String(vehicle_id)
	save_profile()
	EventBus.profile_updated.emit()
	return true


func can_buy_vehicle(vehicle_id: StringName) -> Dictionary:
	var eco: Dictionary = DataManager.get_vehicle_economy(vehicle_id)
	var req_stars: int = int(eco.get("req_stars", 0))
	var cost_sc: int = int(eco.get("cost_sc", 0))
	if is_vehicle_unlocked(vehicle_id):
		return { "ok": false, "reason": "unlocked", "req_stars": req_stars, "cost_sc": cost_sc }
	if get_stars() < req_stars:
		return { "ok": false, "reason": "stars", "req_stars": req_stars, "cost_sc": cost_sc }
	if get_sc() < cost_sc:
		return { "ok": false, "reason": "sc", "req_stars": req_stars, "cost_sc": cost_sc }
	return { "ok": true, "reason": "", "req_stars": req_stars, "cost_sc": cost_sc }


func buy_vehicle(vehicle_id: StringName) -> bool:
	var check: Dictionary = can_buy_vehicle(vehicle_id)
	if not bool(check.get("ok", false)):
		return false
	var cost_sc: int = int(check.get("cost_sc", 0))
	_profile["sc"] = get_sc() - cost_sc
	var unlocked: Array = _profile.get("unlocked_vehicles", []) as Array
	unlocked.append(String(vehicle_id))
	_profile["unlocked_vehicles"] = unlocked
	_profile["equipped_vehicle_id"] = String(vehicle_id)
	save_profile()
	EventBus.shop_purchase_completed.emit(&"vehicle", vehicle_id, cost_sc)
	EventBus.profile_updated.emit()
	return true


func get_upgrade_level(tree_id: StringName) -> int:
	var ups: Dictionary = _profile.get("upgrades", {}) as Dictionary
	return clampi(int(ups.get(String(tree_id), 1)), 1, 6)


func get_next_upgrade_cost(tree_id: StringName) -> int:
	var cur_lvl: int = get_upgrade_level(tree_id)
	if cur_lvl >= 6:
		return -1
	var tree_cfg: Dictionary = DataManager.get_upgrade_tree_config(tree_id)
	var costs: Array = tree_cfg.get("level_costs_sc", []) as Array
	var idx: int = cur_lvl - 1
	if idx < 0 or idx >= costs.size():
		return -1
	return int(costs[idx])


func buy_upgrade(tree_id: StringName) -> bool:
	var cur_lvl: int = get_upgrade_level(tree_id)
	if cur_lvl >= 6:
		return false
	var cost_sc: int = get_next_upgrade_cost(tree_id)
	if cost_sc < 0 or get_sc() < cost_sc:
		return false
	_profile["sc"] = get_sc() - cost_sc
	var ups: Dictionary = _profile.get("upgrades", {}) as Dictionary
	ups[String(tree_id)] = cur_lvl + 1
	_profile["upgrades"] = ups
	save_profile()
	EventBus.shop_purchase_completed.emit(&"upgrade", tree_id, cost_sc)
	EventBus.profile_updated.emit()
	return true


func get_item_count(item_id: StringName) -> int:
	if item_id == &"coin_doubler":
		return 1 if is_coin_doubler_owned() else 0
	var items: Dictionary = _profile.get("items", {}) as Dictionary
	return maxi(0, int(items.get(String(item_id), 0)))


func is_coin_doubler_owned() -> bool:
	return bool(_profile.get("coin_doubler_owned", false))


func buy_item(item_id: StringName) -> bool:
	var item_cfg: Dictionary = DataManager.get_item_config(item_id)
	if item_cfg.is_empty():
		return false
	var is_perm: bool = bool(item_cfg.get("permanent", false))
	if is_perm and item_id == &"coin_doubler" and is_coin_doubler_owned():
		return false
	var cost_sc: int = int(item_cfg.get("cost_sc", 0))
	if get_sc() < cost_sc:
		return false

	_profile["sc"] = get_sc() - cost_sc
	if item_id == &"coin_doubler":
		_profile["coin_doubler_owned"] = true
	else:
		var pack_qty: int = maxi(1, int(item_cfg.get("pack_qty", 1)))
		var items: Dictionary = _profile.get("items", {}) as Dictionary
		items[String(item_id)] = int(items.get(String(item_id), 0)) + pack_qty
		_profile["items"] = items

	save_profile()
	EventBus.shop_purchase_completed.emit(&"item", item_id, cost_sc)
	EventBus.profile_updated.emit()
	return true


func consume_item(item_id: StringName, qty: int = 1) -> bool:
	if qty <= 0 or get_item_count(item_id) < qty:
		return false
	var items: Dictionary = _profile.get("items", {}) as Dictionary
	items[String(item_id)] = maxi(0, int(items.get(String(item_id), 0)) - qty)
	_profile["items"] = items
	save_profile()
	EventBus.profile_updated.emit()
	return true


func get_missions_state() -> Dictionary:
	return (_profile.get("missions_state", {}) as Dictionary).duplicate(true)


func set_missions_state(state: Dictionary) -> void:
	_profile["missions_state"] = state.duplicate(true)
	save_profile()


func get_setting(key: String, default_val: Variant = null) -> Variant:
	var settings: Dictionary = _profile.get("settings", {}) as Dictionary
	return settings.get(key, default_val)


func set_setting(key: String, val: Variant) -> void:
	var settings: Dictionary = _profile.get("settings", {}) as Dictionary
	settings[key] = val
	_profile["settings"] = settings
	save_profile()
	apply_settings_to_systems()
	EventBus.profile_updated.emit()


func apply_settings_to_systems() -> void:
	var default_mode: int = InputManager.ControlMode.TILT if (OS.has_feature("android") or OS.has_feature("ios")) else InputManager.ControlMode.KEYBOARD
	InputManager.set_control_mode(int(get_setting("control_mode", default_mode)))
	InputManager.set_tilt_sensitivity(float(get_setting("tilt_sensitivity", 1.0)))
	InputManager.set_tilt_invert(bool(get_setting("tilt_invert", false)))
	InputManager.set_tilt_neutral_offset(float(get_setting("tilt_neutral_offset", 0.0)))
	AudioManager.set_master_volume(float(get_setting("sfx_volume", 1.0)))
	AudioManager.set_muted(bool(get_setting("sfx_muted", false)))
	AudioManager.set_music_volume(float(get_setting("music_volume", 0.65)))
	AudioManager.set_music_muted(bool(get_setting("music_muted", false)))
	HapticsManager.enabled = bool(get_setting("haptics_enabled", true))
	GraphicsQualityManager.apply_preset(StringName(str(get_setting("graphics_quality", "medium"))))


func _try_read_and_verify(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var raw_text: String = FileAccess.get_file_as_string(path)
	if raw_text.is_empty():
		return {}
	var jp: JSON = JSON.new()
	if jp.parse(raw_text) != OK or not (jp.data is Dictionary):
		return {}
	var env: Dictionary = jp.data as Dictionary
	if not env.has("data") or not (env["data"] is Dictionary):
		return {}
	var data_dict: Dictionary = env["data"] as Dictionary
	var expected_sum: String = str(env.get("checksum", ""))
	if expected_sum.is_empty():
		return {}
	var actual_sum: String = _compute_checksum(_canonical_json(data_dict))
	if actual_sum != expected_sum:
		push_warning("SaveManager: Checksum mismatch in '%s'." % path)
		return {}
	return data_dict


func _canonical_json(val: Variant) -> String:
	if val is Dictionary:
		var d: Dictionary = val as Dictionary
		var keys: Array = d.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		var parts: Array[String] = []
		for k: Variant in keys:
			parts.append("%s:%s" % [JSON.stringify(str(k)), _canonical_json(d[k])])
		return "{%s}" % ",".join(parts)
	elif val is Array:
		var arr: Array = val as Array
		var parts_a: Array[String] = []
		for item: Variant in arr:
			parts_a.append(_canonical_json(item))
		return "[%s]" % ",".join(parts_a)
	elif val is bool:
		return "true" if bool(val) else "false"
	elif val is int:
		return str(int(val))
	elif val is float:
		var f: float = float(val)
		if is_equal_approx(f, roundf(f)):
			return str(int(roundf(f)))
		return "%.4f" % f
	else:
		return JSON.stringify(str(val))


func _compute_checksum(payload: String) -> String:
	return (payload + "|" + CHECKSUM_SALT).sha256_text()


func _build_default_profile() -> Dictionary:
	var starter: Dictionary = {}
	if DataManager.is_loaded():
		starter = DataManager.get_economy_config().get("starter_profile", {}) as Dictionary

	var default_mode: int = InputManager.ControlMode.TILT if (OS.has_feature("android") or OS.has_feature("ios")) else InputManager.ControlMode.KEYBOARD
	var items_dict: Dictionary = (starter.get("items", {
		"super_bomb": 3,
		"headstart": 0,
		"super_headstart": 0,
		"revive": 0,
		"bounty_hunter": 0,
	}) as Dictionary).duplicate(true)

	return {
		"sc": int(starter.get("sc", 0)),
		"stars": int(starter.get("stars", 0)),
		"best_distance_meters": 0.0,
		"total_runs": 0,
		"total_kills": 0,
		"equipped_vehicle_id": str(starter.get("equipped_vehicle_id", "car01")),
		"unlocked_vehicles": (starter.get("unlocked_vehicles", ["car01"]) as Array).duplicate(),
		"upgrades": {
			"in_car_weapon": 1,
			"on_car_weapon": 1,
			"nitro_box": 1,
			"shock": 1,
			"money_bag": 1,
			"repair_kit": 1,
		},
		"items": items_dict,
		"coin_doubler_owned": bool(starter.get("coin_doubler_owned", false)),
		"missions_state": {},
		"settings": {
			"control_mode": default_mode,
			"tilt_sensitivity": 1.0,
			"tilt_invert": false,
			"tilt_neutral_offset": 0.0,
			"sfx_volume": 1.0,
			"sfx_muted": false,
			"music_volume": 0.65,
			"music_muted": false,
			"haptics_enabled": true,
			"debug_overlay_enabled": false,
			"graphics_quality": "medium",
			"touch_buttons_opacity": 0.45,
		},
	}


func _migrate_and_sanitize(raw: Dictionary) -> Dictionary:
	var def: Dictionary = _build_default_profile()
	for key: Variant in def.keys():
		if not raw.has(key):
			raw[key] = def[key]
	if not (raw["upgrades"] is Dictionary):
		raw["upgrades"] = def["upgrades"]
	if not (raw["items"] is Dictionary):
		raw["items"] = def["items"]
	if not (raw["settings"] is Dictionary):
		raw["settings"] = def["settings"]
	else:
		var raw_set: Dictionary = raw["settings"] as Dictionary
		var def_set: Dictionary = def["settings"] as Dictionary
		for skey: Variant in def_set.keys():
			if not raw_set.has(skey):
				raw_set[skey] = def_set[skey]
	if not (raw["unlocked_vehicles"] is Array) or (raw["unlocked_vehicles"] as Array).is_empty():
		raw["unlocked_vehicles"] = ["car01"]
	var unlocked: Array = raw["unlocked_vehicles"] as Array
	if not unlocked.has(str(raw.get("equipped_vehicle_id", "car01"))):
		raw["equipped_vehicle_id"] = str(unlocked[0])
	return raw
