extends Node

## Decoupled procedural PCM AudioManager pre-generating all SFX clips at startup (Zero-GC in gameplay).

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 12

var muted: bool = false
var master_volume: float = 1.0

var _clips: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _is_headless: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_is_headless = (DisplayServer.get_name() == "headless")
	_build_player_pool()
	_synthesize_all_clips()
	_connect_events()


func get_clip_count() -> int:
	return _clips.size()


func play_sfx(sfx_id: StringName, pitch_scale: float = 1.0, volume_db: float = -6.0) -> void:
	if muted or master_volume <= 0.01 or _is_headless or not _clips.has(sfx_id) or _players.is_empty():
		return
	var player: AudioStreamPlayer = _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	player.stream = _clips[sfx_id] as AudioStreamWAV
	player.pitch_scale = clampf(pitch_scale, 0.5, 2.0)
	player.volume_db = volume_db + linear_to_db(clampf(master_volume, 0.01, 1.0))
	player.play()


func set_master_volume(vol: float) -> void:
	master_volume = clampf(vol, 0.0, 1.0)


func set_muted(is_muted: bool) -> void:
	muted = is_muted


func _build_player_pool() -> void:
	for i: int in range(POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "SfxPlayer_%d" % i
		add_child(p)
		_players.append(p)


func _synthesize_all_clips() -> void:
	_clips[&"shoot_in_car"] = _make_tone(0.08, 760.0, 220.0, 0.35, 0.25)
	_clips[&"shoot_on_car"] = _make_tone(0.06, 980.0, 320.0, 0.28, 0.20)
	_clips[&"hit_obstacle"] = _make_tone(0.18, 160.0, 48.0, 0.55, 0.65)
	_clips[&"scrape_mutant"] = _make_tone(0.14, 420.0, 880.0, 0.35, 0.35)
	_clips[&"explosion"] = _make_tone(0.32, 110.0, 32.0, 0.65, 0.85)
	_clips[&"shock_pulse"] = _make_tone(0.11, 1320.0, 620.0, 0.30, 0.40)
	_clips[&"nitro_start"] = _make_tone(0.28, 220.0, 740.0, 0.42, 0.20)
	_clips[&"pickup"] = _make_tone(0.13, 520.0, 1040.0, 0.35, 0.05)
	_clips[&"perfect"] = _make_tone(0.18, 660.0, 1320.0, 0.38, 0.04)
	_clips[&"repair"] = _make_tone(0.22, 440.0, 880.0, 0.35, 0.05)
	_clips[&"super_bomb"] = _make_tone(0.45, 95.0, 28.0, 0.72, 0.90)
	_clips[&"crash"] = _make_tone(0.36, 130.0, 36.0, 0.65, 0.75)


func _make_tone(duration_sec: float, freq_start: float, freq_end: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var total_samples: int = maxi(64, int(duration_sec * float(SAMPLE_RATE)))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(total_samples * 2)
	var phase: float = 0.0
	var seed_val: int = 1337
	for i: int in range(total_samples):
		var t: float = float(i) / float(total_samples)
		var env: float = (1.0 - t) * (1.0 - t)
		var freq: float = lerpf(freq_start, freq_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		seed_val = (seed_val * 1103515245 + 12345) & 0x7fffffff
		var noise: float = (float(seed_val % 2000) / 1000.0) - 1.0
		var sig: float = lerpf(sin(phase), noise, noise_mix) * amp * env
		var sample_i: int = clampi(int(sig * 32767.0), -32767, 32767)
		pcm.encode_s16(i * 2, sample_i)
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	return wav


func _connect_events() -> void:
	EventBus.weapon_fired.connect(func(w_type: StringName, _left: int, _max: int) -> void:
		if w_type == &"on_car":
			play_sfx(&"shoot_on_car", randf_range(0.95, 1.08), -9.0)
		else:
			play_sfx(&"shoot_in_car", randf_range(0.94, 1.06), -6.0)
	)
	EventBus.enemy_killed.connect(func(_id: StringName, hurt_type: StringName, _sc: int, _en: float) -> void:
		if hurt_type == &"obstacle" or hurt_type == &"thrown_out":
			play_sfx(&"scrape_mutant", 1.05, -6.0)
		elif hurt_type == &"shock":
			play_sfx(&"shock_pulse", 1.1, -8.0)
	)
	EventBus.player_damaged.connect(func(_amt: int, reason: StringName) -> void:
		if reason == &"ByExplosion":
			play_sfx(&"explosion", 0.95, -4.0)
		else:
			play_sfx(&"hit_obstacle", 1.0, -5.0)
	)
	EventBus.player_crashed.connect(func(_reason: StringName) -> void:
		play_sfx(&"crash", 0.9, -3.0)
	)
	EventBus.perfect_action_triggered.connect(func(_aid: StringName) -> void:
		play_sfx(&"perfect", 1.0, -6.0)
	)
	EventBus.collectible_picked.connect(func(_kind: StringName) -> void:
		play_sfx(&"pickup", 1.0, -5.0)
	)
	EventBus.powerup_activated.connect(func(pid: StringName, _val: float) -> void:
		if pid == &"nitro_box":
			play_sfx(&"nitro_start", 1.0, -4.0)
		elif pid == &"shock":
			play_sfx(&"shock_pulse", 0.95, -6.0)
		elif pid == &"repair_kit":
			play_sfx(&"repair", 1.0, -6.0)
	)
	EventBus.super_bomb_triggered.connect(func(_origin: Vector3, _kills: int) -> void:
		play_sfx(&"super_bomb", 1.0, -2.0)
	)
