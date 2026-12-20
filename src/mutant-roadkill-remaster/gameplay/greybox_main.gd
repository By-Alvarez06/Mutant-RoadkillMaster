class_name GreyboxMain
extends Node3D

## Root coordinator managing game states (MENU/PLAYING/PAUSED/REVIVE/RESULTS), 3D world, and UI.

enum GameState {
	MENU = 0,
	PLAYING = 1,
	PAUSED = 2,
	REVIVE = 3,
	RESULTS = 4,
}

var combat_enabled: bool = true
var game_state: GameState = GameState.PLAYING

var _vehicle_ids: Array[StringName] = []
var _vehicle_idx: int = 0
var _floating_origin_threshold: float = 500.0
var _total_origin_shifts: int = 0
var _garage_return_state: GameState = GameState.MENU
var _pending_bounty_hunter: bool = false

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $DirectionalLight3D
@onready var env_controller: EnvironmentController = $EnvironmentController
@onready var world_root: Node3D = $WorldRoot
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
@onready var gameplay_hud: GameplayHUD = $GameplayHUD
@onready var main_menu: MainMenu = $MainMenu
@onready var garage_menu: GarageMenu = $GarageMenu
@onready var missions_overlay: MissionsOverlay = $MissionsOverlay
@onready var settings_menu: SettingsMenu = $SettingsMenu
@onready var pause_overlay: PauseOverlay = $PauseOverlay
@onready var revive_overlay: ReviveOverlay = $ReviveOverlay
@onready var result_overlay: ResultOverlay = $ResultOverlay
var game_over_overlay: CanvasLayer = null


func _ready() -> void:
	_apply_fog_from_config()
	_vehicle_ids = DataManager.get_all_vehicle_ids()
	game_over_overlay = result_overlay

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
	car.set_vfx_pool(vfx_pool)

	env_controller.initialize(world_env, sun_light)
	SaveManager.apply_settings_to_systems()
	GraphicsQualityManager.register_scene_targets(sun_light, env_controller, world_root)
	MissionManager.reload_from_save()
	EventBus.debug_overlay_changed.emit(debug_hud.visible)

	EventBus.player_crashed.connect(_on_player_crashed)
	EventBus.revive_prompt_opened.connect(_on_revive_prompt_opened)
	EventBus.run_ended.connect(_on_run_ended)
	InputManager.pause_requested.connect(_on_pause_requested)

	debug_hud.cycle_vehicle_pressed.connect(cycle_vehicle)
	debug_hud.restart_pressed.connect(restart_run)
	debug_hud.damage_mutant_pressed.connect(func() -> void: combat_manager.debug_damage_first_attached())
	debug_hud.super_bomb_pressed.connect(func() -> void: powerup_manager.trigger_super_bomb())

	gameplay_hud.pause_pressed.connect(func() -> void: set_paused(true))
	gameplay_hud.super_bomb_pressed.connect(func() -> void: powerup_manager.trigger_super_bomb())
	gameplay_hud.headstart_pressed.connect(func(is_super: bool) -> void: powerup_manager.activate_headstart(is_super))

	main_menu.play_pressed.connect(func(use_bounty: bool) -> void: start_play(use_bounty))
	main_menu.garage_pressed.connect(func() -> void: open_garage(GameState.MENU))
	main_menu.missions_pressed.connect(open_missions)
	main_menu.settings_pressed.connect(open_settings)

	garage_menu.back_pressed.connect(_on_garage_back_pressed)
	garage_menu.vehicle_equipped.connect(func(v_id: StringName) -> void:
		_sync_vehicle_idx_to(v_id)
		if car != null:
			car.apply_vehicle_data(v_id)
	)

	settings_menu.debug_overlay_toggled.connect(func(enabled: bool) -> void:
		debug_hud.visible = enabled
	)

	pause_overlay.resume_pressed.connect(func() -> void: set_paused(false))
	pause_overlay.missions_pressed.connect(open_missions)
	pause_overlay.settings_pressed.connect(open_settings)
	pause_overlay.restart_pressed.connect(func() -> void: start_play(false))
	pause_overlay.main_menu_pressed.connect(enter_menu)

	revive_overlay.revive_confirmed.connect(_on_revive_confirmed)
	revive_overlay.revive_declined.connect(_on_revive_declined)

	result_overlay.play_again_pressed.connect(func() -> void: start_play(false))
	result_overlay.garage_pressed.connect(func() -> void: open_garage(GameState.RESULTS))
	result_overlay.main_menu_pressed.connect(enter_menu)

	if DisplayServer.get_name() == "headless":
		game_state = GameState.PLAYING
		restart_run()
	else:
		enter_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_toggle_hud"):
		toggle_debug_hud()
		return

	if game_state != GameState.PLAYING:
		if game_state == GameState.RESULTS and event.is_action_pressed(&"debug_restart"):
			start_play(false)
		return

	if event.is_action_pressed(&"debug_super_bomb"):
		powerup_manager.trigger_super_bomb()
		return

	var allow_dev: bool = debug_hud.visible or DisplayServer.get_name() == "headless"
	if not allow_dev:
		return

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
	elif event.is_action_pressed(&"debug_cycle_upgrade"):
		powerup_manager.cycle_upgrade_level()
	elif event.is_action_pressed(&"debug_trigger_powerup"):
		powerup_manager.debug_trigger_next_powerup()
	elif event.is_action_pressed(&"debug_restart"):
		restart_run()


func _physics_process(delta: float) -> void:
	if game_state != GameState.PLAYING:
		return
	var eff_delta: float = combat_manager.get_effective_delta(delta)
	track_generator.update_track(car.global_position, car.heading_idx)
	obstacle_spawner.step_obstacles(eff_delta, car, combat_manager)
	mutant_spawner.step_spawner(eff_delta, car, track_generator, obstacle_spawner, combat_manager)
	collectible_spawner.step_collectibles(eff_delta, car, powerup_manager, vfx_pool)
	weapon_system.step_weapons(eff_delta, car, mutant_spawner, combat_manager, vfx_pool)
	powerup_manager.step_powerups(eff_delta)
	vfx_pool.step_vfx(delta)
	combat_manager.step_combat(eff_delta)
	AudioManager.update_engine(car.current_speed, car.is_nitro_active or car.is_headstart_active, not car.is_crashed)
	_check_floating_origin()


func enter_menu() -> void:
	if get_tree() != null:
		get_tree().paused = false
	game_state = GameState.MENU
	_pending_bounty_hunter = false
	AudioManager.update_engine(0.0, false, false)
	AudioManager.set_music_intensity(false)
	_sync_vehicle_idx_to(SaveManager.get_equipped_vehicle_id())
	_reset_world_nodes(false, false)
	car.set_physics_process(false)

	gameplay_hud.visible = false
	pause_overlay.visible = false
	revive_overlay.visible = false
	result_overlay.visible = false
	garage_menu.visible = false
	missions_overlay.visible = false
	settings_menu.visible = false
	main_menu.visible = true
	main_menu.refresh()


func start_play(use_bounty_hunter: bool = false) -> void:
	if get_tree() != null:
		get_tree().paused = false
	_pending_bounty_hunter = false
	if use_bounty_hunter and SaveManager.consume_item(&"bounty_hunter", 1):
		_pending_bounty_hunter = true

	game_state = GameState.PLAYING
	main_menu.visible = false
	garage_menu.visible = false
	missions_overlay.visible = false
	settings_menu.visible = false
	pause_overlay.visible = false
	revive_overlay.visible = false
	result_overlay.visible = false
	gameplay_hud.visible = true

	_sync_vehicle_idx_to(SaveManager.get_equipped_vehicle_id())
	restart_run()
	AudioManager.set_music_intensity(true)


func set_paused(paused: bool) -> void:
	if paused and game_state == GameState.PLAYING:
		game_state = GameState.PAUSED
		if get_tree() != null:
			get_tree().paused = true
		AudioManager.update_engine(0.0, false, false)
		AudioManager.set_music_intensity(false)
		pause_overlay.visible = true
	elif not paused and game_state == GameState.PAUSED:
		game_state = GameState.PLAYING
		if get_tree() != null:
			get_tree().paused = false
		AudioManager.set_music_intensity(true)
		pause_overlay.visible = false
		missions_overlay.visible = false
		settings_menu.visible = false


func open_garage(return_state: GameState = GameState.MENU) -> void:
	_garage_return_state = return_state
	main_menu.visible = false
	result_overlay.visible = false
	garage_menu.open_garage(0)


func open_missions() -> void:
	missions_overlay.open_missions()


func open_settings() -> void:
	settings_menu.open_settings()


func toggle_debug_hud() -> void:
	var new_val: bool = not debug_hud.visible
	debug_hud.visible = new_val
	SaveManager.set_setting("debug_overlay_enabled", new_val)
	EventBus.debug_overlay_changed.emit(new_val)
	if settings_menu.visible:
		settings_menu.refresh_from_save()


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
	if get_tree() != null:
		get_tree().paused = false
	if game_state == GameState.PAUSED or game_state == GameState.REVIVE or game_state == GameState.RESULTS:
		game_state = GameState.PLAYING
	pause_overlay.visible = false
	revive_overlay.visible = false
	result_overlay.visible = false
	car.set_physics_process(true)
	_reset_world_nodes(_pending_bounty_hunter, combat_enabled)
	_pending_bounty_hunter = false


func _reset_world_nodes(bounty_active: bool, enable_spawners: bool) -> void:
	_total_origin_shifts = 0
	obstacle_spawner.reset_spawner()
	mutant_spawner.reset_spawner()
	collectible_spawner.reset_spawner()
	vfx_pool.reset_vfx()
	combat_manager.reset_run(bounty_active)
	powerup_manager.reset_run()
	obstacle_spawner.enabled = enable_spawners
	mutant_spawner.enabled = enable_spawners
	collectible_spawner.enabled = enable_spawners
	track_generator.reset_track()
	var active_id: StringName = _vehicle_ids[_vehicle_idx] if not _vehicle_ids.is_empty() else DataManager.get_default_vehicle_id()
	car.setup(track_generator, active_id)
	car_camera.setup(car)
	gameplay_hud.setup(car, combat_manager, powerup_manager, weapon_system)
	debug_hud.setup(car, track_generator, combat_manager, obstacle_spawner, mutant_spawner, powerup_manager, weapon_system)


func get_total_origin_shifts() -> int:
	return _total_origin_shifts


func _sync_vehicle_idx_to(v_id: StringName) -> void:
	var idx: int = _vehicle_ids.find(v_id)
	if idx >= 0:
		_vehicle_idx = idx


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


func _on_pause_requested() -> void:
	if missions_overlay.visible:
		missions_overlay.visible = false
		return
	if settings_menu.visible:
		settings_menu.visible = false
		return
	if garage_menu.visible:
		_on_garage_back_pressed()
		return
	if game_state == GameState.PLAYING:
		set_paused(true)
	elif game_state == GameState.PAUSED:
		set_paused(false)


func _on_garage_back_pressed() -> void:
	garage_menu.visible = false
	if _garage_return_state == GameState.RESULTS:
		result_overlay.visible = true
	else:
		main_menu.visible = true
		main_menu.refresh()


func _on_revive_prompt_opened(_cost_sc: int, _has_item: bool, _cd: float) -> void:
	if game_state == GameState.PLAYING:
		game_state = GameState.REVIVE


func _on_revive_confirmed() -> void:
	if combat_manager.perform_revive(mutant_spawner, obstacle_spawner):
		game_state = GameState.PLAYING
	else:
		combat_manager.decline_revive()


func _on_revive_declined() -> void:
	combat_manager.decline_revive()


func _on_run_ended(_summary: Dictionary) -> void:
	if game_state == GameState.PLAYING or game_state == GameState.REVIVE:
		game_state = GameState.RESULTS
	AudioManager.update_engine(0.0, false, false)
	AudioManager.set_music_intensity(false)


func _on_player_crashed(_reason: StringName) -> void:
	car_camera.add_trauma(0.9)
	AudioManager.update_engine(0.0, false, false)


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
