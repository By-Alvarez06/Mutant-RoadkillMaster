class_name TrackChunk
extends PoolableNode3D

## Modular greybox road chunk aligned to cardinal headings (0, 90, 180, 270 deg).

enum ChunkKind {
	STRAIGHT = 0,
	TRANSITION = 1,
	CORNER_LEFT = 2,
	CORNER_RIGHT = 3,
	CORNER_T = 4,
}

const TURN_NONE: int = 0
const TURN_LEFT: int = 1
const TURN_RIGHT: int = 2
const TURN_BOTH: int = 3

@export var biome_id: StringName = &"city"
@export var chunk_kind: ChunkKind = ChunkKind.STRAIGHT
@export var chunk_length: float = 80.0
@export var corner_center_z: float = -50.0
@export var allowed_turn_mask: int = 0

var heading_idx: int = 0
var corner_resolved: bool = false
var chosen_turn_dir: int = 0
var entry_world_pos: Vector3 = Vector3.ZERO


static func heading_to_yaw(h: int) -> float:
	return -float(posmod(h, 4)) * (PI * 0.5)


static func heading_to_forward(h: int) -> Vector3:
	match posmod(h, 4):
		0:
			return Vector3(0.0, 0.0, -1.0)
		1:
			return Vector3(1.0, 0.0, 0.0)
		2:
			return Vector3(0.0, 0.0, 1.0)
		_:
			return Vector3(-1.0, 0.0, 0.0)


static func heading_to_right(h: int) -> Vector3:
	match posmod(h, 4):
		0:
			return Vector3(1.0, 0.0, 0.0)
		1:
			return Vector3(0.0, 0.0, 1.0)
		2:
			return Vector3(-1.0, 0.0, 0.0)
		_:
			return Vector3(0.0, 0.0, -1.0)


func on_pool_acquire() -> void:
	super.on_pool_acquire()
	corner_resolved = false
	chosen_turn_dir = 0


func on_pool_release() -> void:
	corner_resolved = false
	chosen_turn_dir = 0
	heading_idx = 0
	entry_world_pos = Vector3.ZERO
	rotation = Vector3.ZERO
	super.on_pool_release()


func place_at(world_entry: Vector3, h_idx: int) -> void:
	heading_idx = posmod(h_idx, 4)
	entry_world_pos = world_entry
	global_position = world_entry
	rotation = Vector3(0.0, heading_to_yaw(heading_idx), 0.0)


func is_corner() -> bool:
	return chunk_kind >= ChunkKind.CORNER_LEFT


func allows_direction(direction: int) -> bool:
	if direction < 0:
		return (allowed_turn_mask & TURN_LEFT) != 0
	if direction > 0:
		return (allowed_turn_mask & TURN_RIGHT) != 0
	return false


func get_corner_center_world() -> Vector3:
	return to_global(Vector3(0.0, 0.0, corner_center_z))


func get_exit_world_pos(direction: int = 0) -> Vector3:
	if not is_corner():
		return to_global(Vector3(0.0, 0.0, -chunk_length))
	var dir_sign: float = -1.0 if direction < 0 else 1.0
	return to_global(Vector3(dir_sign * 50.0, 0.0, corner_center_z))


func get_exit_heading_idx(direction: int = 0) -> int:
	if not is_corner():
		return heading_idx
	return posmod(heading_idx + direction, 4)


func apply_origin_shift(delta_shift: Vector3) -> void:
	global_position += delta_shift
	entry_world_pos += delta_shift
