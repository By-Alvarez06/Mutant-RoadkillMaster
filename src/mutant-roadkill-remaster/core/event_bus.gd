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

# SPEC-003: Weapons, Power-Ups, Energy Meter, Collectibles, and Game Feel
signal energy_changed(current_energy: float, max_energy: float, fill_tier: int)
signal powerup_roulette_awarded(reward_id: StringName, level: int)
signal powerup_activated(powerup_id: StringName, duration_or_ammo: float)
signal powerup_ended(powerup_id: StringName)
signal weapon_fired(weapon_type: StringName, ammo_left: int, ammo_max: int)
signal weapon_ammo_changed(weapon_type: StringName, ammo_left: int, ammo_max: int)
signal super_bomb_triggered(origin: Vector3, kills_in_blast: int)
signal collectible_picked(kind_id: StringName)

# SPEC-004: Offline Economy, Save Profile, Missions, and UI Flow
signal profile_updated()
signal mission_progress_updated(active_missions: Array)
signal mission_completed(mission_id: StringName, title: String, reward_sc: int, reward_stars: int)
signal shop_purchase_completed(category: StringName, item_id: StringName, cost_sc: int)
signal revive_prompt_opened(cost_sc: int, has_item: bool, countdown_sec: float)
signal player_revived(revive_count: int)

# SPEC-005: Visual Remaster, Quality Presets, and Debug Tag Sync
signal debug_overlay_changed(enabled: bool)
signal graphics_quality_changed(preset_id: StringName)
