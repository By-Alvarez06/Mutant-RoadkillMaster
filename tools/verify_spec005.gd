extends SceneTree

## Headless verification harness for SPEC-005 (Visual Remaster, Quality Presets, Audio Loops, Zero-GC).

const MAIN_SCENE_PATH: String = "res://gameplay/greybox_main.tscn"
const TEMP_SAVE_PATH: String = "user://verify_spec005_profile.json"


func _assert(cond: bool, msg: String) -> bool:
	if not cond:
		push_error("ASSERT FAILED: " + msg)
		return false
	return true


func _cleanup_temp_files() -> void:
	for suffix: String in ["", ".bak", ".tmp"]:
		var abs_p: String = ProjectSettings.globalize_path(TEMP_SAVE_PATH + suffix)
		if FileAccess.file_exists(TEMP_SAVE_PATH + suffix):
			DirAccess.remove_absolute(abs_p)


func _init() -> void:
	call_deferred("_run_all_checks")


func _run_all_checks() -> void:
	var all_ok: bool = true
	await process_frame

	var data_mgr: Node = root.get_node("DataManager")
	var pool_mgr: Node = root.get_node("PoolManager")
	var save_mgr: Node = root.get_node("SaveManager")
	var audio_mgr: Node = root.get_node("AudioManager")
	var quality_mgr: Node = root.get_node("GraphicsQualityManager")
	var event_bus: Node = root.get_node("EventBus")
	var input_mgr: Node = root.get_node("InputManager")

	_cleanup_temp_files()
	save_mgr.call("set_save_path", TEMP_SAVE_PATH)
	save_mgr.call("reset_to_defaults", true)

	# CA-01: visual_config.json + shaders + materials + theme
	var vis_cfg: Dictionary = data_mgr.call("get_visual_config") as Dictionary
	var ca01_ok: bool = _assert(not vis_cfg.is_empty(), "visual_config loaded")
	ca01_ok = _assert((vis_cfg.get("vehicle_profiles", {}) as Dictionary).size() == 8, "8 vehicle profiles in visual_config") and ca01_ok
	ca01_ok = _assert((vis_cfg.get("quality_presets", {}) as Dictionary).size() == 3, "3 quality presets in visual_config") and ca01_ok
	var theme_res: Theme = load("res://assets/themes/wasteland_theme.tres") as Theme
	ca01_ok = _assert(theme_res != null, "wasteland_theme.tres loaded") and ca01_ok
	ca01_ok = _assert(load("res://assets/shaders/road_asphalt.gdshader") != null, "road_asphalt shader loaded") and ca01_ok
	print("%s CA-01: visual_config profiles=8, presets=3, theme & shaders OK" % ["PASS" if ca01_ok else "FAIL"])
	all_ok = all_ok and ca01_ok

	var packed: PackedScene = load(MAIN_SCENE_PATH) as PackedScene
	var main: Node = packed.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame

	var car: Node = main.get("car") as Node
	var track_gen: Node = main.get("track_generator") as Node
	var env_ctrl: Node = main.get("env_controller") as Node
	var vfx_pool: Node = main.get("vfx_pool") as Node
	var mut_spawner: Node = main.get("mutant_spawner") as Node
	var obs_spawner: Node = main.get("obstacle_spawner") as Node
	var powerup_mgr: Node = main.get("powerup_manager") as Node
	var debug_hud: CanvasLayer = main.get("debug_hud") as CanvasLayer
	var sun_light: DirectionalLight3D = main.get("sun_light") as DirectionalLight3D

	# CA-02: car01 external GLB (4 animated wheels, fallback hidden) + 7 procedural silhouettes + turret tiers + 3 damage smoke tiers
	var ca02_ok: bool = true
	var vis_builder: Node = car.get("visual_builder") as Node
	var chassis_node: MeshInstance3D = car.get("chassis_mesh") as MeshInstance3D
	var col_shape: CollisionShape3D = car.get("collision_shape") as CollisionShape3D
	for v_id: StringName in data_mgr.call("get_all_vehicle_ids"):
		car.call("apply_vehicle_data", v_id)
		var is_ext: bool = bool(vis_builder.call("has_external_model")) if vis_builder != null else false
		if v_id == &"car01":
			var wh_cnt: int = int(vis_builder.call("get_external_wheel_count")) if vis_builder != null else 0
			var box_sz: Vector3 = (col_shape.shape as BoxShape3D).size if (col_shape != null and col_shape.shape is BoxShape3D) else Vector3.ZERO
			ca02_ok = _assert(is_ext and wh_cnt == 4 and chassis_node != null and not chassis_node.visible, "car01 external GLB active with 4 wheels (ext=%s wh=%d)" % [is_ext, wh_cnt]) and ca02_ok
			ca02_ok = _assert(is_equal_approx(box_sz.x, 2.4) and is_equal_approx(box_sz.z, 5.15), "car01 hitbox preserved (%.2fx%.2f)" % [box_sz.x, box_sz.z]) and ca02_ok
		else:
			var details: Node = vis_builder.get_node_or_null("StyleDetails") if vis_builder != null else null
			var count: int = details.get_child_count() if details != null else 0
			ca02_ok = _assert(not is_ext and count >= 8 and chassis_node != null and chassis_node.visible, "Vehicle %s has >=8 detail meshes (got %d)" % [v_id, count]) and ca02_ok
	car.call("apply_vehicle_data", &"car_prime")
	car.set("current_hp", int(car.get("max_hp")))
	var t0: int = int(car.call("get_damage_smoke_tier"))
	car.set("current_hp", 4) # 4/6 = 66.7% -> tier 1
	var t1: int = int(car.call("get_damage_smoke_tier"))
	car.set("current_hp", 2) # 2/6 = 33.3% -> tier 2
	var t2: int = int(car.call("get_damage_smoke_tier"))
	car.set("current_hp", 1) # critical -> tier 3
	var t3: int = int(car.call("get_damage_smoke_tier"))
	car.call("set_turret_visible", true, Vector3.ZERO, 6)
	ca02_ok = _assert(t0 == 0 and t1 == 1 and t2 == 2 and t3 == 3, "Damage smoke tiers 0->1->2->3 (got %d/%d/%d/%d)" % [t0, t1, t2, t3]) and ca02_ok
	print("%s CA-02: 8 silhouettes built, smoke tiers=%d/%d/%d/%d" % ["PASS" if ca02_ok else "FAIL", t0, t1, t2, t3])
	all_ok = all_ok and ca02_ok

	# CA-03: Biome EnvironmentController smooth transition City <-> Desert
	main.call("start_play", false)
	main.call("set_combat_enabled", false)
	var start_blend: float = float(env_ctrl.call("get_blend_factor"))
	event_bus.emit_signal("biome_changed", &"desert")
	for _i: int in range(30):
		await physics_frame
	var desert_blend: float = float(env_ctrl.call("get_blend_factor"))
	event_bus.emit_signal("biome_changed", &"city")
	for _i: int in range(30):
		await physics_frame
	var back_blend: float = float(env_ctrl.call("get_blend_factor"))
	var ca03_ok: bool = _assert(start_blend < 0.05 and desert_blend > 0.85 and back_blend < 0.25, "Biome blend City->Desert->City (%.2f -> %.2f -> %.2f)" % [start_blend, desert_blend, back_blend])
	print("%s CA-03: Biome interpolation start=%.2f desert=%.2f city=%.2f" % ["PASS" if ca03_ok else "FAIL", start_blend, desert_blend, back_blend])
	all_ok = all_ok and ca03_ok

	# CA-04: Mutant TypeTag hidden by default, shown on Debug toggle, shared MaterialLibrary
	main.call("set_combat_enabled", true)
	main.call("restart_run")
	save_mgr.call("set_setting", "debug_overlay_enabled", false)
	debug_hud.visible = false
	event_bus.emit_signal("debug_overlay_changed", false)
	var m_test: Node = mut_spawner.call("debug_spawn_ahead", &"BigMutant_R_lv2", car, track_gen, obs_spawner) as Node
	var tag_node: Node3D = m_test.get("type_tag") as Node3D if m_test != null else null
	var tag_off: bool = tag_node != null and not tag_node.visible
	main.call("toggle_debug_hud")
	var tag_on: bool = tag_node != null and tag_node.visible
	main.call("toggle_debug_hud")
	var tag_back_off: bool = tag_node != null and not tag_node.visible
	var ca04_ok: bool = _assert(m_test != null and tag_off and tag_on and tag_back_off, "TypeTag follows [F3] debug toggle")
	ca04_ok = _assert(not FileAccess.file_exists("res://ui/game_over_overlay.tscn"), "Obsolete game_over_overlay removed") and ca04_ok
	print("%s CA-04: TypeTag hidden->F3 shown->hidden (%s/%s/%s), obsolete UI removed" % ["PASS" if ca04_ok else "FAIL", tag_off, tag_on, tag_back_off])
	all_ok = all_ok and ca04_ok

	# CA-05: GraphicsQualityManager presets & AudioManager loops
	save_mgr.call("set_setting", "graphics_quality", "low")
	var q_low_ok: bool = quality_mgr.call("get_preset") == &"low" and not sun_light.shadow_enabled
	save_mgr.call("set_setting", "graphics_quality", "high")
	var q_high_ok: bool = quality_mgr.call("get_preset") == &"high" and sun_light.shadow_enabled
	save_mgr.call("set_setting", "graphics_quality", "medium")
	var q_med_ok: bool = quality_mgr.call("get_preset") == &"medium"
	save_mgr.call("set_setting", "music_volume", 0.45)
	save_mgr.call("load_profile")
	var persisted_vol: float = float(save_mgr.call("get_setting", "music_volume", 0.0))
	var aud_margins: Dictionary = audio_mgr.call("get_loop_safety_margins") as Dictionary
	var eng_m: int = int(aud_margins.get("engine", 0))
	var mus_m: int = int(aud_margins.get("music", 0))
	var aud_ok: bool = bool(audio_mgr.call("has_engine_loop")) and bool(audio_mgr.call("has_music_loop")) and int(audio_mgr.call("get_clip_count")) >= 15 and eng_m >= 32 and mus_m >= 32
	var ca05_ok: bool = _assert(q_low_ok and q_high_ok and q_med_ok and is_equal_approx(persisted_vol, 0.45) and aud_ok, "Quality presets & audio loops/margins/persistence OK (margins %d/%d)" % [eng_m, mus_m])
	print("%s CA-05: Quality low/high/med=%s/%s/%s, Clips=%d, EngineLoop=%s, MusicLoop=%s" % [
		"PASS" if ca05_ok else "FAIL",
		q_low_ok,
		q_high_ok,
		q_med_ok,
		int(audio_mgr.call("get_clip_count")),
		bool(audio_mgr.call("has_engine_loop")),
		bool(audio_mgr.call("has_music_loop")),
	])
	all_ok = all_ok and ca05_ok

	# CA-06: Long remastered run with damage smoke + Nitro + Shock + restarts -> runtime_allocations == 0
	main.call("restart_run")
	car.set("current_hp", 1)
	powerup_mgr.call("activate_powerup", &"nitro_box")
	powerup_mgr.call("activate_powerup", &"shock")
	powerup_mgr.call("activate_powerup", &"on_car_weapon")
	var dt: float = 1.0 / 60.0
	for step_idx: int in range(600):
		if int(car.get("cornering_state")) == 1:
			var c: Node = car.call("get_active_corner") as Node
			if c != null:
				var allow_left: bool = bool(c.call("allows_direction", -1))
				input_mgr.emit_signal("swipe_turn_requested", -1 if allow_left else 1)
		car.call("_physics_process", dt)
		main.call("_physics_process", dt)
		if (step_idx % 180) == 179:
			powerup_mgr.call("activate_powerup", &"nitro_box")
			powerup_mgr.call("activate_powerup", &"shock")
	var run_dist: float = float(car.get("distance_meters"))
	var allocs_run: int = int((pool_mgr.call("get_stats") as Dictionary).get("runtime_allocations", -1))
	for _r: int in range(3):
		main.call("restart_run")
	var allocs_final: int = int((pool_mgr.call("get_stats") as Dictionary).get("runtime_allocations", -1))
	var ca06_ok: bool = _assert(run_dist > 300.0 and allocs_run == 0 and allocs_final == 0 and int(vfx_pool.call("get_active_count")) == 0, "Zero-GC with damage smoke & powerups (dist=%.1f, allocs=%d/%d)" % [run_dist, allocs_run, allocs_final])
	print("%s CA-06: Remastered run Zero-GC -> dist=%.1fm, allocs_run=%d, allocs_final=%d" % ["PASS" if ca06_ok else "FAIL", run_dist, allocs_run, allocs_final])
	all_ok = all_ok and ca06_ok

	# CA-07: DebugHUD render telemetry + export_presets.cfg arm64-v8a & PNG icons
	debug_hud.call("_update_telemetry")
	var tele_lbl: Label = debug_hud.get("telemetry_label") as Label
	var tele_ok: bool = tele_lbl != null and tele_lbl.text.contains("Draws:") and tele_lbl.text.contains("Qual:")
	var preset_txt: String = FileAccess.get_file_as_string("res://export_presets.cfg")
	var proj_txt: String = FileAccess.get_file_as_string("res://project.godot")
	var sensors_ok: bool = proj_txt.contains("sensors/enable_gravity=true") and proj_txt.contains("sensors/enable_accelerometer=true")
	var exp_ok: bool = (
		preset_txt.contains("architectures/arm64-v8a=true")
		and preset_txt.contains("architectures/armeabi-v7a=false")
		and preset_txt.contains("package/unique_name=\"com.remaster.mutantroadkill\"")
		and preset_txt.contains("package/name=\"Mutant Roadkill Remastered\"")
		and preset_txt.contains("permissions/vibrate=true")
		and sensors_ok
	)
	var icons_ok: bool = (
		FileAccess.file_exists("res://assets/icons/icon_main_192.png")
		and FileAccess.file_exists("res://assets/icons/icon_adaptive_fg_432.png")
		and FileAccess.file_exists("res://assets/icons/icon_adaptive_bg_432.png")
		and FileAccess.file_exists("res://assets/icons/splash_1080.png")
	)
	var ca07_ok: bool = _assert(tele_ok and exp_ok and icons_ok, "Telemetry (%s), export_presets (%s), icons (%s)" % [tele_ok, exp_ok, icons_ok])
	print("%s CA-07: DebugHUD telemetry=%s, export_presets=%s, icons=%s" % ["PASS" if ca07_ok else "FAIL", tele_ok, exp_ok, icons_ok])
	all_ok = all_ok and ca07_ok

	# CA-08: 25%/25% Touch buttons, configurable opacity & Spanish UI without PC key hints
	var ghud: CanvasLayer = main.get("gameplay_hud") as CanvasLayer
	var pause_ov: CanvasLayer = main.get("pause_overlay") as CanvasLayer
	var res_ov: CanvasLayer = main.get("result_overlay") as CanvasLayer
	var btn_tl: Button = ghud.get("btn_touch_left") as Button
	var btn_tr: Button = ghud.get("btn_touch_right") as Button
	var btn_pause: Button = ghud.get("btn_pause") as Button
	var btn_sb: Button = ghud.get("btn_super_bomb") as Button
	var span_ok: bool = (
		btn_tl != null and btn_tr != null
		and is_equal_approx(btn_tl.anchor_left, 0.0) and is_equal_approx(btn_tl.anchor_right, 0.25)
		and is_equal_approx(btn_tr.anchor_left, 0.75) and is_equal_approx(btn_tr.anchor_right, 1.0)
	)
	save_mgr.call("set_setting", "touch_buttons_opacity", 0.0)
	var op0_ok: bool = btn_tl != null and is_equal_approx(btn_tl.modulate.a, 0.0) and is_equal_approx(btn_tr.modulate.a, 0.0)
	save_mgr.call("set_setting", "touch_buttons_opacity", 0.65)
	var op65_ok: bool = btn_tl != null and is_equal_approx(btn_tl.modulate.a, 0.65) and is_equal_approx(btn_tr.modulate.a, 0.65)
	var no_keys_ok: bool = (
		not btn_pause.text.contains("[")
		and not btn_sb.text.contains("[")
		and not (pause_ov.get_node("SafeRoot/Center/Panel/Margin/VBox/BtnResume") as Button).text.contains("[")
		and not (res_ov.get_node("SafeRoot/Center/Panel/Margin/VBox/ButtonRow/BtnPlayAgain") as Button).text.contains("[")
		and str(ghud.call("_format_perfect_banner", &"scratch_mutant")) == "¡MUTANTE RASPADO!"
	)
	var ca08_ok: bool = _assert(span_ok and op0_ok and op65_ok and no_keys_ok, "25%/25% TouchZones, opacity (0.0/0.65), & Spanish UI without PC keys")
	print("%s CA-08: TouchZones 25%%/25%%=%s, Opacity=%s/%s, SpanishNoKeys=%s" % ["PASS" if ca08_ok else "FAIL", span_ok, op0_ok, op65_ok, no_keys_ok])
	all_ok = all_ok and ca08_ok

	_cleanup_temp_files()
	if all_ok:
		print("SPEC-005 VERIFICATION: ALL CHECKS PASSED")
		quit(0)
	else:
		push_error("SPEC-005 VERIFICATION: SOME CHECKS FAILED")
		quit(1)
