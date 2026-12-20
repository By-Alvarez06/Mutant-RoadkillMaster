class_name WeaponSystem
extends Node3D

## Manages temporary InCarWeapon (slots) and OnCarWeapon (turret + pooled projectiles).

const BULLET_SCENE_PATH: String = "res://gameplay/weapons/bullet_projectile.tscn"

var in_car_active: bool = false
var in_car_level: int = 1
var in_car_ammo: int = 0
var in_car_max_ammo: int = 0
var in_car_name: String = ""

var on_car_active: bool = false
var on_car_level: int = 1
var on_car_ammo: int = 0
var on_car_max_ammo: int = 0
var on_car_name: String = ""

var _initialized: bool = false
var _bullet_speed: float = 650.0
var _bullet_lifetime: float = 0.5
var _on_car_cone_deg: float = 25.0

var _in_car_damage: float = 10.0
var _in_car_interval: float = 0.4
var _in_car_cooldown: float = 0.0

var _on_car_damage: float = 12.0
var _on_car_interval: float = 0.166
var _on_car_range: float = 70.0
var _on_car_cooldown: float = 0.0

var _active_bullets: Array[BulletProjectile] = []


func initialize() -> void:
	if _initialized:
		return
	var pool_sz: int = 48
	if DataManager.is_loaded():
		var cfg: Dictionary = DataManager.get_weapons_config()
		pool_sz = int(cfg.get("bullet_pool_size", 48))
		_bullet_speed = float(cfg.get("bullet_speed", 650.0))
		_bullet_lifetime = float(cfg.get("bullet_lifetime", 0.5))
		_on_car_cone_deg = float(cfg.get("on_car_aim_angle_deg", 25.0))
	var scene: PackedScene = load(BULLET_SCENE_PATH) as PackedScene
	if scene != null:
		PoolManager.prewarm(&"bullet_projectile", scene, pool_sz, self)
	_initialized = true


func reset_weapons(car: CarController = null) -> void:
	in_car_active = false
	in_car_ammo = 0
	in_car_max_ammo = 0
	in_car_name = ""
	_in_car_cooldown = 0.0

	on_car_active = false
	on_car_ammo = 0
	on_car_max_ammo = 0
	on_car_name = ""
	_on_car_cooldown = 0.0

	for b: BulletProjectile in _active_bullets:
		PoolManager.release(b)
	_active_bullets.clear()

	if car != null:
		car.set_turret_visible(false)


func activate_in_car(level: int) -> void:
	if not DataManager.is_loaded():
		return
	var d: Dictionary = DataManager.get_in_car_weapon_level(level)
	if d.is_empty():
		return
	in_car_level = clampi(level, 1, 6)
	in_car_name = str(d.get("display_name", "Pistol"))
	in_car_max_ammo = int(d.get("ammo", 20))
	in_car_ammo = in_car_max_ammo
	_in_car_damage = float(d.get("damage", 10.0))
	var rpm: float = maxf(30.0, float(d.get("rpm", 150.0)))
	_in_car_interval = 60.0 / rpm
	_in_car_cooldown = 0.0
	in_car_active = true
	EventBus.weapon_ammo_changed.emit(&"in_car", in_car_ammo, in_car_max_ammo)


func activate_on_car(level: int, car: CarController = null) -> void:
	if not DataManager.is_loaded():
		return
	var d: Dictionary = DataManager.get_on_car_weapon_level(level)
	if d.is_empty():
		return
	on_car_level = clampi(level, 1, 6)
	on_car_name = str(d.get("display_name", "Light MG"))
	on_car_max_ammo = int(d.get("ammo", 55))
	on_car_ammo = on_car_max_ammo
	_on_car_damage = float(d.get("damage", 12.0))
	_on_car_range = float(d.get("range_m", 70.0))
	var rpm: float = maxf(60.0, float(d.get("rpm", 360.0)))
	_on_car_interval = 60.0 / rpm
	_on_car_cooldown = 0.0
	on_car_active = true
	if car != null:
		car.set_turret_visible(true, Vector3.ZERO, on_car_level)
	EventBus.weapon_ammo_changed.emit(&"on_car", on_car_ammo, on_car_max_ammo)


func step_weapons(delta: float, car: CarController, mut_spawner: MutantSpawner, combat_mgr: Node, vfx_pool: Node) -> void:
	if car == null:
		return

	var active_mutants: Array[Mutant] = mut_spawner.get_active_mutants() if mut_spawner != null else []

	# Step active projectiles even after turret empties or car crashes.
	var i: int = _active_bullets.size() - 1
	while i >= 0:
		var b: BulletProjectile = _active_bullets[i]
		if b == null or b.is_in_pool():
			_active_bullets.remove_at(i)
			i -= 1
			continue
		if b.step_bullet(delta, active_mutants, car, combat_mgr, vfx_pool):
			_active_bullets.remove_at(i)
			PoolManager.release(b)
		i -= 1

	if car.is_crashed:
		car.set_turret_visible(false)
		return

	if in_car_active:
		_step_in_car(delta, car, combat_mgr, vfx_pool)

	if on_car_active:
		_step_on_car(delta, car, active_mutants, vfx_pool)
	else:
		car.set_turret_visible(false)


func apply_origin_shift(delta_shift: Vector3) -> void:
	for b: BulletProjectile in _active_bullets:
		if b != null and not b.is_in_pool():
			b.apply_origin_shift(delta_shift)


func get_active_bullet_count() -> int:
	return _active_bullets.size()


func _step_in_car(delta: float, car: CarController, combat_mgr: Node, vfx_pool: Node) -> void:
	if _in_car_cooldown > 0.0:
		_in_car_cooldown = maxf(0.0, _in_car_cooldown - delta)
	if _in_car_cooldown > 0.0 or in_car_ammo <= 0:
		return

	var target: Mutant = _pick_attached_target(car)
	if target == null:
		return

	_in_car_cooldown = _in_car_interval
	in_car_ammo -= 1
	target.take_damage(_in_car_damage, &"shoot", car, combat_mgr)
	if vfx_pool != null and vfx_pool.has_method("spawn_burst"):
		vfx_pool.spawn_burst(&"in_car_hit", target.global_position + Vector3(0.0, 1.0, 0.0), 0.35, 1.5, Color(1.0, 0.9, 0.3, 1.0), 0.14)
	EventBus.weapon_fired.emit(&"in_car", in_car_ammo, in_car_max_ammo)
	EventBus.weapon_ammo_changed.emit(&"in_car", in_car_ammo, in_car_max_ammo)

	if in_car_ammo <= 0:
		in_car_active = false
		EventBus.powerup_ended.emit(&"in_car_weapon")


func _step_on_car(delta: float, car: CarController, active_mutants: Array[Mutant], vfx_pool: Node) -> void:
	if _on_car_cooldown > 0.0:
		_on_car_cooldown = maxf(0.0, _on_car_cooldown - delta)

	var target: Mutant = _pick_turret_target(car, active_mutants)
	if target != null:
		car.set_turret_visible(true, target.global_position, on_car_level)
	else:
		car.set_turret_visible(true, Vector3.ZERO, on_car_level)

	if target == null or _on_car_cooldown > 0.0 or on_car_ammo <= 0:
		return

	var muzzle_pos: Vector3 = car.global_position + Vector3(0.0, 1.95, 0.0) - car.get_forward_vector() * 0.4
	if car.turret_mount != null:
		muzzle_pos = car.turret_mount.global_position + (-car.turret_mount.global_transform.basis.z.normalized()) * 0.9

	var aim_point: Vector3 = target.global_position + Vector3(0.0, 1.0, 0.0)
	var dir: Vector3 = (aim_point - muzzle_pos).normalized()

	var node: PoolableNode3D = PoolManager.acquire(&"bullet_projectile")
	if node == null or not (node is BulletProjectile):
		return
	var bullet: BulletProjectile = node as BulletProjectile
	bullet.launch(muzzle_pos, dir, _bullet_speed, _on_car_damage, _bullet_lifetime)
	_active_bullets.append(bullet)

	_on_car_cooldown = _on_car_interval
	on_car_ammo -= 1
	if vfx_pool != null and vfx_pool.has_method("spawn_burst"):
		vfx_pool.spawn_burst(&"muzzle", muzzle_pos, 0.28, 0.85, Color(1.0, 0.95, 0.5, 1.0), 0.08)
	EventBus.weapon_fired.emit(&"on_car", on_car_ammo, on_car_max_ammo)
	EventBus.weapon_ammo_changed.emit(&"on_car", on_car_ammo, on_car_max_ammo)

	if on_car_ammo <= 0:
		on_car_active = false
		car.set_turret_visible(false)
		EventBus.powerup_ended.emit(&"on_car_weapon")


func _pick_attached_target(car: CarController) -> Mutant:
	var best: Mutant = null
	for node: Node3D in car.get_all_attached():
		if node is Mutant:
			var m: Mutant = node as Mutant
			if m.state == Mutant.MutantState.DEAD or m.state == Mutant.MutantState.THROWN_OUT:
				continue
			if m.state == Mutant.MutantState.ATTACK_WINDUP:
				return m
			if best == null:
				best = m
	return best


func _pick_turret_target(car: CarController, active_mutants: Array[Mutant]) -> Mutant:
	var fwd: Vector3 = car.get_forward_vector()
	var right: Vector3 = car.get_right_vector()
	var best_bomber: Mutant = null
	var best_bomber_dz: float = INF
	var best_any: Mutant = null
	var best_any_dz: float = INF

	for m: Mutant in active_mutants:
		if m == null or m.is_in_pool():
			continue
		if m.state != Mutant.MutantState.PATROL and m.state != Mutant.MutantState.ALERT:
			continue
		var rel: Vector3 = m.global_position - car.global_position
		var dz: float = rel.dot(fwd)
		if dz < 2.0 or dz > _on_car_range:
			continue
		var dx: float = absf(rel.dot(right))
		var angle_deg: float = rad_to_deg(atan2(dx, dz))
		if angle_deg > _on_car_cone_deg:
			continue
		if m.archetype == &"bomber" and dz < best_bomber_dz:
			best_bomber_dz = dz
			best_bomber = m
		elif dz < best_any_dz:
			best_any_dz = dz
			best_any = m

	return best_bomber if best_bomber != null else best_any
