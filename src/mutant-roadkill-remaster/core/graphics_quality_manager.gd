extends Node

## Autoload managing mobile GPU quality presets (Low / Medium / High) without runtime GC.

var _current_preset: StringName = &"medium"
var _smoke_interval_mult: float = 1.0
var _decor_vis_range: float = 165.0

var _sun: DirectionalLight3D = null
var _env_ctrl: Node = null
var _world_root: Node3D = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func register_scene_targets(sun: DirectionalLight3D, env_ctrl: Node, world_root: Node3D) -> void:
	_sun = sun
	_env_ctrl = env_ctrl
	_world_root = world_root
	apply_preset(_current_preset)


func get_preset() -> StringName:
	return _current_preset


func get_smoke_interval_mult() -> float:
	return _smoke_interval_mult


func get_decor_visibility_range() -> float:
	return _decor_vis_range


func apply_preset(preset_id: StringName) -> void:
	var norm_id: StringName = preset_id
	if norm_id != &"low" and norm_id != &"medium" and norm_id != &"high":
		norm_id = &"medium"
	_current_preset = norm_id

	var cfg: Dictionary = {}
	if DataManager.is_loaded():
		cfg = DataManager.get_quality_preset(_current_preset)

	var scale_3d: float = clampf(float(cfg.get("scaling_3d_scale", 0.90)), 0.5, 1.0)
	var shadow_en: bool = bool(cfg.get("shadow_enabled", true))
	var shadow_mode: int = int(cfg.get("shadow_mode", 0))
	var shadow_dist: float = float(cfg.get("shadow_max_distance", 65.0))
	var msaa_val: int = int(cfg.get("msaa_3d", 0))
	var fog_sc: float = float(cfg.get("fog_scale", 0.95))
	_smoke_interval_mult = float(cfg.get("smoke_interval_mult", 1.0))
	_decor_vis_range = float(cfg.get("decor_visibility_range", 165.0))

	if DisplayServer.get_name() != "headless":
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.scaling_3d_scale = scale_3d
			vp.msaa_3d = Viewport.MSAA_2X if msaa_val > 0 else Viewport.MSAA_DISABLED

	if _sun != null:
		_sun.shadow_enabled = shadow_en
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if shadow_mode > 0 else DirectionalLight3D.SHADOW_ORTHOGONAL
		_sun.directional_shadow_max_distance = shadow_dist

	if _env_ctrl != null and _env_ctrl.has_method("set_fog_scale"):
		_env_ctrl.call("set_fog_scale", fog_sc)

	if get_tree() != null:
		for node: Node in get_tree().get_nodes_in_group("decor_prop"):
			if node is GeometryInstance3D:
				(node as GeometryInstance3D).visibility_range_end = _decor_vis_range

	EventBus.graphics_quality_changed.emit(_current_preset)
