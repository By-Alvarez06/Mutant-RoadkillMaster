class_name PowerUpManager
extends Node

## Orchestrates EnergyMeter, Roulette rewards, Nitro, Shock, CoinBag, RepairKit, and SuperBomb.

var upgrade_level: int = 1
var current_energy: float = 0.0
var max_energy: float = 60.0
var energy_tier_idx: int = 0
var roulette_count: int = 0

var nitro_timer: float = 0.0
var shock_timer: float = 0.0
var repair_timer: float = 0.0
var super_bomb_charges: int = 3

var _car: CarController = null
var _camera: CarCamera = null
var _combat_mgr: CombatManager = null
var _obs_spawner: ObstacleSpawner = null
var _mut_spawner: MutantSpawner = null
var _weapon_sys: WeaponSystem = null
var _vfx_pool: VfxPool = null

var _thresholds: Array = [60.0, 90.0, 100.0, 110.0]
var _energy_per_hundred: float = 1.0
var _fast_meter_mult: float = 1.5
var _roulette_weights: Array = []

var _last_energy_dist_m: float = 0.0
var _nitro_vfx_timer: float = 0.0
var _shock_pulse_timer: float = 0.0
var _shock_pulse_interval: float = 0.4
var _shock_damage: float = 9.0
var _shock_radius: float = 12.0
var _repair_heal_hp: int = 1
var _super_bomb_dmg: float = 1200.0
var _super_bomb_radius: float = 100.0
var _super_bomb_start_charges: int = 3
var _debug_cycle_idx: int = 0
var _use_override_level: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func initialize(car: CarController, camera: CarCamera, combat_mgr: CombatManager, obs_spawner: ObstacleSpawner, mut_spawner: MutantSpawner, weapon_sys: WeaponSystem, vfx_pool: VfxPool) -> void:
	_car = car
	_camera = camera
	_combat_mgr = combat_mgr
	_obs_spawner = obs_spawner
	_mut_spawner = mut_spawner
	_weapon_sys = weapon_sys
	_vfx_pool = vfx_pool
	_rng.randomize()
	_load_config()

	if not EventBus.enemy_killed.is_connected(_on_enemy_killed):
		EventBus.enemy_killed.connect(_on_enemy_killed)
	if not EventBus.run_distance_updated.is_connected(_on_run_distance_updated):
		EventBus.run_distance_updated.connect(_on_run_distance_updated)

	reset_run()


func reset_run() -> void:
	current_energy = 0.0
	energy_tier_idx = 0
	max_energy = float(_thresholds[0]) if not _thresholds.is_empty() else 60.0
	roulette_count = 0
	_last_energy_dist_m = 0.0

	nitro_timer = 0.0
	shock_timer = 0.0
	repair_timer = 0.0
	_nitro_vfx_timer = 0.0
	_shock_pulse_timer = 0.0
	_use_override_level = false
	super_bomb_charges = SaveManager.get_item_count(&"super_bomb")

	if _car != null:
		_car.set_nitro_state(false, 1.0)
		_car.set_shock_visual(false)
	if _weapon_sys != null:
		_weapon_sys.reset_weapons(_car)

	EventBus.energy_changed.emit(current_energy, max_energy, energy_tier_idx)


func set_upgrade_level(lvl: int) -> void:
	upgrade_level = clampi(lvl, 1, 6)
	_use_override_level = true


func cycle_upgrade_level() -> int:
	upgrade_level = (upgrade_level % 6) + 1
	_use_override_level = true
	return upgrade_level


func get_tree_level(tree_id: StringName) -> int:
	if _use_override_level:
		return upgrade_level
	return SaveManager.get_upgrade_level(tree_id)


func debug_trigger_next_powerup() -> StringName:
	var order: Array[StringName] = [&"nitro_box", &"shock", &"in_car_weapon", &"on_car_weapon", &"money_bag", &"repair_kit"]
	var chosen: StringName = order[_debug_cycle_idx % order.size()]
	_debug_cycle_idx += 1
	activate_powerup(chosen)
	return chosen


func add_energy(raw_amount: float) -> void:
	if raw_amount <= 0.0 or _car == null or _car.is_crashed:
		return
	var mult: float = _fast_meter_mult if _car.has_fast_meter() else 1.0
	current_energy += raw_amount * mult

	while current_energy >= max_energy and max_energy > 0.0:
		current_energy -= max_energy
		energy_tier_idx = mini(energy_tier_idx + 1, _thresholds.size() - 1)
		max_energy = float(_thresholds[energy_tier_idx])
		_trigger_roulette()

	EventBus.energy_changed.emit(current_energy, max_energy, energy_tier_idx)


func activate_powerup(kind_id: StringName) -> void:
	if _car == null or _car.is_crashed:
		return

	match kind_id:
		&"nitro_box":
			var n_lvl: int = get_tree_level(&"nitro_box")
			var n_cfg: Dictionary = DataManager.get_nitrogen_level(n_lvl)
			var dur: float = float(n_cfg.get("duration_sec", 7.0))
			var spd_mult: float = float(n_cfg.get("speed_mult", 1.0))
			nitro_timer = dur
			_nitro_vfx_timer = 0.0
			_car.set_nitro_state(true, spd_mult)
			_eject_attached_for_nitro()
			EventBus.powerup_activated.emit(&"nitro_box", dur)
		&"shock":
			var s_lvl: int = get_tree_level(&"shock")
			var s_cfg: Dictionary = DataManager.get_shock_level(s_lvl)
			shock_timer = float(s_cfg.get("duration_sec", 4.0))
			_shock_damage = float(s_cfg.get("damage", 9.0))
			_shock_pulse_interval = float(s_cfg.get("pulse_interval_sec", 0.4))
			_shock_radius = float(s_cfg.get("near_radius_m", 12.0))
			_shock_pulse_timer = 0.01 # Fire initial shock pulse right away
			_car.set_shock_visual(true)
			EventBus.powerup_activated.emit(&"shock", shock_timer)
		&"in_car_weapon":
			if _weapon_sys != null:
				var ic_lvl: int = get_tree_level(&"in_car_weapon")
				_weapon_sys.activate_in_car(ic_lvl)
				EventBus.powerup_activated.emit(&"in_car_weapon", float(_weapon_sys.in_car_ammo))
		&"on_car_weapon":
			if _weapon_sys != null:
				var oc_lvl: int = get_tree_level(&"on_car_weapon")
				_weapon_sys.activate_on_car(oc_lvl, _car)
				EventBus.powerup_activated.emit(&"on_car_weapon", float(_weapon_sys.on_car_ammo))
		&"money_bag":
			var mb_lvl: int = get_tree_level(&"money_bag")
			var coins: int = DataManager.get_coin_bag_amount(mb_lvl)
			if _combat_mgr != null:
				_combat_mgr.add_bonus_coins(coins)
			EventBus.powerup_activated.emit(&"money_bag", float(coins))
		&"repair_kit":
			var rk_lvl: int = get_tree_level(&"repair_kit")
			var r_cfg: Dictionary = DataManager.get_repair_kit_level(rk_lvl)
			_repair_heal_hp = int(r_cfg.get("heal_hp", 1))
			repair_timer = maxf(0.05, float(r_cfg.get("delay_sec", 1.0)))
			EventBus.powerup_activated.emit(&"repair_kit", repair_timer)


func activate_headstart(is_super: bool) -> bool:
	if _car == null or _car.is_crashed or _car.is_headstart_active:
		return false
	var item_id: StringName = &"super_headstart" if is_super else &"headstart"
	if not SaveManager.consume_item(item_id, 1):
		return false
	var cfg: Dictionary = DataManager.get_item_config(item_id)
	var dist_m: float = float(cfg.get("distance_m", 4828.0 if is_super else 2414.0))
	var spd_mps: float = float(cfg.get("speed_mps", 280.0 if is_super else 260.0))
	_car.start_headstart(dist_m, spd_mps)
	EventBus.powerup_activated.emit(item_id, dist_m)
	return true


func trigger_super_bomb() -> bool:
	if _car == null or _car.is_crashed or super_bomb_charges <= 0:
		return false

	SaveManager.consume_item(&"super_bomb", 1)
	super_bomb_charges = maxi(0, super_bomb_charges - 1)
	var origin: Vector3 = _car.global_position
	var rad_sq: float = _super_bomb_radius * _super_bomb_radius
	var kills: int = 0

	if _mut_spawner != null:
		var list: Array[Mutant] = _mut_spawner.get_active_mutants().duplicate()
		for m: Mutant in list:
			if m != null and not m.is_in_pool() and m.state != Mutant.MutantState.DEAD and m.state != Mutant.MutantState.THROWN_OUT:
				if m.global_position.distance_squared_to(origin) <= rad_sq:
					if m.take_damage(_super_bomb_dmg, &"bomb", _car, _combat_mgr):
						kills += 1

	if _obs_spawner != null:
		_obs_spawner.launch_obstacles_in_radius(origin, _super_bomb_radius, _car.get_forward_vector(), _car.get_right_vector())

	if _combat_mgr != null:
		_combat_mgr.trigger_hitstop(0.06)
	if _camera != null:
		_camera.add_trauma(0.95)
	if _vfx_pool != null:
		_vfx_pool.spawn_burst(&"super_bomb", origin + Vector3(0.0, 1.5, 0.0), 2.5, 22.0, Color(1.0, 0.92, 0.35, 0.95), 0.55)

	EventBus.super_bomb_triggered.emit(origin, kills)
	return true


func step_powerups(delta: float) -> void:
	if _car == null or _car.is_crashed:
		if _car != null and _car.is_nitro_active:
			_car.set_nitro_state(false, 1.0)
			nitro_timer = 0.0
		if _car != null:
			_car.set_shock_visual(false)
		return

	if nitro_timer > 0.0:
		nitro_timer = maxf(0.0, nitro_timer - delta)
		_eject_attached_for_nitro()
		_nitro_vfx_timer -= delta
		if _nitro_vfx_timer <= 0.0:
			_nitro_vfx_timer = 0.09
			if _vfx_pool != null:
				var exhaust: Vector3 = _car.global_position - _car.get_forward_vector() * (_car.get_half_length() + 0.5) + Vector3(0.0, 0.65, 0.0)
				_vfx_pool.spawn_burst(&"nitro_flame", exhaust, 0.5, 1.8, Color(0.25, 0.72, 1.0, 0.9), 0.18)
		if nitro_timer <= 0.0:
			_car.set_nitro_state(false, 1.0)
			EventBus.powerup_ended.emit(&"nitro_box")

	if shock_timer > 0.0:
		shock_timer = maxf(0.0, shock_timer - delta)
		_shock_pulse_timer -= delta
		if _shock_pulse_timer <= 0.0:
			_shock_pulse_timer = _shock_pulse_interval
			_emit_shock_pulse()
		if shock_timer <= 0.0:
			_car.set_shock_visual(false)
			EventBus.powerup_ended.emit(&"shock")

	if repair_timer > 0.0:
		repair_timer = maxf(0.0, repair_timer - delta)
		if repair_timer <= 0.0:
			_car.heal(_repair_heal_hp)
			if _vfx_pool != null:
				_vfx_pool.spawn_burst(&"repair_pulse", _car.global_position + Vector3(0.0, 1.0, 0.0), 0.8, 3.6, Color(0.2, 1.0, 0.4, 0.9), 0.35)
			EventBus.powerup_ended.emit(&"repair_kit")


func _eject_attached_for_nitro() -> void:
	var attached: Array[Node3D] = _car.get_all_attached()
	if attached.is_empty():
		return
	var fwd: Vector3 = _car.get_forward_vector()
	var right: Vector3 = _car.get_right_vector()
	for node: Node3D in attached:
		if node is Mutant:
			var m: Mutant = node as Mutant
			var is_break: bool = (m.state == Mutant.MutantState.ATTACK_WINDUP)
			var s_dir: float = float(m.attached_side) if m.attached_side != 0 else 1.0
			var vel: Vector3 = fwd * (_car.current_speed * 0.5 + 14.0) + right * (s_dir * 18.0) + Vector3(0.0, 12.0, 0.0)
			m.kill_and_throw(&"strike", vel, _combat_mgr, is_break, _car)


func _emit_shock_pulse() -> void:
	var car_pos: Vector3 = _car.global_position
	if _vfx_pool != null:
		_vfx_pool.spawn_burst(&"shock_ring", car_pos + Vector3(0.0, 1.0, 0.0), 1.4, 5.2, Color(0.2, 0.92, 1.0, 0.85), 0.22)

	var attached: Array[Node3D] = _car.get_all_attached()
	for node: Node3D in attached:
		if node is Mutant:
			(node as Mutant).take_damage(_shock_damage, &"shock", _car, _combat_mgr)

	if _mut_spawner != null:
		var rad_sq: float = _shock_radius * _shock_radius
		var list: Array[Mutant] = _mut_spawner.get_active_mutants().duplicate()
		for m: Mutant in list:
			if m != null and not m.is_in_pool() and (m.state == Mutant.MutantState.PATROL or m.state == Mutant.MutantState.ALERT):
				if m.global_position.distance_squared_to(car_pos) <= rad_sq:
					m.take_damage(_shock_damage, &"shock", _car, _combat_mgr)


func _trigger_roulette() -> void:
	roulette_count += 1
	var reward_id: StringName = &""
	var rk_lvl: int = get_tree_level(&"repair_kit")
	var r_cfg: Dictionary = DataManager.get_repair_kit_level(rk_lvl)
	var repair_interval: int = maxi(1, int(r_cfg.get("interval_activations", 10)))

	# Deterministic RepairKit cycle when armored below max_hp (CB-03)
	if (roulette_count % repair_interval) == 0 and _car != null and _car.current_hp < _car.max_hp:
		reward_id = &"repair_kit"
	else:
		reward_id = _pick_weighted_roulette()

	EventBus.powerup_roulette_awarded.emit(reward_id, get_tree_level(reward_id))
	activate_powerup(reward_id)


func _pick_weighted_roulette() -> StringName:
	if _roulette_weights.is_empty():
		return &"shock"
	var total: float = 0.0
	for w_var: Variant in _roulette_weights:
		total += float((w_var as Dictionary).get("weight", 0.0))
	var r: float = _rng.randf() * maxf(0.001, total)
	var accum: float = 0.0
	for w_var: Variant in _roulette_weights:
		var w: Dictionary = w_var as Dictionary
		accum += float(w.get("weight", 0.0))
		if r <= accum:
			return StringName(str(w.get("id", "shock")))
	return StringName(str((_roulette_weights[_roulette_weights.size() - 1] as Dictionary).get("id", "shock")))


func _on_enemy_killed(_id: StringName, _ht: StringName, _sc: int, energy_reward: float) -> void:
	add_energy(energy_reward)


func _on_run_distance_updated(dist_m: float, _spd: float) -> void:
	while (dist_m - _last_energy_dist_m) >= 100.0:
		_last_energy_dist_m += 100.0
		add_energy(_energy_per_hundred)


func _load_config() -> void:
	if not DataManager.is_loaded():
		return
	var cfg: Dictionary = DataManager.get_powerups_config()
	var em: Dictionary = cfg.get("energy_meter", {}) as Dictionary
	var th: Array = em.get("thresholds", []) as Array
	if not th.is_empty():
		_thresholds = th
	_energy_per_hundred = float(em.get("energy_per_hundred_m", 1.0))
	_fast_meter_mult = float(em.get("fast_meter_multiplier", 1.5))
	_roulette_weights = cfg.get("roulette_weights", []) as Array

	var sb: Dictionary = cfg.get("super_bomb", {}) as Dictionary
	_super_bomb_dmg = float(sb.get("damage", 1200.0))
	_super_bomb_radius = float(sb.get("radius_m", 100.0))
	_super_bomb_start_charges = int(sb.get("debug_start_charges", 3))
