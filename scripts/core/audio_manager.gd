extends Node
## Lightweight procedural horror audio manager.
## Uses tiny generated AudioStreamWAV buffers so the game has atmosphere
## immediately with zero external audio files. Swap files in assets/audio/ later.

var _sounds: Dictionary = {}
var _voices: Dictionary = {}
var _ambience_player: AudioStreamPlayer
var _cutscene_music_player: AudioStreamPlayer
var _chase_music_player: AudioStreamPlayer
var _voice_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_index: int = 0
var _heartbeat_timer: float = 0.0
var _breath_timer: float = 0.0
var _captor_danger: float = 0.0
var _chase_active: bool = false
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_build_sounds()
	_setup_players()

func _process(delta: float) -> void:
	if _captor_danger > 0.05:
		var interval := lerpf(1.25, 0.36, clampf(_captor_danger, 0.0, 1.0))
		_heartbeat_timer -= delta
		if _heartbeat_timer <= 0.0:
			_heartbeat_timer = interval
			play_sfx("heartbeat", lerpf(-16.0, -3.0, _captor_danger), lerpf(0.92, 1.15, _captor_danger))
	else:
		_heartbeat_timer = 0.1

	# Enemy breathing cue when Host is close
	if _captor_danger > 0.42:
		_breath_timer -= delta
		if _breath_timer <= 0.0:
			_breath_timer = lerpf(2.8, 1.35, _captor_danger)
			play_sfx("breath", lerpf(-18.0, -8.0, _captor_danger), _rng.randf_range(0.88, 1.08))
	else:
		_breath_timer = 0.8

	# Dynamic chase soundtrack crossfade
	if _chase_music_player:
		var target_vol := -48.0
		if _chase_active:
			target_vol = -9.5
		elif _captor_danger > 0.35:
			target_vol = lerpf(-38.0, -16.5, (_captor_danger - 0.35) / 0.65)
		_chase_music_player.volume_db = lerpf(_chase_music_player.volume_db, target_vol, delta * 3.0)
		if target_vol > -42.0 and not _chase_music_player.playing:
			_chase_music_player.play()
		elif target_vol <= -42.0 and _chase_music_player.playing and _chase_music_player.volume_db < -40.0:
			_chase_music_player.stop()

func set_captor_danger(level: float) -> void:
	_captor_danger = clampf(level, 0.0, 1.0)

func set_chase_active(active: bool) -> void:
	_chase_active = active

func start_ambience() -> void:
	if _ambience_player and not _ambience_player.playing:
		_ambience_player.play()

func stop_ambience() -> void:
	if _ambience_player and _ambience_player.playing:
		_ambience_player.stop()
	if _chase_music_player and _chase_music_player.playing:
		_chase_music_player.stop()
	_chase_active = false

func start_cutscene_music() -> void:
	if _cutscene_music_player and not _cutscene_music_player.playing:
		_cutscene_music_player.volume_db = -13.0
		_cutscene_music_player.play()

func stop_cutscene_music() -> void:
	if _cutscene_music_player and _cutscene_music_player.playing:
		_cutscene_music_player.stop()

func play_knock(volume_db: float = -12.0) -> void:
	play_sfx("knock", volume_db, _rng.randf_range(0.84, 1.05))

func play_enemy_breath(volume_db: float = -11.0) -> void:
	play_sfx("breath", volume_db, _rng.randf_range(0.88, 1.06))

func play_voice(voice_name: String, volume_db: float = -1.5) -> void:
	if _voice_player == null or not _voices.has(voice_name):
		return
	_voice_player.stream = _voices[voice_name]
	_voice_player.volume_db = volume_db
	_voice_player.play()

func stop_voice() -> void:
	if _voice_player and _voice_player.playing:
		_voice_player.stop()

func play_sfx(name: String, volume_db: float = -6.0, pitch: float = 1.0) -> void:
	if not _sounds.has(name):
		return
	var p := _sfx_pool[_pool_index]
	_pool_index = (_pool_index + 1) % _sfx_pool.size()
	p.stream = _sounds[name]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()

func _setup_players() -> void:
	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.stream = _sounds["ambience"]
	_ambience_player.volume_db = -16.0
	add_child(_ambience_player)

	_cutscene_music_player = AudioStreamPlayer.new()
	_cutscene_music_player.stream = _sounds["music_cutscene"]
	_cutscene_music_player.volume_db = -13.0
	add_child(_cutscene_music_player)

	_chase_music_player = AudioStreamPlayer.new()
	_chase_music_player.stream = _sounds["music_chase"]
	_chase_music_player.volume_db = -48.0
	add_child(_chase_music_player)

	_voice_player = AudioStreamPlayer.new()
	_voice_player.volume_db = -1.5
	add_child(_voice_player)

	for i in range(8):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_pool.append(p)

func _load_mp3(path: String, looped: bool = false) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var st := load(path)
	if st is AudioStreamMP3:
		(st as AudioStreamMP3).loop = looped
		return st
	return null

func _build_sounds() -> void:
	# Prefer ElevenLabs generated MP3s; fall back to procedural WAV if missing
	_sounds["ambience"] = _load_mp3("res://assets/audio/sfx_ambience.mp3", true)
	if _sounds["ambience"] == null: _sounds["ambience"] = _gen_ambience(2.8, 11025)
	_sounds["music_cutscene"] = _load_mp3("res://assets/audio/music_cutscene.mp3", true)
	if _sounds["music_cutscene"] == null: _sounds["music_cutscene"] = _gen_cutscene_music(6.0, 11025)
	_sounds["music_chase"] = _load_mp3("res://assets/audio/music_chase.mp3", true)
	if _sounds["music_chase"] == null: _sounds["music_chase"] = _gen_chase_music(2.4, 11025)
	_sounds["step"] = _load_mp3("res://assets/audio/sfx_step.mp3")
	if _sounds["step"] == null: _sounds["step"] = _gen_step(0.11, 11025)
	_sounds["heartbeat"] = _load_mp3("res://assets/audio/sfx_heartbeat.mp3")
	if _sounds["heartbeat"] == null: _sounds["heartbeat"] = _gen_heartbeat(0.24, 11025)
	_sounds["door"] = _load_mp3("res://assets/audio/sfx_door.mp3")
	if _sounds["door"] == null: _sounds["door"] = _gen_creak(0.38, 11025)
	_sounds["pickup"] = _load_mp3("res://assets/audio/sfx_pickup.mp3")
	if _sounds["pickup"] == null: _sounds["pickup"] = _gen_chime(0.26, 440.0, 660.0, 11025)
	_sounds["evidence"] = _load_mp3("res://assets/audio/sfx_evidence.mp3")
	if _sounds["evidence"] == null: _sounds["evidence"] = _gen_chime(0.45, 311.0, 466.0, 11025)
	_sounds["unlock"] = _load_mp3("res://assets/audio/sfx_unlock.mp3")
	if _sounds["unlock"] == null: _sounds["unlock"] = _gen_chime(0.30, 520.0, 780.0, 11025)
	_sounds["locked"] = _load_mp3("res://assets/audio/sfx_locked.mp3")
	if _sounds["locked"] == null: _sounds["locked"] = _gen_buzz(0.18, 130.0, 11025)
	_sounds["alert"] = _load_mp3("res://assets/audio/sfx_alert.mp3")
	if _sounds["alert"] == null: _sounds["alert"] = _gen_sting(0.55, 11025)
	_sounds["caught"] = _load_mp3("res://assets/audio/sfx_caught.mp3")
	if _sounds["caught"] == null: _sounds["caught"] = _gen_thud(0.65, 11025)
	_sounds["bottle"] = _load_mp3("res://assets/audio/sfx_bottle.mp3")
	if _sounds["bottle"] == null: _sounds["bottle"] = _gen_shatter(0.32, 11025)
	_sounds["click"] = _gen_click(0.05, 11025)
	_sounds["flashlight"] = _load_mp3("res://assets/audio/sfx_flashlight.mp3")
	if _sounds["flashlight"] == null: _sounds["flashlight"] = _gen_flashlight_click(0.07, 11025)
	_sounds["knock"] = _load_mp3("res://assets/audio/sfx_knock.mp3")
	if _sounds["knock"] == null: _sounds["knock"] = _gen_knock(0.55, 11025)
	_sounds["breath"] = _load_mp3("res://assets/audio/sfx_breath.mp3")
	if _sounds["breath"] == null: _sounds["breath"] = _gen_breath(0.95, 11025)
	_sounds["power"] = _load_mp3("res://assets/audio/sfx_power.mp3")
	if _sounds["power"] == null: _sounds["power"] = _gen_power_up(0.75, 11025)

	# ElevenLabs Character, Host & Narrator voice lines
	var voice_files := [
		"vo_wake_ananya", "vo_wake_meera", "vo_wake_kavya",
		"vo_intro_0", "vo_intro_3", "vo_intro_5",
		"vo_host_seen", "vo_host_ev", "vo_host_gate", "vo_host_caught",
		"vo_tape_confession",
		"vo_end_justice", "vo_end_weak", "vo_end_caught",
	]
	for vf in voice_files:
		var vs := _load_mp3("res://assets/audio/voices/%s.mp3" % vf, false)
		if vs != null:
			_voices[vf] = vs

func _make_wav(samples: PackedFloat32Array, mix_rate: int, looped: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := clampi(int(clampf(samples[i], -1.0, 1.0) * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	if looped:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = samples.size()
	return wav

func _gen_ambience(duration: float, rate: int) -> AudioStreamWAV:
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var smooth := 0.0
	for i in range(n):
		var t := float(i) / rate
		var drone := sin(TAU * 46.0 * t) * 0.25 + sin(TAU * 69.5 * t) * 0.14
		var wobble := 0.65 + 0.35 * sin(TAU * (1.0 / duration) * t)
		smooth = lerpf(smooth, _rng.randf_range(-0.3, 0.3), 0.015)
		buf[i] = (drone * wobble + smooth * 0.45) * 0.5
	return _make_wav(buf, rate, true)

func _gen_step(duration: float, rate: int) -> AudioStreamWAV:
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / n
		var env := exp(-t * 14.0)
		var thump := sin(TAU * (85.0 - 40.0 * t) * (float(i) / rate))
		var grit := _rng.randf_range(-0.4, 0.4) * exp(-t * 20.0)
		buf[i] = (thump * 0.6 + grit * 0.4) * env * 0.55
	return _make_wav(buf, rate)

func _gen_heartbeat(duration: float, rate: int) -> AudioStreamWAV:
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / n
		var beat1 := exp(-pow((t - 0.15) * 14.0, 2.0))
		var beat2 := exp(-pow((t - 0.48) * 12.0, 2.0)) * 0.72
		var sig := sin(TAU * 54.0 * (float(i) / rate))
		buf[i] = sig * (beat1 + beat2) * 0.85
	return _make_wav(buf, rate)

func _gen_creak(duration: float, rate: int) -> AudioStreamWAV:
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / n
		var freq := 160.0 + sin(t * TAU * 3.0) * 35.0 - t * 65.0
		phase += TAU * freq / rate
		var env := sin(t * PI)
		buf[i] = (sin(phase) * 0.4 + signf(sin(phase * 2.1)) * 0.15) * env * 0.45
	return _make_wav(buf, rate)

func _gen_chime(duration: float, f1: float, f2: float, rate: int) -> AudioStreamWAV:
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var u := float(i) / rate
		var t := float(i) / n
		var f := f1 if t < 0.42 else f2
		var env := exp(-fmod(t, 0.42) * 8.0) * (1.0 - t * 0.4)
		buf[i] = sin(TAU * f * u) * env * 0.48
	return _make_wav(buf, rate)

func _gen_buzz(duration: float, freq: float, rate: int) -> AudioStreamWAV:
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var u := float(i) / rate
		var t := float(i) / n
		buf[i] = signf(sin(TAU * freq * u)) * (1.0 - t) * 0.25
	return _make_wav(buf, rate)

func _gen_sting(duration: float, rate: int) -> AudioStreamWAV:
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var u := float(i) / rate
		var t := float(i) / n
		var env := sin(minf(t * 6.0, 1.0) * PI * 0.5) * exp(-t * 3.0)
		var dissonant := sin(TAU * 185.0 * u) + sin(TAU * 196.0 * u) + sin(TAU * 370.0 * u) * 0.5
		buf[i] = dissonant * 0.22 * env
	return _make_wav(buf, rate)

func _gen_thud(duration: float, rate: int) -> AudioStreamWAV:
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var u := float(i) / rate
		var t := float(i) / n
		var env := exp(-t * 4.5)
		buf[i] = (sin(TAU * (110.0 - 75.0 * t) * u) * 0.75 + _rng.randf_range(-0.35, 0.35) * 0.45) * env * 0.7
	return _make_wav(buf, rate)

func _gen_shatter(duration: float, rate: int) -> AudioStreamWAV:
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var u := float(i) / rate
		var t := float(i) / n
		var env := exp(-t * 9.0)
		var clink := sin(TAU * 1950.0 * u) * 0.3 + sin(TAU * 3100.0 * u) * 0.2
		buf[i] = (_rng.randf_range(-0.7, 0.7) * 0.6 + clink) * env * 0.55
	return _make_wav(buf, rate)

func _gen_click(duration: float, rate: int) -> AudioStreamWAV:
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / n
		buf[i] = _rng.randf_range(-0.5, 0.5) * exp(-t * 30.0) * 0.45
	return _make_wav(buf, rate)

func _gen_power_up(duration: float, rate: int) -> AudioStreamWAV:
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / n
		phase += TAU * (65.0 + 240.0 * t) / rate
		buf[i] = sin(phase) * sin(t * PI) * 0.42
	return _make_wav(buf, rate)

func _gen_cutscene_music(duration: float, rate: int) -> AudioStreamWAV:
	# Slow haunting minor progression (A2 - F2 - D2 - E2) with soft sine pad & sparse piano overtones
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var notes := [220.0, 174.61, 146.83, 164.81]
	var seg := duration / float(notes.size())
	for i in range(n):
		var u := float(i) / rate
		var idx := clampi(int(u / seg), 0, notes.size() - 1)
		var local_t := fmod(u, seg)
		var f: float = notes[idx]
		var env := sin(minf(local_t / 0.14, 1.0) * PI * 0.5) * exp(-local_t * 1.15)
		var pad := sin(TAU * (f * 0.5) * u) * 0.30 + sin(TAU * (f * 0.75) * u) * 0.16
		var chime := (sin(TAU * f * u) + sin(TAU * f * 2.0 * u) * 0.28) * env * 0.36
		buf[i] = clampf((pad + chime) * 0.62, -0.95, 0.95)
	return _make_wav(buf, rate, true)

func _gen_chase_music(duration: float, rate: int) -> AudioStreamWAV:
	# Tense pulsing low strings/bass for dynamic enemy proximity & chase
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var u := float(i) / rate
		var beat := fmod(u, 0.30) / 0.30
		var pulse := exp(-beat * 5.2)
		var f := 73.42 if (int(u / 0.60) % 2 == 0) else 69.30
		var bass := (sin(TAU * f * u) + sin(TAU * f * 2.01 * u) * 0.55 + signf(sin(TAU * f * 1.0 * u)) * 0.18) * pulse * 0.42
		var tension := sin(TAU * 293.66 * u) * 0.10 + sin(TAU * 311.13 * u) * 0.10
		buf[i] = clampf((bass + tension) * 0.75, -0.95, 0.95)
	return _make_wav(buf, rate, true)

func _gen_knock(duration: float, rate: int) -> AudioStreamWAV:
	# Distant hollow triple wooden knock echoing from another floor
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var hits := [0.06, 0.24, 0.40]
	for i in range(n):
		var u := float(i) / rate
		var s := 0.0
		for h in hits:
			var dt: float = u - float(h)
			if dt >= 0.0 and dt < 0.12:
				var e := exp(-dt * 42.0)
				s += (sin(TAU * 135.0 * dt) * 0.7 + sin(TAU * 260.0 * dt) * 0.25 + _rng.randf_range(-0.35, 0.35) * 0.35) * e
		buf[i] = clampf(s * 0.65, -0.95, 0.95)
	return _make_wav(buf, rate)

func _gen_breath(duration: float, rate: int) -> AudioStreamWAV:
	# Slow eerie raspy exhale filter sweep
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var smooth := 0.0
	for i in range(n):
		var t := float(i) / n
		var env := sin(t * PI) * (0.65 + 0.35 * sin(t * TAU * 1.5))
		smooth = lerpf(smooth, _rng.randf_range(-1.0, 1.0), 0.16)
		buf[i] = smooth * env * 0.42
	return _make_wav(buf, rate)

func _gen_flashlight_click(duration: float, rate: int) -> AudioStreamWAV:
	var n := int(duration * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / n
		var c1 := exp(-t * 48.0) * sin(TAU * 1400.0 * float(i) / rate)
		var c2 := exp(-pow((t - 0.45) * 18.0, 2.0)) * _rng.randf_range(-0.6, 0.6)
		buf[i] = clampf((c1 * 0.65 + c2 * 0.55), -0.95, 0.95)
	return _make_wav(buf, rate)
