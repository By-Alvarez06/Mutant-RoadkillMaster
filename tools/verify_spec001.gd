extends SceneTree

## Headless verification harness for SPEC-001 acceptance criteria (CA-01 .. CA-08).
## Uses dynamic scene loading inside _run_all_checks() so project Autoloads are active first.

var _turns_executed: int = 0
var _perfect_drifts: int = 0
var _origin_shifts: int = 0
var _crashed_reasons: Array[StringName] = []
var _visited_desert: bool = false
var _scrape_events: int = 0
var _speed_grades_seen: Array[int] = []


func _init() -> void:
	call_deferred("_run_all_checks")


func _run_all_checks() -> void:
	var all_ok: bool = true

	# CA-01: Load main scene cleanly
	var scene: PackedScene = load("res://gameplay/greybox_main.tscn") as PackedScene
	if scene == null:
		print("FAIL CA-01: Could not load greybox_main.tscn")
		quit(1)
		return

	var main: Node = scene.instantiate()
	if main == null:
		print("FAIL CA-01: Could not instantiate greybox_main.tscn")
		quit(1)
		return

	root.add_child(main)
	await process_frame
	await physics_frame

	if main.has_method("set_combat_enabled"):
		main.set_combat_enabled(false)

	var data_mgr: Node = root.get_node("DataManager")
	var input_mgr: Node = root.get_node("InputManager")
	var pool_mgr: Node = root.get_node("PoolManager")
	var event_bus: Node = root.get_node("EventBus")
	var car: Node = main.get("car") as Node
	var car_camera: Node = main.get("car_camera") as Node
	var track_gen: Node = main.get("track_generator") as Node

	event_bus.corner_turn_executed.connect(func(_dir: int, _perf: bool) -> void: _turns_executed += 1)
	event_bus.perfect_action_triggered.connect(func(aid: StringName) -> void:
		if aid == &"drift":
			_perfect_drifts += 1
	)
	event_bus.origin_shifted.connect(func(_d: Vector3, total: int) -> void: _origin_shifts = total)
	event_bus.player_crashed.connect(func(r: StringName) -> void: _crashed_reasons.append(r))
	event_bus.biome_changed.connect(func(b: StringName) -> void:
		if b == &"desert":
			_visited_desert = true
	)
	event_bus.guardrail_scraped.connect(func(_s: int) -> void: _scrape_events += 1)
	event_bus.speed_grade_changed.connect(func(idx: int, _mn: float, _mx: float) -> void:
		if not _speed_grades_seen.has(idx):
			_speed_grades_seen.append(idx)
	)

	print("PASS CA-01: greybox_main.tscn loaded and initialized")

	# CA-02: Verify all 8 vehicles from vehicles.json
	var v_ids: Array[StringName] = data_mgr.get_all_vehicle_ids()
	var ca02_ok: bool = (v_ids.size() == 8)
	for v_id: StringName in v_ids:
		car.apply_vehicle_data(v_id)
		if car.vehicle_id != v_id:
			ca02_ok = false
	main.restart_run()
	print("%s CA-02: 8 vehicles loaded & applied (%d)" % ["PASS" if ca02_ok else "FAIL", v_ids.size()])
	all_ok = all_ok and ca02_ok

	# CA-03: Input modes & swipe/tilt calibration API
	input_mgr.set_control_mode(0) # TILT
	input_mgr.calibrate_tilt()
	input_mgr.set_control_mode(1) # TOUCH
	input_mgr.set_touch_steer(true, false)
	await physics_frame
	var touch_axis: float = input_mgr.get_steer_axis()
	input_mgr.set_touch_steer(false, false)
	input_mgr.set_control_mode(2) # KEYBOARD
	var ca03_ok: bool = touch_axis < 0.0
	print("%s CA-03: InputManager modes, calibration & touch steer (axis=%.3f)" % ["PASS" if ca03_ok else "FAIL", touch_axis])
	all_ok = all_ok and ca03_ok

	# CB-02: Swipe on straight road should do nothing
	var prev_state: int = int(car.cornering_state)
	input_mgr.inject_swipe(-1)
	var cb02_ok: bool = (int(car.cornering_state) == prev_state)
	print("%s CB-02: Straight-road swipe ignored" % ["PASS" if cb02_ok else "FAIL"])
	all_ok = all_ok and cb02_ok

	# CA-04, CA-05, CA-06, CA-07: Simulate > 2,600 m across City -> Desert with perfect turns & floating origin shifts
	var dt: float = 1.0 / 60.0
	var cb01_tested: bool = false
	var headings_visited: Dictionary = {0: true}
	var max_steps: int = 8000
	for _step: int in range(max_steps):
		var corner: Node = car.get_active_corner()
		var dist_c: float = float(car.get_distance_to_active_corner())

		# State 1 == IN_LIVE_CORNER_ZONE
		if int(car.cornering_state) == 1 and corner != null:
			var mask: int = int(corner.allowed_turn_mask)
			# Test CB-01 once: wrong swipe on L (1) or R (2) corner must be ignored
			if not cb01_tested and mask != 3:
				var wrong_dir: int = 1 if mask == 1 else -1
				input_mgr.inject_swipe(wrong_dir)
				cb01_tested = (int(car.cornering_state) == 1)

			# Execute valid swipe inside perfect [20, 40]m window
			if dist_c <= 35.0 and dist_c >= 22.0:
				var valid_dir: int = -1 if (mask & 1) != 0 else 1
				if mask == 3 and (_turns_executed % 2 == 1):
					valid_dir = 1
				input_mgr.inject_swipe(valid_dir)

		car._physics_process(dt)
		car_camera._physics_process(dt)
		main._physics_process(dt)
		headings_visited[int(car.heading_idx)] = true

		if float(car.distance_meters) >= 2600.0 and _visited_desert and _turns_executed >= 3 and _origin_shifts >= 2:
			break

	var stats: Dictionary = pool_mgr.get_stats()
	var runtime_allocs: int = int(stats.get("runtime_allocations", -1))

	var ca04_ok: bool = _turns_executed >= 3 and _perfect_drifts >= 1 and cb01_tested
	var ca05_ok: bool = _visited_desert
	var ca06_ok: bool = float(car.distance_meters) >= 2000.0 and _origin_shifts >= 2 and runtime_allocs == 0
	var ca07_ok: bool = car_camera.global_position.is_finite() and not bool(car.is_crashed)

	print("%s CA-04: 90-deg turns=%d, perfect_drifts=%d, cb01_wrong_swipe_ignored=%s" % ["PASS" if ca04_ok else "FAIL", _turns_executed, _perfect_drifts, str(cb01_tested)])
	print("%s CA-05: Biome transition City -> Desert verified=%s (dist=%.1fm)" % ["PASS" if ca05_ok else "FAIL", str(_visited_desert), float(car.distance_meters)])
	print("%s CA-06: Long run dist=%.1fm, origin_shifts=%d, runtime_allocations=%d" % ["PASS" if ca06_ok else "FAIL", float(car.distance_meters), _origin_shifts, runtime_allocs])
	print("%s CA-07: Camera finite across headings=%s, speed_grades=%s" % ["PASS" if ca07_ok else "FAIL", str(headings_visited.keys()), str(_speed_grades_seen)])
	all_ok = all_ok and ca04_ok and ca05_ok and ca06_ok and ca07_ok

	# CB-04: Miss a corner on purpose -> verify player_crashed(&"ByCorner")
	main.restart_run()
	_crashed_reasons.clear()
	for _s: int in range(2500):
		car._physics_process(dt)
		main._physics_process(dt)
		if bool(car.is_crashed):
			break
	var cb04_ok: bool = bool(car.is_crashed) and _crashed_reasons.has(&"ByCorner")
	print("%s CB-04: Missed corner triggered ByCorner crash (%s)" % ["PASS" if cb04_ok else "FAIL", str(_crashed_reasons)])
	all_ok = all_ok and cb04_ok

	# CA-08: 5 consecutive restarts preserve runtime_allocations == 0 and bounded active chunks
	for _r: int in range(5):
		main.restart_run()
		await physics_frame
	var post_stats: Dictionary = pool_mgr.get_stats()
	var post_allocs: int = int(post_stats.get("runtime_allocations", -1))
	var active_chunks: int = int(track_gen.get_active_chunk_count())
	var ca08_ok: bool = (post_allocs == 0 and active_chunks <= 10 and float(car.distance_meters) < 5.0 and not bool(car.is_crashed))
	print("%s CA-08: 5 restarts -> runtime_allocations=%d, active_chunks=%d" % ["PASS" if ca08_ok else "FAIL", post_allocs, active_chunks])
	all_ok = all_ok and ca08_ok

	main.queue_free()
	await process_frame

	if all_ok:
		print("SPEC-001 VERIFICATION: ALL CHECKS PASSED")
		quit(0)
	else:
		print("SPEC-001 VERIFICATION: SOME CHECKS FAILED")
		quit(1)
