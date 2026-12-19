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
