extends SceneTree

## Headless verification harness for SPEC-003 (CA-01 .. CA-09: Weapons, Power-Ups, Energy, Collectibles, VFX/Audio & Zero-GC).

var _roulette_rewards: Array[StringName] = []
var _weapon_fires: int = 0
var _kill_hurt_types: Array[StringName] = []
var _picked_kinds: Array[StringName] = []
var _super_bomb_kills: int = -1


func _init() -> void:
	call_deferred("_run_all_checks")


func _run_all_checks() -> void:
	var all_ok: bool = true
	var dt: float = 1.0 / 60.0

	var scene: PackedScene = load("res://gameplay/greybox_main.tscn") as PackedScene
	if scene == null:
		print("FAIL CA-01: Could not load greybox_main.tscn")
		quit(1)
		return

	var main: Node = scene.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame

	var data_mgr: Node = root.get_node("DataManager")
	var pool_mgr: Node = root.get_node("PoolManager")
	var input_mgr: Node = root.get_node("InputManager")
	var event_bus: Node = root.get_node("EventBus")
	var audio_mgr: Node = root.get_node("AudioManager")

	var car: Node = main.get("car") as Node
	var cam: Camera3D = main.get("car_camera") as Camera3D
	var track_gen: Node = main.get("track_generator") as Node
	var obs_spawner: Node = main.get("obstacle_spawner") as Node
	var mut_spawner: Node = main.get("mutant_spawner") as Node
	var combat_mgr: Node = main.get("combat_manager") as Node
	var col_spawner: Node = main.get("collectible_spawner") as Node
	var vfx_pool: Node = main.get("vfx_pool") as Node
	var weapon_sys: Node = main.get("weapon_system") as Node
	var powerup_mgr: Node = main.get("powerup_manager") as Node

	event_bus.powerup_roulette_awarded.connect(func(rid: StringName, _lvl: int) -> void: _roulette_rewards.append(rid))
	event_bus.weapon_fired.connect(func(_wt: StringName, _l: int, _m: int) -> void: _weapon_fires += 1)
	event_bus.enemy_killed.connect(func(_id: StringName, ht: StringName, _sc: int, _en: float) -> void: _kill_hurt_types.append(ht))
	event_bus.collectible_picked.connect(func(kind: StringName) -> void: _picked_kinds.append(kind))
	event_bus.super_bomb_triggered.connect(func(_orig: Vector3, kills: int) -> void: _super_bomb_kills = kills)

	# CA-01: JSON validation (6 InCar, 6 OnCar, 6 Nitrogen/Shock/CoinBag/RepairKit, Shock Lv3 = 11 / 6.0s)
	var w_cfg: Dictionary = data_mgr.get_weapons_config()
	var p_cfg: Dictionary = data_mgr.get_powerups_config()
	var shock3: Dictionary = data_mgr.get_shock_level(3)
	var ca01_ok: bool = (
		(w_cfg.get("in_car_levels", []) as Array).size() == 6
		and (w_cfg.get("on_car_levels", []) as Array).size() == 6
		and (p_cfg.get("nitrogen_levels", []) as Array).size() == 6
		and (p_cfg.get("shock_levels", []) as Array).size() == 6
		and is_equal_approx(float(shock3.get("damage", 0.0)), 11.0)
		and is_equal_approx(float(shock3.get("duration_sec", 0.0)), 6.0)
	)
	print("%s CA-01: weapons(6/6) & powerups(6/6, ShockLv3=11/6.0s) loaded=%s" % ["PASS" if ca01_ok else "FAIL", str(ca01_ok)])
	all_ok = all_ok and ca01_ok

	# CA-02: Energy meter, Camaro 1.5x FastMeter, Roulette at 60, deterministic RepairKit vs full HP CB-03
	main.set_combat_enabled(false)
	main.restart_run()
	car.apply_vehicle_data(&"car_camaro")
	powerup_mgr.reset_run()
	_roulette_rewards.clear()
	powerup_mgr.add_energy(20.0) # 20 * 1.5 = 30.0
	var camaro_energy_30: float = float(powerup_mgr.current_energy)
	powerup_mgr.add_energy(25.0) # +37.5 -> 67.5 >= 60 -> triggers roulette #1, rem = 7.5, next max = 90
	var roulette1_ok: bool = _roulette_rewards.size() == 1 and is_equal_approx(float(powerup_mgr.max_energy), 90.0)

	# CB-03: Full HP skips RepairKit at interval 10; damaged HP awards RepairKit at interval 10
	powerup_mgr.reset_run()
	_roulette_rewards.clear()
	powerup_mgr.roulette_count = 9
	powerup_mgr.add_energy(60.0)
	var full_hp_not_repair: bool = _roulette_rewards.size() == 1 and _roulette_rewards[0] != &"repair_kit"

	powerup_mgr.reset_run()
	_roulette_rewards.clear()
	car.apply_damage(1, &"ByObstacle", false)
	powerup_mgr.roulette_count = 9
	powerup_mgr.add_energy(60.0)
	var damaged_gets_repair: bool = _roulette_rewards.size() == 1 and _roulette_rewards[0] == &"repair_kit"

	var ca02_ok: bool = is_equal_approx(camaro_energy_30, 30.0) and roulette1_ok and full_hp_not_repair and damaged_gets_repair
	print("%s CA-02: fast_meter(30.0)=%.1f, roulette=%s, cb03_full_skip=%s, repair_cycle=%s" % [
		"PASS" if ca02_ok else "FAIL", camaro_energy_30, str(roulette1_ok), str(full_hp_not_repair), str(damaged_gets_repair)
	])
	all_ok = all_ok and ca02_ok

	# CA-03: InCarWeapon auto-shoots attached mutants and kills them
	main.restart_run()
	car.apply_vehicle_data(&"car01")
	_weapon_fires = 0
	_kill_hurt_types.clear()
	mut_spawner.spawn_specific_mutant(&"Mutant_lv1", Vector3(-1.5, 0.0, -20.0), 0)
	mut_spawner.spawn_specific_mutant(&"BigMutant_lv1", Vector3(1.5, 0.0, -22.0), 0)
	for _s: int in range(90):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		if int(car.get_attached_count()) == 2:
			break
	powerup_mgr.set_upgrade_level(4) # Shotgun 30 dmg
	powerup_mgr.activate_powerup(&"in_car_weapon")
	for _s: int in range(300):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		weapon_sys.step_weapons(dt, car, mut_spawner, combat_mgr, vfx_pool)
		combat_mgr.step_combat(dt)
		vfx_pool.step_vfx(dt)
		if int(combat_mgr.run_kills) >= 2 and int(car.get_attached_count()) == 0:
			break
	var ca03_ok: bool = _weapon_fires > 0 and int(weapon_sys.in_car_ammo) < int(weapon_sys.in_car_max_ammo) and int(combat_mgr.run_kills) == 2 and int(car.get_attached_count()) == 0 and _kill_hurt_types.has(&"shoot")
	print("%s CA-03: InCarWeapon shots=%d ammo=%d/%d kills=%d" % [
		"PASS" if ca03_ok else "FAIL", _weapon_fires, int(weapon_sys.in_car_ammo), int(weapon_sys.in_car_max_ammo), int(combat_mgr.run_kills)
	])
	all_ok = all_ok and ca03_ok

	# CA-04: OnCarWeapon Turret fires swept 650 m/s pooled bullets and kills Bomber ahead safely
	main.restart_run()
	_weapon_fires = 0
	_kill_hurt_types.clear()
	mut_spawner.spawn_specific_mutant(&"BombMutant_lv1", Vector3(2.5, 0.0, -55.0), 0)
	powerup_mgr.set_upgrade_level(5) # Gatling 45 dmg, 75m
	powerup_mgr.activate_powerup(&"on_car_weapon")
	var turret_was_visible: bool = bool(car.turret_mount.visible)
	for _s: int in range(180):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		weapon_sys.step_weapons(dt, car, mut_spawner, combat_mgr, vfx_pool)
		combat_mgr.step_combat(dt)
		vfx_pool.step_vfx(dt)
		if int(combat_mgr.run_kills) >= 1 and int(weapon_sys.get_active_bullet_count()) == 0:
			break
	var ca04_ok: bool = turret_was_visible and _weapon_fires > 0 and int(combat_mgr.run_kills) == 1 and _kill_hurt_types.has(&"shoot") and int(car.current_hp) == int(car.max_hp)
	print("%s CA-04: OnCarWeapon turretVis=%s shots=%d kills=%d hpSafe=%s" % [
		"PASS" if ca04_ok else "FAIL", str(turret_was_visible), _weapon_fires, int(combat_mgr.run_kills), str(int(car.current_hp) == int(car.max_hp))
	])
	all_ok = all_ok and ca04_ok

	# CA-05: Nitro Boost speed, camera zoom-out, mutant strike eject, obstacle+bomber smash, AND Option A assisted 90-deg cornering
	main.restart_run()
	_kill_hurt_types.clear()
	mut_spawner.spawn_specific_mutant(&"Mutant_lv1", Vector3(-1.5, 0.0, -18.0), 0)
	for _s: int in range(90):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		if int(car.get_attached_count()) == 1:
			break
	var obs_chunk: TrackChunk = track_gen._main_chain[2] as TrackChunk
	obs_spawner.spawn_specific_obstacle(&"obs_wrecked_car", obs_chunk, 0.0, -30.0)
	mut_spawner.spawn_specific_mutant(&"BombMutant_lv1", Vector3(0.0, 0.0, -45.0), 0)

	var cam_dist_before: float = cam.global_position.distance_to(car.global_position)
	powerup_mgr.set_upgrade_level(2) # 8.0s, 1.1x -> 77 m/s
	powerup_mgr.activate_powerup(&"nitro_box")
	var ejected_on_nitro: bool = (int(car.get_attached_count()) == 0) and _kill_hurt_types.has(&"strike")

	var peak_speed: float = 0.0
	var peak_cam_dist: float = cam_dist_before
	var assisted_turned: bool = false
	for _s: int in range(900):
		# Deliberately inject NO swipe here to verify Option A Nitro assisted cornering!
		car._physics_process(dt)
		cam._physics_process(dt)
		track_gen.update_track(car.global_position, car.heading_idx)
		obs_spawner.step_obstacles(dt, car, combat_mgr)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		powerup_mgr.step_powerups(dt)
		vfx_pool.step_vfx(dt)
		combat_mgr.step_combat(dt)
		peak_speed = maxf(peak_speed, float(car.current_speed))
		peak_cam_dist = maxf(peak_cam_dist, cam.global_position.distance_to(car.global_position))
		if int(car.heading_idx) != 0:
			assisted_turned = true
			break

	var ca05_ok: bool = (
		ejected_on_nitro
		and peak_speed >= 68.0
		and peak_cam_dist > cam_dist_before + 1.5
		and int(car.current_hp) == int(car.max_hp)
		and not bool(car.is_crashed)
		and assisted_turned
	)
	print("%s CA-05: Nitro eject=%s peakSpd=%.1f camDist=%.1f->%.1f assistedTurn=%s hpIntact=%s" % [
		"PASS" if ca05_ok else "FAIL", str(ejected_on_nitro), peak_speed, cam_dist_before, peak_cam_dist, str(assisted_turned), str(int(car.current_hp) == int(car.max_hp))
	])
	all_ok = all_ok and ca05_ok

	# CA-06: Shock 0.4s pulses kill both attached and nearby mutants
	main.restart_run()
	_kill_hurt_types.clear()
	mut_spawner.spawn_specific_mutant(&"Mutant_lv1", Vector3(-1.5, 0.0, -18.0), 0)
	for _s: int in range(90):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		if int(car.get_attached_count()) == 1:
			break
	# Nearby road mutant right beside the car
	mut_spawner.spawn_specific_mutant(&"Mutant_lv1", car.global_position + Vector3(3.5, 0.0, -2.0), car.heading_idx)
	powerup_mgr.set_upgrade_level(4) # 12 dmg / pulse
	powerup_mgr.activate_powerup(&"shock")
	for _s: int in range(210):
		powerup_mgr.step_powerups(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		vfx_pool.step_vfx(dt)
		if int(combat_mgr.run_kills) >= 2:
			break
	var ca06_ok: bool = int(combat_mgr.run_kills) >= 2 and _kill_hurt_types.has(&"shock")
	print("%s CA-06: Shock kills=%d, shockHurt=%s" % ["PASS" if ca06_ok else "FAIL", int(combat_mgr.run_kills), str(_kill_hurt_types.has(&"shock"))])
	all_ok = all_ok and ca06_ok

	# CA-07: CoinBag + RepairKit + SuperBomb (1200 dmg, 100m radius + obstacles)
	main.restart_run()
	powerup_mgr.set_upgrade_level(3) # CoinBag Lv3 = 300 SC
	powerup_mgr.activate_powerup(&"money_bag")
	var coins_ok: bool = (int(combat_mgr.run_coins) == 300)

	car.apply_damage(1, &"ByObstacle", false) # 2 -> 1
	powerup_mgr.activate_powerup(&"repair_kit")
	for _s: int in range(75):
		powerup_mgr.step_powerups(dt)
	var repaired_to_full: bool = (int(car.current_hp) == int(car.max_hp))
	powerup_mgr.activate_powerup(&"repair_kit")
	for _s: int in range(75):
		powerup_mgr.step_powerups(dt)
	var heal_capped_ok: bool = repaired_to_full and (int(car.current_hp) == int(car.max_hp))

	mut_spawner.spawn_specific_mutant(&"WanderMutant", car.global_position + Vector3(0.0, 0.0, -30.0), 0)
	mut_spawner.spawn_specific_mutant(&"BigMutant_lv1", car.global_position + Vector3(4.0, 0.0, -45.0), 0)
	mut_spawner.spawn_specific_mutant(&"BigBombMutant_lv1", car.global_position + Vector3(-3.0, 0.0, -55.0), 0)
	var bomb_obs1: Obstacle = obs_spawner.spawn_specific_obstacle(&"obs_wrecked_car", track_gen._main_chain[1] as TrackChunk, -4.0, -40.0)
	var bomb_obs2: Obstacle = obs_spawner.spawn_specific_obstacle(&"obs_concrete_barrier", track_gen._main_chain[1] as TrackChunk, 4.0, -60.0)
	_super_bomb_kills = -1
	var bomb_fired: bool = powerup_mgr.trigger_super_bomb()
	var obs_flying_ok: bool = (int(bomb_obs1.state) == 1 and int(bomb_obs2.state) == 1)

	var ca07_ok: bool = coins_ok and heal_capped_ok and bomb_fired and _super_bomb_kills == 3 and obs_flying_ok
	print("%s CA-07: CoinBag(300)=%d, RepairCap=%s, SuperBomb kills=%d obsFlying=%s" % [
		"PASS" if ca07_ok else "FAIL", int(combat_mgr.run_coins), str(heal_capped_ok), _super_bomb_kills, str(obs_flying_ok)
	])
	all_ok = all_ok and ca07_ok

	# CA-08: CollectibleSpawner straight-only + 3 guaranteed zones (4800-6000, 6100-6500, 7500-8600) + Floating Origin
	main.set_combat_enabled(true)
	main.restart_run()
	car.is_invulnerable_boost = true
	_picked_kinds.clear()
	var seen_zones: Dictionary = { "shock": false, "money_bag": false, "on_car_weapon": false }
	var corner_spawn_bad: bool = false
	for _step: int in range(14000):
		var corner: Node = car.get_active_corner()
		var dist_c: float = float(car.get_distance_to_active_corner())
		if int(car.cornering_state) == 1 and corner != null and dist_c <= 35.0 and dist_c >= 20.0:
			var mask: int = int(corner.allowed_turn_mask)
			input_mgr.inject_swipe(-1 if (mask & 1) != 0 else 1)

		car._physics_process(dt)
		main._physics_process(dt)

		for p_var: Variant in col_spawner._active_pickups:
			var pk: CollectiblePickup = p_var as CollectiblePickup
			if pk != null and pk.owner_chunk != null and int(pk.owner_chunk.chunk_kind) == 1:
				corner_spawn_bad = true
			if pk != null:
				var d: float = float(car.distance_meters)
				if d >= 4400.0 and d <= 6100.0 and pk.kind_id == &"shock":
					seen_zones["shock"] = true
				elif d >= 5800.0 and d <= 6600.0 and pk.kind_id == &"money_bag":
					seen_zones["money_bag"] = true
				elif d >= 7200.0 and d <= 8700.0 and pk.kind_id == &"on_car_weapon":
					seen_zones["on_car_weapon"] = true
		if float(car.distance_meters) >= 9200.0:
			break
	car.is_invulnerable_boost = false

	# Also test explicit origin shift on active bullet + pickup + vfx
	main.set_combat_enabled(false)
	main.restart_run()
	var test_pickup: Node3D = col_spawner.spawn_specific_pickup(&"nitro_box", Vector3(10.0, 0.0, -30.0), 0)
	var test_fx: Node3D = vfx_pool.spawn_burst(&"test", Vector3(10.0, 1.0, -30.0), 0.5, 2.0, Color.CYAN, 0.5)
	var pre_shift_x: float = test_pickup.global_position.x
	col_spawner.apply_origin_shift(Vector3(-100.0, 0.0, 0.0))
	vfx_pool.apply_origin_shift(Vector3(-100.0, 0.0, 0.0))
	var shift_ok: bool = is_equal_approx(test_pickup.global_position.x, pre_shift_x - 100.0) and is_equal_approx(test_fx.global_position.x, pre_shift_x - 100.0)

	var zones_ok: bool = bool(seen_zones["shock"]) and bool(seen_zones["money_bag"]) and bool(seen_zones["on_car_weapon"])
	var ca08_ok: bool = (not corner_spawn_bad) and zones_ok and _picked_kinds.size() > 0 and shift_ok
	print("%s CA-08: straightOnly=%s, zones=%s, picked=%d, shiftOk=%s" % [
		"PASS" if ca08_ok else "FAIL", str(not corner_spawn_bad), str(zones_ok), _picked_kinds.size(), str(shift_ok)
	])
	all_ok = all_ok and ca08_ok

	# CA-09: AudioManager synthesized clips + VfxPool + 5 restarts -> runtime_allocations == 0
	var clip_count: int = int(audio_mgr.get_clip_count())
	for _r: int in range(5):
		main.restart_run()
		powerup_mgr.activate_powerup(&"nitro_box")
		powerup_mgr.activate_powerup(&"on_car_weapon")
		powerup_mgr.trigger_super_bomb()
		await physics_frame
	main.restart_run()
	await physics_frame
	var allocs_final: int = int(pool_mgr.get_stats().get("runtime_allocations", -1))
	var ca09_ok: bool = clip_count >= 10 and allocs_final == 0
	print("%s CA-09: AudioClips=%d, runtime_allocations=%d" % ["PASS" if ca09_ok else "FAIL", clip_count, allocs_final])
	all_ok = all_ok and ca09_ok

	main.queue_free()
	await process_frame

	if all_ok:
		print("SPEC-003 VERIFICATION: ALL CHECKS PASSED")
		quit(0)
	else:
		print("SPEC-003 VERIFICATION: SOME CHECKS FAILED")
		quit(1)
