class_name CarCamera
extends Camera3D

## Dynamic chase camera with Normal and CorneringFollow modes, speed FOV, and shake trauma.

enum CameraMode {
	NORMAL = 0,
	CORNERING_FOLLOW = 1,
}

var camera_mode: CameraMode = CameraMode.NORMAL

var _target: CarController = null
var _follow_offset: Vector3 = Vector3(0.0, 6.8, 12.0)
var _look_ahead_distance: float = 24.0
var _look_target_y: float = 1.2
var _lateral_follow_ratio: float = 0.45
var _pos_lerp_speed: float = 10.0
var _rot_lerp_speed: float = 8.5
var _corner_rot_lerp_speed: float = 5.5
var _fov_base: float = 65.0
var _fov_max: float = 78.0
var _fov_speed_min: float = 40.0
var _fov_speed_max: float = 70.0
var _max_shake_time: float = 0.5
var _max_shake_offset: float = 0.45

var _smoothed_yaw: float = 0.0
var _smoothed_look_target: Vector3 = Vector3.ZERO
var _shake_timer: float = 0.0
var _shake_strength: float = 0.0
var _nitro_cam_blend: float = 0.0
var _nitro_fov_bonus: float = 7.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_load_config()


func setup(target: CarController) -> void:
	_target = target
	_load_config()
	reset_camera()


func reset_camera() -> void:
	if _target == null:
		return
	camera_mode = CameraMode.NORMAL
	_smoothed_yaw = _target.rotation.y
	var desired_pos: Vector3 = _compute_desired_position(_smoothed_yaw)
	global_position = desired_pos
	_smoothed_look_target = _compute_look_target()
	look_at(_smoothed_look_target, Vector3.UP)
	fov = _fov_base
	_shake_timer = 0.0
	_shake_strength = 0.0
	_nitro_cam_blend = 0.0


func add_trauma(amount: float) -> void:
	_shake_strength = clampf(maxf(_shake_strength, amount), 0.0, 1.0)
	_shake_timer = _max_shake_time


func apply_origin_shift(delta_shift: Vector3) -> void:
	global_position += delta_shift
	_smoothed_look_target += delta_shift


func _physics_process(delta: float) -> void:
	if _target == null:
		return

	if _target.cornering_state == CarController.CorneringState.AUTO_CORNERING:
		camera_mode = CameraMode.CORNERING_FOLLOW
	else:
		camera_mode = CameraMode.NORMAL

	var target_yaw: float = _target.rotation.y
	var yaw_speed: float = _corner_rot_lerp_speed if camera_mode == CameraMode.CORNERING_FOLLOW else _rot_lerp_speed
	_smoothed_yaw = lerp_angle(_smoothed_yaw, target_yaw, clampf(yaw_speed * delta, 0.0, 1.0))

	var desired_pos: Vector3 = _compute_desired_position(_smoothed_yaw)
	global_position = global_position.lerp(desired_pos, clampf(_pos_lerp_speed * delta, 0.0, 1.0))

	var desired_look: Vector3 = _compute_look_target()
	_smoothed_look_target = _smoothed_look_target.lerp(desired_look, clampf(_pos_lerp_speed * 1.2 * delta, 0.0, 1.0))

	var shake_vec: Vector3 = Vector3.ZERO
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var decay: float = _shake_timer / maxf(0.01, _max_shake_time)
		var amp: float = _max_shake_offset * _shake_strength * decay
		shake_vec = Vector3(
			_rng.randf_range(-amp, amp),
			_rng.randf_range(-amp * 0.6, amp * 0.6),
			0.0
		)
		if _shake_timer <= 0.0:
			_shake_strength = 0.0

	if global_position.distance_squared_to(_smoothed_look_target) > 0.01:
		look_at(_smoothed_look_target + shake_vec, Vector3.UP)

	var nitro_goal: float = 1.0 if _target.is_nitro_active else 0.0
	_nitro_cam_blend = move_toward(_nitro_cam_blend, nitro_goal, 4.0 * delta)

	var speed_t: float = clampf((_target.current_speed - _fov_speed_min) / maxf(1.0, _fov_speed_max - _fov_speed_min), 0.0, 1.0)
	var target_fov: float = lerpf(_fov_base, _fov_max, speed_t) + _nitro_fov_bonus * _nitro_cam_blend
	fov = lerpf(fov, target_fov, clampf(6.0 * delta, 0.0, 1.0))


func _compute_desired_position(yaw_rad: float) -> Vector3:
	var basis_yaw: Basis = Basis(Vector3.UP, yaw_rad)
	var effective_offset: Vector3 = _follow_offset
	if _nitro_cam_blend > 0.001 and _target != null:
		var nitro_z: float = maxf(_follow_offset.z, _target.get_nitro_camera_distance() * 0.72)
		effective_offset.z = lerpf(_follow_offset.z, nitro_z, _nitro_cam_blend)
		effective_offset.y = lerpf(_follow_offset.y, _follow_offset.y + 1.2, _nitro_cam_blend)
	var world_offset: Vector3 = basis_yaw * effective_offset
	var base_pos: Vector3 = _target.global_position
	if camera_mode == CameraMode.NORMAL:
		var right: Vector3 = TrackChunk.heading_to_right(_target.heading_idx)
		base_pos -= right * (_target.lateral_offset * (1.0 - _lateral_follow_ratio))
	return base_pos + world_offset


func _compute_look_target() -> Vector3:
	var fwd: Vector3 = _target.get_forward_vector()
	return _target.global_position + fwd * _look_ahead_distance + Vector3(0.0, _look_target_y, 0.0)


func _load_config() -> void:
	if not DataManager.is_loaded():
		return
	var cam: Dictionary = DataManager.get_controls_config().get("camera", {}) as Dictionary
	var off_arr: Array = cam.get("follow_offset", [0.0, 6.8, 12.0]) as Array
	if off_arr.size() >= 3:
		_follow_offset = Vector3(float(off_arr[0]), float(off_arr[1]), float(off_arr[2]))
	_look_ahead_distance = float(cam.get("look_ahead_distance", _look_ahead_distance))
	_look_target_y = float(cam.get("look_target_y", _look_target_y))
	_lateral_follow_ratio = float(cam.get("lateral_follow_ratio", _lateral_follow_ratio))
	_pos_lerp_speed = float(cam.get("pos_lerp_speed", _pos_lerp_speed))
	_rot_lerp_speed = float(cam.get("rot_lerp_speed", _rot_lerp_speed))
	_corner_rot_lerp_speed = float(cam.get("corner_rot_lerp_speed", _corner_rot_lerp_speed))
	_fov_base = float(cam.get("fov_base", _fov_base))
	_fov_max = float(cam.get("fov_max", _fov_max))
	_fov_speed_min = float(cam.get("fov_speed_min", _fov_speed_min))
	_fov_speed_max = float(cam.get("fov_speed_max", _fov_speed_max))
	_max_shake_time = float(cam.get("max_shake_time", _max_shake_time))
	_max_shake_offset = float(cam.get("max_shake_offset", _max_shake_offset))
