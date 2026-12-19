class_name GreyboxMain
extends Node3D

## Root coordinator for the SPEC-001 greybox prototype scene.

var combat_enabled: bool = true

var _vehicle_ids: Array[StringName] = []
var _vehicle_idx: int = 0
var _floating_origin_threshold: float = 500.0
var _total_origin_shifts: int = 0

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var track_generator: TrackGenerator = $WorldRoot/TrackGenerator
@onready var obstacle_spawner: ObstacleSpawner = $WorldRoot/ObstacleSpawner
@onready var mutant_spawner: MutantSpawner = $WorldRoot/MutantSpawner
@onready var collectible_spawner: CollectibleSpawner = $WorldRoot/CollectibleSpawner
@onready var vfx_pool: VfxPool = $WorldRoot/VfxPool
@onready var combat_manager: CombatManager = $CombatManager
@onready var weapon_system: WeaponSystem = $WeaponSystem
@onready var powerup_manager: PowerUpManager = $PowerUpManager
@onready var car: CarController = $CarController
@onready var car_camera: CarCamera = $CarCamera
@onready var debug_hud: DebugHUD = $DebugHUD
@onready var game_over_overlay: GameOverOverlay = $GameOverOverlay


func _ready() -> void:
	_apply_fog_from_config()
	_vehicle_ids = DataManager.get_all_vehicle_ids()

	var trk_cfg: Dictionary = DataManager.get_track_config()
	_floating_origin_threshold = float(trk_cfg.get("floating_origin_threshold", 500.0))

	track_generator.initialize()
	obstacle_spawner.initialize(car)
	mutant_spawner.initialize()
	vfx_pool.initialize()
	weapon_system.initialize()
	collectible_spawner.initialize(car, obstacle_spawner)
	combat_manager.initialize(car, car_camera, vfx_pool)
	powerup_manager.initialize(car, car_camera, combat_manager, obstacle_spawner, mutant_spawner, weapon_system, vfx_pool)

	EventBus.player_crashed.connect(_on_player_crashed)
	debug_hud.cycle_vehicle_pressed.connect(cycle_vehicle)
	debug_hud.restart_pressed.connect(restart_run)
	debug_hud.damage_mutant_pressed.connect(func() -> void: combat_manager.debug_damage_first_attached())
	debug_hud.super_bomb_pressed.connect(func() -> void: powerup_manager.trigger_super_bomb())
	game_over_overlay.play_again_pressed.connect(restart_run)

	restart_run()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_cycle_vehicle"):
		cycle_vehicle()
	elif event.is_action_pressed(&"debug_cycle_input_mode"):
		InputManager.cycle_control_mode()
	elif event.is_action_pressed(&"debug_calibrate_tilt"):
		InputManager.calibrate_tilt()
	elif event.is_action_pressed(&"debug_damage_mutant"):
		combat_manager.debug_damage_first_attached()
	elif event.is_action_pressed(&"debug_spawn_jumper"):
		mutant_spawner.debug_spawn_ahead(&"Mutant_lv1", car, track_generator, obstacle_spawner)
	elif event.is_action_pressed(&"debug_spawn_claw"):
		mutant_spawner.debug_spawn_ahead(&"BigMutant_lv1", car, track_generator, obstacle_spawner)
	elif event.is_action_pressed(&"debug_spawn_bomber"):
		mutant_spawner.debug_spawn_ahead(&"BombMutant_lv1", car, track_generator, obstacle_spawner)
	elif event.is_action_pressed(&"debug_spawn_regen"):
		mutant_spawner.debug_spawn_ahead(&"Mutant_R_lv1", car, track_generator, obstacle_spawner)
	elif event.is_action_pressed(&"debug_spawn_bigbomb"):
		mutant_spawner.debug_spawn_ahead(&"BigBombMutant_lv1", car, track_generator, obstacle_spawner)
	elif event.is_action_pressed(&"debug_super_bomb"):
		powerup_manager.trigger_super_bomb()
	elif event.is_action_pressed(&"debug_cycle_upgrade"):
		powerup_manager.cycle_upgrade_level()
	elif event.is_action_pressed(&"debug_trigger_powerup"):
		powerup_manager.debug_trigger_next_powerup()
	elif event.is_action_pressed(&"debug_restart"):
		restart_run()


func _physics_process(delta: float) -> void:
	var eff_delta: float = combat_manager.get_effective_delta(delta)
	track_generator.update_track(car.global_position, car.heading_idx)
	obstacle_spawner.step_obstacles(eff_delta, car, combat_manager)
	mutant_spawner.step_spawner(eff_delta, car, track_generator, obstacle_spawner, combat_manager)
	collectible_spawner.step_collectibles(eff_delta, car, powerup_manager, vfx_pool)
	weapon_system.step_weapons(eff_delta, car, mutant_spawner, combat_manager, vfx_pool)
	powerup_manager.step_powerups(eff_delta)
	vfx_pool.step_vfx(delta)
	combat_manager.step_combat(eff_delta)
	_check_floating_origin()


func set_combat_enabled(enabled: bool) -> void:
	combat_enabled = enabled
	obstacle_spawner.enabled = enabled
	mutant_spawner.enabled = enabled
	collectible_spawner.enabled = enabled
	if not enabled:
		obstacle_spawner.reset_spawner()
		mutant_spawner.reset_spawner()
		collectible_spawner.reset_spawner()


func cycle_vehicle() -> void:
	if _vehicle_ids.is_empty():
		return
	_vehicle_idx = (_vehicle_idx + 1) % _vehicle_ids.size()
	car.apply_vehicle_data(_vehicle_ids[_vehicle_idx])


func restart_run() -> void:
	_total_origin_shifts = 0
	obstacle_spawner.reset_spawner()
	mutant_spawner.reset_spawner()
	collectible_spawner.reset_spawner()
	vfx_pool.reset_vfx()
	combat_manager.reset_run()
	powerup_manager.reset_run()
	obstacle_spawner.enabled = combat_enabled
	mutant_spawner.enabled = combat_enabled
	collectible_spawner.enabled = combat_enabled
	track_generator.reset_track()
	var active_id: StringName = _vehicle_ids[_vehicle_idx] if not _vehicle_ids.is_empty() else DataManager.get_default_vehicle_id()
	car.setup(track_generator, active_id)
	car_camera.setup(car)
	debug_hud.setup(car, track_generator, combat_manager, obstacle_spawner, mutant_spawner, powerup_manager, weapon_system)


func get_total_origin_shifts() -> int:
	return _total_origin_shifts


func _check_floating_origin() -> void:
	if car.cornering_state == CarController.CorneringState.AUTO_CORNERING:
		return
	var xz_pos: Vector2 = Vector2(car.global_position.x, car.global_position.z)
	if xz_pos.length() < _floating_origin_threshold:
		return

	var delta_shift: Vector3 = Vector3(-car.global_position.x, 0.0, -car.global_position.z)
	car.apply_origin_shift(delta_shift)
	track_generator.apply_origin_shift(delta_shift)
	obstacle_spawner.apply_origin_shift(delta_shift)
	mutant_spawner.apply_origin_shift(delta_shift)
	collectible_spawner.apply_origin_shift(delta_shift)
	weapon_system.apply_origin_shift(delta_shift)
	vfx_pool.apply_origin_shift(delta_shift)
	car_camera.apply_origin_shift(delta_shift)
	_total_origin_shifts += 1
	EventBus.origin_shifted.emit(delta_shift, _total_origin_shifts)


func _on_player_crashed(_reason: StringName) -> void:
	car_camera.add_trauma(0.9)


func _apply_fog_from_config() -> void:
	if world_env == null or world_env.environment == null:
		return
	var fog_cfg: Dictionary = DataManager.get_track_config().get("fog", {}) as Dictionary
	var env: Environment = world_env.environment
	env.fog_enabled = bool(fog_cfg.get("enabled", true))
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = float(fog_cfg.get("begin", 200.0))
	env.fog_depth_end = float(fog_cfg.get("end", 350.0))
	var col_arr: Array = fog_cfg.get("color", [0.5608, 0.5961, 0.6706, 1.0]) as Array
	if col_arr.size() >= 4:
		env.fog_light_color = Color(float(col_arr[0]), float(col_arr[1]), float(col_arr[2]), float(col_arr[3]))
