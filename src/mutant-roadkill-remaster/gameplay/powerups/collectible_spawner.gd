class_name CollectibleSpawner
extends Node3D

## Pooled pickup spawner linked to TrackGenerator with APK guaranteed zones on straight chunks.

const PICKUP_SCENE_PATH: String = "res://gameplay/powerups/collectible_pickup.tscn"

var enabled: bool = true

var _initialized: bool = false
var _car: CarController = null
var _obs_spawner: ObstacleSpawner = null
var _normal_interval_m: float = 260.0
var _pickup_radius: float = 1.5
var _guaranteed_zones: Array = []

var _next_normal_dist: float = 240.0
var _zone_next_dist: Array[float] = []
var _active_pickups: Array[CollectiblePickup] = []
var _by_chunk: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func initialize(car: CarController, obs_spawner: ObstacleSpawner) -> void:
	_car = car
	_obs_spawner = obs_spawner
	if _initialized:
		return
	MaterialLibrary.precache_all()
	_rng.randomize()

	var pool_sz: int = 24
	if DataManager.is_loaded():
		var col_cfg: Dictionary = DataManager.get_powerups_config().get("collectibles", {}) as Dictionary
		pool_sz = int(col_cfg.get("pool_size", 24))
		_normal_interval_m = float(col_cfg.get("normal_interval_m", 260.0))
		_pickup_radius = float(col_cfg.get("pickup_radius", 1.5))
		_guaranteed_zones = col_cfg.get("guaranteed_zones", []) as Array

	var scene: PackedScene = load(PICKUP_SCENE_PATH) as PackedScene
	if scene != null:
		PoolManager.prewarm(&"collectible_pickup", scene, pool_sz, self)

	if not EventBus.chunk_spawned.is_connected(_on_chunk_spawned):
		EventBus.chunk_spawned.connect(_on_chunk_spawned)
	if not EventBus.chunk_released.is_connected(_on_chunk_released):
		EventBus.chunk_released.connect(_on_chunk_released)

	_initialized = true
	reset_spawner()


func reset_spawner() -> void:
	for p: CollectiblePickup in _active_pickups:
		PoolManager.release(p)
	_active_pickups.clear()
	_by_chunk.clear()
	_next_normal_dist = 240.0
	_zone_next_dist.clear()
	for z_var: Variant in _guaranteed_zones:
		var z: Dictionary = z_var as Dictionary
		_zone_next_dist.append(float(z.get("min_distance", 4800.0)))


func spawn_specific_pickup(kind_id: StringName, world_pos: Vector3, h_idx: int, chunk: TrackChunk = null) -> CollectiblePickup:
	var node: PoolableNode3D = PoolManager.acquire(&"collectible_pickup")
	if node == null or not (node is CollectiblePickup):
		return null
	var p: CollectiblePickup = node as CollectiblePickup
	p.configure(kind_id, world_pos, h_idx, chunk)
	_active_pickups.append(p)
	if chunk != null:
		if not _by_chunk.has(chunk):
			var arr: Array[CollectiblePickup] = []
			_by_chunk[chunk] = arr
		(_by_chunk[chunk] as Array[CollectiblePickup]).append(p)
	return p


func step_collectibles(delta: float, car: CarController, powerup_mgr: Node, vfx_pool: Node) -> void:
	if car == null:
		return

	var fwd: Vector3 = car.get_forward_vector()
	var right: Vector3 = car.get_right_vector()
	var car_hw: float = car.get_half_width()
	var car_hl: float = car.get_half_length()
	var can_collect: bool = not car.is_crashed and car.cornering_state != CarController.CorneringState.AUTO_CORNERING

	var i: int = _active_pickups.size() - 1
	while i >= 0:
		var p: CollectiblePickup = _active_pickups[i]
		if p == null or p.is_in_pool():
			_active_pickups.remove_at(i)
			i -= 1
			continue

		p.step_pickup(delta)

		var rel: Vector3 = p.global_position - car.global_position
		var dz: float = rel.dot(fwd)
		if dz < -45.0:
			_detach_from_chunk_map(p)
			_active_pickups.remove_at(i)
			PoolManager.release(p)
			i -= 1
			continue

		if can_collect:
			var dx: float = rel.dot(right)
			if absf(dz) <= (car_hl + _pickup_radius) and absf(dx) <= (car_hw + _pickup_radius):
				var picked_kind: StringName = p.kind_id
				var burst_pos: Vector3 = p.global_position + Vector3(0.0, 1.1, 0.0)
				_detach_from_chunk_map(p)
				_active_pickups.remove_at(i)
				PoolManager.release(p)
				if vfx_pool != null and vfx_pool.has_method("spawn_burst"):
					vfx_pool.spawn_burst(&"pickup_flash", burst_pos, 0.6, 2.6, CollectiblePickup._color_for_kind(picked_kind), 0.25)
				EventBus.collectible_picked.emit(picked_kind)
				if powerup_mgr != null and powerup_mgr.has_method("activate_powerup"):
					powerup_mgr.activate_powerup(picked_kind)
				i -= 1
				continue
		i -= 1


func apply_origin_shift(delta_shift: Vector3) -> void:
	for p: CollectiblePickup in _active_pickups:
		if p != null and not p.is_in_pool():
			p.apply_origin_shift(delta_shift)


func get_active_count() -> int:
	return _active_pickups.size()


func _on_chunk_spawned(chunk: TrackChunk) -> void:
	if not enabled or chunk == null:
		return
	if chunk.chunk_kind != TrackChunk.ChunkKind.STRAIGHT:
		return

	var dist_ahead: float = (_car.distance_meters if _car != null else 0.0) + 180.0
	var chosen_kind: StringName = &""

	for z_idx: int in range(_guaranteed_zones.size()):
		var zone: Dictionary = _guaranteed_zones[z_idx] as Dictionary
		var z_min: float = float(zone.get("min_distance", 0.0))
		var z_max: float = float(zone.get("max_distance", 0.0))
		var z_int: float = float(zone.get("interval_m", 500.0))
		if dist_ahead >= z_min and dist_ahead <= z_max and dist_ahead >= _zone_next_dist[z_idx]:
			_zone_next_dist[z_idx] = dist_ahead + z_int
			chosen_kind = StringName(str(zone.get("kind", "shock")))
			break

	if chosen_kind == &"" and dist_ahead >= _next_normal_dist:
		_next_normal_dist = dist_ahead + _normal_interval_m
		chosen_kind = _pick_random_kind()

	if chosen_kind == &"":
		return

	var candidate_xs: Array[float] = [_rng.randf_range(-6.0, 6.0), 0.0, -5.5, 5.5]
	for lx: float in candidate_xs:
		var world_pos: Vector3 = chunk.to_global(Vector3(lx, 0.0, -40.0))
		if _obs_spawner == null or not _obs_spawner.has_obstacle_near(world_pos, 4.0):
			spawn_specific_pickup(chosen_kind, world_pos, chunk.heading_idx, chunk)
			return


func _on_chunk_released(chunk: TrackChunk) -> void:
	if chunk == null or not _by_chunk.has(chunk):
		return
	var list: Array[CollectiblePickup] = _by_chunk[chunk] as Array[CollectiblePickup]
	for p: CollectiblePickup in list:
		if p != null and not p.is_in_pool():
			var idx: int = _active_pickups.find(p)
			if idx >= 0:
				_active_pickups.remove_at(idx)
			PoolManager.release(p)
	_by_chunk.erase(chunk)


func _detach_from_chunk_map(p: CollectiblePickup) -> void:
	var ch: TrackChunk = p.owner_chunk
	if ch == null or not _by_chunk.has(ch):
		return
	var list: Array[CollectiblePickup] = _by_chunk[ch] as Array[CollectiblePickup]
	var idx: int = list.find(p)
	if idx >= 0:
		list.remove_at(idx)


func _pick_random_kind() -> StringName:
	var kinds: Array[StringName] = [&"nitro_box", &"shock", &"in_car_weapon", &"on_car_weapon", &"money_bag"]
	if _car != null and _car.current_hp < _car.max_hp and _rng.randf() < 0.25:
		return &"repair_kit"
	return kinds[_rng.randi_range(0, kinds.size() - 1)]
