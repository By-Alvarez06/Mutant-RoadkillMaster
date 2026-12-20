class_name Mutant
extends PoolableNode3D

## Pooled mutant unit supporting Jumper, Claw (ThickArmor), and Bomber (Explosion) archetypes.

enum MutantState {
	PATROL = 0,
	ALERT = 1,
	JUMP = 2,
	HANG = 3,
	ATTACK_WINDUP = 4,
	ATTACK = 5,
	THROWN_OUT = 6,
	DEAD = 7,
}

var mutant_id: StringName = &"WanderMutant"
var display_name: String = "MutantBlood"
var archetype: StringName = &"jumper"
var attack_type: StringName = &"drag"

var max_hp: float = 30.0
var current_hp: float = 30.0
var damage: float = 1.0
var walk_speed: float = 3.0
var run_speed: float = 20.0
var jump_speed: float = 40.0
var jump_distance_max: float = 120.0
var alarm_range: float = 80.0
var attack_interval: float = 3.5
var regen_enabled: bool = false
var regen_delay: float = 1.0
var regen_hp_per_sec: float = 10.0
var drag_level: int = 1
var scale_factor: float = 1.2
var energy_reward: float = 2.0
var coin_reward: int = 1
var use_explosion_force: bool = false

var state: MutantState = MutantState.PATROL
var attached_slot: int = -1
var attached_side: int = 0
var heading_idx: int = 0
var near_miss_awarded: bool = false

var _patrol_dir: float = 1.0
var _jump_t: float = 0.0
var _jump_start_pos: Vector3 = Vector3.ZERO
var _hang_timer: float = 0.0
var _attack_timer: float = 0.0
var _windup_timer: float = 0.0
var _time_since_hit: float = 0.0
var _hit_flash_timer: float = 0.0
var _fly_vel: Vector3 = Vector3.ZERO
var _fly_ang_vel: Vector3 = Vector3.ZERO
var _fly_timer: float = 0.0
var _pulse_timer: float = 0.0
var _anim_time: float = 0.0
var _base_color: Color = Color(0.25, 0.75, 0.30, 1.0)
var _shared_base_mat: StandardMaterial3D = null

# Shared tuning from mutants.json
var _bomber_near_miss_radius: float = 4.5
var _bomber_patrol_speed: float = 0.6
var _jump_trigger_min: float = 5.0
var _jump_trigger_max: float = 24.0
var _jump_lateral_range: float = 7.0
var _jump_duration: float = 0.32
var _claw_windup_sec: float = 0.5
var _tip_base_deg_per_sec: float = 3.0
var _drag_multipliers: Array = [1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 9.0]

@onready var visual_pivot: Node3D = $VisualPivot
@onready var body_mesh: MeshInstance3D = $VisualPivot/BodyMesh
@onready var arm_l: MeshInstance3D = $VisualPivot/ArmL
@onready var arm_r: MeshInstance3D = $VisualPivot/ArmR
@onready var leg_l: MeshInstance3D = $VisualPivot/LegL
@onready var leg_r: MeshInstance3D = $VisualPivot/LegR
@onready var claw_arms: Node3D = $VisualPivot/ClawArms
@onready var bomb_pack: MeshInstance3D = $VisualPivot/BombPack
@onready var regen_halo: MeshInstance3D = $VisualPivot/RegenHalo
@onready var type_tag: Label3D = $VisualPivot/TypeTag
@onready var hp_bar_root: Node3D = $VisualPivot/HPBarRoot
@onready var hp_bar_fill: MeshInstance3D = $VisualPivot/HPBarRoot/HPBarFill


func _ready() -> void:
	if not EventBus.debug_overlay_changed.is_connected(_on_debug_overlay_changed):
		EventBus.debug_overlay_changed.connect(_on_debug_overlay_changed)


func on_pool_acquire() -> void:
	super.on_pool_acquire()
	state = MutantState.PATROL
	attached_slot = -1
	attached_side = 0
	near_miss_awarded = false
	_jump_t = 0.0
	_hang_timer = 0.0
	_attack_timer = 0.0
	_windup_timer = 0.0
	_time_since_hit = 0.0
	_hit_flash_timer = 0.0
	_fly_vel = Vector3.ZERO
	_fly_timer = 0.0
	_pulse_timer = 0.0
	_anim_time = 0.0
	if visual_pivot != null:
		visual_pivot.rotation = Vector3.ZERO
	_reset_limb_poses()
	if body_mesh != null:
		body_mesh.scale = Vector3.ONE
	if claw_arms != null:
		claw_arms.visible = false
	if bomb_pack != null:
		bomb_pack.visible = false
		bomb_pack.scale = Vector3.ONE
	if regen_halo != null:
		regen_halo.visible = false
	if type_tag != null:
		type_tag.visible = false
	if hp_bar_root != null:
		hp_bar_root.visible = false


func on_pool_release() -> void:
	state = MutantState.DEAD
	attached_slot = -1
	attached_side = 0
	if visual_pivot != null:
		visual_pivot.scale = Vector3.ONE
		visual_pivot.rotation = Vector3.ZERO
	if body_mesh != null:
		body_mesh.scale = Vector3.ONE
	if claw_arms != null:
		claw_arms.visible = false
	if bomb_pack != null:
		bomb_pack.visible = false
		bomb_pack.scale = Vector3.ONE
	if regen_halo != null:
		regen_halo.visible = false
	if type_tag != null:
		type_tag.visible = false
	super.on_pool_release()


func configure(data: Dictionary, world_pos: Vector3, h_idx: int, settings: Dictionary, drag_levels: Dictionary) -> void:
	mutant_id = StringName(str(data.get("id", "WanderMutant")))
	display_name = str(data.get("display_name", String(mutant_id)))
	archetype = StringName(str(data.get("archetype", "jumper")))
	attack_type = StringName(str(data.get("attack_type", "drag")))

	max_hp = float(data.get("max_hp", 30.0))
	current_hp = max_hp
	damage = float(data.get("damage", 1.0))
	walk_speed = float(data.get("walk_speed", 3.0))
	run_speed = float(data.get("run_speed", 20.0))
	jump_speed = float(data.get("jump_speed", 40.0))
	jump_distance_max = float(data.get("jump_distance_max", 120.0))
	alarm_range = float(data.get("alarm_range", 80.0))
	attack_interval = maxf(0.5, float(data.get("attack_interval", 3.5)))
	regen_enabled = bool(data.get("regen_enabled", false))
	regen_delay = float(data.get("regen_delay", 1.0))
	regen_hp_per_sec = float(data.get("regen_hp_per_sec", 10.0))
	drag_level = int(data.get("drag_level", 1))
	scale_factor = float(data.get("scale", 1.2))
	energy_reward = float(data.get("energy_reward", 2.0))
	coin_reward = int(data.get("coin_reward", 1))
	use_explosion_force = bool(data.get("use_explosion_force", false))

	_bomber_near_miss_radius = float(settings.get("bomber_near_miss_radius", 4.5))
	_bomber_patrol_speed = float(settings.get("bomber_patrol_speed", 0.6))
	_jump_trigger_min = float(settings.get("jump_trigger_min_dist", 5.0))
	_jump_trigger_max = float(settings.get("jump_trigger_max_dist", 24.0))
	_jump_lateral_range = float(settings.get("jump_lateral_range", 7.0))
	_jump_duration = float(settings.get("jump_duration_sec", 0.32))
	_claw_windup_sec = float(settings.get("claw_windup_sec", 0.5))
	_tip_base_deg_per_sec = float(settings.get("tip_base_deg_per_sec", 3.0))

	if drag_levels.has(str(drag_level)):
		_drag_multipliers = drag_levels[str(drag_level)] as Array
	else:
		_drag_multipliers = [1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 9.0]

	var col_arr: Array = data.get("greybox_color", [0.3, 0.75, 0.3, 1.0]) as Array
	if col_arr.size() >= 4:
		_base_color = Color(float(col_arr[0]), float(col_arr[1]), float(col_arr[2]), float(col_arr[3]))
	_shared_base_mat = MaterialLibrary.get_mutant_material(mutant_id, _base_color)
	if body_mesh != null and _shared_base_mat != null:
		body_mesh.material_override = _shared_base_mat

	_pulse_timer = 0.0
	_anim_time = randf_range(0.0, TAU)
	if body_mesh != null:
		if archetype == &"claw":
			body_mesh.scale = Vector3(1.32, 1.05, 1.25)
		elif archetype == &"bomber":
			body_mesh.scale = Vector3(1.18, 0.92, 1.18)
		else:
			body_mesh.scale = Vector3.ONE
	if claw_arms != null:
		claw_arms.visible = (archetype == &"claw")
	if bomb_pack != null:
		bomb_pack.visible = (archetype == &"bomber")
		bomb_pack.scale = Vector3.ONE
	if regen_halo != null:
		regen_halo.visible = regen_enabled
	if type_tag != null:
		type_tag.text = _build_type_tag()
		type_tag.modulate = _base_color.lightened(0.25)
		type_tag.visible = bool(SaveManager.get_setting("debug_overlay_enabled", false))

	if visual_pivot != null:
		visual_pivot.scale = Vector3.ONE * scale_factor
		visual_pivot.rotation = Vector3.ZERO

	heading_idx = posmod(h_idx, 4)
	global_position = Vector3(world_pos.x, 0.0, world_pos.z)
	rotation = Vector3(0.0, TrackChunk.heading_to_yaw(heading_idx), 0.0)
	_patrol_dir = -1.0 if (randi() % 2 == 0) else 1.0
	state = MutantState.PATROL
	_refresh_hp_bar()


func take_damage(amount: float, hurt_type: StringName, car: CarController, combat_mgr: Node) -> bool:
	if state == MutantState.DEAD or state == MutantState.THROWN_OUT:
		return false
	current_hp = maxf(0.0, current_hp - amount)
	_time_since_hit = 0.0
	_hit_flash_timer = 0.15
	if body_mesh != null:
		body_mesh.material_override = MaterialLibrary.get_flash_material()
	_refresh_hp_bar()

	if current_hp <= 0.0:
		var right: Vector3 = car.get_right_vector() if car != null else Vector3.RIGHT
		var fwd: Vector3 = car.get_forward_vector() if car != null else Vector3.FORWARD
		var s_dir: float = float(attached_side) if attached_side != 0 else 1.0
		var vel: Vector3 = fwd * 12.0 + right * (s_dir * 16.0) + Vector3(0.0, 11.0, 0.0)
		var was_windup: bool = (state == MutantState.ATTACK_WINDUP)
		kill_and_throw(hurt_type, vel, combat_mgr, was_windup, car)
		return true
	return false


func kill_and_throw(hurt_type: StringName, launch_vel: Vector3, combat_mgr: Node, is_break_attack: bool = false, car: CarController = null) -> void:
	if state == MutantState.DEAD or state == MutantState.THROWN_OUT:
		return

	if attached_slot >= 0:
		var detached_slot: int = attached_slot
		if car != null:
			car.release_slot(detached_slot)
		attached_slot = -1
		attached_side = 0
		EventBus.enemy_detached.emit(mutant_id, detached_slot, hurt_type)

	state = MutantState.THROWN_OUT
	_fly_vel = launch_vel
	_fly_ang_vel = Vector3(6.0, 7.0, 5.0)
	_fly_timer = 0.65
	if hp_bar_root != null:
		hp_bar_root.visible = false
	if type_tag != null:
		type_tag.visible = false

	if combat_mgr != null and combat_mgr.has_method("on_mutant_killed"):
		combat_mgr.on_mutant_killed(self, hurt_type, is_break_attack)


## Advances mutant FSM. Returns true when finished and ready to return to PoolManager.
func step_mutant(delta: float, car: CarController, combat_mgr: Node) -> bool:
	if state == MutantState.DEAD:
		return true

	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
		if _hit_flash_timer <= 0.0 and body_mesh != null and state != MutantState.ATTACK_WINDUP:
			body_mesh.material_override = _shared_base_mat

	_step_limb_animation(delta)

	if regen_enabled and current_hp < max_hp and (state == MutantState.HANG or state == MutantState.ATTACK_WINDUP or state == MutantState.ALERT or state == MutantState.PATROL):
		_time_since_hit += delta
		if _time_since_hit >= regen_delay:
			current_hp = minf(max_hp, current_hp + regen_hp_per_sec * delta)
			_refresh_hp_bar()

	if archetype == &"bomber" and bomb_pack != null and bomb_pack.visible and (state == MutantState.PATROL or state == MutantState.ALERT):
		_pulse_timer += delta
		bomb_pack.scale = Vector3.ONE * (1.0 + sin(_pulse_timer * 14.0) * 0.15)

	match state:
		MutantState.PATROL, MutantState.ALERT:
			return _step_ground(delta, car, combat_mgr)
		MutantState.JUMP:
			_step_jump(delta, car)
			return false
		MutantState.HANG:
			_step_hang(delta, car)
			return false
		MutantState.ATTACK_WINDUP:
			_step_windup(delta, car)
			return false
		MutantState.THROWN_OUT:
			return _step_thrown(delta)
		_:
			return true


func apply_origin_shift(delta_shift: Vector3) -> void:
	if state == MutantState.HANG or state == MutantState.ATTACK_WINDUP:
		return
	global_position += delta_shift
	_jump_start_pos += delta_shift


func _step_ground(delta: float, car: CarController, combat_mgr: Node) -> bool:
	if car == null:
		return true

	var fwd: Vector3 = TrackChunk.heading_to_forward(heading_idx)
	var right: Vector3 = TrackChunk.heading_to_right(heading_idx)
	var rel: Vector3 = global_position - car.global_position
	var dz: float = rel.dot(fwd)
	var dx: float = rel.dot(right)

	# Passed far behind player: recycle cleanly.
	if dz < -45.0:
		state = MutantState.DEAD
		return true

	if state == MutantState.PATROL:
		var spd: float = _bomber_patrol_speed if archetype == &"bomber" else walk_speed
		global_position += right * (_patrol_dir * spd * delta)
		if archetype != &"bomber" and alarm_range > 0.0 and dz > 0.0 and dz <= alarm_range:
			state = MutantState.ALERT
	elif state == MutantState.ALERT:
		var chase_dir: float = 0.0
		if archetype != &"bomber":
			var car_hw_alert: float = car.get_half_width()
			if absf(dx) > car_hw_alert * 0.6:
				var target_dx: float = (1.0 if dx >= 0.0 else -1.0) * (car_hw_alert + 1.2)
				var diff_x: float = target_dx - dx
				if absf(diff_x) > 0.25:
					chase_dir = signf(diff_x)
		global_position += (right * chase_dir - fwd * 0.2) * (run_speed * delta)

	# Re-evaluate relative offset after movement
	rel = global_position - car.global_position
	dz = rel.dot(fwd)
	dx = rel.dot(right)
	var car_hw: float = car.get_half_width()
	var car_hl: float = car.get_half_length()

	if archetype == &"bomber":
		var hit_r: float = 0.85 * scale_factor
		if absf(dz) <= (car_hl + hit_r) and absf(dx) <= (car_hw + hit_r):
			if car.is_invulnerable():
				var boost_launch: Vector3 = fwd * (car.current_speed * 0.85 + 18.0) + right * (signf(dx) * 14.0) + Vector3(0.0, 14.0, 0.0)
				kill_and_throw(&"strike", boost_launch, combat_mgr, false, car)
				return false
			if not car.is_crashed and combat_mgr != null and combat_mgr.has_method("handle_bomber_explosion"):
				combat_mgr.handle_bomber_explosion(self)
			state = MutantState.DEAD
			return true
		if dz < -(car_hl + 0.5) and not near_miss_awarded and absf(dx) <= (car_hw + _bomber_near_miss_radius):
			near_miss_awarded = true
			EventBus.perfect_action_triggered.emit(&"miss_explosion")
		return false

	# Jumper or Claw on road: check direct frontal roadkill first.
	if absf(dz) <= (car_hl + 0.85) and absf(dx) <= (car_hw + 0.45):
		var launch: Vector3 = fwd * (car.current_speed * 0.8 + 14.0) + right * (signf(dx) * 10.0) + Vector3(0.0, 12.0, 0.0)
		kill_and_throw(&"collide", launch, combat_mgr, false, car)
		return false

	# Check jump onto car sides
	if alarm_range > 0.0 and not car.is_crashed and car.cornering_state == CarController.CorneringState.NORMAL:
		if dz >= _jump_trigger_min and dz <= _jump_trigger_max and absf(dx) <= _jump_lateral_range and absf(dx) >= (car_hw * 0.75):
			if car.has_free_slot():
				var pref_side: int = -1 if dx < 0.0 else 1
				var slot_idx: int = car.claim_slot(pref_side, self)
				if slot_idx >= 0:
					attached_slot = slot_idx
					attached_side = CarController.get_slot_side(slot_idx)
					_jump_start_pos = global_position
					_jump_t = 0.0
					state = MutantState.JUMP

	return false


func _step_jump(delta: float, car: CarController) -> void:
	if car == null or attached_slot < 0:
		state = MutantState.DEAD
		return
	var marker: Marker3D = car.get_slot_marker(attached_slot)
	if marker == null:
		state = MutantState.DEAD
		return

	_jump_t += delta / maxf(0.05, _jump_duration)
	var t: float = clampf(_jump_t, 0.0, 1.0)
	var target_pos: Vector3 = marker.global_position
	var pos: Vector3 = _jump_start_pos.lerp(target_pos, t)
	pos.y += sin(t * PI) * 2.4
	global_position = pos

	if t >= 1.0:
		state = MutantState.HANG
		_hang_timer = 0.0
		_attack_timer = 0.0
		EventBus.enemy_attached.emit(mutant_id, attached_slot)


func _step_hang(delta: float, car: CarController) -> void:
	if car == null or attached_slot < 0:
		state = MutantState.DEAD
		return
	var marker: Marker3D = car.get_slot_marker(attached_slot)
	if marker != null:
		global_position = marker.global_position
	if car.visual_root != null:
		global_rotation = car.visual_root.global_rotation

	if car.is_crashed:
		return

	if archetype == &"jumper":
		if car.cornering_state != CarController.CorneringState.AUTO_CORNERING:
			_hang_timer += delta
	elif archetype == &"claw":
		_attack_timer += delta
		if _attack_timer >= attack_interval:
			_attack_timer = 0.0
			_windup_timer = _claw_windup_sec
			state = MutantState.ATTACK_WINDUP


func _step_windup(delta: float, car: CarController) -> void:
	if car == null or attached_slot < 0:
		state = MutantState.DEAD
		return
	var marker: Marker3D = car.get_slot_marker(attached_slot)
	if marker != null:
		global_position = marker.global_position
	if car.visual_root != null:
		global_rotation = car.visual_root.global_rotation

	if body_mesh != null:
		var blink: bool = int(_windup_timer * 16.0) % 2 == 0
		body_mesh.material_override = MaterialLibrary.get_windup_material(blink)

	_windup_timer -= delta
	if _windup_timer <= 0.0:
		if body_mesh != null:
			body_mesh.material_override = _shared_base_mat
		if not car.is_crashed:
			car.apply_damage(maxi(1, int(damage)), &"ByClaw")
		state = MutantState.HANG


func get_drag_multiplier_for_stage(stage: int) -> float:
	if _drag_multipliers.is_empty():
		return 1.5
	var idx: int = clampi(stage, 0, _drag_multipliers.size() - 1)
	return float(_drag_multipliers[idx])


func _step_thrown(delta: float) -> bool:
	_fly_vel.y -= 26.0 * delta
	global_position += _fly_vel * delta
	if visual_pivot != null:
		visual_pivot.rotation += _fly_ang_vel * delta
	_fly_timer -= delta
	if _fly_timer <= 0.0 or global_position.y < -8.0:
		state = MutantState.DEAD
		return true
	return false


func _build_type_tag() -> String:
	if mutant_id == &"WanderMutant":
		return "WANDER"
	if mutant_id == &"LuckyMutant":
		return "LUCKY ★"
	if mutant_id == &"BigBombMutant_lv1":
		return "BIG BOMB!!"
	var id_str: String = String(mutant_id)
	var lv_idx: int = id_str.find("_lv")
	var lv_suffix: String = "Lv" + id_str.substr(lv_idx + 3) if lv_idx >= 0 else ""
	if archetype == &"claw":
		var prefix_c: String = "CLAW+R" if regen_enabled else "CLAW"
		return (prefix_c + " " + lv_suffix).strip_edges()
	if archetype == &"bomber":
		return ("BOMBER " + lv_suffix).strip_edges()
	var prefix_j: String = "JUMPER+R" if regen_enabled else "JUMPER"
	return (prefix_j + " " + lv_suffix).strip_edges()


func _refresh_hp_bar() -> void:
	if hp_bar_root == null or hp_bar_fill == null:
		return
	var show: bool = current_hp < max_hp and current_hp > 0.0
	hp_bar_root.visible = show
	if show:
		var ratio: float = clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)
		hp_bar_fill.scale = Vector3(ratio, 1.0, 1.0)
		hp_bar_fill.position.x = -0.5 * (1.0 - ratio)


func _on_debug_overlay_changed(enabled: bool) -> void:
	if type_tag != null:
		type_tag.visible = enabled and state != MutantState.DEAD and state != MutantState.THROWN_OUT


func _reset_limb_poses() -> void:
	if arm_l != null:
		arm_l.rotation = Vector3.ZERO
	if arm_r != null:
		arm_r.rotation = Vector3.ZERO
	if leg_l != null:
		leg_l.rotation = Vector3.ZERO
	if leg_r != null:
		leg_r.rotation = Vector3.ZERO


func _step_limb_animation(delta: float) -> void:
	if state == MutantState.PATROL or state == MutantState.ALERT:
		var spd: float = 14.0 if state == MutantState.ALERT else 7.5
		_anim_time = wrapf(_anim_time + delta * spd, -TAU, TAU)
		var swing: float = sin(_anim_time) * 0.55
		if leg_l != null:
			leg_l.rotation.x = swing
		if leg_r != null:
			leg_r.rotation.x = -swing
		if arm_l != null:
			arm_l.rotation.x = -swing * 0.85
		if arm_r != null:
			arm_r.rotation.x = swing * 0.85
	elif state == MutantState.HANG or state == MutantState.ATTACK_WINDUP:
		_anim_time = wrapf(_anim_time + delta * 12.0, -TAU, TAU)
		var clutch: float = -1.1 + sin(_anim_time) * 0.25
		if arm_l != null:
			arm_l.rotation.x = clutch
		if arm_r != null:
			arm_r.rotation.x = -1.1 - sin(_anim_time) * 0.25
		if leg_l != null:
			leg_l.rotation.x = 0.35
		if leg_r != null:
			leg_r.rotation.x = -0.25
	if regen_halo != null and regen_halo.visible:
		regen_halo.rotation.y = wrapf(regen_halo.rotation.y + delta * 3.0, -TAU, TAU)
