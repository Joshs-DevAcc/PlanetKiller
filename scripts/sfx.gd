extends Node
## Sound effects (autoloaded as "Sfx"). Every sound is made from code when the game
## starts (noise and tones shaped by envelopes), so there are no audio files to manage.
##   Sfx.play("dig")            one-shot
##   Sfx.play_loop("jet")       keeps playing until Sfx.stop_loop("jet")

const RATE := 22050
const VOICES := 10
const MIX := "Expedition mix"
const CATEGORIES := {
	"Tools": "volume_tools", "Machinery": "volume_machinery", "Vehicles": "volume_vehicles",
	"World": "volume_world", "Interface": "volume_interface"
}
const ROUTES := {
	"drill": "Machinery", "auger": "Machinery", "engine": "Vehicles", "jet": "Vehicles",
	"laser": "Machinery", "plasma": "Machinery", "resonance": "Machinery",
	"hit": "Tools", "dig": "Tools", "swing": "Tools", "shoot": "Tools", "split": "Tools",
	"reload": "Tools", "dry_fire": "Tools", "grapple": "Tools", "grapple_release": "Tools",
	"breakup": "World",
	"sell": "Interface", "buy": "Interface", "goal": "Interface", "craft": "Interface",
	"deny": "Interface", "ping": "Interface"
}
const TRIM_DB := {
	"drill": -16.0, "auger": -17.0, "laser": -14.0, "plasma": -15.0, "resonance": -14.0,
	"engine": -9.0, "jet": -9.0, "dig": -5.0, "split": -4.0
}
var _one_shots := {}
var _save_settings_in := -1.0

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _loops := {}
var _next := 0
var _rng := RandomNumberGenerator.new()
var _fades := {}


func _ready() -> void:
	_setup_mixer()
	_rng.seed = 7
	_streams["step"] = _noise_burst(0.07, 900.0, 0.5)
	_streams["swing"] = _sweep_noise(0.16, 500.0, 2500.0, 0.25)
	_streams["hit"] = _mix(_noise_burst(0.09, 1800.0, 0.6), _tone(0.09, 180.0, 0.5, 30.0))
	_streams["dig"] = _crumble(0.45)
	_streams["drill"] = _drill(0.5)
	_streams["auger"] = _streams["drill"]
	_one_shots["drill"] = _drill(0.25, false)
	_one_shots["auger"] = _mix(_tone(.16, 72.0, .30, 16.0), _noise_burst(.17, 600.0, .21))
	_streams["laser"] = _tone(.18, 570.0, .32, 14.0, -180.0)
	_streams["plasma"] = _mix(_tone(.23, 139.0, .32, 10.0), _noise_burst(.20, 710.0, .22))
	_streams["resonance"] = _mix(_tone(.28, 174.0, .24, 9.0), _tone(.24, 261.0, .23, 9.0))
	_streams["jet"] = _jet(0.6)
	_streams["shoot"] = _zap(0.14)
	# Arc pistol reload: a latch click, then the capacitor whining back up.
	_streams["reload"] = _mix(_noise_burst(0.04, 2600.0, 0.35), _tone(0.34, 240.0, 0.26, 5.0, 900.0))
	_streams["dry_fire"] = _tone(0.05, 1500.0, 0.3, 45.0)
	# Grapple: the line whipping out, and the claw letting go.
	_streams["grapple"] = _mix(_sweep_noise(0.28, 2400.0, 500.0, 0.32), _tone(0.1, 880.0, 0.3, 24.0, -500.0))
	_streams["grapple_release"] = _mix(_noise_burst(0.05, 1800.0, 0.3), _tone(0.12, 520.0, 0.25, 20.0, 300.0))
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
	for id in ["jet", "engine"]:
		var clip: AudioStreamWAV = _streams[id].duplicate()
		clip.loop_mode = AudioStreamWAV.LOOP_DISABLED
		_one_shots[id] = clip
	_streams["ping"] = _mix(_tone(0.9, 1760.0, 0.35, 4.0), _tone(0.9, 2637.0, 0.2, 5.0))
	_streams["split"] = _mix(_mix(_noise_burst(0.5, 2600.0, 0.55), _tone(0.5, 95.0, 0.6, 7.0, -40.0)), _tone(0.25, 1250.0, 0.25, 16.0))
	_streams["teleport"] = _tone(0.4, 300.0, 0.4, 4.0, 1600.0)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	Game.goal_completed.connect(func(_i: int) -> void: play("goal"))
	Game.player_hurt.connect(func(_a: float) -> void: play("hurt", -4.0))


func _setup_mixer() -> void:
	var group := _bus(MIX)
	if AudioServer.get_bus_effect_count(group) == 0:
		var limiter := AudioEffectLimiter.new()
		limiter.ceiling_db = -4.0
		AudioServer.add_bus_effect(group, limiter)
	for category: String in CATEGORIES:
		var index := _bus(category)
		AudioServer.set_bus_send(index, MIX)
		_apply_level(index, volume_for(category))

func _bus(label: String) -> int:
	var i := AudioServer.get_bus_index(label)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, label)
	return i

func volume_for(category: String) -> float:
	var key := "volume" if category == "Master" else str(CATEGORIES.get(category, ""))
	return float(Game.settings.get(key, 1.0))

func change_volume(category: String, v: float) -> void:
	var index := AudioServer.get_bus_index(category)
	if index < 0 or (category != "Master" and not CATEGORIES.has(category)):
		return
	var key := "volume" if category == "Master" else str(CATEGORIES[category])
	Game.settings[key] = clampf(v, 0.0, 1.0)
	_apply_level(index, Game.settings[key])
	_save_settings_in = .35

func _apply_level(index: int, v: float) -> void:
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(index, v <= 0.001)

## One-shot and continuous versions have separate envelopes. A finite strike
## cannot leave a looping stream running after the button is released.
func play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not _streams.has(sound) and not _build_lazy(sound):
		return
	var category: String = ROUTES.get(sound, "World")
	var voices := 0
	for voice in _players:
		if voice.playing and voice.bus == category:
			voices += 1
	var budget := 1 if category == "Machinery" else 3
	if voices >= budget:
		return
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	_cancel_fade(p)
	p.bus = category
	p.stream = _one_shots.get(sound, _streams[sound])
	p.volume_db = volume_db + float(TRIM_DB.get(sound, -2.0))
	p.pitch_scale = pitch * _rng.randf_range(.96, 1.04)
	p.play()

## Build a lazy sound ahead of time (at a quiet moment, never at boot), so its
## first play does not stall a frame.
func prewarm(sound: String) -> void:
	if not _streams.has(sound):
		_build_lazy(sound)

## Fade out every one-shot voice playing this sound.
func stop(sound: String, fade := 0.3) -> void:
	if not _streams.has(sound):
		return
	var clip: AudioStream = _one_shots.get(sound, _streams[sound])
	for voice in _players:
		if not voice.playing or voice.stream != clip:
			continue
		_cancel_fade(voice)
		var tween := voice.create_tween()
		tween.tween_property(voice, "volume_db", -60.0, fade)
		tween.tween_callback(voice.stop)
		_fades[voice] = tween

func _cancel_fade(voice: AudioStreamPlayer) -> void:
	if _fades.has(voice):
		var tween: Tween = _fades[voice]
		if tween.is_valid():
			tween.kill()
		_fades.erase(voice)

## Long, rarely heard sounds are synthesized on first use so boot stays quick.
func _build_lazy(sound: String) -> bool:
	match sound:
		"breakup":
			var noise := RandomNumberGenerator.new()
			noise.seed = 11
			_streams[sound] = _breakup(6.0, 3.0, noise)
			return true
	return false

func play_loop(sound: String, volume_db := -6.0) -> void:
	if not _streams.has(sound) and not _build_lazy(sound):
		return
	if not _loops.has(sound):
		var p := AudioStreamPlayer.new()
		p.bus = ROUTES.get(sound, "World")
		p.stream = _streams[sound]
		p.volume_db = -68.0
		add_child(p)
		p.play()
		_loops[sound] = {"player": p, "running": true, "db": -68.0}
	var loop: Dictionary = _loops[sound]
	loop.running = true
	loop.db = volume_db + float(TRIM_DB.get(sound, -2.0))

func stop_loop(sound: String) -> void:
	if _loops.has(sound):
		_loops[sound].running = false

func _exit_tree() -> void:
	if _save_settings_in >= 0.0 and is_instance_valid(Game):
		Game.save_settings()

func _process(delta: float) -> void:
	if _save_settings_in >= 0.0:
		_save_settings_in -= delta
		if _save_settings_in <= 0.0:
			_save_settings_in = -1.0
			Game.save_settings()
	for id in _loops.keys():
		var loop: Dictionary = _loops[id]
		var p: AudioStreamPlayer = loop.player
		var target := float(loop.db) if loop.running else -68.0
		p.volume_db = move_toward(p.volume_db, target, delta * (190.0 if loop.running else 125.0))
		if not loop.running and p.volume_db <= -67.9:
			p.stop()
			p.queue_free()
			_loops.erase(id)

func is_looping(sound: String) -> bool:
	return _loops.has(sound) and _loops[sound].running

func set_volume(v: float) -> void:
	change_volume("Master", v)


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


func _drill(length: float, looping := true) -> AudioStreamWAV:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var buzz := sin(t * TAU * 110.0) + 0.5 * sin(t * TAU * 220.0) + 0.3 * signf(sin(t * TAU * 55.0))
		var envelope := 1.0 if looping else minf(1.0, t / .022) * minf(1.0, (length - t) / .075)
		out[i] = (buzz * 0.20 + _rng.randf_range(-1, 1) * 0.04) * envelope
	return _wav(out, looping)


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


## A world's core giving way: a deep rumble that swells for `crack` seconds,
## a sharp split, then a long falling boom.
func _breakup(length: float, crack: float, noise: RandomNumberGenerator) -> AudioStreamWAV:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var deep := 0.0
	var bright := 0.0
	var grain := 0.0
	for i in n:
		var t := float(i) / RATE
		var rise := minf(t / crack, 1.0)
		deep += (noise.randf_range(-1, 1) - deep) * 0.018
		bright += (noise.randf_range(-1, 1) - bright) * 0.4
		if t < crack and noise.randf() < 0.0006 + rise * 0.004:
			grain = noise.randf_range(0.4, 1.0)
		grain *= 0.994
		var swell := rise * rise if t < crack else exp(-(t - crack) * 0.9)
		var tremor := sin(t * TAU * (34.0 + rise * 26.0)) * 0.3
		var sample := (deep * 5.0 + tremor) * swell * 0.6 + bright * grain * 0.3 * rise * float(t < crack)
		var after := t - crack
		if after >= 0.0:
			sample += bright * exp(-after * 8.0) * 0.9 + sin(after * TAU * (58.0 - after * 9.0)) * exp(-after * 1.4) * 0.75
		out[i] = sample * minf(1.0, (length - t) / 0.4)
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
