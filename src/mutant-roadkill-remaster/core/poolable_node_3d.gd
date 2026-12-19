class_name PoolableNode3D
extends Node3D

## Base class for all 3D pooled objects managed by PoolManager.

@export var pool_id: StringName = &""

var _in_pool: bool = false


## Called by PoolManager right after removing this instance from the free list.
func on_pool_acquire() -> void:
	_in_pool = false
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT


## Called by PoolManager when returning this instance to the free list.
func on_pool_release() -> void:
	_in_pool = true
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	global_position = Vector3(0.0, -500.0, 0.0)


func is_in_pool() -> bool:
	return _in_pool
