extends Node

## Decoupled procedural PCM AudioManager pre-generating SFX, engine hum, and industrial music loops (Zero-GC).

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 12
const LOOP_TRAILER_SAMPLES: int = 64
const SFX_TRAILER_SAMPLES: int = 32

var muted: bool = false
var master_volume: float = 1.0
var music_muted: bool = false
var music_volume: float = 0.65

var _clips: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _engine_loop: AudioStreamWAV = null
var _music_loop: AudioStreamWAV = null
var _engine_player: AudioStreamPlayer = null
var _music_player: AudioStreamPlayer = null
var _music_in_gameplay: bool = false
var _is_headless: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_is_headless = (DisplayServer.get_name() == "headless")
	_build_player_pool()
	_synthesize_all_clips()
	_synthesize_ambient_loops()
	_connect_events()


func get_clip_count() -> int:
	return _clips.size()


func has_engine_loop() -> bool:
	return _engine_loop != null


func has_music_loop() -> bool:
	return _music_loop != null


func get_loop_safety_margins() -> Dictionary:
	var eng_margin: int = 0
	if _engine_loop != null:
		eng_margin = (_engine_loop.data.size() / 2) - _engine_loop.loop_end
	var mus_margin: int = 0
	if _music_loop != null:
		mus_margin = (_music_loop.data.size() / 2) - _music_loop.loop_end
	return { "engine": eng_margin, "music": mus_margin }


func play_sfx(sfx_id: StringName, pitch_scale: float = 1.0, volume_db: float = -6.0) -> void:
	if muted or master_volume <= 0.01 or _is_headless or not _clips.has(sfx_id) or _players.is_empty():
		return
	var player: AudioStreamPlayer = _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	player.stream = _clips[sfx_id] as AudioStreamWAV
	player.pitch_scale = clampf(pitch_scale, 0.5, 2.0)
	player.volume_db = volume_db + linear_to_db(clampf(master_volume, 0.01, 1.0))
	player.play()


func play_ui_click() -> void:
	play_sfx(&"ui_click", 1.0, -9.0)


func set_master_volume(vol: float) -> void:
	master_volume = clampf(vol, 0.0, 1.0)
	_refresh_ambient_volumes()


func set_muted(is_muted: bool) -> void:
	muted = is_muted
	_refresh_ambient_volumes()


func set_music_volume(vol: float) -> void:
	music_volume = clampf(vol, 0.0, 1.0)
	_refresh_ambient_volumes()


func set_music_muted(is_muted: bool) -> void:
	music_muted = is_muted
	_refresh_ambient_volumes()


func update_engine(speed_mps: float, is_nitro: bool, active: bool) -> void:
	if _engine_player == null or _engine_loop == null:
		return
	if _is_headless or not active or muted or master_volume <= 0.01:
		if _engine_player.playing:
			_engine_player.stop()
		return
	var speed_t: float = clampf((speed_mps - 35.0) / 45.0, 0.0, 1.4)
	var target_pitch: float = 0.85 + speed_t * 0.65 + (0.28 if is_nitro else 0.0)
	_engine_player.pitch_scale = clampf(target_pitch, 0.65, 2.0)
	var base_db: float = -15.0 + speed_t * 4.0 + (2.5 if is_nitro else 0.0)
	_engine_player.volume_db = base_db + linear_to_db(clampf(master_volume, 0.01, 1.0))
	if not _engine_player.playing:
		_engine_player.play()


func set_music_intensity(in_gameplay: bool) -> void:
	_music_in_gameplay = in_gameplay
	_refresh_ambient_volumes()


func _refresh_ambient_volumes() -> void:
	if _engine_player != null and (muted or master_volume <= 0.01):
		if _engine_player.playing:
			_engine_player.stop()
	if _music_player == null or _music_loop == null:
		return
	if _is_headless or muted or music_muted or music_volume <= 0.01:
		if _music_player.playing:
			_music_player.stop()
		return
	var mode_db: float = -11.0 if _music_in_gameplay else -16.0
	_music_player.volume_db = mode_db + linear_to_db(clampf(music_volume * master_volume, 0.01, 1.0))
	if not _music_player.playing:
		_music_player.play()


func _build_player_pool() -> void:
	for i: int in range(POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "SfxPlayer_%d" % i
		add_child(p)
		_players.append(p)

	_engine_player = AudioStreamPlayer.new()
	_engine_player.name = "EngineLoopPlayer"
	add_child(_engine_player)

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicLoopPlayer"
	add_child(_music_player)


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
	_clips[&"ui_click"] = _make_tone(0.045, 680.0, 440.0, 0.24, 0.05)
	_clips[&"ui_buy"] = _make_tone(0.16, 540.0, 1120.0, 0.36, 0.04)
	_clips[&"ui_error"] = _make_tone(0.14, 240.0, 140.0, 0.34, 0.25)


func _synthesize_ambient_loops() -> void:
	# 1.0s seamless V8 engine rumble + 64-sample circular trailer preventing cubic resampler OOB read
	var eng_samples: int = SAMPLE_RATE
	var eng_pcm: PackedByteArray = PackedByteArray()
	eng_pcm.resize((eng_samples + LOOP_TRAILER_SAMPLES) * 2)
	var seed_e: int = 4099
	for i: int in range(eng_samples):
		var t: float = float(i) / float(SAMPLE_RATE)
		var f0: float = 54.0
		var w: float = TAU * f0 * t
		var sig: float = 0.50 * sin(w) + 0.28 * sin(2.0 * w) + 0.14 * sin(3.0 * w) + 0.08 * sin(4.0 * w)
		seed_e = (seed_e * 1103515245 + 12345) & 0x7fffffff
		var noise: float = (float(seed_e % 2000) / 1000.0) - 1.0
		sig = (sig * 0.82 + noise * 0.18) * 0.36
		eng_pcm.encode_s16(i * 2, clampi(int(sig * 32767.0), -32767, 32767))
	for j: int in range(LOOP_TRAILER_SAMPLES):
		var src_sample: int = eng_pcm.decode_s16((j % eng_samples) * 2)
		eng_pcm.encode_s16((eng_samples + j) * 2, src_sample)
	_engine_loop = AudioStreamWAV.new()
	_engine_loop.format = AudioStreamWAV.FORMAT_16_BITS
	_engine_loop.mix_rate = SAMPLE_RATE
	_engine_loop.stereo = false
	_engine_loop.data = eng_pcm
	_engine_loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_engine_loop.loop_begin = 0
	_engine_loop.loop_end = eng_samples - 4
	if _engine_player != null:
		_engine_player.stream = _engine_loop

	# 4.0s seamless 120 BPM wasteland bass + kick groove + 64-sample circular trailer
	var mus_sec: float = 4.0
	var mus_samples: int = int(mus_sec * float(SAMPLE_RATE))
	var mus_pcm: PackedByteArray = PackedByteArray()
	mus_pcm.resize((mus_samples + LOOP_TRAILER_SAMPLES) * 2)
	var bass_notes: Array[float] = [55.0, 55.0, 65.41, 73.42, 55.0, 55.0, 82.41, 65.41]
	var seed_m: int = 8191
	for i: int in range(mus_samples):
		var t: float = float(i) / float(SAMPLE_RATE)
		var beat_pos: float = fmod(t * 2.0, 1.0) # 2 beats/sec = 120 BPM
		var bar_step: int = int(floorf(t * 2.0)) % bass_notes.size()
		var bass_f: float = bass_notes[bar_step]
		var bass_env: float = exp(-beat_pos * 4.2)
		var bass_sig: float = (sin(TAU * bass_f * t) * 0.65 + sin(TAU * bass_f * 2.0 * t) * 0.35) * bass_env * 0.32
		var kick_env: float = exp(-beat_pos * 12.0)
		var kick_f: float = 46.0 + 72.0 * kick_env
		var kick_sig: float = sin(TAU * kick_f * beat_pos) * kick_env * 0.34
		var hat_pos: float = fmod(t * 4.0, 1.0)
		seed_m = (seed_m * 1103515245 + 12345) & 0x7fffffff
		var n: float = (float(seed_m % 2000) / 1000.0) - 1.0
		var hat_sig: float = n * exp(-hat_pos * 24.0) * 0.10
		var total: float = (bass_sig + kick_sig + hat_sig) * 0.72
		mus_pcm.encode_s16(i * 2, clampi(int(total * 32767.0), -32767, 32767))
	for j: int in range(LOOP_TRAILER_SAMPLES):
		var src_m: int = mus_pcm.decode_s16((j % mus_samples) * 2)
		mus_pcm.encode_s16((mus_samples + j) * 2, src_m)
	_music_loop = AudioStreamWAV.new()
	_music_loop.format = AudioStreamWAV.FORMAT_16_BITS
	_music_loop.mix_rate = SAMPLE_RATE
	_music_loop.stereo = false
	_music_loop.data = mus_pcm
	_music_loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_music_loop.loop_begin = 0
	_music_loop.loop_end = mus_samples - 4
	if _music_player != null:
		_music_player.stream = _music_loop


func _make_tone(duration_sec: float, freq_start: float, freq_end: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var total_samples: int = maxi(64, int(duration_sec * float(SAMPLE_RATE)))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize((total_samples + SFX_TRAILER_SAMPLES) * 2)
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
	for j: int in range(SFX_TRAILER_SAMPLES):
		pcm.encode_s16((total_samples + j) * 2, 0)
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
	EventBus.shop_purchase_completed.connect(func(_cat: StringName, _item: StringName, _cost: int) -> void:
		play_sfx(&"ui_buy", 1.0, -5.0)
	)
