class_name CarController
extends CharacterBody3D

## Arcade vehicle controller with distance-based speed grades, lateral steering,
## guardrail scraping, and 90-degree Swipe-to-Turn cornering state machine.

enum CorneringState {
	NORMAL = 0,
	IN_LIVE_CORNER_ZONE = 1,
	IN_DEAD_CORNER_ZONE = 2,
	AUTO_CORNERING = 3,
}

@export var vehicle_id: StringName = &"car01"

var heading_idx: int = 0
var distance_meters: float = 0.0
var current_speed: float = 40.0
var lateral_velocity: float = 0.0
var lateral_offset: float = 0.0
var cornering_state: CorneringState = CorneringState.NORMAL
var mutant_tip_roll_deg: float = 0.0
var is_crashed: bool = false
var max_hp: int = 2
var current_hp: int = 2
var is_invulnerable_boost: bool = false
var is_nitro_active: bool = false
var is_headstart_active: bool = false
var nitro_speed_mult: float = 1.0
var _headstart_remaining_m: float = 0.0
var _headstart_speed: float = 260.0

# Vehicle stats loaded from vehicles.json
var _display_name: String = "Old Muscle"
var _steer_max_deg: float = 30.0
var _angle_diff_curve_t: float = 0.55
var _speed_grades: Array = []
var _current_grade_idx: int = 0
var _car_width: float = 2.4
var _car_length: float = 5.15
var _nitro_max_speed: float = 70.0
var _nitro_camera_distance: float = 26.0
var _passive_buff: StringName = &""

# Damage, slowdown & mutant slots
var _invuln_timer: float = 0.0
var _slowdown_timer: float = 0.0
var _slowdown_factor: float = 1.0
var _hit_flash_timer: float = 0.0
var _base_chassis_color: Color = Color(0.78, 0.22, 0.20, 1.0)
var _chassis_mat: StandardMaterial3D = null
var _slot_occupants: Array[Node3D] = [null, null, null, null]

# Handling & cornering parameters from controls_config.json / track_config.json
var _forward_accel: float = 18.0
var _lateral_accel: float = 26.0
var _lateral_damping: float = 7.5
var _max_lateral_speed: float = 18.0
var _max_offset_x: float = 12.0
var _scrape_offset_x: float = 11.0
var _scrape_cooldown: float = 0.25
var _scrape_timer: float = 0.0
var _visual_max_roll_deg: float = 10.0
var _visual_max_yaw_deg: float = 18.0
var _visual_max_pitch_deg: float = 5.0
var _corner_drift_slip_deg: float = 14.0
var _wheel_radius: float = 0.45
var _max_mutant_tip_deg: float = 75.0

var _corner_radius: float = 30.0
var _corner_alert_dist: float = 65.0
var _corner_start_dist: float = 50.0
var _corner_dead_dist: float = 10.0
var _corner_perfect_min: float = 20.0
var _corner_perfect_max: float = 40.0

var _track_generator: TrackGenerator = null
var _lane_origin: Vector3 = Vector3.ZERO
var _active_corner: TrackChunk = null
var _dist_to_active_corner: float = 999.0
var _last_alerted_corner: TrackChunk = null

# Bezier 90-degree auto-cornering state (in active corner local XZ)
var _arc_p0: Vector2 = Vector2.ZERO
var _arc_p1: Vector2 = Vector2.ZERO
var _arc_p2: Vector2 = Vector2.ZERO
var _arc_p3: Vector2 = Vector2.ZERO
var _arc_length: float = 47.0
var _arc_traveled: float = 0.0
var _arc_corner_chunk: TrackChunk = null
var _arc_direction: int = 0
var _wheel_spin_rad: float = 0.0
var _vfx_pool: VfxPool = null
var _smoke_timer: float = 0.0
var _smoke_interval_mult: float = 1.0
var _smoke_tiers: Array = []

@onready var visual_root: Node3D = $VisualRoot
@onready var visual_builder: CarVisualBuilder = $VisualRoot/VisualDetails
@onready var chassis_mesh: MeshInstance3D = $VisualRoot/ChassisMesh
@onready var cabin_mesh: MeshInstance3D = $VisualRoot/CabinMesh
@onready var wheel_fl: MeshInstance3D = $VisualRoot/WheelFL
@onready var wheel_fr: MeshInstance3D = $VisualRoot/WheelFR
@onready var wheel_rl: MeshInstance3D = $VisualRoot/WheelRL
@onready var wheel_rr: MeshInstance3D = $VisualRoot/WheelRR
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var slot_lf: Marker3D = $VisualRoot/MonsterSlotLF
@onready var slot_lb: Marker3D = $VisualRoot/MonsterSlotLB
@onready var slot_rf: Marker3D = $VisualRoot/MonsterSlotRF
@onready var slot_rb: Marker3D = $VisualRoot/MonsterSlotRB
@onready var turret_mount: Node3D = $VisualRoot/TurretMount


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4 | 64
	_load_configs()
	if not InputManager.swipe_turn_requested.is_connected(_on_swipe_turn_requested):
		InputManager.swipe_turn_requested.connect(_on_swipe_turn_requested)
	if not EventBus.graphics_quality_changed.is_connected(_on_graphics_quality_changed):
		EventBus.graphics_quality_changed.connect(_on_graphics_quality_changed)


func setup(track_gen: TrackGenerator, initial_vehicle_id: StringName = &"") -> void:
	_track_generator = track_gen
	_load_configs()
	var target_id: StringName = initial_vehicle_id if initial_vehicle_id != &"" else DataManager.get_default_vehicle_id()
	reset_run(target_id)


func apply_vehicle_data(v_id: StringName) -> void:
	var v_data: Dictionary = DataManager.get_vehicle_data(v_id)
	if v_data.is_empty():
		return

	vehicle_id = StringName(str(v_data.get("id", String(v_id))))
	_display_name = str(v_data.get("display_name", String(vehicle_id)))
	_steer_max_deg = float(v_data.get("steer_max_deg", 30.0))
	_angle_diff_curve_t = float(v_data.get("angle_diff_curve_t", 0.50))
	_speed_grades = v_data.get("speed_grades", []) as Array
	_nitro_max_speed = float(v_data.get("nitro_max_speed", 70.0))
	_nitro_camera_distance = float(v_data.get("nitro_camera_distance", 26.0))
	_passive_buff = StringName(str(v_data.get("passive_buff", "")))

	var dims: Dictionary = v_data.get("dimensions", {}) as Dictionary
	var w: float = float(dims.get("width", 2.4))
	var l: float = float(dims.get("length", 5.15))
	var h: float = float(dims.get("height", 1.65))
	_car_width = w
	_car_length = l
	max_hp = int(v_data.get("max_hp", 2))
	current_hp = max_hp

	if collision_shape != null and collision_shape.shape is BoxShape3D:
		var box_col: BoxShape3D = collision_shape.shape as BoxShape3D
		box_col.size = Vector3(w, h, l)
		collision_shape.position = Vector3(0.0, h * 0.5, 0.0)

	if chassis_mesh != null and chassis_mesh.mesh is BoxMesh:
		var chassis_box: BoxMesh = chassis_mesh.mesh as BoxMesh
		var body_h: float = h * 0.52
		chassis_box.size = Vector3(w, body_h, l)
		chassis_mesh.position = Vector3(0.0, 0.35 + body_h * 0.5, 0.0)

		var color_arr: Array = v_data.get("body_color", [0.8, 0.2, 0.2, 1.0]) as Array
		if color_arr.size() >= 4:
			_base_chassis_color = Color(float(color_arr[0]), float(color_arr[1]), float(color_arr[2]), float(color_arr[3]))
			if _chassis_mat == null:
				_chassis_mat = StandardMaterial3D.new()
				_chassis_mat.metallic = 0.35
				_chassis_mat.roughness = 0.36
				chassis_mesh.material_override = _chassis_mat
			_chassis_mat.albedo_color = _base_chassis_color

	if cabin_mesh != null and cabin_mesh.mesh is BoxMesh:
		var cab_box: BoxMesh = cabin_mesh.mesh as BoxMesh
		var cab_h: float = h * 0.38
		cab_box.size = Vector3(w * 0.82, cab_h, l * 0.48)
		cabin_mesh.position = Vector3(0.0, 0.35 + h * 0.52 + cab_h * 0.5, l * 0.06)

	var half_w: float = w * 0.5
	var wheel_z: float = l * 0.32
	if wheel_fl != null:
		wheel_fl.position = Vector3(-half_w, _wheel_radius, -wheel_z)
	if wheel_fr != null:
		wheel_fr.position = Vector3(half_w, _wheel_radius, -wheel_z)
	if wheel_rl != null:
		wheel_rl.position = Vector3(-half_w, _wheel_radius, wheel_z)
	if wheel_rr != null:
		wheel_rr.position = Vector3(half_w, _wheel_radius, wheel_z)

	var slot_y: float = h * 0.55
	var slot_z: float = l * 0.22
	if slot_lf != null:
		slot_lf.position = Vector3(-half_w, slot_y, -slot_z)
	if slot_lb != null:
		slot_lb.position = Vector3(-half_w, slot_y, slot_z)
	if slot_rf != null:
		slot_rf.position = Vector3(half_w, slot_y, -slot_z)
	if slot_rb != null:
		slot_rb.position = Vector3(half_w, slot_y, slot_z)

	var used_external: bool = false
	if visual_builder != null:
		var prof: Dictionary = DataManager.get_vehicle_visual_profile(vehicle_id)
		var acc_arr: Array = prof.get("accent_color", [0.9, 0.85, 0.8, 1.0]) as Array
		var acc_col: Color = Color(float(acc_arr[0]), float(acc_arr[1]), float(acc_arr[2]), float(acc_arr[3])) if acc_arr.size() >= 4 else Color.WHITE
		var wheels: Array[MeshInstance3D] = [wheel_fl, wheel_fr, wheel_rl, wheel_rr]
		used_external = visual_builder.build_vehicle_visuals(vehicle_id, Vector3(w, h, l), acc_col, prof, wheels)
		visual_builder.set_flash_overlay(Color.WHITE, false)
		if turret_mount != null:
			turret_mount.position.y = float(prof.get("turret_y_offset", 1.92))

	var show_fallback: bool = not used_external
	if chassis_mesh != null:
		chassis_mesh.visible = show_fallback
	if cabin_mesh != null:
		cabin_mesh.visible = show_fallback
	if wheel_fl != null:
		wheel_fl.visible = show_fallback
	if wheel_fr != null:
		wheel_fr.visible = show_fallback
	if wheel_rl != null:
		wheel_rl.visible = show_fallback
	if wheel_rr != null:
		wheel_rr.visible = show_fallback

	EventBus.player_hp_changed.emit(current_hp, max_hp)


func reset_run(v_id: StringName = &"") -> void:
	if v_id != &"":
		apply_vehicle_data(v_id)
	elif vehicle_id != &"":
		apply_vehicle_data(vehicle_id)

	heading_idx = 0
	distance_meters = 0.0
	_current_grade_idx = 0
	var base_spd: float = _get_grade_target_speed(0.0)
	current_speed = base_spd
	lateral_velocity = 0.0
	lateral_offset = 0.0
	cornering_state = CorneringState.NORMAL
	mutant_tip_roll_deg = 0.0
	is_crashed = false
	is_invulnerable_boost = false
	is_nitro_active = false
	is_headstart_active = false
	nitro_speed_mult = 1.0
	_headstart_remaining_m = 0.0
	_scrape_timer = 0.0
	if turret_mount != null:
		turret_mount.visible = false
		turret_mount.rotation = Vector3.ZERO
	if visual_builder != null:
		visual_builder.set_nitro_visual(false)
		visual_builder.set_shock_visual(false)
		visual_builder.set_flash_overlay(Color.WHITE, false)
	_smoke_timer = 0.0
	_invuln_timer = 0.0
	_slowdown_timer = 0.0
	_slowdown_factor = 1.0
	_hit_flash_timer = 0.0
	clear_all_slots()
	if _chassis_mat != null:
		_chassis_mat.albedo_color = _base_chassis_color

	global_position = Vector3.ZERO
	rotation = Vector3.ZERO
	_lane_origin = Vector3.ZERO
	_active_corner = null
	_last_alerted_corner = null
	_arc_corner_chunk = null
	_dist_to_active_corner = 999.0

	if visual_root != null:
		visual_root.position = Vector3.ZERO
		visual_root.rotation = Vector3.ZERO

	EventBus.run_started.emit(vehicle_id)
	var grade_pair: Vector2 = _get_grade_bounds(0)
	EventBus.speed_grade_changed.emit(0, grade_pair.x, grade_pair.y)


func get_display_name() -> String:
	return _display_name


func get_nitro_max_speed() -> float:
	return _nitro_max_speed


func get_nitro_camera_distance() -> float:
	return _nitro_camera_distance


func has_fast_meter() -> bool:
	return _passive_buff == &"fast_meter_fill"


func is_invulnerable() -> bool:
	return is_invulnerable_boost or is_nitro_active or is_headstart_active


func set_nitro_state(active: bool, spd_mult: float = 1.0) -> void:
	is_nitro_active = active
	nitro_speed_mult = maxf(1.0, spd_mult) if active else 1.0
	if visual_builder != null:
		visual_builder.set_nitro_visual(active or is_headstart_active)


func set_vfx_pool(vfx: VfxPool) -> void:
	_vfx_pool = vfx


func set_shock_visual(active: bool) -> void:
	if visual_builder != null:
		visual_builder.set_shock_visual(active)


func get_damage_smoke_tier() -> int:
	if max_hp <= 0 or current_hp >= max_hp:
		return 0
	if current_hp <= 1:
		return 3
	var ratio: float = float(current_hp) / float(max_hp)
	if ratio <= 0.34:
		return 2
	if ratio <= 0.67:
		return 1
	return 0


func start_headstart(dist_m: float, speed_mps: float) -> void:
	if is_crashed or dist_m <= 0.0:
		return
	is_headstart_active = true
	is_nitro_active = true
	_headstart_remaining_m = dist_m
	_headstart_speed = maxf(120.0, speed_mps)
	nitro_speed_mult = _headstart_speed / maxf(1.0, _nitro_max_speed)
	if visual_builder != null:
		visual_builder.set_nitro_visual(true)


func revive_car(post_invuln_sec: float = 2.5) -> void:
	is_crashed = false
	current_hp = max_hp
	mutant_tip_roll_deg = 0.0
	_invuln_timer = post_invuln_sec
	_slowdown_timer = 0.0
	_slowdown_factor = 1.0
	clear_all_slots()

	# Center laterally on the active lane so wall/corner crashes recover cleanly (CB-03)
	var right: Vector3 = TrackChunk.heading_to_right(heading_idx)
	if absf(lateral_offset) > 0.01:
		global_position -= right * lateral_offset
	lateral_offset = 0.0
	lateral_velocity = 0.0

	if visual_root != null:
		visual_root.position = Vector3.ZERO
		visual_root.rotation = Vector3.ZERO

	current_speed = _get_grade_target_speed(distance_meters)
	EventBus.player_hp_changed.emit(current_hp, max_hp)

	if cornering_state == CorneringState.IN_DEAD_CORNER_ZONE and _active_corner != null:
		var auto_dir: int = -1 if _active_corner.allows_direction(-1) else 1
		EventBus.corner_turn_executed.emit(auto_dir, false)
		_begin_auto_cornering(_active_corner, auto_dir)


func set_turret_visible(vis: bool, world_target: Vector3 = Vector3.ZERO, turret_level: int = 1) -> void:
	if turret_mount == null:
		return
	turret_mount.visible = vis
	if vis and visual_builder != null:
		visual_builder.configure_turret_tier(turret_mount, turret_level)
	if vis and world_target != Vector3.ZERO and visual_root != null:
		var local_tgt: Vector3 = visual_root.to_local(world_target)
		var local_dir: Vector3 = Vector3(local_tgt.x, 0.0, local_tgt.z) - Vector3(turret_mount.position.x, 0.0, turret_mount.position.z)
		if local_dir.length_squared() > 0.01:
			turret_mount.rotation.y = atan2(-local_dir.x, -local_dir.z)
	elif vis:
		turret_mount.rotation.y = lerpf(turret_mount.rotation.y, 0.0, 0.15)


func heal(amount: int) -> bool:
	if is_crashed or amount <= 0 or current_hp >= max_hp:
		return false
	current_hp = mini(max_hp, current_hp + amount)
	_hit_flash_timer = 0.25
	if _chassis_mat != null:
		_chassis_mat.albedo_color = Color(0.25, 1.0, 0.45, 1.0)
	if visual_builder != null:
		visual_builder.set_flash_overlay(Color(0.25, 1.0, 0.45, 1.0), true)
	EventBus.player_hp_changed.emit(current_hp, max_hp)
	return true


func get_speed_grade_index() -> int:
	return _current_grade_idx


func get_forward_vector() -> Vector3:
	if cornering_state == CorneringState.AUTO_CORNERING:
		return -global_transform.basis.z.normalized()
	return TrackChunk.heading_to_forward(heading_idx)


func get_right_vector() -> Vector3:
	if cornering_state == CorneringState.AUTO_CORNERING:
		return global_transform.basis.x.normalized()
	return TrackChunk.heading_to_right(heading_idx)


func get_active_corner() -> TrackChunk:
	return _active_corner


func get_distance_to_active_corner() -> float:
	return _dist_to_active_corner


func get_half_width() -> float:
	return _car_width * 0.5


func get_half_length() -> float:
	return _car_length * 0.5


func apply_damage(amount: int, reason: StringName, bypass_invuln: bool = false) -> bool:
	if is_crashed or amount <= 0:
		return false
	if is_invulnerable():
		return false
	if not bypass_invuln and _invuln_timer > 0.0:
		return false

	current_hp = maxi(0, current_hp - amount)
	_invuln_timer = 0.8
	_slowdown_timer = 3.0
	_slowdown_factor = 0.6
	_hit_flash_timer = 0.2
	if _chassis_mat != null:
		_chassis_mat.albedo_color = Color(1.0, 0.95, 0.95, 1.0)
	if visual_builder != null:
		visual_builder.set_flash_overlay(Color(1.0, 0.95, 0.95, 1.0), true)

	EventBus.player_damaged.emit(amount, reason)
	EventBus.player_hp_changed.emit(current_hp, max_hp)

	if current_hp <= 0:
		is_crashed = true
		current_speed = 0.0
		lateral_velocity = 0.0
		EventBus.player_crashed.emit(reason)
	return true


func trigger_flip_death() -> void:
	if is_crashed or is_invulnerable():
		return
	is_crashed = true
	current_speed = 0.0
	lateral_velocity = 0.0
	var sgn: float = 1.0 if mutant_tip_roll_deg >= 0.0 else -1.0
	mutant_tip_roll_deg = sgn * _max_mutant_tip_deg
	EventBus.player_crashed.emit(&"ByJumper")


static func get_slot_side(slot_idx: int) -> int:
	return -1 if slot_idx < 2 else 1


func get_slot_marker(slot_idx: int) -> Marker3D:
	match slot_idx:
		0:
			return slot_lf
		1:
			return slot_lb
		2:
			return slot_rf
		_:
			return slot_rb


func has_free_slot() -> bool:
	for occ: Node3D in _slot_occupants:
		if occ == null:
			return true
	return false


func claim_slot(preferred_side: int, occupant: Node3D) -> int:
	if occupant == null:
		return -1
	var order: Array[int] = [0, 1, 2, 3]
	if preferred_side >= 0:
		order = [2, 3, 0, 1]
	for idx: int in order:
		if _slot_occupants[idx] == null:
			_slot_occupants[idx] = occupant
			return idx
	return -1


func release_slot(slot_idx: int) -> void:
	if slot_idx >= 0 and slot_idx < _slot_occupants.size():
		_slot_occupants[slot_idx] = null


func clear_all_slots() -> void:
	for i: int in range(_slot_occupants.size()):
		_slot_occupants[i] = null


func get_attached_on_side(side: int) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var start_idx: int = 0 if side < 0 else 2
	for idx: int in range(start_idx, start_idx + 2):
		var occ: Node3D = _slot_occupants[idx]
		if occ != null and is_instance_valid(occ):
			result.append(occ)
	return result


func get_all_attached() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for occ: Node3D in _slot_occupants:
		if occ != null and is_instance_valid(occ):
			result.append(occ)
	return result


func get_attached_count() -> int:
	var count: int = 0
	for occ: Node3D in _slot_occupants:
		if occ != null and is_instance_valid(occ):
			count += 1
	return count


func apply_tip_torque(delta_deg: float) -> void:
	if is_crashed or cornering_state == CorneringState.AUTO_CORNERING:
		return
	mutant_tip_roll_deg = clampf(mutant_tip_roll_deg + delta_deg, -_max_mutant_tip_deg, _max_mutant_tip_deg)
	if absf(mutant_tip_roll_deg) >= _max_mutant_tip_deg - 0.05:
		trigger_flip_death()


func set_tip_roll_deg(angle_deg: float) -> void:
	if is_crashed or cornering_state == CorneringState.AUTO_CORNERING:
		return
	mutant_tip_roll_deg = clampf(angle_deg, -_max_mutant_tip_deg, _max_mutant_tip_deg)
	if absf(mutant_tip_roll_deg) >= _max_mutant_tip_deg - 0.05:
		trigger_flip_death()


func recover_tip_roll(rate_deg_per_sec: float, delta: float) -> void:
	if is_crashed:
		return
	mutant_tip_roll_deg = move_toward(mutant_tip_roll_deg, 0.0, rate_deg_per_sec * delta)


func apply_origin_shift(delta_shift: Vector3) -> void:
	global_position += delta_shift
	_lane_origin += delta_shift


func _physics_process(delta: float) -> void:
	if _track_generator == null:
		return

	if _scrape_timer > 0.0:
		_scrape_timer = maxf(0.0, _scrape_timer - delta)
	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - delta)
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
		if _hit_flash_timer <= 0.0:
			if _chassis_mat != null:
				_chassis_mat.albedo_color = _base_chassis_color
			if visual_builder != null:
				visual_builder.set_flash_overlay(Color.WHITE, false)
	if _slowdown_timer > 0.0:
		_slowdown_timer = maxf(0.0, _slowdown_timer - delta)
		var rec_t: float = 1.0 - (_slowdown_timer / 3.0)
		_slowdown_factor = lerpf(0.6, 1.0, rec_t)
	else:
		_slowdown_factor = 1.0

	if is_crashed:
		current_speed = move_toward(current_speed, 0.0, 60.0 * delta)
		_update_visual_rig(0.0, 0.0, delta)
		return

	var target_spd: float = _get_grade_target_speed(distance_meters) * _slowdown_factor
	var accel_rate: float = _forward_accel
	if is_headstart_active:
		target_spd = _headstart_speed
		accel_rate = _forward_accel * 8.0
	elif is_nitro_active:
		target_spd = maxf(target_spd, _nitro_max_speed * nitro_speed_mult)
		accel_rate = _forward_accel * 3.0
	current_speed = move_toward(current_speed, target_spd, accel_rate * delta)

	if is_headstart_active:
		_headstart_remaining_m -= current_speed * delta
		if _headstart_remaining_m <= 0.0:
			is_headstart_active = false
			is_nitro_active = false
			nitro_speed_mult = 1.0
			if visual_builder != null:
				visual_builder.set_nitro_visual(false)
			_invuln_timer = 1.5
			current_speed = _get_grade_target_speed(distance_meters)

	_step_damage_smoke(delta)

	if cornering_state == CorneringState.AUTO_CORNERING:
		_step_auto_cornering(delta)
	else:
		_step_normal_driving(delta)
		_update_corner_detection()

	EventBus.run_distance_updated.emit(distance_meters, current_speed)


func _step_normal_driving(delta: float) -> void:
	var steer: float = InputManager.get_steer_axis()
	var handling_factor: float = (_steer_max_deg / 30.0) * (0.50 / maxf(0.25, _angle_diff_curve_t))
	var target_lat_vel: float = steer * _max_lateral_speed * handling_factor

	if absf(steer) > 0.01:
		lateral_velocity = move_toward(lateral_velocity, target_lat_vel, _lateral_accel * handling_factor * delta)
	else:
		lateral_velocity = move_toward(lateral_velocity, 0.0, _lateral_damping * _max_lateral_speed * delta * 0.25)

	var fwd: Vector3 = TrackChunk.heading_to_forward(heading_idx)
	var right: Vector3 = TrackChunk.heading_to_right(heading_idx)
	var prev_pos: Vector3 = global_position

	global_position += (fwd * current_speed + right * lateral_velocity) * delta
	distance_meters += current_speed * delta

	# Clamp lateral offset within +/- _max_offset_x relative to current lane centerline.
	var rel: Vector3 = global_position - _lane_origin
	var raw_offset: float = rel.dot(right)
	var max_allowed_x: float = _max_offset_x - 1.2
	if absf(raw_offset) >= _scrape_offset_x - 0.5:
		if _scrape_timer <= 0.0:
			_scrape_timer = _scrape_cooldown
			EventBus.guardrail_scraped.emit(1 if raw_offset > 0.0 else -1)
	if absf(raw_offset) > max_allowed_x:
		var clamped_offset: float = clampf(raw_offset, -max_allowed_x, max_allowed_x)
		global_position += right * (clamped_offset - raw_offset)
		lateral_velocity = 0.0
		raw_offset = clamped_offset
	lateral_offset = raw_offset

	var actual_disp: float = (global_position - prev_pos).dot(fwd)
	if actual_disp < 0.0:
		actual_disp = 0.0

	rotation = Vector3(0.0, TrackChunk.heading_to_yaw(heading_idx), 0.0)
	_update_visual_rig(steer, 0.0, delta)


func _step_auto_cornering(delta: float) -> void:
	if _arc_corner_chunk == null:
		cornering_state = CorneringState.NORMAL
		return

	_arc_traveled += current_speed * delta
	distance_meters += current_speed * delta
	var t: float = clampf(_arc_traveled / maxf(1.0, _arc_length), 0.0, 1.0)

	var local_xz: Vector2 = _eval_bezier(t)
	var tan_xz: Vector2 = _eval_bezier_deriv(t)
	var world_pos: Vector3 = _arc_corner_chunk.to_global(Vector3(local_xz.x, 0.0, local_xz.y))
	global_position = Vector3(world_pos.x, 0.0, world_pos.z)

	var world_fwd: Vector3 = _arc_corner_chunk.global_transform.basis * Vector3(tan_xz.x, 0.0, tan_xz.y)
	world_fwd.y = 0.0
	if world_fwd.length_squared() > 0.0001:
		world_fwd = world_fwd.normalized()
		rotation = Vector3(0.0, atan2(-world_fwd.x, -world_fwd.z), 0.0)

	var drift_slip: float = sin(t * PI) * _corner_drift_slip_deg * float(_arc_direction)
	_update_visual_rig(float(_arc_direction) * 0.85, drift_slip, delta)

	if t >= 1.0:
		heading_idx = _arc_corner_chunk.get_exit_heading_idx(_arc_direction)
		var exit_pos: Vector3 = _arc_corner_chunk.get_exit_world_pos(_arc_direction)
		global_position = Vector3(exit_pos.x, 0.0, exit_pos.z)
		_lane_origin = global_position
		rotation = Vector3(0.0, TrackChunk.heading_to_yaw(heading_idx), 0.0)
		lateral_offset = 0.0
		lateral_velocity = 0.0
		_active_corner = null
		_arc_corner_chunk = null
		_dist_to_active_corner = 999.0
		_set_corner_state(CorneringState.NORMAL, TrackChunk.TURN_NONE)


func _update_corner_detection() -> void:
	var next_corner: TrackChunk = _track_generator.get_next_unresolved_corner(global_position, heading_idx)
	_active_corner = next_corner
	if next_corner == null:
		_dist_to_active_corner = 999.0
		if cornering_state != CorneringState.NORMAL:
			_set_corner_state(CorneringState.NORMAL, TrackChunk.TURN_NONE)
		return

	var fwd: Vector3 = TrackChunk.heading_to_forward(heading_idx)
	_dist_to_active_corner = (next_corner.get_corner_center_world() - global_position).dot(fwd)

	if _dist_to_active_corner <= _corner_dead_dist:
		_set_corner_state(CorneringState.IN_DEAD_CORNER_ZONE, next_corner.allowed_turn_mask)
		is_crashed = true
		current_speed = 0.0
		lateral_velocity = 0.0
		EventBus.player_crashed.emit(&"ByCorner")
		return

	if _dist_to_active_corner <= _corner_start_dist:
		_set_corner_state(CorneringState.IN_LIVE_CORNER_ZONE, next_corner.allowed_turn_mask)
		EventBus.corner_approached.emit(next_corner.allowed_turn_mask, _dist_to_active_corner)
		var assisted_trigger_dist: float = 45.0 if is_headstart_active else 26.0
		if (is_nitro_active or is_headstart_active) and _dist_to_active_corner <= assisted_trigger_dist and _dist_to_active_corner > _corner_dead_dist:
			var auto_dir: int = -1 if next_corner.allows_direction(-1) else 1
			EventBus.corner_turn_executed.emit(auto_dir, false)
			_begin_auto_cornering(next_corner, auto_dir)
		return

	if _dist_to_active_corner <= _corner_alert_dist:
		_last_alerted_corner = next_corner
		EventBus.corner_approached.emit(next_corner.allowed_turn_mask, _dist_to_active_corner)
		if cornering_state != CorneringState.NORMAL:
			_set_corner_state(CorneringState.NORMAL, TrackChunk.TURN_NONE)
		return

	if cornering_state != CorneringState.NORMAL:
		_set_corner_state(CorneringState.NORMAL, TrackChunk.TURN_NONE)


func _on_swipe_turn_requested(direction: int) -> void:
	if is_crashed or _track_generator == null:
		return
	if cornering_state != CorneringState.IN_LIVE_CORNER_ZONE:
		return
	if _active_corner == null or not _active_corner.allows_direction(direction):
		return

	var is_perfect: bool = _dist_to_active_corner >= _corner_perfect_min and _dist_to_active_corner <= _corner_perfect_max
	if is_perfect:
		EventBus.perfect_action_triggered.emit(&"drift")

	EventBus.corner_turn_executed.emit(direction, is_perfect)
	_begin_auto_cornering(_active_corner, direction)


func _begin_auto_cornering(corner: TrackChunk, direction: int) -> void:
	_arc_corner_chunk = corner
	_arc_direction = direction
	_arc_traveled = 0.0

	var local_pos: Vector3 = corner.to_local(global_position)
	var dir_x: float = 50.0 * float(direction)
	var cz: float = corner.corner_center_z

	_arc_p0 = Vector2(local_pos.x, local_pos.z)
	_arc_p1 = Vector2(local_pos.x, lerpf(local_pos.z, cz, 0.72))
	_arc_p2 = Vector2(dir_x * 0.36, cz)
	_arc_p3 = Vector2(dir_x, cz)
	_arc_length = _measure_bezier_length(16)

	_track_generator.commit_corner_turn(corner, direction)
	_set_corner_state(CorneringState.AUTO_CORNERING, corner.allowed_turn_mask)


func _set_corner_state(new_state: CorneringState, allowed_mask: int) -> void:
	if cornering_state == new_state:
		return
	cornering_state = new_state
	EventBus.corner_zone_changed.emit(int(new_state), allowed_mask)


func _update_visual_rig(steer: float, extra_yaw_deg: float, delta: float) -> void:
	if visual_root == null:
		return

	var clamped_tip_deg: float = clampf(mutant_tip_roll_deg, -_max_mutant_tip_deg, _max_mutant_tip_deg)
	# Positive mutant_tip_roll_deg leans RIGHT (+X), which requires negative Z rotation in Godot.
	var target_roll_deg: float = clampf(-steer * _visual_max_roll_deg - clamped_tip_deg, -_max_mutant_tip_deg, _max_mutant_tip_deg)
	var target_yaw_deg: float = clampf(-steer * _visual_max_yaw_deg + extra_yaw_deg, -60.0, 60.0)
	var target_pitch_deg: float = clampf((current_speed - 40.0) * 0.08, -_visual_max_pitch_deg, _visual_max_pitch_deg)

	visual_root.rotation.z = lerpf(visual_root.rotation.z, deg_to_rad(target_roll_deg), clampf(12.0 * delta, 0.0, 1.0))
	visual_root.rotation.y = lerpf(visual_root.rotation.y, deg_to_rad(target_yaw_deg), clampf(10.0 * delta, 0.0, 1.0))
	visual_root.rotation.x = lerpf(visual_root.rotation.x, deg_to_rad(target_pitch_deg), clampf(8.0 * delta, 0.0, 1.0))
	var target_tip_lift: float = (_car_width * 0.45) * sin(absf(deg_to_rad(clamped_tip_deg)))
	visual_root.position.y = lerpf(visual_root.position.y, target_tip_lift, clampf(12.0 * delta, 0.0, 1.0))

	_wheel_spin_rad = wrapf(_wheel_spin_rad - (current_speed / maxf(0.1, _wheel_radius)) * delta, -TAU, TAU)
	var steer_wheel_yaw: float = deg_to_rad(-steer * 25.0)
	if visual_builder != null and visual_builder.has_external_model():
		visual_builder.update_external_wheels(_wheel_spin_rad, steer_wheel_yaw)
	else:
		if wheel_fl != null:
			wheel_fl.rotation = Vector3(_wheel_spin_rad, steer_wheel_yaw, PI * 0.5)
		if wheel_fr != null:
			wheel_fr.rotation = Vector3(_wheel_spin_rad, steer_wheel_yaw, PI * 0.5)
		if wheel_rl != null:
			wheel_rl.rotation = Vector3(_wheel_spin_rad, 0.0, PI * 0.5)
		if wheel_rr != null:
			wheel_rr.rotation = Vector3(_wheel_spin_rad, 0.0, PI * 0.5)


func _get_grade_target_speed(dist: float) -> float:
	if _speed_grades.is_empty():
		return 40.0

	var chosen_idx: int = 0
	for i: int in range(_speed_grades.size()):
		var g: Dictionary = _speed_grades[i] as Dictionary
		if dist >= float(g.get("distance", 0.0)):
			chosen_idx = i

	if chosen_idx != _current_grade_idx:
		_current_grade_idx = chosen_idx
		var bounds: Vector2 = _get_grade_bounds(chosen_idx)
		EventBus.speed_grade_changed.emit(chosen_idx, bounds.x, bounds.y)

	var active_g: Dictionary = _speed_grades[chosen_idx] as Dictionary
	var min_s: float = float(active_g.get("min_speed", 40.0))
	var max_s: float = float(active_g.get("max_speed", 42.0))
	return (min_s + max_s) * 0.5


func _get_grade_bounds(idx: int) -> Vector2:
	if idx < 0 or idx >= _speed_grades.size():
		return Vector2(40.0, 42.0)
	var g: Dictionary = _speed_grades[idx] as Dictionary
	return Vector2(float(g.get("min_speed", 40.0)), float(g.get("max_speed", 42.0)))


func _eval_bezier(t: float) -> Vector2:
	var u: float = 1.0 - t
	return (u * u * u) * _arc_p0 + (3.0 * u * u * t) * _arc_p1 + (3.0 * u * t * t) * _arc_p2 + (t * t * t) * _arc_p3


func _eval_bezier_deriv(t: float) -> Vector2:
	var u: float = 1.0 - t
	return 3.0 * u * u * (_arc_p1 - _arc_p0) + 6.0 * u * t * (_arc_p2 - _arc_p1) + 3.0 * t * t * (_arc_p3 - _arc_p2)


func _measure_bezier_length(samples: int) -> float:
	var total: float = 0.0
	var prev: Vector2 = _arc_p0
	for i: int in range(1, samples + 1):
		var cur: Vector2 = _eval_bezier(float(i) / float(samples))
		total += prev.distance_to(cur)
		prev = cur
	return maxf(1.0, total)


func _load_configs() -> void:
	if not DataManager.is_loaded():
		return
	var ctrl_cfg: Dictionary = DataManager.get_controls_config()
	var h: Dictionary = ctrl_cfg.get("vehicle_handling", {}) as Dictionary
	_forward_accel = float(h.get("forward_accel", _forward_accel))
	_lateral_accel = float(h.get("lateral_accel", _lateral_accel))
	_lateral_damping = float(h.get("lateral_damping", _lateral_damping))
	_max_lateral_speed = float(h.get("max_lateral_speed", _max_lateral_speed))
	_max_offset_x = float(h.get("max_offset_x", _max_offset_x))
	_scrape_offset_x = float(h.get("scrape_offset_x", _scrape_offset_x))
	_scrape_cooldown = float(h.get("scrape_event_cooldown", _scrape_cooldown))
	_visual_max_roll_deg = float(h.get("visual_max_roll_deg", _visual_max_roll_deg))
	_visual_max_yaw_deg = float(h.get("visual_max_yaw_deg", _visual_max_yaw_deg))
	_visual_max_pitch_deg = float(h.get("visual_max_pitch_deg", _visual_max_pitch_deg))
	_corner_drift_slip_deg = float(h.get("corner_drift_slip_deg", _corner_drift_slip_deg))
	_wheel_radius = float(h.get("wheel_radius", _wheel_radius))
	_max_mutant_tip_deg = float(h.get("max_mutant_tip_deg", _max_mutant_tip_deg))

	var trk_cfg: Dictionary = DataManager.get_track_config()
	var cc: Dictionary = trk_cfg.get("corner_constants", {}) as Dictionary
	_corner_radius = float(cc.get("radius", _corner_radius))
	_corner_alert_dist = float(cc.get("alert_distance", _corner_alert_dist))
	_corner_start_dist = float(cc.get("start_distance", _corner_start_dist))
	_corner_dead_dist = float(cc.get("dead_distance", _corner_dead_dist))
	_corner_perfect_min = float(cc.get("perfect_min_distance", _corner_perfect_min))
	_corner_perfect_max = float(cc.get("perfect_max_distance", _corner_perfect_max))

	var vis_cfg: Dictionary = DataManager.get_visual_config()
	var ds: Dictionary = vis_cfg.get("damage_smoke", {}) as Dictionary
	_smoke_tiers = ds.get("tiers", []) as Array
	var q_id: StringName = StringName(str(SaveManager.get_setting("graphics_quality", "medium")))
	_on_graphics_quality_changed(q_id)


func _on_graphics_quality_changed(preset_id: StringName) -> void:
	if not DataManager.is_loaded():
		return
	var q: Dictionary = DataManager.get_quality_preset(preset_id)
	_smoke_interval_mult = maxf(0.5, float(q.get("smoke_interval_mult", 1.0)))


func _step_damage_smoke(delta: float) -> void:
	var tier: int = get_damage_smoke_tier()
	if tier <= 0 or _vfx_pool == null:
		return
	_smoke_timer -= delta
	if _smoke_timer > 0.0:
		return

	var interval: float = 0.24
	var col: Color = Color(0.65, 0.67, 0.70, 0.45)
	var s0: float = 0.35
	var s1: float = 1.35
	var dur: float = 0.45
	var idx: int = clampi(tier - 1, 0, _smoke_tiers.size() - 1)
	if idx >= 0 and idx < _smoke_tiers.size():
		var td: Dictionary = _smoke_tiers[idx] as Dictionary
		interval = float(td.get("interval_sec", interval))
		s0 = float(td.get("scale_start", s0))
		s1 = float(td.get("scale_end", s1))
		dur = float(td.get("duration_sec", dur))
		var ca: Array = td.get("color", []) as Array
		if ca.size() >= 4:
			col = Color(float(ca[0]), float(ca[1]), float(ca[2]), float(ca[3]))

	_smoke_timer = interval * _smoke_interval_mult
	var hood_pos: Vector3 = global_position + get_forward_vector() * (_car_length * 0.32) + Vector3(0.0, 1.05, 0.0)
	_vfx_pool.spawn_burst(&"damage_smoke", hood_pos, s0, s1, col, dur)
