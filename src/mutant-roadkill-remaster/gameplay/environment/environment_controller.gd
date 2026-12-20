class_name EnvironmentController
extends Node

## Smoothly interpolates ProceduralSkyMaterial, depth fog, and DirectionalLight3D across City <-> Desert biomes.

var _world_env: WorldEnvironment = null
var _sun: DirectionalLight3D = null
var _target_biome: StringName = &"city"
var _blend_t: float = 0.0 # 0.0 = City, 1.0 = Desert
var _transition_speed: float = 2.2
var _fog_scale: float = 1.0

var _city_cfg: Dictionary = {}
var _desert_cfg: Dictionary = {}


func initialize(world_env: WorldEnvironment, sun: DirectionalLight3D) -> void:
	_world_env = world_env
	_sun = sun
	_load_biome_configs()
	if not EventBus.biome_changed.is_connected(_on_biome_changed):
		EventBus.biome_changed.connect(_on_biome_changed)
	_apply_blend(0.0)


func set_fog_scale(scale: float) -> void:
	_fog_scale = clampf(scale, 0.5, 1.2)
	_apply_blend(_blend_t)


func get_target_biome() -> StringName:
	return _target_biome


func get_blend_factor() -> float:
	return _blend_t


func _process(delta: float) -> void:
	var target_t: float = 1.0 if _target_biome == &"desert" else 0.0
	if not is_equal_approx(_blend_t, target_t):
		_blend_t = move_toward(_blend_t, target_t, _transition_speed * delta)
		_apply_blend(_blend_t)


func _on_biome_changed(biome_id: StringName) -> void:
	_target_biome = biome_id


func _load_biome_configs() -> void:
	if not DataManager.is_loaded():
		return
	var vis: Dictionary = DataManager.get_visual_config()
	var biomes: Dictionary = vis.get("biomes", {}) as Dictionary
	_transition_speed = float(biomes.get("transition_speed", 2.2))
	_city_cfg = DataManager.get_biome_visual(&"city")
	_desert_cfg = DataManager.get_biome_visual(&"desert")


func _apply_blend(t: float) -> void:
	if _world_env == null or _world_env.environment == null:
		return
	var env: Environment = _world_env.environment
	var sky_mat: ProceduralSkyMaterial = null
	if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		sky_mat = env.sky.sky_material as ProceduralSkyMaterial

	var c_top: Color = _arr_to_color(_city_cfg.get("sky_top_color", [0.28, 0.34, 0.44, 1.0]) as Array, Color(0.28, 0.34, 0.44, 1.0))
	var d_top: Color = _arr_to_color(_desert_cfg.get("sky_top_color", [0.42, 0.38, 0.52, 1.0]) as Array, Color(0.42, 0.38, 0.52, 1.0))
	var c_hor: Color = _arr_to_color(_city_cfg.get("sky_horizon_color", [0.48, 0.52, 0.60, 1.0]) as Array, Color(0.48, 0.52, 0.60, 1.0))
	var d_hor: Color = _arr_to_color(_desert_cfg.get("sky_horizon_color", [0.82, 0.56, 0.36, 1.0]) as Array, Color(0.82, 0.56, 0.36, 1.0))
	var c_bot: Color = _arr_to_color(_city_cfg.get("ground_bottom_color", [0.16, 0.16, 0.18, 1.0]) as Array, Color(0.16, 0.16, 0.18, 1.0))
	var d_bot: Color = _arr_to_color(_desert_cfg.get("ground_bottom_color", [0.34, 0.24, 0.15, 1.0]) as Array, Color(0.34, 0.24, 0.15, 1.0))

	if sky_mat != null:
		sky_mat.sky_top_color = c_top.lerp(d_top, t)
		sky_mat.sky_horizon_color = c_hor.lerp(d_hor, t)
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
		sky_mat.ground_bottom_color = c_bot.lerp(d_bot, t)

	var c_fog: Color = _arr_to_color(_city_cfg.get("fog_color", [0.48, 0.52, 0.60, 1.0]) as Array, Color(0.48, 0.52, 0.60, 1.0))
	var d_fog: Color = _arr_to_color(_desert_cfg.get("fog_color", [0.78, 0.56, 0.38, 1.0]) as Array, Color(0.78, 0.56, 0.38, 1.0))
	env.fog_light_color = c_fog.lerp(d_fog, t)
	var c_begin: float = float(_city_cfg.get("fog_begin", 195.0))
	var d_begin: float = float(_desert_cfg.get("fog_begin", 185.0))
	var c_end: float = float(_city_cfg.get("fog_end", 345.0))
	var d_end: float = float(_desert_cfg.get("fog_end", 335.0))
	env.fog_depth_begin = lerpf(c_begin, d_begin, t) * _fog_scale
	env.fog_depth_end = lerpf(c_end, d_end, t) * _fog_scale

	if _sun != null:
		var c_sun: Color = _arr_to_color(_city_cfg.get("sun_color", [0.88, 0.92, 1.0, 1.0]) as Array, Color(0.88, 0.92, 1.0, 1.0))
		var d_sun: Color = _arr_to_color(_desert_cfg.get("sun_color", [1.0, 0.86, 0.66, 1.0]) as Array, Color(1.0, 0.86, 0.66, 1.0))
		_sun.light_color = c_sun.lerp(d_sun, t)
		_sun.light_energy = lerpf(float(_city_cfg.get("sun_energy", 1.1)), float(_desert_cfg.get("sun_energy", 1.3)), t)


static func _arr_to_color(arr: Array, fallback: Color) -> Color:
	if arr.size() >= 4:
		return Color(float(arr[0]), float(arr[1]), float(arr[2]), float(arr[3]))
	return fallback
