class_name ObstacleSpawner
extends Node3D

## Pooled obstacle spawner synced to TrackGenerator chunks and frontal/scrape collision checks.

var enabled: bool = true

var _initialized: bool = false
var _car: CarController = null
var _frontal_ratio: float = 0.65
var _scrape_margin: float = 1.25
var _progression: Array = []
var _patterns: Dictionary = {}
var _types: Dictionary = {}

var _active_obstacles: Array[Obstacle] = []
var _by_chunk: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func initialize(car: CarController) -> void:
	_car = car
	if _initialized:
		return
	_rng.randomize()

	var cfg: Dictionary = DataManager.get_obstacles_config()
	var col_cfg: Dictionary = cfg.get("collision", {}) as Dictionary
	_frontal_ratio = float(col_cfg.get("frontal_ratio", _frontal_ratio))
	_scrape_margin = float(col_cfg.get("scrape_margin", _scrape_margin))
	_progression = cfg.get("difficulty_progression", []) as Array
	_patterns = cfg.get("patterns", {}) as Dictionary
	_types = cfg.get("types", {}) as Dictionary

	var prewarm_cfg: Dictionary = cfg.get("pool_prewarm", {}) as Dictionary
	for type_key: Variant in _types.keys():
		var t_str: String = str(type_key)
		var t_data: Dictionary = _types[type_key] as Dictionary
		var scene_path: String = str(t_data.get("scene_path", ""))
		var scene: PackedScene = load(scene_path) as PackedScene
		var count: int = int(prewarm_cfg.get(t_str, 16))
		if scene != null:
			PoolManager.prewarm(StringName(t_str), scene, count, self)

	if not EventBus.chunk_spawned.is_connected(_on_chunk_spawned):
		EventBus.chunk_spawned.connect(_on_chunk_spawned)
	if not EventBus.chunk_released.is_connected(_on_chunk_released):
		EventBus.chunk_released.connect(_on_chunk_released)

	_initialized = true


func reset_spawner() -> void:
	for obs: Obstacle in _active_obstacles:
		PoolManager.release(obs)
	_active_obstacles.clear()
	_by_chunk.clear()


func step_obstacles(delta: float, car: CarController, combat_mgr: Node) -> void:
	if car == null:
		return

	var fwd: Vector3 = car.get_forward_vector()
	var right: Vector3 = car.get_right_vector()
	var car_hw: float = car.get_half_width()
	var car_hl: float = car.get_half_length()
	var check_collisions: bool = not car.is_crashed and car.cornering_state != CarController.CorneringState.AUTO_CORNERING

	var i: int = _active_obstacles.size() - 1
	while i >= 0:
		var obs: Obstacle = _active_obstacles[i]
		if obs == null or obs.is_in_pool():
			_active_obstacles.remove_at(i)
			i -= 1
			continue

		if obs.state == Obstacle.ObstacleState.FLYING:
			if obs.step_flying(delta):
				_active_obstacles.remove_at(i)
				PoolManager.release(obs)
			i -= 1
			continue

		if check_collisions and obs.state == Obstacle.ObstacleState.IDLE:
			var rel: Vector3 = obs.global_position - car.global_position
			var dz: float = rel.dot(fwd)
			if absf(dz) <= (car_hl + obs.half_length):
				var dx: float = rel.dot(right)
				var sum_hw: float = car_hw + obs.half_width
				if absf(dx) < sum_hw * _frontal_ratio:
					_detach_from_chunk_map(obs)
					var side_sign: float = 1.0 if dx >= 0.0 else -1.0
					obs.launch_from_hit(fwd, right, side_sign, car.current_speed)
					if car.is_invulnerable():
						if combat_mgr != null and combat_mgr.has_method("handle_obstacle_boost_smash"):
							combat_mgr.handle_obstacle_boost_smash(obs)
					elif combat_mgr != null and combat_mgr.has_method("handle_obstacle_frontal_hit"):
						combat_mgr.handle_obstacle_frontal_hit(obs, dx)
				elif absf(dx) <= (sum_hw + _scrape_margin) and not obs.scraped_by_player:
					obs.scraped_by_player = true
					var scrape_side: int = 1 if dx > 0.0 else -1
					if combat_mgr != null and combat_mgr.has_method("handle_obstacle_scrape"):
						combat_mgr.handle_obstacle_scrape(scrape_side, obs)
		i -= 1


func spawn_specific_obstacle(type_id: StringName, chunk: TrackChunk, local_x: float, local_z: float) -> Obstacle:
	if chunk == null:
		return null
	var node: PoolableNode3D = PoolManager.acquire(type_id)
	if node == null or not (node is Obstacle):
		return null
	var obs: Obstacle = node as Obstacle
	obs.place_on_chunk(chunk, local_x, local_z)
	_active_obstacles.append(obs)
	if not _by_chunk.has(chunk):
		var arr: Array[Obstacle] = []
		_by_chunk[chunk] = arr
	(_by_chunk[chunk] as Array[Obstacle]).append(obs)
	return obs


func has_obstacle_near(world_pos: Vector3, min_dist: float) -> bool:
	var min_sq: float = min_dist * min_dist
	for obs: Obstacle in _active_obstacles:
		if obs != null and not obs.is_in_pool() and obs.state == Obstacle.ObstacleState.IDLE:
			var dx: float = obs.global_position.x - world_pos.x
			var dz: float = obs.global_position.z - world_pos.z
			if (dx * dx + dz * dz) <= min_sq:
				return true
	return false


func apply_origin_shift(delta_shift: Vector3) -> void:
	for obs: Obstacle in _active_obstacles:
		if obs != null and not obs.is_in_pool():
			obs.apply_origin_shift(delta_shift)


func get_active_count() -> int:
	return _active_obstacles.size()


func launch_obstacles_in_radius(center: Vector3, radius: float, fwd: Vector3, right: Vector3) -> int:
	var rad_sq: float = radius * radius
	var count: int = 0
	for obs: Obstacle in _active_obstacles:
		if obs != null and not obs.is_in_pool() and obs.state == Obstacle.ObstacleState.IDLE:
			var dx: float = obs.global_position.x - center.x
			var dz: float = obs.global_position.z - center.z
			if (dx * dx + dz * dz) <= rad_sq:
				_detach_from_chunk_map(obs)
				var sgn: float = 1.0 if dx >= 0.0 else -1.0
				obs.launch_from_hit(fwd, right, sgn, 75.0)
				count += 1
	return count


func get_current_difficulty_tier(dist_m: float) -> String:
	var tier: String = "easy_guide"
	for entry_var: Variant in _progression:
		var entry: Dictionary = entry_var as Dictionary
		if dist_m >= float(entry.get("min_distance", 0.0)):
			tier = str(entry.get("tier", tier))
	return tier


func _on_chunk_spawned(chunk: TrackChunk) -> void:
	if not enabled or chunk == null:
		return
	if chunk.chunk_kind != TrackChunk.ChunkKind.STRAIGHT:
		return

	var dist_m: float = _car.distance_meters if _car != null else 0.0
	var tier_name: String = get_current_difficulty_tier(dist_m)
	var tier_patterns: Array = _patterns.get(tier_name, []) as Array
	if tier_patterns.is_empty():
		return

	var pat_idx: int = _rng.randi_range(0, tier_patterns.size() - 1)
	var pattern: Array = tier_patterns[pat_idx] as Array
	for item_var: Variant in pattern:
		var item: Dictionary = item_var as Dictionary
		var type_id: StringName = StringName(str(item.get("type", "obs_wrecked_car")))
		var lx: float = float(item.get("x", 0.0))
		var lz: float = float(item.get("z", -40.0))
		spawn_specific_obstacle(type_id, chunk, lx, lz)


func _on_chunk_released(chunk: TrackChunk) -> void:
	if chunk == null or not _by_chunk.has(chunk):
		return
	var list: Array[Obstacle] = _by_chunk[chunk] as Array[Obstacle]
	for obs: Obstacle in list:
		if obs != null and not obs.is_in_pool() and obs.state == Obstacle.ObstacleState.IDLE:
			var idx: int = _active_obstacles.find(obs)
			if idx >= 0:
				_active_obstacles.remove_at(idx)
			PoolManager.release(obs)
	_by_chunk.erase(chunk)


func _detach_from_chunk_map(obs: Obstacle) -> void:
	var ch: TrackChunk = obs.owner_chunk
	if ch == null or not _by_chunk.has(ch):
		return
	var list: Array[Obstacle] = _by_chunk[ch] as Array[Obstacle]
	var idx: int = list.find(obs)
	if idx >= 0:
		list.remove_at(idx)
