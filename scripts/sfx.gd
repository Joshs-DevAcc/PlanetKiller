extends Node
## Sound effects (autoloaded as "Sfx"). Every sound is made from code when the game
## starts (noise and tones shaped by envelopes), so there are no audio files to manage.
##   Sfx.play("dig")            one-shot
##   Sfx.play_loop("jet")       keeps playing until Sfx.stop_loop("jet")

const RATE := 22050
const VOICES := 10

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _loops := {}
var _next := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 7
	_streams["step"] = _noise_burst(0.07, 900.0, 0.5)
	_streams["swing"] = _sweep_noise(0.16, 500.0, 2500.0, 0.25)
	_streams["hit"] = _mix(_noise_burst(0.09, 1800.0, 0.6), _tone(0.09, 180.0, 0.5, 30.0))
	_streams["dig"] = _crumble(0.45)
	_streams["drill"] = _drill(0.5)
	_streams["jet"] = _jet(0.6)
	_streams["shoot"] = _zap(0.14)
	_streams["monster_hurt"] = _tone(0.12, 320.0, 0.5, 12.0, -900.0)
	_streams["monster_die"] = _mix(_tone(0.35, 260.0, 0.5, 6.0, -500.0), _noise_burst(0.3, 600.0, 0.4))
	_streams["hurt"] = _mix(_tone(0.18, 140.0, 0.6, 10.0, -200.0), _noise_burst(0.12, 400.0, 0.5))
	_streams["sell"] = _chime([1046.5, 1318.5, 1568.0], 0.07, 0.5)
	_streams["buy"] = _chime([784.0, 1046.5], 0.08, 0.45)
	_streams["goal"] = _chime([784.0, 987.8, 1174.7, 1568.0], 0.09, 0.5)
	_streams["place"] = _mix(_tone(0.1, 220.0, 0.5, 25.0), _noise_burst(0.06, 1200.0, 0.4))
	_streams["remove"] = _mix(_tone(0.1, 160.0, 0.5, 25.0, -300.0), _noise_burst(0.08, 900.0, 0.4))
	_streams["craft"] = _mix(_noise_burst(0.05, 3000.0, 0.4), _tone(0.15, 660.0, 0.35, 18.0))
	_streams["door"] = _sweep_noise(0.25, 300.0, 700.0, 0.35)
	_streams["deny"] = _tone(0.15, 150.0, 0.4, 8.0)
	_streams["engine"] = _engine(0.5)
	_streams["ping"] = _mix(_tone(0.9, 1760.0, 0.35, 4.0), _tone(0.9, 2637.0, 0.2, 5.0))
	_streams["split"] = _mix(_mix(_noise_burst(0.5, 2600.0, 0.55), _tone(0.5, 95.0, 0.6, 7.0, -40.0)), _tone(0.25, 1250.0, 0.25, 16.0))
	_streams["teleport"] = _tone(0.4, 300.0, 0.4, 4.0, 1600.0)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	Game.goal_completed.connect(func(_i: int) -> void: play("goal"))
	Game.player_hurt.connect(func(_a: float) -> void: play("hurt", -4.0))


## Plays a one-shot sound. volume_db 0 is full volume. Pitch varies a little each time.
func play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not _streams.has(sound):
		return
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[sound]
	p.volume_db = volume_db
	p.pitch_scale = pitch * _rng.randf_range(0.92, 1.08)
	p.play()


func play_loop(sound: String, volume_db := -6.0) -> void:
	if _loops.has(sound) or not _streams.has(sound):
		return
	var p := AudioStreamPlayer.new()
	p.stream = _streams[sound]
	p.volume_db = volume_db
	add_child(p)
	p.play()
	_loops[sound] = p


func stop_loop(sound: String) -> void:
	if _loops.has(sound):
		_loops[sound].queue_free()
		_loops.erase(sound)


func is_looping(sound: String) -> bool:
	return _loops.has(sound)


## Master volume, 0 to 1.
func set_volume(v: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(0, v <= 0.001)


# --- Sound recipes -------------------------------------------------------------------

func _noise_burst(length: float, cutoff: float, amp: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var a := clampf(cutoff / RATE * 6.28, 0.0, 1.0)
	for i in n:
		lp += (_rng.randf_range(-1, 1) - lp) * a
		var t := float(i) / n
		out[i] = lp * amp * 3.0 * pow(1.0 - t, 2.0)
	return _wav(out)


func _sweep_noise(length: float, from_hz: float, to_hz: float, amp: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		var a := clampf(lerpf(from_hz, to_hz, t) / RATE * 6.28, 0.0, 1.0)
		lp += (_rng.randf_range(-1, 1) - lp) * a
		out[i] = lp * amp * 3.0 * sin(PI * t)
	return _wav(out)


## A tone that decays. bend is how many Hz the pitch slides over the sound.
func _tone(length: float, hz: float, amp: float, decay: float, bend := 0.0) -> AudioStreamWAV:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		phase += (hz + bend * t / length) / RATE
		out[i] = sin(phase * TAU) * amp * exp(-t * decay) * minf(t * 400.0, 1.0)
	return _wav(out)


func _crumble(length: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var grain := 0.0
	for i in n:
		var t := float(i) / n
		if _rng.randf() < 0.004:
			grain = _rng.randf_range(0.5, 1.0)
		grain *= 0.996
		lp += (_rng.randf_range(-1, 1) - lp) * 0.12
		var thump := sin(float(i) / RATE * TAU * 70.0) * exp(-float(i) / RATE * 14.0)
		out[i] = (lp * (0.4 + grain) * 1.6 + thump * 0.6) * pow(1.0 - t, 1.5)
	return _wav(out)


func _drill(length: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var buzz := sin(t * TAU * 110.0) + 0.5 * sin(t * TAU * 220.0) + 0.3 * signf(sin(t * TAU * 55.0))
		out[i] = (buzz * 0.25 + _rng.randf_range(-1, 1) * 0.08)
	return _wav(out, true)


func _jet(length: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		lp += (_rng.randf_range(-1, 1) - lp) * 0.25
		var t := float(i) / RATE
		out[i] = lp * 0.9 + sin(t * TAU * 60.0) * 0.08
	return _wav(out, true)


func _engine(length: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (_rng.randf_range(-1, 1) - lp) * 0.05
		var chug := 0.5 + 0.5 * signf(sin(t * TAU * 16.0))
		out[i] = (sin(t * TAU * 48.0) * 0.35 + sin(t * TAU * 96.0) * 0.12) * (0.6 + 0.4 * chug) + lp * 0.5
	return _wav(out, true)


func _zap(length: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		phase += lerpf(1400.0, 200.0, t) / RATE
		out[i] = (signf(sin(phase * TAU)) * 0.25 + _rng.randf_range(-1, 1) * 0.1) * (1.0 - t)
	return _wav(out)


func _chime(notes: Array, step: float, amp: float) -> AudioStreamWAV:
	var length := step * notes.size() + 0.35
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for k in notes.size():
		var start := int(k * step * RATE)
		for i in range(start, n):
			var t := float(i - start) / RATE
			out[i] += (sin(t * TAU * notes[k]) + 0.3 * sin(t * TAU * notes[k] * 2.0)) * amp * 0.5 * exp(-t * 7.0) * minf(t * 300.0, 1.0)
	return _wav(out)


func _mix(a: AudioStreamWAV, b: AudioStreamWAV) -> AudioStreamWAV:
	var da := a.data
	var db := b.data
	var n := maxi(da.size(), db.size()) / 2
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var va := da.decode_s16(i * 2) / 32767.0 if i * 2 < da.size() else 0.0
		var vb := db.decode_s16(i * 2) / 32767.0 if i * 2 < db.size() else 0.0
		out[i] = va + vb
	return _wav(out)


func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w
