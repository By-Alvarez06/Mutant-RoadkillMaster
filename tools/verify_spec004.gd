extends SceneTree

## Headless verification harness for SPEC-004 (CA-01 .. CA-09: Offline Economy, SaveManager, Missions, Garage, Headstart, Revive, Settings & Responsive UI).

var _completed_missions_events: Array[String] = []
var _revive_opened: bool = false
var _revived_events: int = 0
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
	var save_mgr: Node = root.get_node("SaveManager")
	var mission_mgr: Node = root.get_node("MissionManager")
	var input_mgr: Node = root.get_node("InputManager")
	var audio_mgr: Node = root.get_node("AudioManager")
	var pool_mgr: Node = root.get_node("PoolManager")
	var event_bus: Node = root.get_node("EventBus")

	var test_save_path: String = "user://verify_spec004_profile.json"
	save_mgr.set_save_path(test_save_path)
	save_mgr.reset_to_defaults(true)
	mission_mgr.reload_from_save()

	var car: Node = main.get("car") as Node
	var track_gen: Node = main.get("track_generator") as Node
	var obs_spawner: Node = main.get("obstacle_spawner") as Node
	var mut_spawner: Node = main.get("mutant_spawner") as Node
	var combat_mgr: Node = main.get("combat_manager") as Node
	var powerup_mgr: Node = main.get("powerup_manager") as Node
	var gameplay_hud: CanvasLayer = main.get("gameplay_hud") as CanvasLayer
	var debug_hud: CanvasLayer = main.get("debug_hud") as CanvasLayer
	var main_menu: CanvasLayer = main.get("main_menu") as CanvasLayer
	var garage_menu: CanvasLayer = main.get("garage_menu") as CanvasLayer
	var missions_overlay: CanvasLayer = main.get("missions_overlay") as CanvasLayer
	var settings_menu: CanvasLayer = main.get("settings_menu") as CanvasLayer
	var pause_overlay: CanvasLayer = main.get("pause_overlay") as CanvasLayer
	var revive_overlay: CanvasLayer = main.get("revive_overlay") as CanvasLayer
	var result_overlay: CanvasLayer = main.get("result_overlay") as CanvasLayer

	event_bus.mission_completed.connect(func(_id: StringName, title: String, _sc: int, _st: int) -> void: _completed_missions_events.append(title))
	event_bus.revive_prompt_opened.connect(func(_c: int, _hi: bool, _cd: float) -> void: _revive_opened = true)
	event_bus.player_revived.connect(func(_cnt: int) -> void: _revived_events += 1)
	event_bus.run_ended.connect(func(s: Dictionary) -> void: _run_ended_summary = s)

	# CA-01: economy.json (8 vehicles, 6 trees, 6 items, coin_doubler = 100000) & missions.json >= 24
	var eco_cfg: Dictionary = data_mgr.get_economy_config()
	var mis_cfg: Dictionary = data_mgr.get_missions_config()
	var doubler_cfg: Dictionary = data_mgr.get_item_config(&"coin_doubler")
	var ca01_ok: bool = (
		(eco_cfg.get("vehicles", []) as Array).size() == 8
		and (eco_cfg.get("upgrade_trees", []) as Array).size() == 6
		and (eco_cfg.get("items", []) as Array).size() == 6
		and int(doubler_cfg.get("cost_sc", 0)) == 100000
		and (mis_cfg.get("missions", []) as Array).size() >= 24
	)
	print("%s CA-01: economy(8v/6u/6i, Doubler=%d) & missions(%d)=%s" % [
		"PASS" if ca01_ok else "FAIL", int(doubler_cfg.get("cost_sc", 0)), (mis_cfg.get("missions", []) as Array).size(), str(ca01_ok)
	])
	all_ok = all_ok and ca01_ok

	# CA-02: SaveManager atomic save/reload + corruption recovery via .bak
	save_mgr.add_sc(12500)
	save_mgr.add_stars(10)
	save_mgr.record_run_result(1850.5, 500, 12) # sc=13000, best=1850.5
	save_mgr.save_profile() # creates valid .bak on next save
	save_mgr.add_sc(100) # sc=13100; .bak holds 13000
	var f_bad: FileAccess = FileAccess.open(test_save_path, FileAccess.WRITE)
	f_bad.store_string("{corrupt_json!!!")
	f_bad.close()
	var recovered_ok: bool = save_mgr.load_profile() and int(save_mgr.get_sc()) == 13000 and is_equal_approx(float(save_mgr.get_best_distance()), 1850.5)
	var ca02_ok: bool = recovered_ok and int(save_mgr.get_stars()) == 10
	print("%s CA-02: SaveManager atomic + .bak recovery=%s (SC=%d, Best=%.1f)" % [
		"PASS" if ca02_ok else "FAIL", str(ca02_ok), int(save_mgr.get_sc()), float(save_mgr.get_best_distance())
	])
	all_ok = all_ok and ca02_ok

	# CA-03: Garage vehicle star/SC gates, individual upgrade tree persistence, Coin Doubler 100k purchase & CB-02 duplicate block
	save_mgr.reset_to_defaults(true)
	mission_mgr.reload_from_save()
	var block_no_stars: bool = not save_mgr.buy_vehicle(&"car02") # needs 5 stars + 2000 SC
	save_mgr.add_stars(5)
	save_mgr.add_sc(2500)
	var buy_car02_ok: bool = save_mgr.buy_vehicle(&"car02") and save_mgr.get_equipped_vehicle_id() == &"car02"

	var up_in1: bool = save_mgr.buy_upgrade(&"in_car_weapon") # Lv1->2 (400 SC)
	save_mgr.add_sc(2000)
	var up_in2: bool = save_mgr.buy_upgrade(&"in_car_weapon") # Lv2->3 (1000 SC)
	main.restart_run()
	var tree_levels_ok: bool = (int(powerup_mgr.get_tree_level(&"in_car_weapon")) == 3 and int(powerup_mgr.get_tree_level(&"shock")) == 1)

	save_mgr.add_sc(95000)
	var block_doubler_low: bool = (save_mgr.get_sc() < 100000) and (not save_mgr.buy_item(&"coin_doubler"))
	save_mgr.add_sc(10000)
	var buy_doubler_ok: bool = save_mgr.buy_item(&"coin_doubler") and save_mgr.is_coin_doubler_owned()
	var block_dup_doubler: bool = not save_mgr.buy_item(&"coin_doubler")

	var ca03_ok: bool = block_no_stars and buy_car02_ok and up_in1 and up_in2 and tree_levels_ok and block_doubler_low and buy_doubler_ok and block_dup_doubler
	print("%s CA-03: Garage(car02=%s, trees=3/1:%s, doubler100k=%s, dupBlock=%s)" % [
		"PASS" if ca03_ok else "FAIL", str(buy_car02_ok), str(tree_levels_ok), str(buy_doubler_ok), str(block_dup_doubler)
	])
	all_ok = all_ok and ca03_ok

	# CA-04: MissionManager completes run & cumulative missions via EventBus, awards SC + Stars, and rotates slots
	save_mgr.reset_to_defaults(true)
	mission_mgr.reload_from_save()
	_completed_missions_events.clear()
	var initial_ids: Array[String] = []
	for m_d: Dictionary in mission_mgr.get_active_missions():
		initial_ids.append(str(m_d.get("id", "")))
	main.set_combat_enabled(false)
	main.restart_run()
	# Simulate driving > 500m and killing 5 WanderMutants -> completes Hit the Road & Bumper Cleaner
	for k: int in range(5):
		event_bus.enemy_killed.emit(&"WanderMutant", &"collide", 1, 1.0)
	event_bus.run_distance_updated.emit(550.0, 45.0)
	var after_ids: Array[String] = []
	for m_d: Dictionary in mission_mgr.get_active_missions():
		after_ids.append(str(m_d.get("id", "")))
	var rotated_ok: bool = after_ids.size() == 3 and after_ids != initial_ids
	var ca04_ok: bool = _completed_missions_events.size() >= 2 and int(save_mgr.get_stars()) >= 4 and int(save_mgr.get_sc()) >= 330 and rotated_ok
	print("%s CA-04: Missions completed=%d, stars=%d, sc=%d, rotated=%s" % [
		"PASS" if ca04_ok else "FAIL", _completed_missions_events.size(), int(save_mgr.get_stars()), int(save_mgr.get_sc()), str(rotated_ok)
	])
	all_ok = all_ok and ca04_ok

	# CA-05: Coin Doubler (2x) + Bounty Hunter (3x) = 6x kill coins + Headstart 2414m invulnerable auto-corner run
	save_mgr.reset_to_defaults(true)
	save_mgr.add_sc(105000)
	save_mgr.buy_item(&"coin_doubler")
	save_mgr.buy_item(&"bounty_hunter")
	save_mgr.buy_item(&"headstart")
	main.start_play(true) # Consumes 1 bounty_hunter -> 2x * 3x = 6x
	mut_spawner.spawn_specific_mutant(&"WanderMutant", Vector3(0.0, 0.0, -30.0), 0)
	for _s: int in range(120):
		car._physics_process(dt)
		mut_spawner.step_spawner(dt, car, track_gen, obs_spawner, combat_mgr)
		if int(combat_mgr.run_kills) >= 1:
			break
	var mult_ok: bool = (int(combat_mgr.kill_coin_multiplier) == 6 and int(combat_mgr.run_coins) == 6)

	var hs_ok: bool = powerup_mgr.activate_headstart(false)
	for _s: int in range(900):
		car._physics_process(dt)
		main._physics_process(dt)
		if float(car.distance_meters) >= 2450.0 and not bool(car.is_headstart_active):
			break
	var ca05_ok: bool = mult_ok and hs_ok and float(car.distance_meters) >= 2400.0 and not bool(car.is_crashed)
	print("%s CA-05: 6xMult=%s (coins=%d), Headstart dist=%.1f m, safe=%s (reason=%s hsActive=%s)" % [
		"PASS" if ca05_ok else "FAIL", str(mult_ok), int(combat_mgr.run_coins), float(car.distance_meters), str(not bool(car.is_crashed)), str(combat_mgr._crash_reason), str(car.is_headstart_active)
	])
	all_ok = all_ok and ca05_ok

	# CA-06: Revive (9s prompt -> perform_revive restores HP & continues -> decline_revive banks SC & shows ResultOverlay)
	save_mgr.reset_to_defaults(true)
	save_mgr.add_sc(500)
	main.set_combat_enabled(false)
	main.start_play(false)
	combat_mgr.add_bonus_coins(120)
	_revive_opened = false
	_revived_events = 0
	car.apply_damage(99, &"ByObstacle", true)
	for _s: int in range(60):
		combat_mgr.step_combat(dt)
		if _revive_opened:
			break
	await process_frame
	var prompt_vis_ok: bool = _revive_opened and bool(revive_overlay.visible) and not bool(result_overlay.visible)
	revive_overlay._on_revive_pressed()
	await process_frame
	var revived_ok: bool = _revived_events == 1 and not bool(car.is_crashed) and int(car.current_hp) == int(car.max_hp) and int(combat_mgr.run_coins) == 120

	# Second crash -> skip revive -> ResultOverlay opens & banks 120 SC
	_revive_opened = false
	_run_ended_summary.clear()
	car.apply_damage(99, &"ByObstacle", true)
	for _s: int in range(60):
		combat_mgr.step_combat(dt)
		if _revive_opened:
			break
	revive_overlay._on_skip_pressed()
	await process_frame
	var results_ok: bool = bool(result_overlay.visible) and int(save_mgr.get_sc()) >= 520 # 500 - 100 revive + 120 earned
	var ca06_ok: bool = prompt_vis_ok and revived_ok and results_ok
	print("%s CA-06: RevivePrompt=%s, RevivedHP=%s, ResultBanked=%s (SC=%d)" % [
		"PASS" if ca06_ok else "FAIL", str(prompt_vis_ok), str(revived_ok), str(results_ok), int(save_mgr.get_sc())
	])
	all_ok = all_ok and ca06_ok

	# CA-07: SettingsMenu updates InputManager & AudioManager and survives SaveManager reload
	save_mgr.reset_to_defaults(true)
	save_mgr.set_setting("control_mode", 1)
	save_mgr.set_setting("tilt_sensitivity", 1.75)
	save_mgr.set_setting("tilt_invert", true)
	save_mgr.set_setting("sfx_volume", 0.5)
	save_mgr.set_setting("sfx_muted", true)
	var applied_ok: bool = (
		int(input_mgr.get_control_mode()) == 1
		and is_equal_approx(float(input_mgr.get_tilt_sensitivity()), 1.75)
		and bool(input_mgr.get_tilt_invert())
		and is_equal_approx(float(audio_mgr.master_volume), 0.5)
		and bool(audio_mgr.muted)
	)
	save_mgr.load_profile()
	var persisted_ok: bool = is_equal_approx(float(input_mgr.get_tilt_sensitivity()), 1.75) and bool(audio_mgr.muted)
	var ca07_ok: bool = applied_ok and persisted_ok
	print("%s CA-07: Settings applied & persisted=%s" % ["PASS" if ca07_ok else "FAIL", str(ca07_ok)])
	all_ok = all_ok and ca07_ok

	# CA-08: Complete UI Screen Flow & DebugHUD [F3] toggle
	main.enter_menu()
	var menu_vis_ok: bool = bool(main_menu.visible) and not bool(gameplay_hud.visible)
	main.open_garage(0)
	var gar_vis_ok: bool = bool(garage_menu.visible) and not bool(main_menu.visible)
	garage_menu.back_pressed.emit()
	main.open_missions()
	var mis_vis_ok: bool = bool(missions_overlay.visible)
	missions_overlay.btn_close.pressed.emit()
	main.open_settings()
	var set_vis_ok: bool = bool(settings_menu.visible)
	settings_menu.btn_close.pressed.emit()
	main.start_play(false)
	var play_vis_ok: bool = bool(gameplay_hud.visible) and not bool(main_menu.visible) and not bool(debug_hud.visible)
	main.toggle_debug_hud()
	var f3_on: bool = bool(debug_hud.visible)
	main.toggle_debug_hud()
	var f3_off: bool = not bool(debug_hud.visible)
	main.set_paused(true)
	var pause_on: bool = bool(pause_overlay.visible) and bool(paused)
	main.set_paused(false)
	var pause_off: bool = not bool(pause_overlay.visible) and not bool(paused)
	var ca08_ok: bool = menu_vis_ok and gar_vis_ok and mis_vis_ok and set_vis_ok and play_vis_ok and f3_on and f3_off and pause_on and pause_off
	print("%s CA-08: UI flow (Menu=%s Gar=%s Play=%s F3=%s/%s Pause=%s/%s)" % [
		"PASS" if ca08_ok else "FAIL", str(menu_vis_ok), str(gar_vis_ok), str(play_vis_ok), str(f3_on), str(f3_off), str(pause_on), str(pause_off)
	])
	all_ok = all_ok and ca08_ok

	# CA-09: 5 Menu <-> Play transitions + active pools -> runtime_allocations == 0
	for _i: int in range(5):
		main.enter_menu()
		await physics_frame
		main.start_play(false)
		await physics_frame
	var allocs_final: int = int(pool_mgr.get_stats().get("runtime_allocations", -1))
	var ca09_ok: bool = (allocs_final == 0)
	print("%s CA-09: Menu<->Play x5 runtime_allocations=%d" % ["PASS" if ca09_ok else "FAIL", allocs_final])
	all_ok = all_ok and ca09_ok

	# Cleanup temp save files
	for suf: String in ["", ".bak", ".tmp"]:
		var abs_p: String = ProjectSettings.globalize_path(test_save_path + suf)
		if FileAccess.file_exists(test_save_path + suf):
			DirAccess.remove_absolute(abs_p)

	main.queue_free()
	await process_frame

	if all_ok:
		print("SPEC-004 VERIFICATION: ALL CHECKS PASSED")
		quit(0)
	else:
		print("SPEC-004 VERIFICATION: SOME CHECKS FAILED")
		quit(1)
