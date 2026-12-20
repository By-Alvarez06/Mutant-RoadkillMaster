class_name DebugHUD
extends CanvasLayer

## Greybox diagnostic overlay with safe-area margins, telemetry, swipe alerts, and touch controls.

signal cycle_vehicle_pressed()
signal restart_pressed()
signal damage_mutant_pressed()
signal super_bomb_pressed()

var _car: CarController = null
var _track_gen: TrackGenerator = null
var _combat_mgr: CombatManager = null
var _obs_spawner: ObstacleSpawner = null
var _mutant_spawner: MutantSpawner = null
var _powerup_mgr: PowerUpManager = null
var _weapon_sys: WeaponSystem = null
var _origin_shifts: int = 0
var _perfect_timer: float = 0.0
var _scrape_timer: float = 0.0
var _crashed_reason: StringName = &""
var _left_held: bool = false
var _right_held: bool = false

@onready var safe_root: MarginContainer = $SafeRoot
@onready var telemetry_label: Label = $SafeRoot/TopRow/TelemetryPanel/TelemetryLabel
@onready var alert_label: Label = $SafeRoot/TopRow/CenterAlerts/AlertLabel
@onready var perfect_label: Label = $SafeRoot/TopRow/CenterAlerts/PerfectLabel
@onready var crash_label: Label = $SafeRoot/TopRow/CenterAlerts/CrashLabel
@onready var btn_vehicle: Button = $SafeRoot/TopRow/ActionButtons/BtnVehicle
@onready var btn_mode: Button = $SafeRoot/TopRow/ActionButtons/BtnMode
@onready var btn_calibrate: Button = $SafeRoot/TopRow/ActionButtons/BtnCalibrate
@onready var btn_dmg_mutant: Button = $SafeRoot/TopRow/ActionButtons/BtnDamageMutant
@onready var btn_super_bomb: Button = $SafeRoot/TopRow/ActionButtons/BtnSuperBomb
@onready var btn_restart: Button = $SafeRoot/TopRow/ActionButtons/BtnRestart
@onready var touch_row: HBoxContainer = $SafeRoot/BottomTouchRow
@onready var btn_touch_left: Button = $SafeRoot/BottomTouchRow/BtnTouchLeft
@onready var btn_touch_right: Button = $SafeRoot/BottomTouchRow/BtnTouchRight


func _ready() -> void:
	_apply_safe_area()
	visible = bool(SaveManager.get_setting("debug_overlay_enabled", false))
	btn_vehicle.pressed.connect(func() -> void: cycle_vehicle_pressed.emit())
	btn_mode.pressed.connect(_on_mode_pressed)
	btn_calibrate.pressed.connect(func() -> void: InputManager.calibrate_tilt())
	btn_dmg_mutant.pressed.connect(func() -> void: damage_mutant_pressed.emit())
	btn_super_bomb.pressed.connect(func() -> void: super_bomb_pressed.emit())
	btn_restart.pressed.connect(func() -> void: restart_pressed.emit())

	btn_touch_left.button_down.connect(func() -> void:
		_left_held = true
		InputManager.set_touch_steer(_left_held, _right_held)
	)
	btn_touch_left.button_up.connect(func() -> void:
		_left_held = false
		InputManager.set_touch_steer(_left_held, _right_held)
	)
	btn_touch_right.button_down.connect(func() -> void:
		_right_held = true
		InputManager.set_touch_steer(_left_held, _right_held)
	)
	btn_touch_right.button_up.connect(func() -> void:
		_right_held = false
		InputManager.set_touch_steer(_left_held, _right_held)
	)

	EventBus.run_started.connect(_on_run_started)
	EventBus.perfect_action_triggered.connect(_on_perfect_action)
	EventBus.guardrail_scraped.connect(_on_guardrail_scraped)
	EventBus.player_crashed.connect(_on_player_crashed)
	EventBus.run_ended.connect(_on_run_ended)
	EventBus.origin_shifted.connect(_on_origin_shifted)
	EventBus.powerup_roulette_awarded.connect(_on_roulette_awarded)
	EventBus.super_bomb_triggered.connect(_on_super_bomb_triggered)
	InputManager.control_mode_changed.connect(_on_control_mode_changed)

	_refresh_control_mode_ui()


func setup(car: CarController, track_gen: TrackGenerator, combat_mgr: CombatManager = null, obs_spawner: ObstacleSpawner = null, mutant_spawner: MutantSpawner = null, powerup_mgr: PowerUpManager = null, weapon_sys: WeaponSystem = null) -> void:
	_car = car
	_track_gen = track_gen
	_combat_mgr = combat_mgr
	_obs_spawner = obs_spawner
	_mutant_spawner = mutant_spawner
	_powerup_mgr = powerup_mgr
	_weapon_sys = weapon_sys
	_refresh_control_mode_ui()


func _process(delta: float) -> void:
	if _perfect_timer > 0.0:
		_perfect_timer = maxf(0.0, _perfect_timer - delta)
		if _perfect_timer <= 0.0:
			perfect_label.visible = false
	if _scrape_timer > 0.0:
		_scrape_timer = maxf(0.0, _scrape_timer - delta)

	_update_telemetry()
	_update_corner_alert()


func _update_telemetry() -> void:
	if _car == null or _track_gen == null:
		return

	var stats: Dictionary = PoolManager.get_stats()
	var miles: float = _car.distance_meters / 1609.34
	var state_names: Array[String] = ["NORMAL", "LIVE_ZONE", "DEAD_ZONE", "AUTO_CORNER"]
	var state_str: String = state_names[int(_car.cornering_state)]
	var scrape_tag: String = " [RAIL]" if _scrape_timer > 0.0 else ""

	var left_cnt: int = _car.get_attached_on_side(-1).size()
	var right_cnt: int = _car.get_attached_on_side(1).size()
	var kills: int = _combat_mgr.run_kills if _combat_mgr != null else 0
	var combo: int = _combat_mgr.combo_count if _combat_mgr != null else 0
	var coins: int = _combat_mgr.run_coins if _combat_mgr != null else 0
	var tier_name: String = _mutant_spawner.get_active_tier_name(_car.distance_meters) if _mutant_spawner != null else "-"
	var obs_cnt: int = _obs_spawner.get_active_count() if _obs_spawner != null else 0
	var mut_cnt: int = _mutant_spawner.get_active_count() if _mutant_spawner != null else 0
	var cur_en: float = _powerup_mgr.current_energy if _powerup_mgr != null else 0.0
	var max_en: float = _powerup_mgr.max_energy if _powerup_mgr != null else 60.0
	var en_tier: int = (_powerup_mgr.energy_tier_idx + 1) if _powerup_mgr != null else 1
	var upg_lvl: int = _powerup_mgr.upgrade_level if _powerup_mgr != null else 1
	var sb_cnt: int = _powerup_mgr.super_bomb_charges if _powerup_mgr != null else 0

	var pw_parts: Array[String] = []
	if _powerup_mgr != null and _powerup_mgr.nitro_timer > 0.0:
		pw_parts.append("NITRO:%.1fs" % _powerup_mgr.nitro_timer)
	if _powerup_mgr != null and _powerup_mgr.shock_timer > 0.0:
		pw_parts.append("SHOCK:%.1fs" % _powerup_mgr.shock_timer)
	if _powerup_mgr != null and _powerup_mgr.repair_timer > 0.0:
		pw_parts.append("REPAIR:%.1fs" % _powerup_mgr.repair_timer)
	if _weapon_sys != null and _weapon_sys.in_car_active:
		pw_parts.append("%s:%d/%d" % [_weapon_sys.in_car_name, _weapon_sys.in_car_ammo, _weapon_sys.in_car_max_ammo])
	if _weapon_sys != null and _weapon_sys.on_car_active:
		pw_parts.append("%s:%d/%d" % [_weapon_sys.on_car_name, _weapon_sys.on_car_ammo, _weapon_sys.on_car_max_ammo])
	var pw_str: String = " | ".join(pw_parts) if not pw_parts.is_empty() else "None"

	var fps: int = Engine.get_frames_per_second()
	var frame_ms: float = 1000.0 / float(maxi(1, fps))
	var draw_calls: int = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims: int = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var qual_name: String = String(GraphicsQualityManager.get_preset()).to_upper()

	telemetry_label.text = (
		"FPS: %d (%.1f ms) | Draws: %d | Prims: %d | Qual: %s\n"
		+ "Dist: %.1f m (%.2f mi) | Tier: %s | SmokeTier: %d\n"
		+ "HP: %d/%d | Spd: %.1f m/s (G%d) | X: %.2f m%s\n"
		+ "Vehicle: %s | Biome: %s | Corner: %s\n"
		+ "Hang L:%d R:%d | Tip: %.1f deg | Kills:%d Combo:%dx SC:%d\n"
		+ "Energy: %.0f/%.0f (T%d) | Upg: Lv%d [U] | Bombs:%d [B] | Act: %s\n"
		+ "Obs:%d Mut:%d | Shifts:%d | Pool Act:%d Av:%d Alloc:%d\n"
		+ "Dev: [1-5]Spawn [G]PowerUp [U]UpgLv [B]SuperBomb [K]Dmg | Blue=Wnd Gold=Lck"
	) % [
		fps,
		frame_ms,
		draw_calls,
		prims,
		qual_name,
		_car.distance_meters,
		miles,
		tier_name,
		_car.get_damage_smoke_tier(),
		_car.current_hp,
		_car.max_hp,
		_car.current_speed,
		_car.get_speed_grade_index() + 1,
		_car.lateral_offset,
		scrape_tag,
		_car.get_display_name(),
		String(_track_gen.get_current_biome()).to_upper(),
		state_str,
		left_cnt,
		right_cnt,
		_car.mutant_tip_roll_deg,
		kills,
		combo,
		coins,
		cur_en,
		max_en,
		en_tier,
		upg_lvl,
		sb_cnt,
		pw_str,
		obs_cnt,
		mut_cnt,
		_origin_shifts,
		int(stats.get("active", 0)),
		int(stats.get("available", 0)),
		int(stats.get("runtime_allocations", 0)),
	]


func _update_corner_alert() -> void:
	if _car == null:
		alert_label.visible = false
		return

	var corner: TrackChunk = _car.get_active_corner()
	var dist: float = _car.get_distance_to_active_corner()
	if corner == null or _car.is_crashed or _car.cornering_state == CarController.CorneringState.AUTO_CORNERING or dist > 65.0:
		alert_label.visible = false
		return

	alert_label.visible = true
	if corner.allowed_turn_mask == TrackChunk.TURN_LEFT:
		alert_label.text = "<<< SWIPE LEFT [Q] (%.0f m)" % dist
	elif corner.allowed_turn_mask == TrackChunk.TURN_RIGHT:
		alert_label.text = "SWIPE RIGHT [E] >>> (%.0f m)" % dist
	else:
		alert_label.text = "<<< SWIPE LEFT [Q]  |  RIGHT [E] >>> (%.0f m)" % dist


func _on_mode_pressed() -> void:
	InputManager.cycle_control_mode()


func _on_control_mode_changed(_new_mode: int) -> void:
	_refresh_control_mode_ui()


func _refresh_control_mode_ui() -> void:
	btn_mode.text = "Input: %s [M]" % InputManager.get_control_mode_name()
	touch_row.visible = (InputManager.get_control_mode() == InputManager.ControlMode.TOUCH_BUTTONS)


func _on_run_started(_vehicle_id: StringName) -> void:
	_origin_shifts = 0
	_crashed_reason = &""
	crash_label.visible = false
	perfect_label.visible = false
	alert_label.visible = false


func _on_perfect_action(action_id: StringName) -> void:
	perfect_label.text = "PERFECT %s!" % String(action_id).to_upper()
	perfect_label.visible = true
	_perfect_timer = 1.2


func _on_guardrail_scraped(_side: int) -> void:
	_scrape_timer = 0.35


func _on_player_crashed(reason: StringName) -> void:
	_crashed_reason = reason
	crash_label.text = "CRASHED (%s)!" % String(_crashed_reason)
	crash_label.visible = true


func _on_run_ended(_summary: Dictionary) -> void:
	crash_label.visible = false


func _on_origin_shifted(_shift_delta: Vector3, total_shifts: int) -> void:
	_origin_shifts = total_shifts


func _on_roulette_awarded(reward_id: StringName, level: int) -> void:
	perfect_label.text = "POWER-UP: %s (Lv%d)" % [String(reward_id).to_upper(), level]
	perfect_label.visible = true
	_perfect_timer = 1.4


func _on_super_bomb_triggered(_origin: Vector3, kills_in_blast: int) -> void:
	perfect_label.text = "SUPER BOMB! (%d KILLS)" % kills_in_blast
	perfect_label.visible = true
	_perfect_timer = 1.5


func _apply_safe_area() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var win_size: Vector2i = DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0:
		return
	var left_pad: int = maxi(16, safe.position.x)
	var top_pad: int = maxi(12, safe.position.y)
	var right_pad: int = maxi(16, win_size.x - (safe.position.x + safe.size.x))
	var bottom_pad: int = maxi(12, win_size.y - (safe.position.y + safe.size.y))
	safe_root.add_theme_constant_override("margin_left", left_pad)
	safe_root.add_theme_constant_override("margin_top", top_pad)
	safe_root.add_theme_constant_override("margin_right", right_pad)
	safe_root.add_theme_constant_override("margin_bottom", bottom_pad)
