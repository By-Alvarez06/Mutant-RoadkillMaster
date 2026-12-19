class_name TrackGenerator
extends Node3D

## Procedural cardinal road generator with PoolManager recycling, CornerT previews, and Floating Origin.

const SCENE_PATHS: Dictionary = {
	&"straight_city": "res://gameplay/track/chunk_straight_city.tscn",
	&"straight_desert": "res://gameplay/track/chunk_straight_desert.tscn",
	&"transition_city_desert": "res://gameplay/track/chunk_transition_city_desert.tscn",
	&"transition_desert_city": "res://gameplay/track/chunk_transition_desert_city.tscn",
	&"corner_left": "res://gameplay/track/chunk_corner_left.tscn",
	&"corner_right": "res://gameplay/track/chunk_corner_right.tscn",
	&"corner_t": "res://gameplay/track/chunk_corner_t.tscn",
}

var _initialized: bool = false
var _chunks_ahead: int = 6
var _chunks_behind: int = 1
var _corner_t_preview_chunks: int = 2
var _straight_length: float = 80.0
var _level_sequence: Array = []

var _main_chain: Array[TrackChunk] = []
var _t_left_preview: Array[TrackChunk] = []
var _t_right_preview: Array[TrackChunk] = []
var _discarded_branch: Array[TrackChunk] = []

var _seq_index: int = 0
var _seq_loop_count: int = 0
var _seq_chunks_emitted: int = 0
var _chunks_since_last_turn: int = 0
var _next_turn_target: int = 6
var _current_biome: StringName = &"city"
var _last_emitted_biome: StringName = &"city"

var _frontier_pos: Vector3 = Vector3.ZERO
var _frontier_heading: int = 0
var _waiting_t_choice: bool = false
var _pending_t_chunk: TrackChunk = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func initialize() -> void:
	if _initialized:
		return
	_rng.randomize()

	var cfg: Dictionary = DataManager.get_track_config()
	_chunks_ahead = int(cfg.get("chunks_ahead", 6))
	_chunks_behind = int(cfg.get("chunks_behind", 1))
	_corner_t_preview_chunks = int(cfg.get("corner_t_preview_chunks", 2))
	_straight_length = float(cfg.get("straight_chunk_length", 80.0))
	_level_sequence = cfg.get("level_sequence", []) as Array

	var prewarm_cfg: Dictionary = cfg.get("pool_prewarm", {}) as Dictionary
	for pid_variant: Variant in SCENE_PATHS.keys():
		var pid: StringName = pid_variant as StringName
		var path: String = str(SCENE_PATHS[pid])
		var scene: PackedScene = load(path) as PackedScene
		var count: int = int(prewarm_cfg.get(String(pid), 4))
		if scene != null:
			PoolManager.prewarm(pid, scene, count, self)

	_initialized = true


func reset_track() -> void:
	if not _initialized:
		initialize()

	_release_array(_main_chain)
	_release_array(_t_left_preview)
	_release_array(_t_right_preview)
	_release_array(_discarded_branch)

	_seq_index = 0
	_seq_loop_count = 0
	_seq_chunks_emitted = 0
	_chunks_since_last_turn = 0
	_waiting_t_choice = false
	_pending_t_chunk = null
	_frontier_pos = Vector3.ZERO
	_frontier_heading = 0
	_current_biome = &"city"
	_last_emitted_biome = &"city"
	_roll_next_turn_target()

	# Place 1 trailing straight chunk behind player origin (z = +80 -> 0) and 1 starting chunk (z = 0 -> -80).
	var back_chunk: TrackChunk = _acquire_chunk(&"straight_city")
	if back_chunk != null:
		back_chunk.place_at(Vector3(0.0, 0.0, _straight_length), 0)
		_main_chain.append(back_chunk)

	var start_chunk: TrackChunk = _acquire_chunk(&"straight_city")
	if start_chunk != null:
		start_chunk.place_at(Vector3.ZERO, 0)
		_main_chain.append(start_chunk)
		_frontier_pos = start_chunk.get_exit_world_pos(0)
		_seq_chunks_emitted = 1
		_chunks_since_last_turn = 1

	_fill_ahead(0)
	EventBus.biome_changed.emit(_current_biome)


func update_track(player_pos: Vector3, player_heading_idx: int) -> void:
	if _main_chain.is_empty():
		return

	var player_idx: int = _find_player_chunk_index(player_pos)
	if player_idx >= 0 and player_idx < _main_chain.size():
		var cur_chunk: TrackChunk = _main_chain[player_idx]
		if cur_chunk.biome_id != _current_biome:
			_current_biome = cur_chunk.biome_id
			EventBus.biome_changed.emit(_current_biome)

	# Recycle old chunks behind player keeping _chunks_behind visible.
	while player_idx > _chunks_behind and _main_chain.size() > 2:
		var old_chunk: TrackChunk = _main_chain.pop_front()
		EventBus.chunk_released.emit(old_chunk)
		PoolManager.release(old_chunk)
		player_idx -= 1

	# Recycle discarded CornerT branch once player has cleared the turn and moved past it.
	if not _discarded_branch.is_empty() and player_idx >= 0:
		var cur: TrackChunk = _main_chain[player_idx]
		if not cur.is_corner() and cur.heading_idx == player_heading_idx:
			var dist_into_cur: float = (player_pos - cur.entry_world_pos).dot(TrackChunk.heading_to_forward(cur.heading_idx))
			if dist_into_cur > 15.0:
				_release_array(_discarded_branch)

	_fill_ahead(maxi(0, player_idx))


func commit_corner_turn(corner_chunk: TrackChunk, direction: int) -> void:
	if corner_chunk == null:
		return
	corner_chunk.corner_resolved = true
	corner_chunk.chosen_turn_dir = direction

	if corner_chunk == _pending_t_chunk:
		var chosen_list: Array[TrackChunk] = _t_left_preview if direction < 0 else _t_right_preview
		var other_list: Array[TrackChunk] = _t_right_preview if direction < 0 else _t_left_preview

		for ch: TrackChunk in chosen_list:
			_main_chain.append(ch)
		chosen_list.clear()

		for och: TrackChunk in other_list:
			_discarded_branch.append(och)
		other_list.clear()

		if not _main_chain.is_empty():
			var tail: TrackChunk = _main_chain[_main_chain.size() - 1]
			_frontier_pos = tail.get_exit_world_pos(0)
			_frontier_heading = tail.heading_idx

		_waiting_t_choice = false
		_pending_t_chunk = null
		_fill_ahead(maxi(0, _find_player_chunk_index(corner_chunk.entry_world_pos)))


func get_next_unresolved_corner(player_pos: Vector3, player_heading_idx: int) -> TrackChunk:
	for chunk: TrackChunk in _main_chain:
		if chunk.is_corner() and not chunk.corner_resolved and chunk.heading_idx == player_heading_idx:
			var fwd: Vector3 = TrackChunk.heading_to_forward(player_heading_idx)
			var dist: float = (chunk.get_corner_center_world() - player_pos).dot(fwd)
			if dist > -5.0:
				return chunk
	return null


func apply_origin_shift(delta_shift: Vector3) -> void:
	_frontier_pos += delta_shift
	for ch: TrackChunk in _main_chain:
		ch.apply_origin_shift(delta_shift)
	for ch_l: TrackChunk in _t_left_preview:
		ch_l.apply_origin_shift(delta_shift)
	for ch_r: TrackChunk in _t_right_preview:
		ch_r.apply_origin_shift(delta_shift)
	for ch_d: TrackChunk in _discarded_branch:
		ch_d.apply_origin_shift(delta_shift)


func get_active_chunk_count() -> int:
	return _main_chain.size() + _t_left_preview.size() + _t_right_preview.size() + _discarded_branch.size()


func get_current_biome() -> StringName:
	return _current_biome


## Finds a straight-road world position distance_ahead meters in front of the player.
func get_spawn_point_ahead(player_pos: Vector3, _player_heading_idx: int, distance_ahead: float) -> Dictionary:
	if _main_chain.is_empty():
		return {"valid": false}
	var p_idx: int = _find_player_chunk_index(player_pos)
	if p_idx < 0:
		return {"valid": false}

	var cur: TrackChunk = _main_chain[p_idx]
	if cur.is_corner():
		return {"valid": false}

	var local_p: Vector3 = cur.to_local(player_pos)
	var dist_left_in_cur: float = maxf(0.0, cur.chunk_length - maxf(0.0, -local_p.z))
	if distance_ahead <= dist_left_in_cur:
		var target_z: float = local_p.z - distance_ahead
		if target_z <= -8.0 and target_z >= -(cur.chunk_length - 8.0):
			return {
				"valid": true,
				"chunk": cur,
				"world_pos": cur.to_global(Vector3(0.0, 0.0, target_z)),
				"heading_idx": cur.heading_idx,
				"local_z": target_z,
			}
		return {"valid": false}

	var accum: float = dist_left_in_cur
	for i: int in range(p_idx + 1, _main_chain.size()):
		var ch: TrackChunk = _main_chain[i]
		if ch.is_corner():
			# Do not spawn across or inside a corner until player clears it.
			return {"valid": false}
		if accum + ch.chunk_length >= distance_ahead:
			var into_ch: float = distance_ahead - accum
			var local_z: float = -into_ch
			if local_z <= -8.0 and local_z >= -(ch.chunk_length - 8.0):
				return {
					"valid": true,
					"chunk": ch,
					"world_pos": ch.to_global(Vector3(0.0, 0.0, local_z)),
					"heading_idx": ch.heading_idx,
					"local_z": local_z,
				}
			return {"valid": false}
		accum += ch.chunk_length

	return {"valid": false}


func _fill_ahead(player_idx: int) -> void:
	if _level_sequence.is_empty():
		return

	var safety: int = 0
	while not _waiting_t_choice and (_main_chain.size() - 1 - player_idx) < _chunks_ahead and safety < 16:
		safety += 1
		var pid: StringName = _pick_next_pool_id()
		var chunk: TrackChunk = _acquire_chunk(pid)
		if chunk == null:
			break

		chunk.place_at(_frontier_pos, _frontier_heading)
		_main_chain.append(chunk)
		EventBus.chunk_spawned.emit(chunk)

		if chunk.chunk_kind == TrackChunk.ChunkKind.CORNER_T:
			_waiting_t_choice = true
			_pending_t_chunk = chunk
			_spawn_t_previews(chunk)
			_chunks_since_last_turn = 0
			_roll_next_turn_target()
		elif chunk.chunk_kind == TrackChunk.ChunkKind.CORNER_LEFT:
			_frontier_pos = chunk.get_exit_world_pos(-1)
			_frontier_heading = chunk.get_exit_heading_idx(-1)
			_chunks_since_last_turn = 0
			_roll_next_turn_target()
		elif chunk.chunk_kind == TrackChunk.ChunkKind.CORNER_RIGHT:
			_frontier_pos = chunk.get_exit_world_pos(1)
			_frontier_heading = chunk.get_exit_heading_idx(1)
			_chunks_since_last_turn = 0
			_roll_next_turn_target()
		else:
			_frontier_pos = chunk.get_exit_world_pos(0)
			_chunks_since_last_turn += 1


func _spawn_t_previews(t_chunk: TrackChunk) -> void:
	var left_pos: Vector3 = t_chunk.get_exit_world_pos(-1)
	var left_h: int = t_chunk.get_exit_heading_idx(-1)
	for _i: int in range(_corner_t_preview_chunks):
		var ch_l: TrackChunk = _acquire_chunk(&"straight_city")
		if ch_l == null:
			break
		ch_l.place_at(left_pos, left_h)
		_t_left_preview.append(ch_l)
		EventBus.chunk_spawned.emit(ch_l)
		left_pos = ch_l.get_exit_world_pos(0)

	var right_pos: Vector3 = t_chunk.get_exit_world_pos(1)
	var right_h: int = t_chunk.get_exit_heading_idx(1)
	for _j: int in range(_corner_t_preview_chunks):
		var ch_r: TrackChunk = _acquire_chunk(&"straight_city")
		if ch_r == null:
			break
		ch_r.place_at(right_pos, right_h)
		_t_right_preview.append(ch_r)
		EventBus.chunk_spawned.emit(ch_r)
		right_pos = ch_r.get_exit_world_pos(0)


func _pick_next_pool_id() -> StringName:
	var block: Dictionary = _level_sequence[_seq_index] as Dictionary
	var target_biome: StringName = StringName(str(block.get("biome", "city")))

	if target_biome != _last_emitted_biome:
		var trans_pid: StringName = &"transition_city_desert" if target_biome == &"desert" else &"transition_desert_city"
		_last_emitted_biome = target_biome
		return trans_pid

	var turn_min: int = int(block.get("turn_interval_min", -1))
	var chosen_pid: StringName = &"straight_desert" if target_biome == &"desert" else &"straight_city"

	if turn_min > 0 and _chunks_since_last_turn >= _next_turn_target:
		var l_prob: float = float(block.get("left_prob", 0.35))
		var r_prob: float = float(block.get("right_prob", 0.35))
		var roll: float = _rng.randf()
		if roll < l_prob:
			chosen_pid = &"corner_left"
		elif roll < l_prob + r_prob:
			chosen_pid = &"corner_right"
		else:
			chosen_pid = &"corner_t"

	_advance_sequence(block)
	return chosen_pid


func _advance_sequence(block: Dictionary) -> void:
	_seq_chunks_emitted += 1
	var per_loop: int = int(block.get("chunks_per_loop", 6))
	var loops_limit: int = int(block.get("loops", 1))
	if _seq_chunks_emitted >= per_loop:
		_seq_chunks_emitted = 0
		_seq_loop_count += 1
		if loops_limit > 0 and _seq_loop_count >= loops_limit:
			_seq_loop_count = 0
			if _seq_index + 1 < _level_sequence.size():
				_seq_index += 1
				_roll_next_turn_target()


func _roll_next_turn_target() -> void:
	if _level_sequence.is_empty():
		_next_turn_target = 6
		return
	var block: Dictionary = _level_sequence[_seq_index] as Dictionary
	var t_min: int = int(block.get("turn_interval_min", -1))
	var t_max: int = int(block.get("turn_interval_max", -1))
	if t_min <= 0:
		_next_turn_target = 999999
	elif t_max <= t_min:
		_next_turn_target = t_min
	else:
		_next_turn_target = _rng.randi_range(t_min, t_max)


func _find_player_chunk_index(player_pos: Vector3) -> int:
	for i: int in range(_main_chain.size()):
		var ch: TrackChunk = _main_chain[i]
		var local_p: Vector3 = ch.to_local(player_pos)
		if ch.is_corner():
			if local_p.z <= 2.0 and local_p.z >= -65.0 and absf(local_p.x) <= 52.0:
				return i
		else:
			if local_p.z <= 2.0 and local_p.z >= -(ch.chunk_length + 2.0) and absf(local_p.x) <= 20.0:
				return i
	return -1


func _acquire_chunk(pid: StringName) -> TrackChunk:
	var node: PoolableNode3D = PoolManager.acquire(pid)
	if node == null:
		return null
	return node as TrackChunk


func _release_array(arr: Array[TrackChunk]) -> void:
	for ch: TrackChunk in arr:
		EventBus.chunk_released.emit(ch)
		PoolManager.release(ch)
	arr.clear()
