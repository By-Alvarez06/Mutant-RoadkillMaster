extends Node

## Tracks 3 concurrent offline missions (single-run + cumulative) via EventBus and grants SC/Stars.

var _catalog: Array = []
var _active_slots: int = 3
var _active_missions: Array[Dictionary] = []
var _completed_ids: Array[String] = []
var _cumulative_stats: Dictionary = {}
var _run_stats: Dictionary = {}
var _run_completed_log: Array[Dictionary] = []
var _last_dist_reported: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_catalog()
	reload_from_save()
	_connect_events()


func reload_from_save() -> void:
	_load_catalog()
	var saved: Dictionary = SaveManager.get_missions_state()
	_active_missions.clear()
	_completed_ids.clear()
	_cumulative_stats = (saved.get("cumulative_stats", {}) as Dictionary).duplicate()

	for cid_var: Variant in (saved.get("completed_ids", []) as Array):
		_completed_ids.append(str(cid_var))

	var saved_active: Array = saved.get("active", []) as Array
	for m_var: Variant in saved_active:
		if m_var is Dictionary:
			_active_missions.append((m_var as Dictionary).duplicate(true))

	_fill_missing_slots()
	_persist_state()
	EventBus.mission_progress_updated.emit(get_active_missions())


func get_active_missions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in _active_missions:
		out.append(m.duplicate(true))
	return out


func get_run_completed_missions() -> Array[Dictionary]:
	return _run_completed_log.duplicate(true)


func _load_catalog() -> void:
	if not DataManager.is_loaded():
		return
	var cfg: Dictionary = DataManager.get_missions_config()
	_active_slots = maxi(1, int(cfg.get("active_slots", 3)))
	_catalog = cfg.get("missions", []) as Array


func _connect_events() -> void:
	EventBus.run_started.connect(_on_run_started)
	EventBus.run_distance_updated.connect(_on_run_distance_updated)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.corner_turn_executed.connect(_on_corner_turn_executed)
	EventBus.perfect_action_triggered.connect(_on_perfect_action_triggered)
	EventBus.super_bomb_triggered.connect(_on_super_bomb_triggered)
	EventBus.shop_purchase_completed.connect(_on_shop_purchase_completed)
	EventBus.run_ended.connect(_on_run_ended)


func _on_run_started(_vehicle_id: StringName) -> void:
	_run_stats.clear()
	_run_completed_log.clear()
	_last_dist_reported = 0.0
	for m: Dictionary in _active_missions:
		if str(m.get("scope", "run")) == "run":
			m["progress"] = 0.0
	EventBus.mission_progress_updated.emit(get_active_missions())


func _on_run_ended(_summary: Dictionary) -> void:
	_persist_state()


func _on_run_distance_updated(dist_m: float, _spd: float) -> void:
	var delta_d: float = maxf(0.0, dist_m - _last_dist_reported)
	_last_dist_reported = dist_m
	_run_stats["run_distance"] = dist_m
	_cumulative_stats["total_distance"] = float(_cumulative_stats.get("total_distance", 0.0)) + delta_d
	_evaluate_progress(false)


func _on_enemy_killed(_id: StringName, hurt_type: StringName, _sc: int, _en: float) -> void:
	_run_stats["run_kills"] = float(_run_stats.get("run_kills", 0.0)) + 1.0
	_cumulative_stats["total_kills"] = float(_cumulative_stats.get("total_kills", 0.0)) + 1.0
	if hurt_type == &"obstacle":
		_run_stats["run_scrapes"] = float(_run_stats.get("run_scrapes", 0.0)) + 1.0
		_cumulative_stats["total_scrapes"] = float(_cumulative_stats.get("total_scrapes", 0.0)) + 1.0
	_evaluate_progress(false)


func _on_corner_turn_executed(_dir: int, is_perfect: bool) -> void:
	if is_perfect:
		_run_stats["run_perfect_drifts"] = float(_run_stats.get("run_perfect_drifts", 0.0)) + 1.0
		_cumulative_stats["total_perfect_drifts"] = float(_cumulative_stats.get("total_perfect_drifts", 0.0)) + 1.0
		_evaluate_progress(false)


func _on_perfect_action_triggered(action_id: StringName) -> void:
	if action_id == &"miss_explosion":
		_run_stats["run_near_misses"] = float(_run_stats.get("run_near_misses", 0.0)) + 1.0
		_evaluate_progress(false)
	elif action_id == &"break_attack":
		_run_stats["run_break_attacks"] = float(_run_stats.get("run_break_attacks", 0.0)) + 1.0
		_evaluate_progress(false)


func _on_super_bomb_triggered(_origin: Vector3, _kills: int) -> void:
	_cumulative_stats["total_super_bombs"] = float(_cumulative_stats.get("total_super_bombs", 0.0)) + 1.0
	_evaluate_progress(true)


func _on_shop_purchase_completed(category: StringName, _item_id: StringName, _cost_sc: int) -> void:
	if category == &"upgrade":
		_cumulative_stats["total_upgrades_bought"] = float(_cumulative_stats.get("total_upgrades_bought", 0.0)) + 1.0
	elif category == &"vehicle":
		_cumulative_stats["total_vehicles_owned"] = float(SaveManager.get_unlocked_vehicles().size())
	_evaluate_progress(true)


func _evaluate_progress(persist_progress_only: bool = true) -> void:
	if _active_missions.is_empty():
		return

	var changed: bool = false
	var completed_any: bool = false
	for i: int in range(_active_missions.size()):
		var m: Dictionary = _active_missions[i]
		var stat_key: String = str(m.get("stat", ""))
		var scope: String = str(m.get("scope", "run"))
		var target: float = maxf(1.0, float(m.get("target", 1.0)))

		var cur_val: float = 0.0
		if stat_key == "total_vehicles_owned":
			cur_val = float(SaveManager.get_unlocked_vehicles().size())
		elif scope == "run":
			cur_val = float(_run_stats.get(stat_key, 0.0))
		else:
			var base_val: float = float(m.get("baseline", 0.0))
			cur_val = maxf(0.0, float(_cumulative_stats.get(stat_key, 0.0)) - base_val)

		if not is_equal_approx(float(m.get("progress", 0.0)), minf(cur_val, target)):
			m["progress"] = minf(cur_val, target)
			changed = true

		if cur_val >= target:
			_complete_slot(i)
			changed = true
			completed_any = true

	if changed:
		if completed_any or persist_progress_only:
			_persist_state()
		EventBus.mission_progress_updated.emit(get_active_missions())


func _complete_slot(slot_idx: int) -> void:
	var m: Dictionary = _active_missions[slot_idx]
	var mid: String = str(m.get("id", ""))
	var title: String = str(m.get("title", "Mission"))
	var r_sc: int = int(m.get("reward_sc", 100))
	var r_stars: int = int(m.get("reward_stars", 1))

	if not _completed_ids.has(mid):
		_completed_ids.append(mid)

	_run_completed_log.append({
		"id": mid,
		"title": title,
		"reward_sc": r_sc,
		"reward_stars": r_stars,
	})

	SaveManager.add_sc(r_sc)
	SaveManager.add_stars(r_stars)
	EventBus.mission_completed.emit(StringName(mid), title, r_sc, r_stars)

	# Replace completed slot with next eligible mission from catalog
	var next_m: Dictionary = _pick_next_mission()
	if not next_m.is_empty():
		_active_missions[slot_idx] = next_m
	else:
		_completed_ids.clear()
		_active_missions[slot_idx] = _pick_next_mission()


func _fill_missing_slots() -> void:
	while _active_missions.size() < _active_slots:
		var next_m: Dictionary = _pick_next_mission()
		if next_m.is_empty():
			break
		_active_missions.append(next_m)


func _pick_next_mission() -> Dictionary:
	var active_ids: Array[String] = []
	for m: Dictionary in _active_missions:
		active_ids.append(str(m.get("id", "")))

	for entry_var: Variant in _catalog:
		var entry: Dictionary = entry_var as Dictionary
		var mid: String = str(entry.get("id", ""))
		if active_ids.has(mid) or _completed_ids.has(mid):
			continue
		return _instantiate_mission(entry)

	# Cycle fallback if all missions were completed once
	for entry_var: Variant in _catalog:
		var entry: Dictionary = entry_var as Dictionary
		var mid: String = str(entry.get("id", ""))
		if not active_ids.has(mid):
			return _instantiate_mission(entry)
	return {}


func _instantiate_mission(tpl: Dictionary) -> Dictionary:
	var stat_key: String = str(tpl.get("stat", ""))
	var scope: String = str(tpl.get("scope", "run"))
	var baseline: float = 0.0
	if scope == "cumulative" and stat_key != "total_vehicles_owned":
		baseline = float(_cumulative_stats.get(stat_key, 0.0))
	return {
		"id": str(tpl.get("id", "")),
		"title": str(tpl.get("title", "")),
		"description": str(tpl.get("description", "")),
		"stat": stat_key,
		"target": float(tpl.get("target", 1.0)),
		"scope": scope,
		"reward_sc": int(tpl.get("reward_sc", 100)),
		"reward_stars": int(tpl.get("reward_stars", 1)),
		"baseline": baseline,
		"progress": 0.0,
	}


func _persist_state() -> void:
	SaveManager.set_missions_state({
		"active": _active_missions,
		"completed_ids": _completed_ids,
		"cumulative_stats": _cumulative_stats,
	})
