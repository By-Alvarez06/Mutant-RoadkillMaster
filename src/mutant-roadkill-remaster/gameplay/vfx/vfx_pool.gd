class_name VfxPool
extends Node3D

## Strict Zero-GC pooled burst VFX manager respecting PoolManager prewarm bounds.

const VFX_SCENE_PATH: String = "res://gameplay/vfx/vfx_effect.tscn"

var _initialized: bool = false
var _active: Array[VfxEffect] = []


func initialize() -> void:
	if _initialized:
		return
	var pool_sz: int = 64
	if DataManager.is_loaded():
		var gf: Dictionary = DataManager.get_powerups_config().get("game_feel", {}) as Dictionary
		pool_sz = int(gf.get("vfx_pool_size", 64))
	var scene: PackedScene = load(VFX_SCENE_PATH) as PackedScene
	if scene != null:
		PoolManager.prewarm(&"vfx_effect", scene, pool_sz, self)
	_initialized = true


func reset_vfx() -> void:
	for fx: VfxEffect in _active:
		PoolManager.release(fx)
	_active.clear()


func spawn_burst(_kind: StringName, world_pos: Vector3, s_start: float, s_end: float, col: Color, dur: float) -> VfxEffect:
	if not PoolManager.has_available(&"vfx_effect"):
		return null
	var node: PoolableNode3D = PoolManager.acquire(&"vfx_effect")
	if node == null or not (node is VfxEffect):
		return null
	var fx: VfxEffect = node as VfxEffect
	fx.play(world_pos, s_start, s_end, col, dur)
	_active.append(fx)
	return fx


func step_vfx(delta: float) -> void:
	var i: int = _active.size() - 1
	while i >= 0:
		var fx: VfxEffect = _active[i]
		if fx == null or fx.is_in_pool():
			_active.remove_at(i)
			i -= 1
			continue
		if fx.step_vfx(delta):
			_active.remove_at(i)
			PoolManager.release(fx)
		i -= 1


func apply_origin_shift(delta_shift: Vector3) -> void:
	for fx: VfxEffect in _active:
		if fx != null and not fx.is_in_pool():
			fx.apply_origin_shift(delta_shift)


func get_active_count() -> int:
	return _active.size()
