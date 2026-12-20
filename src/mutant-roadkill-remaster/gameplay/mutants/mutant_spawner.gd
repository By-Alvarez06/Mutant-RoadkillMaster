class_name MutantSpawner
extends Node3D

## Pooled mutant spawner implementing start_ground_mutants, LuckyMutant windows, and 13 distance tiers.

const MUTANT_SCENE_PATH: String = "res://gameplay/mutants/mutant.tscn"

var enabled: bool = true

var _initialized: bool = false
var _settings: Dictionary = {}
var _drag_levels: Dictionary = {}
var _start_ground: Array = []
var _special_spawns: Array = []
var _wave_tiers: Array = []
var _max_active: int = 20

var _active_mutants: Array[Mutant] = []
var _next_spawn_distance: float = 200.0
var _special_done: Array[bool] = []
var _start_spawned: bool = false
var _debug_spawn_side: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func initialize() -> void:
	if _initialized:
		return
	_rng.randomize()

	var cfg: Dictionary = DataManager.get_mutants_config()
	MaterialLibrary.precache_all(cfg.get("mutants", []) as Array)
	_settings = cfg.get("settings", {}) as Dictionary
	_drag_levels = cfg.get("drag_attack_levels", {}) as Dictionary
	_start_ground = cfg.get("start_ground_mutants", []) as Array
	_special_spawns = cfg.get("special_spawns", []) as Array
	_wave_tiers = cfg.get("wave_tiers", []) as Array
	_max_active = int(_settings.get("max_active", 20))

	var pool_sz: int = int(_settings.get("pool_size", 28))
	var scene: PackedScene = load(MUTANT_SCENE_PATH) as PackedScene
	if scene != null:
		PoolManager.prewarm(&"mutant_unit", scene, pool_sz, self)

	_initialized = true


func reset_spawner() -> void:
	for m: Mutant in _active_mutants:
		PoolManager.release(m)
	_active_mutants.clear()
	_next_spawn_distance = 200.0
	_start_spawned = false
	_special_done.clear()
	for _i: int in range(_special_spawns.size()):
		_special_done.append(false)


func step_spawner(delta: float, car: CarController, track_gen: TrackGenerator, obs_spawner: ObstacleSpawner, combat_mgr: Node) -> void:
	if car == null:
		return

	var i: int = _active_mutants.size() - 1
	while i >= 0:
		var m: Mutant = _active_mutants[i]
		if m == null or m.is_in_pool():
			_active_mutants.remove_at(i)
			i -= 1
			continue
		if m.step_mutant(delta, car, combat_mgr):
			_active_mutants.remove_at(i)
			PoolManager.release(m)
		i -= 1

	if not enabled or car.is_crashed:
		return

	# Initial ground mutants
	if not _start_spawned and car.distance_meters >= 5.0:
		_start_spawned = true
		for entry_var: Variant in _start_ground:
			var entry: Dictionary = entry_var as Dictionary
			var m_id: StringName = StringName(str(entry.get("id", "Mutant_lv1")))
			var dist_a: float = float(entry.get("distance_ahead", 120.0))
			var lx: float = float(entry.get("x", 0.0))
			_try_spawn_ahead(m_id, dist_a, lx, car, track_gen, obs_spawner)

	# Special LuckyMutant spawns
	for s_idx: int in range(_special_spawns.size()):
		if s_idx < _special_done.size() and not _special_done[s_idx]:
			var sp: Dictionary = _special_spawns[s_idx] as Dictionary
			var s_dist: float = float(sp.get("start_distance", 50.0))
			if car.distance_meters >= s_dist:
				_special_done[s_idx] = true
				var m_id: StringName = StringName(str(sp.get("id", "LuckyMutant")))
				_try_spawn_ahead(m_id, 110.0, _rng.randf_range(-8.0, 8.0), car, track_gen, obs_spawner)

	# Main 13-tier wave curve
	if car.distance_meters >= _next_spawn_distance and _active_mutants.size() < _max_active:
		var tier: Dictionary = get_active_tier(car.distance_meters)
		if not tier.is_empty():
			var chosen_id: StringName = _pick_weighted_mutant(tier.get("weights", []) as Array)
			var lx: float = _rng.randf_range(-9.5, 9.5)
			if _try_spawn_ahead(chosen_id, 115.0, lx, car, track_gen, obs_spawner):
				var int_min: float = float(tier.get("interval_min", 50.0))
				var int_max: float = float(tier.get("interval_max", 60.0))
				_next_spawn_distance = car.distance_meters + _rng.randf_range(int_min, int_max)
			else:
				# Retry soon when a corner was blocking the spawn point
				_next_spawn_distance = car.distance_meters + 12.0


func spawn_specific_mutant(mutant_id: StringName, world_pos: Vector3, h_idx: int) -> Mutant:
	var data: Dictionary = DataManager.get_mutant_data(mutant_id)
	if data.is_empty():
		return null
	var node: PoolableNode3D = PoolManager.acquire(&"mutant_unit")
	if node == null or not (node is Mutant):
		return null
	var m: Mutant = node as Mutant
	m.configure(data, world_pos, h_idx, _settings, _drag_levels)
	_active_mutants.append(m)
	return m


func debug_spawn_ahead(mutant_id: StringName, car: CarController, track_gen: TrackGenerator, obs_spawner: ObstacleSpawner) -> Mutant:
	if car == null or car.is_crashed:
		return null
	var data: Dictionary = DataManager.get_mutant_data(mutant_id)
	if data.is_empty():
		return null
	var arch: StringName = StringName(str(data.get("archetype", "jumper")))
	var local_x: float = clampf(car.lateral_offset, -4.0, 4.0)
	if arch != &"bomber":
		_debug_spawn_side = -_debug_spawn_side
		local_x = clampf(car.lateral_offset + float(_debug_spawn_side) * 3.0, -8.0, 8.0)

	var spawn_pos: Vector3 = car.global_position + car.get_forward_vector() * 65.0
	var spawn_heading: int = car.heading_idx
	if track_gen != null:
		var pt: Dictionary = track_gen.get_spawn_point_ahead(car.global_position, car.heading_idx, 65.0)
		if bool(pt.get("valid", false)):
			spawn_heading = int(pt.get("heading_idx", car.heading_idx))
			var center_pos: Vector3 = pt.get("world_pos", spawn_pos) as Vector3
			spawn_pos = center_pos + TrackChunk.heading_to_right(spawn_heading) * local_x
		else:
			spawn_pos += TrackChunk.heading_to_right(spawn_heading) * local_x
	if obs_spawner != null and obs_spawner.has_obstacle_near(spawn_pos, 3.5):
		spawn_pos -= TrackChunk.heading_to_right(spawn_heading) * (local_x * 0.5)
	return spawn_specific_mutant(mutant_id, spawn_pos, spawn_heading)


func get_active_tier(distance: float) -> Dictionary:
	var active_tier: Dictionary = {}
	for t_var: Variant in _wave_tiers:
		var t: Dictionary = t_var as Dictionary
		if distance >= float(t.get("born_distance", 0.0)):
			active_tier = t
	if active_tier.is_empty() and not _wave_tiers.is_empty():
		active_tier = _wave_tiers[0] as Dictionary
	return active_tier


func get_active_tier_name(distance: float) -> String:
	var t: Dictionary = get_active_tier(distance)
	return str(t.get("name", "0-1"))


func apply_origin_shift(delta_shift: Vector3) -> void:
	for m: Mutant in _active_mutants:
		if m != null and not m.is_in_pool():
			m.apply_origin_shift(delta_shift)


func get_active_count() -> int:
	return _active_mutants.size()


func get_active_mutants() -> Array[Mutant]:
	return _active_mutants


func _try_spawn_ahead(mutant_id: StringName, dist_ahead: float, local_x: float, car: CarController, track_gen: TrackGenerator, obs_spawner: ObstacleSpawner) -> bool:
	if track_gen == null:
		return false
	var pt: Dictionary = track_gen.get_spawn_point_ahead(car.global_position, car.heading_idx, dist_ahead)
	if not bool(pt.get("valid", false)):
		return false
	var h_idx: int = int(pt.get("heading_idx", car.heading_idx))
	var center_pos: Vector3 = pt.get("world_pos", Vector3.ZERO) as Vector3
	var right: Vector3 = TrackChunk.heading_to_right(h_idx)
	var candidate_pos: Vector3 = center_pos + right * local_x
	if obs_spawner != null and obs_spawner.has_obstacle_near(candidate_pos, 4.0):
		candidate_pos = center_pos - right * local_x
		if obs_spawner.has_obstacle_near(candidate_pos, 4.0):
			return false
	return spawn_specific_mutant(mutant_id, candidate_pos, h_idx) != null


func _pick_weighted_mutant(weights: Array) -> StringName:
	if weights.is_empty():
		return &"WanderMutant"
	var total: float = 0.0
	for w_var: Variant in weights:
		total += float((w_var as Dictionary).get("percent", 0.0))
	var r: float = _rng.randf() * maxf(0.001, total)
	var accum: float = 0.0
	for w_var: Variant in weights:
		var w: Dictionary = w_var as Dictionary
		accum += float(w.get("percent", 0.0))
		if r <= accum:
			return StringName(str(w.get("id", "WanderMutant")))
	return StringName(str((weights[weights.size() - 1] as Dictionary).get("id", "WanderMutant")))
