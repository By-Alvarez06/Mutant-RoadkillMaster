class_name GameplayHUD
extends CanvasLayer

## Clean, responsive production HUD with Safe Areas, touch steering, Super Bomb, and Headstart buttons.

signal pause_pressed()
signal super_bomb_pressed()
signal headstart_pressed(is_super: bool)

var _car: CarController = null
var _combat_mgr: CombatManager = null
var _powerup_mgr: PowerUpManager = null
var _weapon_sys: WeaponSystem = null
var _banner_timer: float = 0.0
var _left_held: bool = false
var _right_held: bool = false

@onready var safe_root: MarginContainer = $SafeRoot
@onready var hp_bar: ProgressBar = $SafeRoot/VBox/TopRow/StatusPanel/Margin/VBox/HPBar
@onready var hp_label: Label = $SafeRoot/VBox/TopRow/StatusPanel/Margin/VBox/HPLabel
@onready var energy_bar: ProgressBar = $SafeRoot/VBox/TopRow/StatusPanel/Margin/VBox/EnergyBar
@onready var energy_label: Label = $SafeRoot/VBox/TopRow/StatusPanel/Margin/VBox/EnergyLabel
@onready var active_label: Label = $SafeRoot/VBox/TopRow/StatusPanel/Margin/VBox/ActiveLabel

@onready var dist_label: Label = $SafeRoot/VBox/TopRow/CenterInfo/DistLabel
@onready var coins_label: Label = $SafeRoot/VBox/TopRow/CenterInfo/CoinsLabel
@onready var swipe_label: Label = $SafeRoot/VBox/TopRow/CenterInfo/SwipeLabel
@onready var banner_label: Label = $SafeRoot/VBox/TopRow/CenterInfo/BannerLabel
@onready var btn_pause: Button = $SafeRoot/VBox/TopRow/RightActions/BtnPause

@onready var btn_touch_left: Button = $SafeRoot/VBox/BottomRow/BtnTouchLeft
@onready var btn_headstart: Button = $SafeRoot/VBox/BottomRow/CenterBottom/BtnHeadstart
@onready var btn_super_headstart: Button = $SafeRoot/VBox/BottomRow/CenterBottom/BtnSuperHeadstart
@onready var btn_super_bomb: Button = $SafeRoot/VBox/BottomRow/CenterBottom/BtnSuperBomb
@onready var btn_touch_right: Button = $SafeRoot/VBox/BottomRow/BtnTouchRight


func _ready() -> void:
	visible = false
	UiLayoutHelper.apply_safe_area(safe_root, 18, 12)
	btn_pause.pressed.connect(func() -> void: pause_pressed.emit())
	btn_super_bomb.pressed.connect(func() -> void: super_bomb_pressed.emit())
	btn_headstart.pressed.connect(func() -> void: headstart_pressed.emit(false))
	btn_super_headstart.pressed.connect(func() -> void: headstart_pressed.emit(true))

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

	EventBus.perfect_action_triggered.connect(func(aid: StringName) -> void: _show_banner("PERFECT %s!" % String(aid).to_upper(), Color(0.25, 1.0, 0.45, 1.0), 1.2))
	EventBus.powerup_roulette_awarded.connect(func(rid: StringName, lvl: int) -> void: _show_banner("POWER-UP: %s (Lv%d)" % [String(rid).to_upper(), lvl], Color(0.25, 0.9, 1.0, 1.0), 1.5))
	EventBus.mission_completed.connect(func(_id: StringName, title: String, r_sc: int, r_st: int) -> void: _show_banner("MISSION DONE: %s (+%d SC +%d★)" % [title, r_sc, r_st], Color(1.0, 0.88, 0.2, 1.0), 2.2))
	InputManager.control_mode_changed.connect(func(_m: int) -> void: _refresh_touch_buttons())
	_refresh_touch_buttons()


func setup(car: CarController, combat_mgr: CombatManager, powerup_mgr: PowerUpManager, weapon_sys: WeaponSystem) -> void:
	_car = car
	_combat_mgr = combat_mgr
	_powerup_mgr = powerup_mgr
	_weapon_sys = weapon_sys
	banner_label.visible = false
	swipe_label.visible = false
	_refresh_touch_buttons()


func _process(delta: float) -> void:
	if not visible or _car == null:
		return

	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - delta)
		if _banner_timer <= 0.0:
			banner_label.visible = false

	hp_bar.max_value = maxf(1.0, float(_car.max_hp))
	hp_bar.value = float(_car.current_hp)
	hp_label.text = "ARMOR %d / %d" % [_car.current_hp, _car.max_hp]

	if _powerup_mgr != null:
		energy_bar.max_value = maxf(1.0, _powerup_mgr.max_energy)
		energy_bar.value = _powerup_mgr.current_energy
		energy_label.text = "ENERGY %.0f / %.0f" % [_powerup_mgr.current_energy, _powerup_mgr.max_energy]
		btn_super_bomb.text = "Super Bomb [B] (%d)" % _powerup_mgr.super_bomb_charges
		btn_super_bomb.disabled = (_powerup_mgr.super_bomb_charges <= 0 or _car.is_crashed)

		var early_run: bool = (_car.distance_meters < 180.0 and not _car.is_headstart_active and not _car.is_crashed)
		var hs_cnt: int = SaveManager.get_item_count(&"headstart")
		var shs_cnt: int = SaveManager.get_item_count(&"super_headstart")
		btn_headstart.visible = early_run and hs_cnt > 0
		btn_headstart.text = "Headstart (%d)" % hs_cnt
		btn_super_headstart.visible = early_run and shs_cnt > 0
		btn_super_headstart.text = "Super Headstart (%d)" % shs_cnt

	var status_parts: Array[String] = []
	if _car.is_headstart_active:
		status_parts.append("HEADSTART")
	elif _powerup_mgr != null and _powerup_mgr.nitro_timer > 0.0:
		status_parts.append("NITRO %.1fs" % _powerup_mgr.nitro_timer)
	if _powerup_mgr != null and _powerup_mgr.shock_timer > 0.0:
		status_parts.append("SHOCK %.1fs" % _powerup_mgr.shock_timer)
	if _weapon_sys != null and _weapon_sys.in_car_active:
		status_parts.append("%s %d" % [_weapon_sys.in_car_name, _weapon_sys.in_car_ammo])
	if _weapon_sys != null and _weapon_sys.on_car_active:
		status_parts.append("%s %d" % [_weapon_sys.on_car_name, _weapon_sys.on_car_ammo])
	active_label.text = " | ".join(status_parts) if not status_parts.is_empty() else "No Active Weapon"

	dist_label.text = "%.0f m (%.2f mi)" % [_car.distance_meters, _car.distance_meters / 1609.34]
	if _combat_mgr != null:
		var combo_str: String = "  |  %dx COMBO" % _combat_mgr.combo_count if _combat_mgr.combo_count > 1 else ""
		coins_label.text = "%d SC%s" % [_combat_mgr.run_coins, combo_str]

	var corner: TrackChunk = _car.get_active_corner()
	var dist_c: float = _car.get_distance_to_active_corner()
	if corner != null and not _car.is_crashed and _car.cornering_state != CarController.CorneringState.AUTO_CORNERING and dist_c <= 65.0:
		swipe_label.visible = true
		if corner.allowed_turn_mask == TrackChunk.TURN_LEFT:
			swipe_label.text = "<<< SWIPE LEFT [Q] (%.0fm)" % dist_c
		elif corner.allowed_turn_mask == TrackChunk.TURN_RIGHT:
			swipe_label.text = "SWIPE RIGHT [E] >>> (%.0fm)" % dist_c
		else:
			swipe_label.text = "<<< SWIPE L/R >>> (%.0fm)" % dist_c
	else:
		swipe_label.visible = false


func _show_banner(txt: String, col: Color, dur: float) -> void:
	banner_label.text = txt
	banner_label.add_theme_color_override("font_color", col)
	banner_label.visible = true
	_banner_timer = dur


func _refresh_touch_buttons() -> void:
	var is_touch: bool = (InputManager.get_control_mode() == InputManager.ControlMode.TOUCH_BUTTONS)
	btn_touch_left.visible = is_touch
	btn_touch_right.visible = is_touch
