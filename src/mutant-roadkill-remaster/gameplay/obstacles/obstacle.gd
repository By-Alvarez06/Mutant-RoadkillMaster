class_name Obstacle
extends PoolableNode3D

## Pooled road obstacle supporting static placement and parabolic launch on impact.

enum ObstacleState {
	IDLE = 0,
	FLYING = 1,
}

@export var half_width: float = 1.2
@export var half_length: float = 2.6

var state: ObstacleState = ObstacleState.IDLE
var owner_chunk: TrackChunk = null
var scraped_by_player: bool = false

var _fly_velocity: Vector3 = Vector3.ZERO
var _fly_ang_vel: Vector3 = Vector3.ZERO
var _fly_timer: float = 0.0


func on_pool_acquire() -> void:
	super.on_pool_acquire()
	state = ObstacleState.IDLE
	owner_chunk = null
	scraped_by_player = false
	_fly_velocity = Vector3.ZERO
	_fly_ang_vel = Vector3.ZERO
	_fly_timer = 0.0
	rotation = Vector3.ZERO


func on_pool_release() -> void:
	state = ObstacleState.IDLE
	owner_chunk = null
	scraped_by_player = false
	_fly_velocity = Vector3.ZERO
	_fly_ang_vel = Vector3.ZERO
	_fly_timer = 0.0
	rotation = Vector3.ZERO
	super.on_pool_release()


func place_on_chunk(chunk: TrackChunk, local_x: float, local_z: float) -> void:
	owner_chunk = chunk
	state = ObstacleState.IDLE
	scraped_by_player = false
	global_position = chunk.to_global(Vector3(local_x, 0.0, local_z))
	rotation = Vector3(0.0, TrackChunk.heading_to_yaw(chunk.heading_idx), 0.0)


func launch_from_hit(car_fwd: Vector3, car_right: Vector3, side_sign: float, car_speed: float) -> void:
	state = ObstacleState.FLYING
	owner_chunk = null
	var side_dir: float = side_sign if not is_zero_approx(side_sign) else 1.0
	_fly_velocity = car_fwd * (car_speed * 0.75 + 16.0) + car_right * (side_dir * 14.0) + Vector3(0.0, 12.0, 0.0)
	_fly_ang_vel = Vector3(4.5, side_dir * 5.0, -side_dir * 3.5)
	_fly_timer = 0.85


## Advances parabolic flight; returns true when flight finishes and obstacle should be pooled.
func step_flying(delta: float) -> bool:
	if state != ObstacleState.FLYING:
		return false
	_fly_velocity.y -= 28.0 * delta
	global_position += _fly_velocity * delta
	rotation += _fly_ang_vel * delta
	_fly_timer -= delta
	return _fly_timer <= 0.0 or global_position.y < -8.0


func apply_origin_shift(delta_shift: Vector3) -> void:
	global_position += delta_shift
