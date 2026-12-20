class_name CombatManager
extends Node

## Coordinates combat events, obstacle scrapes, centrifugal corner ejections, combo window, and Game Over flow.

enum RockPhase {
	IDLE = 0,
	PULLING = 1,
	RECOVERING = 2,
	RESTING = 3,
}

var run_kills: int = 0
var run_coins: int = 0
var run_energy: float = 0.0
var combo_count: int = 0
var combo_timer: float = 0.0
var max_combo: int = 0
var best_distance_meters: float = 0.0
var kill_coin_multiplier: int = 1
var revives_used: int = 0
var revive_enabled: bool = true
var revive_prompt_active: bool = false
var bounty_hunter_active: bool = false
var last_run_is_new_best: bool = false

var _car: CarController = null
var _camera: CarCamera = null
var _vfx_pool: Node = null
var _hitstop_timer: float = 0.0
var _hitstop_duration: float = 0.035
var _hitstop_scale: float = 0.15
var _combo_window_sec: float = 2.0
var _tip_recovery_deg_per_sec: float = 45.0
var _debug_damage_amount: float = 25.0
var _perfect_rewards: Dictionary = {}
var _game_over_pending: bool = false
var _game_over_delay_timer: float = 0.0
var _crash_reason: StringName = &""
var _revive_countdown_sec: float = 9.0
var _revive_max_per_run: int = 3
var _revive_sc_costs: Array = [100, 250, 1000]
var _revive_clear_radius: float = 60.0
var _revive_invuln_sec: float = 2.5

var _rock_phase: RockPhase = RockPhase.IDLE
var _rock_active_side: int = 0
var _rock_last_side: int = 0
var _rock_timer: float = 0.0
var _rock_duration: float = 1.0
var _rock_peak_deg: float = 0.0
var _rock_pause_duration: float = 0.95
var _rock_stage_left: int = 0
var _rock_stage_right: int = 0

var _rock_angle_per_drag: float = 19.0
var _rock_base_pull_sec: float = 1.0
var _rock_pull_step_sec: float = 0.25
var _rock_max_pull_sec: float = 2.2
var _rock_base_pause_sec: float = 0.95
var _rock_pause_decay_sec: float = 0.10
var _rock_min_pause_sec: float = 0.45
var _rock_both_sides_pause_scale: float = 0.72
var _rock_recover_deg_per_sec: float = 100.0
var _rock_extra_jumper_mult: float = 0.55


func initialize(car: CarController, camera: CarCamera, vfx: Node = null) -> void:
	_car = car
	_camera = camera
	_vfx_pool = vfx
	_load_config()

	if not EventBus.corner_turn_executed.is_connected(_on_corner_turn_executed):
		EventBus.corner_turn_executed.connect(_on_corner_turn_executed)
	if not EventBus.perfect_action_triggered.is_connected(_on_perfect_action_triggered):
		EventBus.perfect_action_triggered.connect(_on_perfect_action_triggered)
	if not EventBus.player_crashed.is_connected(_on_player_crashed):
		EventBus.player_crashed.connect(_on_player_crashed)


func reset_run(bounty_active: bool = false) -> void:
	run_kills = 0
	run_coins = 0
	run_energy = 0.0
	combo_count = 0
	combo_timer = 0.0
	max_combo = 0
	revives_used = 0
	revive_prompt_active = false
	bounty_hunter_active = bounty_active
	last_run_is_new_best = false
	var doubler_mult: int = 2 if SaveManager.is_coin_doubler_owned() else 1
	var bounty_mult: int = 3 if bounty_active else 1
	kill_coin_multiplier = doubler_mult * bounty_mult
	best_distance_meters = SaveManager.get_best_distance()
	_game_over_pending = false
	_game_over_delay_timer = 0.0
	_crash_reason = &""
	_hitstop_timer = 0.0
	_rock_phase = RockPhase.IDLE
	_rock_active_side = 0
	_rock_last_side = 0
	_rock_timer = 0.0
	_rock_duration = _rock_base_pull_sec
	_rock_peak_deg = 0.0
	_rock_pause_duration = _rock_base_pause_sec
	_rock_stage_left = 0
	_rock_stage_right = 0
	EventBus.combo_updated.emit(0, 0.0)


func step_combat(delta: float) -> void:
	if _car == null:
		return

	if combo_count > 0:
		combo_timer = maxf(0.0, combo_timer - delta)
		if combo_timer <= 0.0:
			combo_count = 0
		EventBus.combo_updated.emit(combo_count, combo_timer)

	# Pulsed, progressive, alternating lateral rocking when Jumpers are clinging.
	if not _car.is_crashed:
		_step_jumper_rocking(delta)

	if _game_over_pending:
		_game_over_delay_timer -= delta
		if _game_over_delay_timer <= 0.0:
			_game_over_pending = false
			if can_offer_revive():
				revive_prompt_active = true
				var has_item: bool = SaveManager.get_item_count(&"revive") > 0
				EventBus.revive_prompt_opened.emit(get_next_revive_cost(), has_item, _revive_countdown_sec)
			else:
				_emit_run_ended()


func trigger_hitstop(duration_sec: float = -1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_hitstop_timer = duration_sec if duration_sec > 0.0 else _hitstop_duration


func get_effective_delta(raw_delta: float) -> float:
	if _hitstop_timer > 0.0:
		_hitstop_timer = maxf(0.0, _hitstop_timer - raw_delta)
		return raw_delta * _hitstop_scale
	return raw_delta


func add_bonus_coins(amount: int) -> void:
	if amount > 0:
		run_coins += amount


func handle_obstacle_frontal_hit(obs: Obstacle, _dx: float) -> void:
	if _car == null:
		return
	var took_dmg: bool = _car.apply_damage(1, &"ByObstacle", false)
	if took_dmg:
		if _camera != null:
			_camera.add_trauma(0.65)
		trigger_hitstop()
		if _vfx_pool != null and _vfx_pool.has_method("spawn_burst") and obs != null:
			_vfx_pool.spawn_burst(&"impact_spark", obs.global_position + Vector3(0.0, 1.0, 0.0), 0.7, 3.0, Color(1.0, 0.55, 0.15, 1.0), 0.25)


func handle_obstacle_boost_smash(obs: Obstacle) -> void:
	if _camera != null:
		_camera.add_trauma(0.32)
	if _vfx_pool != null and _vfx_pool.has_method("spawn_burst") and obs != null:
		_vfx_pool.spawn_burst(&"boost_smash", obs.global_position + Vector3(0.0, 1.0, 0.0), 1.0, 4.2, Color(1.0, 0.45, 0.10, 1.0), 0.30)


## Exclusive obstacle side-scrape rule: guardrail scraping does NOT eject mutants.
func handle_obstacle_scrape(side: int, _obs: Obstacle) -> void:
	if _car == null or _car.is_crashed:
		return
	var attached: Array[Node3D] = _car.get_attached_on_side(side)
	if attached.is_empty():
		return

	var fwd: Vector3 = _car.get_forward_vector()
	var right: Vector3 = _car.get_right_vector()
	var any_break: bool = false
	var ejected_count: int = 0

	for node: Node3D in attached:
		if node is Mutant:
			var m: Mutant = node as Mutant
			var is_break: bool = (m.state == Mutant.MutantState.ATTACK_WINDUP)
			if is_break:
				any_break = true
			var vel: Vector3 = fwd * (_car.current_speed * 0.4 + 6.0) + right * (float(side) * 18.0) + Vector3(0.0, 10.0, 0.0)
			m.kill_and_throw(&"obstacle", vel, self, is_break, _car)
			ejected_count += 1

	if ejected_count > 0 and not any_break:
		EventBus.perfect_action_triggered.emit(&"scratch_mutant")


func handle_bomber_explosion(bomber: Mutant) -> void:
	if _car == null or bomber == null:
		return
	var is_lethal: bool = bomber.damage >= 999.0
	var dmg: int = int(bomber.damage) if is_lethal else maxi(1, int(bomber.damage))
	_car.apply_damage(dmg, &"ByExplosion", is_lethal)
	if _vfx_pool != null and _vfx_pool.has_method("spawn_burst"):
		_vfx_pool.spawn_burst(&"explosion_burst", bomber.global_position + Vector3(0.0, 1.0, 0.0), 1.2, 5.5 if is_lethal else 4.0, Color(1.0, 0.35, 0.05, 1.0), 0.35)
	trigger_hitstop(0.05)
	if _camera != null:
		_camera.add_trauma(0.95 if is_lethal else 0.75)


func on_mutant_killed(m: Mutant, hurt_type: StringName, is_break_attack: bool) -> void:
	if m == null:
		return
	run_kills += 1
	var coin_gain: int = m.coin_reward * kill_coin_multiplier
	run_coins += coin_gain
	run_energy += m.energy_reward

	combo_count += 1
	combo_timer = _combo_window_sec
	max_combo = maxi(max_combo, combo_count)
	EventBus.combo_updated.emit(combo_count, combo_timer)

	if is_break_attack:
		EventBus.perfect_action_triggered.emit(&"break_attack")

	EventBus.enemy_killed.emit(m.mutant_id, hurt_type, coin_gain, m.energy_reward)


## Temporary debug helper [K]: damages first attached mutant to validate HP bars and _R regeneration.
func debug_damage_first_attached() -> void:
	if _car == null:
		return
	var attached: Array[Node3D] = _car.get_all_attached()
	for node: Node3D in attached:
		if node is Mutant:
			(node as Mutant).take_damage(_debug_damage_amount, &"shoot", _car, self)
			return


func _on_corner_turn_executed(direction: int, _is_perfect: bool) -> void:
	if _car == null or _car.is_crashed:
		return
	# Centrifugal ejection: turning left (-1) flings mutants clinging on right (+1), and vice-versa.
	var ejected_side: int = -direction
	var attached: Array[Node3D] = _car.get_attached_on_side(ejected_side)
	if attached.is_empty():
		return

	var fwd: Vector3 = _car.get_forward_vector()
	var right: Vector3 = _car.get_right_vector()
	for node: Node3D in attached:
		if node is Mutant:
			var m: Mutant = node as Mutant
			var is_break: bool = (m.state == Mutant.MutantState.ATTACK_WINDUP)
			var vel: Vector3 = fwd * (_car.current_speed * 0.55 + 12.0) + right * (float(ejected_side) * 20.0) + Vector3(0.0, 12.0, 0.0)
			m.kill_and_throw(&"thrown_out", vel, self, is_break, _car)


func _on_perfect_action_triggered(action_id: StringName) -> void:
	var reward: int = int(_perfect_rewards.get(String(action_id), 0))
	run_coins += reward


func _on_player_crashed(reason: StringName) -> void:
	if _game_over_pending:
		return
	_crash_reason = reason
	_game_over_pending = true
	_game_over_delay_timer = 0.6


func can_offer_revive() -> bool:
	if not revive_enabled or revives_used >= _revive_max_per_run:
		return false
	if SaveManager.get_item_count(&"revive") > 0:
		return true
	return SaveManager.get_sc() >= get_next_revive_cost()


func get_next_revive_cost() -> int:
	if _revive_sc_costs.is_empty():
		return 100
	var idx: int = clampi(revives_used, 0, _revive_sc_costs.size() - 1)
	return int(_revive_sc_costs[idx])


func perform_revive(mut_spawner: MutantSpawner, obs_spawner: ObstacleSpawner) -> bool:
	if _car == null or not revive_prompt_active:
		return false

	if SaveManager.get_item_count(&"revive") > 0:
		SaveManager.consume_item(&"revive", 1)
	else:
		var cost: int = get_next_revive_cost()
		if not SaveManager.spend_sc(cost):
			return false

	revive_prompt_active = false
	revives_used += 1
	_game_over_pending = false
	_crash_reason = &""

	var origin: Vector3 = _car.global_position
	var rad_sq: float = _revive_clear_radius * _revive_clear_radius
	if mut_spawner != null:
		var list: Array[Mutant] = mut_spawner.get_active_mutants().duplicate()
		for m: Mutant in list:
			if m != null and not m.is_in_pool() and m.state != Mutant.MutantState.DEAD:
				if m.attached_slot >= 0 or m.global_position.distance_squared_to(origin) <= rad_sq:
					m.take_damage(9999.0, &"bomb", _car, self)
	if obs_spawner != null:
		obs_spawner.launch_obstacles_in_radius(origin, _revive_clear_radius, _car.get_forward_vector(), _car.get_right_vector())

	_car.revive_car(_revive_invuln_sec)
	if _vfx_pool != null and _vfx_pool.has_method("spawn_burst"):
		_vfx_pool.spawn_burst(&"revive_pulse", _car.global_position + Vector3(0.0, 1.0, 0.0), 1.5, 9.0, Color(0.25, 1.0, 0.65, 0.9), 0.45)

	EventBus.player_revived.emit(revives_used)
	return true


func decline_revive() -> void:
	if not revive_prompt_active:
		return
	revive_prompt_active = false
	_emit_run_ended()


func _emit_run_ended() -> void:
	var dist_m: float = _car.distance_meters if _car != null else 0.0
	last_run_is_new_best = SaveManager.record_run_result(dist_m, run_coins, run_kills)
	best_distance_meters = SaveManager.get_best_distance()
	var summary: Dictionary = {
		"reason": _crash_reason,
		"headline": _get_death_headline(_crash_reason),
		"distance_meters": dist_m,
		"distance_miles": dist_m / 1609.34,
		"best_distance_meters": best_distance_meters,
		"is_new_best": last_run_is_new_best,
		"kills": run_kills,
		"max_combo": max_combo,
		"coins": run_coins,
		"coin_multiplier": kill_coin_multiplier,
		"energy": run_energy,
		"total_sc": SaveManager.get_sc(),
		"total_stars": SaveManager.get_stars(),
		"completed_missions": MissionManager.get_run_completed_missions(),
	}
	EventBus.run_ended.emit(summary)


func _get_death_headline(reason: StringName) -> String:
	match reason:
		&"ByJumper":
			return "Flipped over!"
		&"ByClaw":
			return "The Claw strikes!"
		&"ByExplosion":
			return "Bombers explode on impact!"
		&"ByObstacle":
			return "Car needs more armor!"
		&"ByCorner":
			return "Missed the turn!"
		_:
			return "Wrecked!"


func _get_hanging_jumpers_on_side(side: int) -> Array[Mutant]:
	var result: Array[Mutant] = []
	var attached: Array[Node3D] = _car.get_attached_on_side(side)
	for node: Node3D in attached:
		if node is Mutant:
			var m: Mutant = node as Mutant
			if m.archetype == &"jumper" and (m.state == Mutant.MutantState.HANG or m.state == Mutant.MutantState.ATTACK_WINDUP):
				result.append(m)
	return result


func _start_next_rock_pull(left_jumpers: Array[Mutant], right_jumpers: Array[Mutant]) -> void:
	var has_left: bool = not left_jumpers.is_empty()
	var has_right: bool = not right_jumpers.is_empty()
	if not has_left and not has_right:
		_rock_phase = RockPhase.IDLE
		_rock_active_side = 0
		return

	var next_side: int = 0
	if has_left and has_right:
		next_side = -_rock_last_side if _rock_last_side != 0 else -1
	elif has_left:
		next_side = -1
	else:
		next_side = 1

	var side_list: Array[Mutant] = left_jumpers if next_side < 0 else right_jumpers
	var stage: int = _rock_stage_left if next_side < 0 else _rock_stage_right

	var max_mult: float = 1.5
	for m: Mutant in side_list:
		max_mult = maxf(max_mult, m.get_drag_multiplier_for_stage(stage))

	var count_factor: float = 1.0 + _rock_extra_jumper_mult * float(maxi(0, side_list.size() - 1))
	_rock_active_side = next_side
	_rock_peak_deg = max_mult * count_factor * _rock_angle_per_drag
	_rock_duration = minf(_rock_max_pull_sec, _rock_base_pull_sec + float(stage) * _rock_pull_step_sec)
	_rock_timer = 0.0
	_rock_phase = RockPhase.PULLING


func _step_jumper_rocking(delta: float) -> void:
	var left_jumpers: Array[Mutant] = _get_hanging_jumpers_on_side(-1)
	var right_jumpers: Array[Mutant] = _get_hanging_jumpers_on_side(1)

	if left_jumpers.is_empty():
		_rock_stage_left = 0
	if right_jumpers.is_empty():
		_rock_stage_right = 0

	if _car.cornering_state == CarController.CorneringState.AUTO_CORNERING:
		_car.recover_tip_roll(_rock_recover_deg_per_sec, delta)
		if _rock_phase == RockPhase.PULLING:
			_rock_phase = RockPhase.RECOVERING
			_rock_timer = 0.0
			_rock_pause_duration = _rock_min_pause_sec
		return

	if left_jumpers.is_empty() and right_jumpers.is_empty():
		_rock_phase = RockPhase.IDLE
		_rock_active_side = 0
		_rock_last_side = 0
		_car.recover_tip_roll(_tip_recovery_deg_per_sec, delta)
		return

	match _rock_phase:
		RockPhase.IDLE:
			_start_next_rock_pull(left_jumpers, right_jumpers)
		RockPhase.PULLING:
			var active_list: Array[Mutant] = left_jumpers if _rock_active_side < 0 else right_jumpers
			if active_list.is_empty():
				_rock_phase = RockPhase.RECOVERING
				_rock_timer = 0.0
				_rock_pause_duration = _rock_min_pause_sec
				return

			_rock_timer += delta
			var u: float = clampf(_rock_timer / maxf(0.1, _rock_duration), 0.0, 1.0)
			if u < 0.62:
				var ease_val: float = 1.0 - pow(1.0 - (u / 0.62), 3.0)
				_car.set_tip_roll_deg(float(_rock_active_side) * (_rock_peak_deg * ease_val))
			else:
				if _rock_peak_deg >= 75.0:
					_car.set_tip_roll_deg(float(_rock_active_side) * _rock_peak_deg)
				else:
					var tremor: float = sin(_rock_timer * 26.0) * 1.4
					_car.set_tip_roll_deg(float(_rock_active_side) * maxf(0.0, _rock_peak_deg + tremor))

			if _car.is_crashed:
				return

			if _rock_timer >= _rock_duration:
				var finished_stage: int = 0
				if _rock_active_side < 0:
					_rock_stage_left += 1
					finished_stage = _rock_stage_left
				else:
					_rock_stage_right += 1
					finished_stage = _rock_stage_right
				_rock_last_side = _rock_active_side
				_rock_pause_duration = maxf(_rock_min_pause_sec, _rock_base_pause_sec - float(finished_stage - 1) * _rock_pause_decay_sec)
				if not left_jumpers.is_empty() and not right_jumpers.is_empty():
					_rock_pause_duration = maxf(0.3, _rock_pause_duration * _rock_both_sides_pause_scale)
				_rock_phase = RockPhase.RECOVERING
				_rock_timer = 0.0
		RockPhase.RECOVERING:
			_car.recover_tip_roll(_rock_recover_deg_per_sec, delta)
			if absf(_car.mutant_tip_roll_deg) <= 0.25:
				_car.mutant_tip_roll_deg = 0.0
				if _camera != null:
					_camera.add_trauma(0.1)
				_rock_phase = RockPhase.RESTING
				_rock_timer = 0.0
		RockPhase.RESTING:
			_car.mutant_tip_roll_deg = 0.0
			_rock_timer += delta
			if _rock_timer >= _rock_pause_duration:
				_start_next_rock_pull(left_jumpers, right_jumpers)


func _load_config() -> void:
	if not DataManager.is_loaded():
		return
	var cfg: Dictionary = DataManager.get_mutants_config()
	var s: Dictionary = cfg.get("settings", {}) as Dictionary
	_combo_window_sec = float(s.get("combo_window_sec", _combo_window_sec))
	_tip_recovery_deg_per_sec = float(s.get("tip_recovery_deg_per_sec", _tip_recovery_deg_per_sec))
	_debug_damage_amount = float(s.get("debug_damage_amount", _debug_damage_amount))
	_rock_angle_per_drag = float(s.get("rock_angle_per_drag", _rock_angle_per_drag))
	_rock_base_pull_sec = float(s.get("rock_base_pull_sec", _rock_base_pull_sec))
	_rock_pull_step_sec = float(s.get("rock_pull_step_sec", _rock_pull_step_sec))
	_rock_max_pull_sec = float(s.get("rock_max_pull_sec", _rock_max_pull_sec))
	_rock_base_pause_sec = float(s.get("rock_base_pause_sec", _rock_base_pause_sec))
	_rock_pause_decay_sec = float(s.get("rock_pause_decay_sec", _rock_pause_decay_sec))
	_rock_min_pause_sec = float(s.get("rock_min_pause_sec", _rock_min_pause_sec))
	_rock_both_sides_pause_scale = float(s.get("rock_both_sides_pause_scale", _rock_both_sides_pause_scale))
	_rock_recover_deg_per_sec = float(s.get("rock_recover_deg_per_sec", _rock_recover_deg_per_sec))
	_rock_extra_jumper_mult = float(s.get("rock_extra_jumper_mult", _rock_extra_jumper_mult))
	_perfect_rewards = cfg.get("perfect_rewards", {}) as Dictionary
	var pw: Dictionary = DataManager.get_powerups_config()
	var gf: Dictionary = pw.get("game_feel", {}) as Dictionary
	_hitstop_duration = float(gf.get("hitstop_sec", _hitstop_duration))
	_hitstop_scale = float(gf.get("hitstop_time_scale", _hitstop_scale))
	var rev: Dictionary = DataManager.get_economy_config().get("revive", {}) as Dictionary
	_revive_countdown_sec = float(rev.get("countdown_sec", _revive_countdown_sec))
	_revive_max_per_run = int(rev.get("max_per_run", _revive_max_per_run))
	var costs: Array = rev.get("sc_costs", []) as Array
	if not costs.is_empty():
		_revive_sc_costs = costs
	_revive_clear_radius = float(rev.get("clear_radius_m", _revive_clear_radius))
	_revive_invuln_sec = float(rev.get("post_revive_invuln_sec", _revive_invuln_sec))
