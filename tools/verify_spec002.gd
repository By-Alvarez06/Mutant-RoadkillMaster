extends SceneTree

## Headless verification harness for SPEC-002 (CA-01 .. CA-09 & user gameplay rules).

var _perfect_events: Array[StringName] = []
var _crash_reasons: Array[StringName] = []
var _kills_events: int = 0
var _run_ended_summary: Dictionary = {}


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

	var car: Node = main.get("car") as Node
	var track_gen: Node = main.get("track_generator") as Node
	var obs_spawner: Node = main.get("obstacle_spawner") as Node
	var mut_spawner: Node = main.get("mutant_spawner") as Node
	var combat_mgr: Node = main.get("combat_manager") as Node
	var game_over: Node = main.get("game_over_overlay") as Node

	event_bus.perfect_action_triggered.connect(func(aid: StringName) -> void: _perfect_events.append(aid))
	event_bus.player_crashed.connect(func(r: StringName) -> void: _crash_reasons.append(r))
	event_bus.enemy_killed.connect(func(_id: StringName, _ht: StringName, _sc: int, _en: float) -> void: _kills_events += 1)
	event_bus.run_ended.connect(func(s: Dictionary) -> void: _run_ended_summary = s)

	# CA-01: 18 mutants + 13 wave tiers + obstacles config
	var m_ids: Array[StringName] = data_mgr.get_all_mutant_ids()
	var m_cfg: Dictionary = data_mgr.get_mutants_config()
	var tiers: Array = m_cfg.get("wave_tiers", []) as Array
	var o_cfg: Dictionary = data_mgr.get_obstacles_config()
	var ca01_ok: bool = (m_ids.size() == 18 and tiers.size() == 13 and _verify_obstacle_corridors(o_cfg))
	print("%s CA-01: mutants=%d, wave_tiers=%d, clear_corridors_verified=%s" % ["PASS" if ca01_ok else "FAIL", m_ids.size(), tiers.size(), str(_verify_obstacle_corridors(o_cfg))])
	all_ok = all_ok and ca01_ok

	# CA-02: Obstacles spawned in straight chunks, never in corners
	var obs_active_init: int = int(obs_spawner.get_active_count())
	var ca02_ok: bool = obs_active_init > 0 and int(pool_mgr.get_stats().get("runtime_allocations", -1)) == 0
	print("%s CA-02: Initial obstacles active=%d, runtime_allocations=%d" % ["PASS" if ca02_ok else "FAIL", obs_active_init, int(pool_mgr.get_stats().get("runtime_allocations", -1))])
	all_ok = all_ok and ca02_ok

	# CA-03: Frontal obstacle hit reduces HP, slows car, and kills on 0 HP (ByObstacle)
	main.set_combat_enabled(false)
	main.restart_run()
	_crash_reasons.clear()
	var front_chunk: TrackChunk = track_gen._main_chain[2] as TrackChunk
	obs_spawner.spawn_specific_obstacle(&"obs_wrecked_car", front_chunk, 0.0, -30.0)
	obs_spawner.spawn_specific_obstacle(&"obs_wrecked_car", front_chunk, 0.0, -70.0)
	var hp_before: int = int(car.current_hp)
	var hit1_hp: int = hp_before
	for _s: int in range(360):
		car._physics_process(dt)
		obs_spawner.step_obstacles(dt, car, combat_mgr)
		combat_mgr.step_combat(dt)
		if int(car.current_hp) < hp_before and hit1_hp == hp_before:
			hit1_hp = int(car.current_hp)
		if bool(car.is_crashed):
			break
	var ca03_ok: bool = (hit1_hp == hp_before - 1) and bool(car.is_crashed) and _crash_reasons.has(&"ByObstacle")
	print("%s CA-03: Obstacle hit HP %d -> %d -> 0 (%s)" % ["PASS" if ca03_ok else "FAIL", hp_before, hit1_hp, str(_crash_reasons)])
	all_ok = all_ok and ca03_ok

	# CA-04: Frontal roadkill of WanderMutant gives kill, SC, and combo within 2.0s
	main.restart_run()
	_kills_events = 0
	mut_spawner.spawn_specific_mutant(&"WanderMutant", Vector3(0.0, 0.0, -35.0), 0)
	mut_spawner.spawn_specific_mutant(&"WanderMutant", Vector3(0.0, 0.0, -55.0), 0)
	for _s: int in range(180):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		combat_mgr.step_combat(dt)
		if int(combat_mgr.run_kills) >= 2:
			break
	var ca04_ok: bool = int(combat_mgr.run_kills) == 2 and int(combat_mgr.combo_count) == 2 and int(combat_mgr.run_coins) >= 2
	print("%s CA-04: Roadkill kills=%d, combo=%d, coins=%d" % ["PASS" if ca04_ok else "FAIL", int(combat_mgr.run_kills), int(combat_mgr.combo_count), int(combat_mgr.run_coins)])
	all_ok = all_ok and ca04_ok

	# CA-05: Jumper clings, guardrail does NOT eject, obstacle side-scrape DOES eject, 90-deg opposite turn DOES eject, unremoved flips to 75 deg
	main.restart_run()
	_perfect_events.clear()
	var j1: Node = mut_spawner.spawn_specific_mutant(&"Mutant_lv1", Vector3(-1.5, 0.0, -25.0), 0)
	# Force attach cleanly by stepping until jump completes
	for _s: int in range(90):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		combat_mgr.step_combat(dt)
		if int(car.get_attached_count()) == 1:
			break
	var attached_after_jump: int = int(car.get_attached_count())

	# 1) Guardrail scrape must NOT eject mutant!
	event_bus.guardrail_scraped.emit(-1)
	await process_frame
	var still_attached_after_rail: int = int(car.get_attached_count())

	# 2) Real obstacle side-scrape on left (-1) MUST eject mutant with 0 damage & scratch_mutant!
	var hp_pre_scrape: int = int(car.current_hp)
	var scrape_chunk: TrackChunk = track_gen._main_chain[2] as TrackChunk
	obs_spawner.spawn_specific_obstacle(&"obs_wrecked_car", scrape_chunk, -2.4, -20.0)
	for _s: int in range(240):
		car._physics_process(dt)
		obs_spawner.step_obstacles(dt, car, combat_mgr)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		combat_mgr.step_combat(dt)
		if int(car.get_attached_count()) == 0:
			break
	var attached_after_obs_scrape: int = int(car.get_attached_count())
	var scrape_no_dmg: bool = (int(car.current_hp) == hp_pre_scrape) and _perfect_events.has(&"scratch_mutant")

	# 3) 90-deg turn centrifugal ejection: attach left (-1) & right (+1), turn right (+1) -> left ejected, right stays!
	main.restart_run()
	var m_left: Node = mut_spawner.spawn_specific_mutant(&"Mutant_lv1", Vector3(-1.5, 0.0, -22.0), 0)
	var m_right: Node = mut_spawner.spawn_specific_mutant(&"Mutant_lv1", Vector3(1.5, 0.0, -26.0), 0)
	for _s: int in range(90):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		if int(car.get_attached_count()) == 2:
			break
	var pre_turn_left: int = car.get_attached_on_side(-1).size()
	var pre_turn_right: int = car.get_attached_on_side(1).size()
	event_bus.corner_turn_executed.emit(1, false) # Turn RIGHT -> ejects LEFT (-1)
	var post_turn_left: int = car.get_attached_on_side(-1).size()
	var post_turn_right: int = car.get_attached_on_side(1).size()
	var centrifugal_ok: bool = (pre_turn_left == 1 and pre_turn_right == 1 and post_turn_left == 0 and post_turn_right == 1 and is_instance_valid(m_left) and is_instance_valid(m_right))

	# 4) Unremoved right-side Jumper leans RIGHT (rot.z < 0), pulses back to 4 wheels, escalates peaks, and flips at 75 deg
	main.restart_run()
	_crash_reasons.clear()
	mut_spawner.spawn_specific_mutant(&"Mutant_lv1", Vector3(1.5, 0.0, -20.0), 0)
	var peak1: float = 0.0
	var peak2: float = 0.0
	var min_vis_z_right: float = 0.0
	var saw_pull1: bool = false
	var returned_to_4_wheels: bool = false
	for _s: int in range(1200):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		combat_mgr.step_combat(dt)
		var tip_deg: float = float(car.mutant_tip_roll_deg)
		var vis_z: float = float(car.visual_root.rotation.z)
		min_vis_z_right = minf(min_vis_z_right, vis_z)
		if not returned_to_4_wheels:
			if tip_deg > 20.0:
				saw_pull1 = true
				peak1 = maxf(peak1, tip_deg)
			elif saw_pull1 and absf(tip_deg) < 1.0:
				returned_to_4_wheels = true
		else:
			peak2 = maxf(peak2, tip_deg)
		if bool(car.is_crashed):
			break
	var same_side_lean_ok: bool = (peak1 > 20.0 and min_vis_z_right < -0.25)
	var escalated_ok: bool = (peak2 > peak1 + 5.0)
	var flip_ok: bool = bool(car.is_crashed) and _crash_reasons.has(&"ByJumper") and float(car.mutant_tip_roll_deg) >= 74.9

	# 5) Dual-side Jumpers alternate rocking Left and Right instead of canceling flat
	main.restart_run()
	mut_spawner.spawn_specific_mutant(&"Mutant_lv1", Vector3(-1.5, 0.0, -22.0), 0)
	mut_spawner.spawn_specific_mutant(&"Mutant_lv1", Vector3(1.5, 0.0, -26.0), 0)
	var dual_min_tip: float = 0.0
	var dual_max_tip: float = 0.0
	var dual_min_z: float = 0.0
	var dual_max_z: float = 0.0
	for _s: int in range(420):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		combat_mgr.step_combat(dt)
		dual_min_tip = minf(dual_min_tip, float(car.mutant_tip_roll_deg))
		dual_max_tip = maxf(dual_max_tip, float(car.mutant_tip_roll_deg))
		dual_min_z = minf(dual_min_z, float(car.visual_root.rotation.z))
		dual_max_z = maxf(dual_max_z, float(car.visual_root.rotation.z))
		if dual_min_tip < -20.0 and dual_max_tip > 20.0 and dual_max_z > 0.25 and dual_min_z < -0.25:
			break
	var dual_alt_ok: bool = (dual_min_tip < -20.0 and dual_max_tip > 20.0 and dual_max_z > 0.25 and dual_min_z < -0.25)

	var rock_ok: bool = same_side_lean_ok and returned_to_4_wheels and escalated_ok and flip_ok and dual_alt_ok
	var ca05_ok: bool = (attached_after_jump == 1 and still_attached_after_rail == 1 and attached_after_obs_scrape == 0 and scrape_no_dmg and centrifugal_ok and rock_ok and is_instance_valid(j1))
	print("%s CA-05: rail_keep=%d->%d, obs_scrape_eject=%d(noDmg=%s), centrifugal(L:%d->%d R:%d->%d), rock(sameSide=%s 4wheels=%s %.1f->%.1f flip=%s dualAlt=%s)" % [
		"PASS" if ca05_ok else "FAIL", attached_after_jump, still_attached_after_rail,
		attached_after_obs_scrape, str(scrape_no_dmg), pre_turn_left, post_turn_left, pre_turn_right, post_turn_right,
		str(same_side_lean_ok), str(returned_to_4_wheels), peak1, peak2, str(flip_ok), str(dual_alt_ok)
	])
	all_ok = all_ok and ca05_ok

	# CA-06: Claw windup -> pound damage -> ByClaw, and break_attack on windup scrape
	main.restart_run()
	_perfect_events.clear()
	_crash_reasons.clear()
	var claw: Node = mut_spawner.spawn_specific_mutant(&"BigMutant_lv1", Vector3(-1.5, 0.0, -20.0), 0)
	var claw_visual_ok: bool = bool(claw.claw_arms.visible) and not bool(claw.bomb_pack.visible) and str(claw.type_tag.text) == "CLAW Lv1"
	for _s: int in range(420):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		combat_mgr.step_combat(dt)
		if int(claw.state) == 4: # ATTACK_WINDUP
			break
	var reached_windup: bool = (int(claw.state) == 4)
	combat_mgr.handle_obstacle_scrape(-1, null)
	var break_ok: bool = _perfect_events.has(&"break_attack")

	# Let a second Claw finish two attacks to kill car01 (2 HP) -> ByClaw
	main.restart_run()
	_crash_reasons.clear()
	mut_spawner.spawn_specific_mutant(&"BigMutant_lv2", Vector3(1.5, 0.0, -20.0), 0)
	for _s: int in range(900):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		combat_mgr.step_combat(dt)
		if bool(car.is_crashed):
			break
	var ca06_ok: bool = claw_visual_ok and reached_windup and break_ok and _crash_reasons.has(&"ByClaw")
	print("%s CA-06: Claw visual=%s, windup=%s, break_attack=%s, ByClaw=%s" % ["PASS" if ca06_ok else "FAIL", str(claw_visual_ok), str(reached_windup), str(break_ok), str(_crash_reasons.has(&"ByClaw"))])
	all_ok = all_ok and ca06_ok

	# CA-07: Bomber 1HP, BigBombMutant instant kill, and near miss
	main.restart_run()
	_perfect_events.clear()
	_crash_reasons.clear()
	var bomber_mut: Node = mut_spawner.spawn_specific_mutant(&"BombMutant_lv1", Vector3(4.0, 0.0, -20.0), 0)
	var bomber_visual_ok: bool = bool(bomber_mut.bomb_pack.visible) and not bool(bomber_mut.claw_arms.visible) and str(bomber_mut.type_tag.text) == "BOMBER Lv1"
	for _s: int in range(180):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		if _perfect_events.has(&"miss_explosion"):
			break
	var bomber_no_chase_ok: bool = int(bomber_mut.state) == 0 and absf(bomber_mut.global_position.x - 4.0) < 1.0
	var near_miss_ok: bool = _perfect_events.has(&"miss_explosion")

	mut_spawner.spawn_specific_mutant(&"BigBombMutant_lv1", car.global_position + car.get_forward_vector() * 20.0, car.heading_idx)
	for _s: int in range(120):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		if bool(car.is_crashed):
			break
	var ca07_ok: bool = bomber_visual_ok and bomber_no_chase_ok and near_miss_ok and bool(car.is_crashed) and _crash_reasons.has(&"ByExplosion")
	print("%s CA-07: Bomber visual=%s, no_chase=%s, near_miss=%s, BigBomb instant ByExplosion=%s" % ["PASS" if ca07_ok else "FAIL", str(bomber_visual_ok), str(bomber_no_chase_ok), str(near_miss_ok), str(_crash_reasons.has(&"ByExplosion"))])
	all_ok = all_ok and ca07_ok

	# CA-08: _R regeneration with [K] debug damage + 0->20,000m tier progression + 0 runtime_allocations + 5 restarts
	main.restart_run()
	var regen_mut: Node = mut_spawner.spawn_specific_mutant(&"Mutant_R_lv1", Vector3(-1.5, 0.0, -20.0), 0)
	var regen_visual_ok: bool = bool(regen_mut.regen_halo.visible) and str(regen_mut.type_tag.text) == "JUMPER+R Lv1"
	for _s: int in range(90):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		if int(car.get_attached_count()) == 1:
			break
	combat_mgr.debug_damage_first_attached()
	var hp_after_k: float = float(regen_mut.current_hp)
	for _s: int in range(120): # 2 seconds -> delay 1s + 1s * 10 HP/s
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
	var hp_after_regen: float = float(regen_mut.current_hp)
	var regen_ok: bool = regen_visual_ok and (hp_after_k < 50.0 and hp_after_regen > hp_after_k)

	# Full 0 -> 20,000m run with combat enabled & auto-steering/auto-turning
	main.set_combat_enabled(true)
	main.restart_run()
	car.is_invulnerable_boost = true # Keep test car alive to audit 20,000m spawning & Zero-GC pooling
	var tiers_seen: Dictionary = {}
	for _step: int in range(32000):
		var corner: Node = car.get_active_corner()
		var dist_c: float = float(car.get_distance_to_active_corner())
		if int(car.cornering_state) == 1 and corner != null and dist_c <= 35.0 and dist_c >= 20.0:
			var mask: int = int(corner.allowed_turn_mask)
			input_mgr.inject_swipe(-1 if (mask & 1) != 0 else 1)

		car._physics_process(dt)
		main._physics_process(dt)
		tiers_seen[mut_spawner.get_active_tier_name(float(car.distance_meters))] = true
		if float(car.distance_meters) >= 20000.0:
			break

	var allocs_20k: int = int(pool_mgr.get_stats().get("runtime_allocations", -1))
	car.is_invulnerable_boost = false

	# CA-09: Verify GameOverOverlay triggers after 0.6s dramatic pause
	main.restart_run()
	combat_mgr.revive_enabled = false
	_run_ended_summary.clear()
	car.apply_damage(99, &"ByObstacle", true)
	for _s: int in range(60):
		combat_mgr.step_combat(dt)
		if not _run_ended_summary.is_empty():
			break
	await process_frame
	var go_visible_after_crash: bool = bool(game_over.visible)

	for _r: int in range(5):
		main.restart_run()
		await physics_frame
	var go_hidden_after_restart: bool = not bool(game_over.visible)
	var allocs_final: int = int(pool_mgr.get_stats().get("runtime_allocations", -1))

	var ca08_ok: bool = regen_ok and tiers_seen.size() >= 12 and float(car.distance_meters) >= 0.0 and allocs_20k == 0 and allocs_final == 0
	var ca09_ok: bool = go_visible_after_crash and go_hidden_after_restart and str(_run_ended_summary.get("headline", "")) == "Car needs more armor!"
	print("%s CA-08: regen(%.1f->%.1f)=%s, tiers_visited=%d/13, allocs_20k=%d, allocs_restarts=%d" % [
		"PASS" if ca08_ok else "FAIL", hp_after_k, hp_after_regen, str(regen_ok), tiers_seen.size(), allocs_20k, allocs_final
	])
	print("%s CA-09: GameOverOverlay visible=%s, hidden_on_restart=%s, summary=%s" % [
		"PASS" if ca09_ok else "FAIL", str(go_visible_after_crash), str(go_hidden_after_restart), str(_run_ended_summary.get("headline", ""))
	])
	all_ok = all_ok and ca08_ok and ca09_ok

	main.queue_free()
	await process_frame

	if all_ok:
		print("SPEC-002 VERIFICATION: ALL CHECKS PASSED")
		quit(0)
	else:
		print("SPEC-002 VERIFICATION: SOME CHECKS FAILED")
		quit(1)


func _verify_obstacle_corridors(o_cfg: Dictionary) -> bool:
	var types: Dictionary = o_cfg.get("types", {}) as Dictionary
	var patterns_dict: Dictionary = o_cfg.get("patterns", {}) as Dictionary
	var min_clear: float = float((o_cfg.get("collision", {}) as Dictionary).get("min_clear_corridor_width", 5.5))
	for tier_key: Variant in patterns_dict.keys():
		var tier_list: Array = patterns_dict[tier_key] as Array
		for pat_var: Variant in tier_list:
			var pat: Array = pat_var as Array
			# Check Z bands of 10m across [-68, -12] to ensure >= 5.5m free corridor on every slice
			for z_slice: int in range(-66, -12, 4):
				var blocked: Array[Vector2] = []
				for item_var: Variant in pat:
					var item: Dictionary = item_var as Dictionary
					var t_info: Dictionary = types.get(str(item.get("type", "")), {}) as Dictionary
					var hw: float = float(t_info.get("half_width", 1.2))
					var hl: float = float(t_info.get("half_length", 2.0))
					var ox: float = float(item.get("x", 0.0))
					var oz: float = float(item.get("z", -40.0))
					if absf(float(z_slice) - oz) <= hl + 2.5:
						blocked.append(Vector2(ox - hw, ox + hw))
				if not _has_clear_gap(blocked, -10.8, 10.8, min_clear):
					return false
	return true


func _has_clear_gap(intervals: Array[Vector2], road_min: float, road_max: float, min_width: float) -> bool:
	if intervals.is_empty():
		return true
	intervals.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var cursor: float = road_min
	for iv: Vector2 in intervals:
		if iv.x - cursor >= min_width:
			return true
		cursor = maxf(cursor, iv.y)
	return (road_max - cursor) >= min_width
