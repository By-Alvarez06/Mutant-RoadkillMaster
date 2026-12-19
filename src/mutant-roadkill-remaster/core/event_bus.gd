extends Node

## Central decoupled signal hub for gameplay, track, vehicle, and UI systems.

signal run_started(vehicle_id: StringName)
signal run_distance_updated(distance_meters: float, current_speed_mps: float)
signal biome_changed(biome_id: StringName)
signal corner_approached(allowed_directions: int, distance_meters: float)
signal corner_zone_changed(state: int, allowed_directions: int)
signal corner_turn_executed(direction: int, is_perfect: bool)
signal perfect_action_triggered(action_id: StringName)
signal guardrail_scraped(side: int)
signal player_crashed(reason: StringName)
signal speed_grade_changed(grade_index: int, min_speed: float, max_speed: float)
signal origin_shifted(shift_delta: Vector3, total_shifts: int)

# SPEC-002: Track lifecycle, combat, mutants, combo, and Game Over
signal chunk_spawned(chunk: TrackChunk)
signal chunk_released(chunk: TrackChunk)
signal player_hp_changed(current_hp: int, max_hp: int)
signal player_damaged(amount: int, damage_type: StringName)
signal enemy_attached(mutant_id: StringName, slot_index: int)
signal enemy_detached(mutant_id: StringName, slot_index: int, reason: StringName)
signal enemy_killed(mutant_id: StringName, hurt_type: StringName, coin_reward: int, energy_reward: float)
signal combo_updated(combo_count: int, time_remaining: float)
signal run_ended(summary: Dictionary)
