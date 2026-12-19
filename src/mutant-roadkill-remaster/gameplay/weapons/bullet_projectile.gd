class_name BulletProjectile
extends PoolableNode3D

## Pooled high-speed turret projectile with swept segment hit detection.

var velocity: Vector3 = Vector3.ZERO
var damage: float = 12.0

var _life_timer: float = 0.0


func on_pool_acquire() -> void:
	super.on_pool_acquire()
	velocity = Vector3.ZERO
	damage = 12.0
	_life_timer = 0.0


func on_pool_release() -> void:
	velocity = Vector3.ZERO
	_life_timer = 0.0
	super.on_pool_release()


func launch(origin: Vector3, dir: Vector3, speed: float, dmg: float, lifetime: float) -> void:
	global_position = origin
	var norm_dir: Vector3 = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	velocity = norm_dir * speed
	damage = dmg
	_life_timer = maxf(0.05, lifetime)
	look_at(origin + norm_dir, Vector3.UP)


## Advances projectile with swept intersection against active ground mutants; returns true when done.
func step_bullet(delta: float, active_mutants: Array[Mutant], car: CarController, combat_mgr: Node, vfx_pool: Node) -> bool:
	var prev_pos: Vector3 = global_position
	var step_vec: Vector3 = velocity * delta
	var next_pos: Vector3 = prev_pos + step_vec
	var seg_len_sq: float = step_vec.length_squared()

	for m: Mutant in active_mutants:
		if m == null or m.is_in_pool():
			continue
		if m.state != Mutant.MutantState.PATROL and m.state != Mutant.MutantState.ALERT:
			continue
		var m_center: Vector3 = m.global_position + Vector3(0.0, 1.0, 0.0)
		var closest: Vector3 = prev_pos
		if seg_len_sq > 0.0001:
			var t: float = clampf((m_center - prev_pos).dot(step_vec) / seg_len_sq, 0.0, 1.0)
			closest = prev_pos + step_vec * t
		var hit_r: float = 1.35 * m.scale_factor
		if closest.distance_squared_to(m_center) <= (hit_r * hit_r):
			m.take_damage(damage, &"shoot", car, combat_mgr)
			if vfx_pool != null and vfx_pool.has_method("spawn_burst"):
				vfx_pool.spawn_burst(&"bullet_hit", closest, 0.35, 1.4, Color(1.0, 0.85, 0.2, 1.0), 0.16)
			return true

	global_position = next_pos
	_life_timer -= delta
	return _life_timer <= 0.0


func apply_origin_shift(delta_shift: Vector3) -> void:
	global_position += delta_shift
