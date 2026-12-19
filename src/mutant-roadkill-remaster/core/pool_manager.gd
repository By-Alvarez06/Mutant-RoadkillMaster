extends Node

## Strict Zero-GC Object Pool manager for 3D chunks, enemies, obstacles, and projectiles.

var runtime_allocations: int = 0
var total_prewarmed: int = 0

var _scenes: Dictionary = {}
var _parents: Dictionary = {}
var _available: Dictionary = {}
var _active: Dictionary = {}


## Pre-instantiates count objects under parent. Safe to call on scene reload.
func prewarm(pool_id: StringName, scene: PackedScene, count: int, parent: Node) -> void:
	if scene == null or parent == null or count <= 0:
		push_error("PoolManager: Invalid prewarm parameters for '%s'." % pool_id)
		return

	if _parents.has(pool_id) and is_instance_valid(_parents[pool_id]):
		var existing_parent: Node = _parents[pool_id] as Node
		if existing_parent == parent:
			return

	_scenes[pool_id] = scene
	_parents[pool_id] = parent
	var avail_list: Array[PoolableNode3D] = []
	var active_list: Array[PoolableNode3D] = []
	_available[pool_id] = avail_list
	_active[pool_id] = active_list

	for _i: int in range(count):
		var inst: PoolableNode3D = _instantiate_node(pool_id, scene, parent)
		if inst != null:
			inst.on_pool_release()
			avail_list.append(inst)
			total_prewarmed += 1


## Acquires an instance from the free list; falls back to emergency allocation if exhausted.
func has_available(pool_id: StringName) -> bool:
	if not _available.has(pool_id):
		return false
	var avail_list: Array[PoolableNode3D] = _available[pool_id] as Array[PoolableNode3D]
	return not avail_list.is_empty()


func acquire(pool_id: StringName) -> PoolableNode3D:
	if not _available.has(pool_id):
		push_error("PoolManager: Pool '%s' was not prewarmed." % pool_id)
		return null

	var avail_list: Array[PoolableNode3D] = _available[pool_id] as Array[PoolableNode3D]
	var active_list: Array[PoolableNode3D] = _active[pool_id] as Array[PoolableNode3D]
	var inst: PoolableNode3D = null

	if avail_list.is_empty():
		var scene: PackedScene = _scenes[pool_id] as PackedScene
		var parent: Node = _parents[pool_id] as Node
		inst = _instantiate_node(pool_id, scene, parent)
		runtime_allocations += 1
		push_warning("PoolManager: Pool '%s' exhausted; emergency runtime allocation #%d." % [pool_id, runtime_allocations])
	else:
		inst = avail_list.pop_back()

	if inst == null:
		return null

	active_list.append(inst)
	inst.on_pool_acquire()
	return inst


## Returns an active instance back to the free list.
func release(instance: PoolableNode3D) -> void:
	if instance == null or not is_instance_valid(instance):
		return
	if instance.is_in_pool():
		return

	var pid: StringName = instance.pool_id
	if not _available.has(pid):
		push_warning("PoolManager: Releasing unknown pool_id '%s'." % pid)
		return

	var active_list: Array[PoolableNode3D] = _active[pid] as Array[PoolableNode3D]
	var avail_list: Array[PoolableNode3D] = _available[pid] as Array[PoolableNode3D]
	var idx: int = active_list.find(instance)
	if idx >= 0:
		active_list.remove_at(idx)

	instance.on_pool_release()
	avail_list.append(instance)


## Releases all active objects for a given pool_id or across every pool.
func release_all(pool_id: StringName = &"") -> void:
	if pool_id != &"":
		if not _active.has(pool_id):
			return
		var copy_list: Array[PoolableNode3D] = (_active[pool_id] as Array[PoolableNode3D]).duplicate()
		for inst: PoolableNode3D in copy_list:
			release(inst)
		return

	for key: Variant in _active.keys():
		var pid: StringName = key as StringName
		var copy_all: Array[PoolableNode3D] = (_active[pid] as Array[PoolableNode3D]).duplicate()
		for inst: PoolableNode3D in copy_all:
			release(inst)


## Clears pool registries when switching out of scenes whose parents were freed.
func clear_all_pools() -> void:
	_scenes.clear()
	_parents.clear()
	_available.clear()
	_active.clear()
	runtime_allocations = 0
	total_prewarmed = 0


func reset_runtime_allocation_counter() -> void:
	runtime_allocations = 0


func get_stats() -> Dictionary:
	var total_active: int = 0
	var total_avail: int = 0
	var by_pool: Dictionary = {}

	for key: Variant in _available.keys():
		var pid: StringName = key as StringName
		var act_cnt: int = (_active[pid] as Array[PoolableNode3D]).size()
		var av_cnt: int = (_available[pid] as Array[PoolableNode3D]).size()
		total_active += act_cnt
		total_avail += av_cnt
		by_pool[pid] = {"active": act_cnt, "available": av_cnt}

	return {
		"active": total_active,
		"available": total_avail,
		"runtime_allocations": runtime_allocations,
		"total_prewarmed": total_prewarmed,
		"by_pool": by_pool,
	}


func _instantiate_node(pool_id: StringName, scene: PackedScene, parent: Node) -> PoolableNode3D:
	if not is_instance_valid(parent):
		push_error("PoolManager: Parent node invalid for '%s'." % pool_id)
		return null
	var raw: Node = scene.instantiate()
	if not (raw is PoolableNode3D):
		push_error("PoolManager: Root node of '%s' must extend PoolableNode3D." % pool_id)
		raw.queue_free()
		return null
	var inst: PoolableNode3D = raw as PoolableNode3D
	inst.pool_id = pool_id
	parent.add_child(inst)
	return inst
