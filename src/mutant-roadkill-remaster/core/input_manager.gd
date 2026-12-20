extends Node

## Unified input abstraction for Tilt, Touch Buttons, Keyboard, and 90-degree Swipe gestures.

enum ControlMode {
	TILT = 0,
	TOUCH_BUTTONS = 1,
	KEYBOARD = 2,
}

signal swipe_turn_requested(direction: int)
signal control_mode_changed(new_mode: int)
signal pause_requested()

var _control_mode: ControlMode = ControlMode.KEYBOARD
var _steer_value: float = 0.0
var _tilt_filtered_axis: float = 0.0
var _tilt_neutral_offset: float = 0.0

var _touch_left_held: bool = false
var _touch_right_held: bool = false

# Swipe gesture tracking
var _gesture_active: bool = false
var _gesture_triggered: bool = false
var _gesture_start_pos: Vector2 = Vector2.ZERO
var _gesture_start_time_sec: float = 0.0

# Config parameters loaded from controls_config.json
var _tilt_deadzone: float = 0.06
var _tilt_max_angle_rad: float = 0.45
var _tilt_low_pass_alpha: float = 0.18
var _tilt_sensitivity: float = 1.0
var _tilt_invert: bool = false
var _keyboard_response_speed: float = 8.0
var _swipe_min_ratio: float = 0.05
var _swipe_min_px: float = 56.0
var _swipe_max_duration: float = 0.35
var _swipe_horiz_dominance: float = 1.4


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_input_actions()
	_load_config()
	if OS.has_feature("android") or OS.has_feature("ios"):
		_control_mode = ControlMode.TILT
	else:
		_control_mode = ControlMode.KEYBOARD


func _physics_process(delta: float) -> void:
	match _control_mode:
		ControlMode.TILT:
			_update_tilt_steer(delta)
		ControlMode.TOUCH_BUTTONS:
			var target: float = (1.0 if _touch_right_held else 0.0) - (1.0 if _touch_left_held else 0.0)
			if is_zero_approx(target):
				target = Input.get_axis(&"steer_left", &"steer_right")
			_steer_value = move_toward(_steer_value, target, _keyboard_response_speed * delta)
		ControlMode.KEYBOARD:
			var target_kb: float = Input.get_axis(&"steer_left", &"steer_right")
			_steer_value = move_toward(_steer_value, target_kb, _keyboard_response_speed * delta)


func _input(event: InputEvent) -> void:
	if get_tree() != null and get_tree().paused:
		return
	if event is InputEventScreenTouch:
		var touch_ev: InputEventScreenTouch = event as InputEventScreenTouch
		if touch_ev.index == 0:
			if touch_ev.pressed:
				_begin_gesture(touch_ev.position)
			else:
				_evaluate_gesture(touch_ev.position, true)
	elif event is InputEventScreenDrag:
		var drag_ev: InputEventScreenDrag = event as InputEventScreenDrag
		if drag_ev.index == 0 and _gesture_active:
			_evaluate_gesture(drag_ev.position, false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		pause_requested.emit()
		return
	if event.is_action_pressed(&"swipe_left"):
		swipe_turn_requested.emit(-1)
		return
	if event.is_action_pressed(&"swipe_right"):
		swipe_turn_requested.emit(1)
		return

	if event is InputEventMouseButton:
		var mb_ev: InputEventMouseButton = event as InputEventMouseButton
		if mb_ev.button_index == MOUSE_BUTTON_LEFT:
			if mb_ev.pressed:
				_begin_gesture(mb_ev.position)
			else:
				_evaluate_gesture(mb_ev.position, true)
	elif event is InputEventMouseMotion:
		var mm_ev: InputEventMouseMotion = event as InputEventMouseMotion
		if _gesture_active and (mm_ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_evaluate_gesture(mm_ev.position, false)


func get_steer_axis() -> float:
	return _steer_value


func set_touch_steer(left_held: bool, right_held: bool) -> void:
	_touch_left_held = left_held
	_touch_right_held = right_held


func set_control_mode(mode: int) -> void:
	var clamped: int = clampi(mode, ControlMode.TILT, ControlMode.KEYBOARD)
	if _control_mode == clamped:
		return
	_control_mode = clamped as ControlMode
	_touch_left_held = false
	_touch_right_held = false
	_steer_value = 0.0
	control_mode_changed.emit(int(_control_mode))


func cycle_control_mode() -> int:
	var next_mode: int = (int(_control_mode) + 1) % 3
	set_control_mode(next_mode)
	return next_mode


func get_control_mode() -> int:
	return int(_control_mode)


func get_control_mode_name() -> String:
	match _control_mode:
		ControlMode.TILT:
			return "TILT"
		ControlMode.TOUCH_BUTTONS:
			return "TOUCH"
		_:
			return "KEYBOARD"


## Captures the current lateral gravity reading as the neutral steering center.
func calibrate_tilt() -> void:
	var raw_axis: float = _read_raw_tilt_axis()
	_tilt_neutral_offset = raw_axis
	_tilt_filtered_axis = 0.0
	_steer_value = 0.0


func get_tilt_sensitivity() -> float:
	return _tilt_sensitivity


func set_tilt_sensitivity(val: float) -> void:
	_tilt_sensitivity = clampf(val, 0.4, 2.5)


func get_tilt_invert() -> bool:
	return _tilt_invert


func set_tilt_invert(inv: bool) -> void:
	_tilt_invert = inv


func get_tilt_neutral_offset() -> float:
	return _tilt_neutral_offset


func set_tilt_neutral_offset(off: float) -> void:
	_tilt_neutral_offset = clampf(off, -1.0, 1.0)


## Allows automated tests or UI triggers to inject a discrete 90-degree turn request.
func inject_swipe(direction: int) -> void:
	if direction == -1 or direction == 1:
		swipe_turn_requested.emit(direction)


func _update_tilt_steer(delta: float) -> void:
	var raw_axis: float = _read_raw_tilt_axis()
	if is_zero_approx(raw_axis) and _has_no_motion_sensor():
		var kb_fallback: float = Input.get_axis(&"steer_left", &"steer_right")
		_steer_value = move_toward(_steer_value, kb_fallback, _keyboard_response_speed * delta)
		return

	var centered: float = raw_axis - _tilt_neutral_offset
	if absf(centered) < _tilt_deadzone:
		centered = 0.0
	else:
		var sign_val: float = signf(centered)
		centered = sign_val * ((absf(centered) - _tilt_deadzone) / maxf(0.05, _tilt_max_angle_rad - _tilt_deadzone))

	var normalized: float = clampf(centered * _tilt_sensitivity, -1.0, 1.0)
	if _tilt_invert:
		normalized = -normalized

	_tilt_filtered_axis = lerpf(_tilt_filtered_axis, normalized, _tilt_low_pass_alpha)
	_steer_value = _tilt_filtered_axis


func _read_raw_tilt_axis() -> float:
	var g: Vector3 = Input.get_gravity()
	if g.length_squared() < 0.001:
		g = Input.get_accelerometer()
	if g.length_squared() < 0.001:
		return 0.0
	# In landscape orientation on Android, device +X points toward the right edge of screen.
	var norm_g: Vector3 = g.normalized()
	return clampf(norm_g.x, -1.0, 1.0)


func _has_no_motion_sensor() -> bool:
	return Input.get_gravity().length_squared() < 0.001 and Input.get_accelerometer().length_squared() < 0.001


func _begin_gesture(pos: Vector2) -> void:
	_gesture_active = true
	_gesture_triggered = false
	_gesture_start_pos = pos
	_gesture_start_time_sec = float(Time.get_ticks_msec()) * 0.001


func _evaluate_gesture(pos: Vector2, is_release: bool) -> void:
	if not _gesture_active:
		return
	if not _gesture_triggered:
		var elapsed: float = (float(Time.get_ticks_msec()) * 0.001) - _gesture_start_time_sec
		if elapsed <= _swipe_max_duration:
			var delta_vec: Vector2 = pos - _gesture_start_pos
			var vp_width: float = 1280.0
			var vp: Viewport = get_viewport()
			if vp != null:
				vp_width = maxf(320.0, vp.get_visible_rect().size.x)
			var threshold_px: float = maxf(_swipe_min_px, vp_width * _swipe_min_ratio)
			if absf(delta_vec.x) >= threshold_px and absf(delta_vec.x) >= absf(delta_vec.y) * _swipe_horiz_dominance:
				_gesture_triggered = true
				swipe_turn_requested.emit(1 if delta_vec.x > 0.0 else -1)
	if is_release:
		_gesture_active = false


func _load_config() -> void:
	if not DataManager.is_loaded():
		return
	var cfg: Dictionary = DataManager.get_controls_config()
	var tilt: Dictionary = cfg.get("tilt", {}) as Dictionary
	var kb: Dictionary = cfg.get("keyboard", {}) as Dictionary
	var sw: Dictionary = cfg.get("swipe", {}) as Dictionary

	_tilt_deadzone = float(tilt.get("deadzone", _tilt_deadzone))
	_tilt_max_angle_rad = float(tilt.get("max_angle_rad", _tilt_max_angle_rad))
	_tilt_low_pass_alpha = float(tilt.get("low_pass_alpha", _tilt_low_pass_alpha))
	_tilt_sensitivity = float(tilt.get("sensitivity", _tilt_sensitivity))
	_tilt_invert = bool(tilt.get("invert", _tilt_invert))
	_keyboard_response_speed = float(kb.get("steer_response_speed", _keyboard_response_speed))
	_swipe_min_ratio = float(sw.get("min_distance_ratio", _swipe_min_ratio))
	_swipe_min_px = float(sw.get("min_distance_px", _swipe_min_px))
	_swipe_max_duration = float(sw.get("max_duration_sec", _swipe_max_duration))
	_swipe_horiz_dominance = float(sw.get("horizontal_dominance", _swipe_horiz_dominance))


func _ensure_input_actions() -> void:
	_bind_key_action(&"steer_left", [KEY_A, KEY_LEFT])
	_bind_key_action(&"steer_right", [KEY_D, KEY_RIGHT])
	_bind_key_action(&"swipe_left", [KEY_Q])
	_bind_key_action(&"swipe_right", [KEY_E])
	_bind_key_action(&"debug_cycle_vehicle", [KEY_V])
	_bind_key_action(&"debug_cycle_input_mode", [KEY_M])
	_bind_key_action(&"debug_calibrate_tilt", [KEY_C])
	_bind_key_action(&"debug_damage_mutant", [KEY_K])
	_bind_key_action(&"debug_spawn_jumper", [KEY_1])
	_bind_key_action(&"debug_spawn_claw", [KEY_2])
	_bind_key_action(&"debug_spawn_bomber", [KEY_3])
	_bind_key_action(&"debug_spawn_regen", [KEY_4])
	_bind_key_action(&"debug_spawn_bigbomb", [KEY_5])
	_bind_key_action(&"debug_super_bomb", [KEY_B])
	_bind_key_action(&"debug_cycle_upgrade", [KEY_U])
	_bind_key_action(&"debug_trigger_powerup", [KEY_G])
	_bind_key_action(&"debug_restart", [KEY_R])
	_bind_key_action(&"debug_toggle_hud", [KEY_F3])
	_bind_key_action(&"pause", [KEY_ESCAPE])


func _bind_key_action(action_name: StringName, keys: Array[Key]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for key_code: Key in keys:
		var already_bound: bool = false
		for ev: InputEvent in InputMap.action_get_events(action_name):
			if ev is InputEventKey and (ev as InputEventKey).keycode == key_code:
				already_bound = true
				break
		if not already_bound:
			var key_ev: InputEventKey = InputEventKey.new()
			key_ev.keycode = key_code
			InputMap.action_add_event(action_name, key_ev)
