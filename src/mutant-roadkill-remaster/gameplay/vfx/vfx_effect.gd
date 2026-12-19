class_name VfxEffect
extends PoolableNode3D

## Pooled lightweight 3D burst effect scaling and fading without runtime allocations.

var _duration: float = 0.25
var _timer: float = 0.0
var _scale_start: float = 0.5
var _scale_end: float = 2.5
var _base_color: Color = Color(1.0, 0.7, 0.2, 1.0)
var _mat: StandardMaterial3D = null

@onready var mesh_inst: MeshInstance3D = $BurstMesh


func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.no_depth_test = false
	if mesh_inst != null:
		mesh_inst.material_override = _mat


func on_pool_acquire() -> void:
	super.on_pool_acquire()
	_timer = 0.0
	scale = Vector3.ONE


func on_pool_release() -> void:
	_timer = 0.0
	scale = Vector3.ONE
	super.on_pool_release()


func play(world_pos: Vector3, s_start: float, s_end: float, col: Color, dur: float) -> void:
	global_position = world_pos
	_scale_start = maxf(0.05, s_start)
	_scale_end = maxf(_scale_start, s_end)
	_base_color = col
	_duration = maxf(0.04, dur)
	_timer = 0.0
	scale = Vector3.ONE * _scale_start
	if _mat != null:
		_mat.albedo_color = _base_color


## Advances burst animation; returns true when complete and ready for PoolManager.release().
func step_vfx(delta: float) -> bool:
	_timer += delta
	var t: float = clampf(_timer / _duration, 0.0, 1.0)
	var cur_s: float = lerpf(_scale_start, _scale_end, 1.0 - pow(1.0 - t, 2.0))
	scale = Vector3.ONE * cur_s
	if _mat != null:
		_mat.albedo_color = Color(_base_color.r, _base_color.g, _base_color.b, _base_color.a * (1.0 - t))
	return t >= 1.0


func apply_origin_shift(delta_shift: Vector3) -> void:
	global_position += delta_shift
