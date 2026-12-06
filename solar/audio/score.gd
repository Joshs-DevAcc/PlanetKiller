extends Node
## The procedural soundtrack. Every context ("title", "station", "surface",
## "deep", "flight", "finale") is one looping stem synthesised from code: soft
## pads, additive bells, plucked arpeggios, drones and a sub pulse, baked with a
## low-pass and a feedback echo. All stems share one tempo and one loop length
## so they line up when they cross-fade. A separate muted heartbeat stem fades
## in with creature threat. Stems are built lazily on a worker thread and cached
## by context and world; headless runs only track state.

const RATE := 22050
const BPM := 72.0
const BEAT := 60.0 / BPM
const BAR := BEAT * 4.0
const LOOP := BAR * 6.0 # 20 s
const FADE := 2.5
const BUS := "Music"
const PLACES := ["title", "station", "surface", "deep", "flight", "finale"]
const SCALES := {
	"ionian": [0, 2, 4, 5, 7, 9, 11], "dorian": [0, 2, 3, 5, 7, 9, 10],
	"phrygian": [0, 1, 3, 5, 7, 8, 10], "lydian": [0, 2, 4, 6, 7, 9, 11],
	"mixolydian": [0, 2, 4, 5, 7, 9, 10], "aeolian": [0, 2, 3, 5, 7, 8, 10]
}
## Root pitch class and mode for each world, in System.NAMES order.
const WORLDS := [
	[2, "dorian"], # Vesper: D dorian
	[4, "lydian"], # Rime: E lydian
	[9, "phrygian"], # Cinder: A phrygian
	[7, "mixolydian"], # Verdance: G mixolydian
	[10, "ionian"], # Aurelia: B flat major
	[0, "aeolian"], # Ferrum: C minor
	[5, "lydian"], # Canopy: F lydian
	[6, "phrygian"], # Obsidia: F sharp phrygian
	[8, "lydian"] # Ilyra: A flat lydian
]
const PLUCK := [[1.0, 1.0, 2.6], [2.0, 0.45, 4.5], [3.0, 0.18, 7.0]]
const BELL := [[1.0, 1.0, 0.9], [2.76, 0.42, 1.8], [5.4, 0.2, 3.2], [8.93, 0.07, 5.0]]

var _place := ""
var _world := 0
var _threat := 0.0
var _volume := 0.55
var _audio := false
var _streams := {}
var _queue: Array[String] = []
## The stem being synthesised: the task id and its key are main-thread state; the
## result dictionary belongs to the worker until the task has completed.
var _job_id := -1
var _job_key := ""
var _job_result := {}
var _players := {}
var _gains := {}
var _threat_player: AudioStreamPlayer
var _threat_gain := 0.0
## Milliseconds each stem took to synthesise, by cache key.
var timings := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_audio = DisplayServer.get_name() != "headless" and AudioServer.get_driver_name() != "Dummy" and AudioServer.get_bus_count() > 0
	if not _audio:
		return
	var index := AudioServer.get_bus_index(BUS)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, BUS)
		AudioServer.set_bus_send(index, "Master")
	_apply_volume()
	if not _place.is_empty():
		_want(_key())


func _exit_tree() -> void:
	if _job_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_job_id)
		_job_id = -1
		_job_key = ""
		_job_result = {}


func set_context(place: String) -> void:
	if not place in PLACES or place == _place:
		return
	_place = place
	_want(_key())


func set_world(body_id: int) -> void:
	var id := clampi(body_id, 0, WORLDS.size() - 1)
	if id == _world:
		return
	_world = id
	if _place in ["surface", "deep"]:
		_want(_key())


func set_threat(level: float) -> void:
	_threat = clampf(level, 0.0, 1.0)
	if _threat > 0.02:
		_want("threat")


func set_volume(v: float) -> void:
	_volume = clampf(v, 0.0, 1.0)
	_apply_volume()


func current() -> String:
	return _place

func world() -> int:
	return _world

func volume() -> float:
	return _volume

func threat() -> float:
	return _threat

func stems_built() -> int:
	return _streams.size()

func player_count() -> int:
	return _players.size() + (1 if _threat_player != null else 0)


func _key() -> String:
	return "%s:%d" % [_place, _world] if _place in ["surface", "deep"] else _place


func _apply_volume() -> void:
	if not _audio:
		return
	var index := AudioServer.get_bus_index(BUS)
	if index >= 0:
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(_volume, 0.0001)))
		AudioServer.set_bus_mute(index, _volume <= 0.001)


## Queue a stem for synthesis; the newest request goes first.
func _want(key: String) -> void:
	if not _audio or key.is_empty() or _streams.has(key) or (_job_id >= 0 and _job_key == key):
		return
	_queue.erase(key)
	_queue.push_front(key)


func _process(delta: float) -> void:
	if not _audio:
		return
	_pump_jobs()
	var target := _key()
	if _streams.has(target) and not _players.has(target):
		_start_player(target)
	# Until the new stem is ready, the old one keeps playing.
	var arrived := _players.has(target)
	for key: String in _players.keys():
		var gain: float = _gains[key]
		if key == target or arrived:
			gain = move_toward(gain, 1.0 if key == target else 0.0, delta / FADE)
		_gains[key] = gain
		var p: AudioStreamPlayer = _players[key]
		if gain <= 0.0 and key != target:
			p.stop()
			p.queue_free()
			_players.erase(key)
			_gains.erase(key)
		else:
			p.volume_db = linear_to_db(maxf(sin(gain * PI * 0.5), 0.0001))
	var wanted := _threat if _place in ["surface", "deep"] else 0.0
	_threat_gain = move_toward(_threat_gain, wanted, delta / (1.2 if wanted > _threat_gain else 3.0))
	if _threat_gain > 0.0 and _threat_player == null and _streams.has("threat"):
		_threat_player = _make_player("threat")
	if _threat_player != null:
		if _threat_gain <= 0.0:
			_threat_player.stop()
			_threat_player.queue_free()
			_threat_player = null
		else:
			_threat_player.volume_db = linear_to_db(maxf(_threat_gain * 0.9, 0.0001))


func _start_player(key: String) -> void:
	_players[key] = _make_player(key)
	_gains[key] = 0.0


## Every stem has the same length and tempo, so a new one starts where the
## playing ones are and the beat carries across the cross-fade.
func _make_player(key: String) -> AudioStreamPlayer:
	var at := 0.0
	for other: AudioStreamPlayer in _players.values():
		if other.playing:
			at = fmod(other.get_playback_position(), LOOP)
			break
	var p := AudioStreamPlayer.new()
	p.bus = BUS
	p.stream = _streams[key]
	p.volume_db = -80.0
	add_child(p)
	p.play(at)
	return p


func _pump_jobs() -> void:
	if _job_id >= 0:
		if not WorkerThreadPool.is_task_completed(_job_id):
			return
		WorkerThreadPool.wait_for_task_completion(_job_id)
		var data: Dictionary = _job_result
		_job_id = -1
		_job_key = ""
		_job_result = {}
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = RATE
		w.stereo = false
		w.data = data["bytes"]
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(data["samples"])
		var key: String = str(data["key"])
		_streams[key] = w
		timings[key] = int(data["ms"])
		print_verbose("Music stem %s synthesised in %d ms" % [key, int(data["ms"])])
	if _queue.is_empty():
		# Idle: prepare the places the pilot is most likely to go next.
		for next: String in ["station", "flight"]:
			if not _streams.has(next):
				_queue.append(next)
				break
		if _queue.is_empty():
			return
	var key: String = _queue.pop_front()
	var parts := key.split(":")
	var data := {"key": key, "place": parts[0], "world": int(parts[1]) if parts.size() > 1 else 0, "bytes": PackedByteArray(), "samples": 0, "ms": 0}
	_job_key = key
	_job_result = data
	_job_id = WorkerThreadPool.add_task(_build.bind(data), false, "Music stem")


## Runs on a worker thread: touches only packed arrays and its own result
## dictionary, which the main thread does not read until the task completes.
func _build(data: Dictionary) -> void:
	var started := Time.get_ticks_usec()
	var samples := render(str(data["place"]), int(data["world"]))
	data["bytes"] = encode(samples)
	data["samples"] = samples.size()
	data["ms"] = (Time.get_ticks_usec() - started) / 1000


# --- Synthesis (pure functions) ---------------------------------------------------

## One context's looping stem as mono samples at RATE. Deterministic: the same
## place, world and length always give the same samples.
static func render(place: String, world_id := 0, seconds := LOOP) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(int(seconds * RATE))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%d" % [place, world_id])
	var level := -21.0
	match place:
		"title":
			_station(buf, rng, true)
		"station":
			_station(buf, rng, false)
		"surface":
			_surface(buf, rng, world_id)
		"deep":
			_deep(buf, rng, world_id)
			level = -22.0
		"flight":
			_flight(buf, rng)
		"finale":
			_finale(buf, rng)
		"threat":
			_threat_pulse(buf, rng)
			level = -24.0
	_normalize(buf, level, 0.8)
	return buf


static func encode(samples: PackedFloat32Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	return bytes


## Warm pad progression (F major, I–vi–IV–V–iii–IV) with a soft bell line. The
## title variant holds each chord two bars and rings fewer, higher bells.
static func _station(buf: PackedFloat32Array, rng: RandomNumberGenerator, title: bool) -> void:
	var scale: Array = SCALES["ionian"]
	var root := 53
	var chords := [0, 0, 3, 3, 5, 4] if title else [0, 5, 3, 4, 2, 3]
	for bar in 6:
		var d: int = chords[bar]
		if title and bar % 2 == 1:
			continue
		var hold := BAR * (2.0 if title else 1.0)
		var t := bar * BAR - 0.4
		_chord(buf, scale, root, d, t, hold, 0.075, 1.6, 2.0)
		_pad(buf, t, hold, _hz(_degree(scale, root - 12, d)), 0.07, 1.2, 1.8)
		var bells := 1 if title else 2
		for k in bells:
			if rng.randf() < (0.55 if title else 0.75):
				var beat := float(rng.randi_range(0, 3)) + (0.5 if rng.randf() < 0.3 else 0.0)
				var note := _degree(scale, root + (24 if title else 12), d + 2 * rng.randi_range(0, 2))
				_voice(buf, bar * BAR + beat * BEAT, 0.0, _hz(note), 0.06, 0.004, 3.2, BELL)
	if title:
		_drone(buf, _hz(root - 12), 0.035, 1)
	_lowpass(buf, 3200.0)
	_echo(buf, BEAT * 0.75, 0.38, 0.4)
	_echo(buf, 0.113, 0.3, 0.2)


## A drone on the world's root and fifth and a sparse plucked arpeggio walking
## the world's mode, with a faint modal pad every third bar.
static func _surface(buf: PackedFloat32Array, rng: RandomNumberGenerator, world_id: int) -> void:
	var spec: Array = WORLDS[clampi(world_id, 0, WORLDS.size() - 1)]
	var scale: Array = SCALES[spec[1]]
	var base := 36 + int(spec[0])
	_drone(buf, _hz(base), 0.07, 1)
	_drone(buf, _hz(base + 7), 0.035, 2)
	_drone(buf, _hz(base + 12), 0.025, 3)
	var step := rng.randi_range(0, 4)
	for bar in 6:
		for slot in 8:
			if rng.randf() > (0.5 if slot % 2 == 0 else 0.25):
				continue
			var move: int = [-2, -1, 1, 2, 1, -1][rng.randi_range(0, 5)]
			step = clampi(step + move, 0, 9)
			_voice(buf, bar * BAR + slot * BEAT * 0.5, 0.0, _hz(_degree(scale, base + 24, step)), 0.085, 0.006, 1.8, PLUCK)
		if bar % 3 == 1:
			for d in [0, 3, 6]:
				_pad(buf, bar * BAR, BAR * 1.5, _hz(_degree(scale, base + 24, d)), 0.03, 2.0, 2.5)
	_lowpass(buf, 2600.0)
	_echo(buf, BEAT * 0.75, 0.36, 0.38)
	_echo(buf, 0.137, 0.32, 0.22)


## Deep under rock: a low drone, a slow sub pulse every two beats and an
## occasional distant bell, all behind a dark filter.
static func _deep(buf: PackedFloat32Array, rng: RandomNumberGenerator, world_id: int) -> void:
	var spec: Array = WORLDS[clampi(world_id, 0, WORLDS.size() - 1)]
	var scale: Array = SCALES[spec[1]]
	var base := 36 + int(spec[0])
	_drone(buf, _hz(base - 12), 0.09, 1)
	_drone(buf, _hz(base), 0.05, 2)
	_drone(buf, _hz(_degree(scale, base, 2)), 0.022, 3)
	for beat in range(0, 24, 2):
		_thump(buf, beat * BEAT, maxf(_hz(base - 12), 41.0), 0.16, 5.0)
	for bar in 6:
		if rng.randf() < 0.5:
			var at := bar * BAR + float(rng.randi_range(0, 3)) * BEAT
			_voice(buf, at, 0.0, _hz(_degree(scale, base + 24, rng.randi_range(0, 6))), 0.07, 0.01, 4.0, BELL)
	_lowpass(buf, 950.0)
	_echo(buf, BEAT * 1.5, 0.45, 0.45)
	_echo(buf, 0.171, 0.35, 0.25)


## Flight: a floating lydian pad (A lydian, I–II–vi–II–I–V) over a gentle
## eighth-note pulse arpeggio on the chord tones.
static func _flight(buf: PackedFloat32Array, _rng: RandomNumberGenerator) -> void:
	var scale: Array = SCALES["lydian"]
	var root := 57
	var chords := [0, 1, 5, 1, 0, 4]
	var shape := [0, 2, 4, 7, 9, 7, 4, 2]
	for bar in 6:
		var d: int = chords[bar]
		var t := bar * BAR - 0.4
		_chord(buf, scale, root - 12, d, t, BAR, 0.065, 1.4, 1.8)
		for slot in 8:
			var amp := 0.05 if slot % 2 == 0 else 0.032
			_voice(buf, bar * BAR + slot * BEAT * 0.5, 0.0, _hz(_degree(scale, root + 12, d + int(shape[slot]))), amp, 0.006, 0.7, PLUCK)
	_drone(buf, _hz(root - 24), 0.04, 1)
	_lowpass(buf, 3000.0)
	_echo(buf, BEAT * 0.75, 0.32, 0.35)


## The finale: a slow swelling build in D major, IV – V(sus) – V – I, growing
## louder and wider until it resolves with a cascade of bells.
static func _finale(buf: PackedFloat32Array, _rng: RandomNumberGenerator) -> void:
	var scale: Array = SCALES["ionian"]
	var root := 50
	_drone(buf, _hz(root - 12), 0.05, 1)
	_chord(buf, scale, root, 3, -0.4, BAR * 2.0, 0.045, 3.0, 2.2)
	_pad(buf, BAR * 2.0 - 0.4, BAR, _hz(_degree(scale, root, 4)), 0.06, 1.5, 1.5)
	_pad(buf, BAR * 2.0 - 0.4, BAR, _hz(_degree(scale, root, 7)), 0.06, 1.5, 1.5) # sus4
	_pad(buf, BAR * 2.0 - 0.4, BAR, _hz(_degree(scale, root, 8)), 0.06, 1.5, 1.5)
	_chord(buf, scale, root, 4, BAR * 3.0 - 0.4, BAR, 0.07, 1.0, 1.6)
	_pad(buf, BAR * 2.0 - 0.4, BAR * 2.0, _hz(_degree(scale, root - 12, 4)), 0.08, 2.0, 1.6)
	_chord(buf, scale, root, 0, BAR * 4.0 - 0.2, BAR * 2.0 - 0.6, 0.085, 0.8, 2.6)
	_chord(buf, scale, root + 12, 0, BAR * 4.0, BAR * 2.0 - 0.8, 0.045, 1.2, 2.4)
	_pad(buf, BAR * 4.0 - 0.2, BAR * 2.0 - 0.6, _hz(root - 12), 0.09, 0.8, 2.6)
	for k in 6:
		_voice(buf, BAR * 4.0 + k * BEAT * 0.5, 0.0, _hz(_degree(scale, root + 24, 7 - k)), 0.05, 0.004, 3.5, BELL)
	_lowpass(buf, 3600.0)
	_echo(buf, BEAT * 0.75, 0.4, 0.42)
	_echo(buf, 0.127, 0.3, 0.22)


## Threat: a muted heartbeat, a low sine thump and a breath of filtered noise.
static func _threat_pulse(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	for beat in 24:
		var t := beat * BEAT
		_thump(buf, t, 58.0, 0.5, 9.0)
		_thump(buf, t + 0.24, 52.0, 0.3, 11.0)
		_hiss(buf, rng, t, 0.16, 380.0, 0.35)
	_lowpass(buf, 700.0)


# --- Instruments ------------------------------------------------------------------

static func _hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


## The note `d` steps up `scale` from `root` (a MIDI note), across octaves.
static func _degree(scale: Array, root: int, d: int) -> float:
	var size := scale.size()
	var octave := floori(float(d) / size)
	return float(root + 12 * octave + int(scale[d - octave * size]))


## A triad on scale step `d`, each note a chorused pad voice.
static func _chord(buf: PackedFloat32Array, scale: Array, root: int, d: int, start: float, hold: float, amp: float, attack: float, release: float) -> void:
	for step in [0, 2, 4]:
		_pad(buf, start, hold, _hz(_degree(scale, root, d + int(step))), amp, attack, release)


## A warm pad note: two voices detuned by about four cents each way, each a
## fundamental with a soft octave, all four sines in one pass.
static func _pad(buf: PackedFloat32Array, start: float, hold: float, hz: float, amp: float, attack: float, release: float) -> void:
	var n := buf.size()
	var first := int(start * RATE)
	if first >= n:
		return
	first = posmod(first, n)
	var total := mini(int((maxf(hold, 0.0) + attack + release) * RATE), n)
	var rise := int(attack * RATE)
	var fall := int(release * RATE)
	var wa := TAU * hz * 1.0025 / RATE
	var wb := TAU * hz * 0.9975 / RATE
	var ca := 2.0 * cos(wa)
	var cb := 2.0 * cos(wb)
	var ca2 := 2.0 * cos(wa * 2.0)
	var cb2 := 2.0 * cos(wb * 2.0)
	var a1 := sin(-wa)
	var a2 := sin(-2.0 * wa)
	var b1 := sin(-wb)
	var b2 := sin(-2.0 * wb)
	var h1 := sin(-2.0 * wa + 0.7)
	var h2 := sin(-4.0 * wa + 0.7)
	var g1 := sin(-2.0 * wb + 1.9)
	var g2 := sin(-4.0 * wb + 1.9)
	var level := amp * 0.5
	var i := first
	for k in total:
		var a := ca * a1 - a2
		a2 = a1
		a1 = a
		var b := cb * b1 - b2
		b2 = b1
		b1 = b
		var h := ca2 * h1 - h2
		h2 = h1
		h1 = h
		var g := cb2 * g1 - g2
		g2 = g1
		g1 = g
		var e := level
		if k < rise:
			e *= float(k) / rise
		elif k > total - fall:
			e *= float(total - k) / fall
		buf[i] += (a + b + 0.16 * (h + g)) * e
		i += 1
		if i == n:
			i = 0


## One additive note. partials: [ratio, gain, decay per second]. Sines come
## from a two-multiply recurrence, and notes past the end wrap to the start so
## the stem loops seamlessly.
static func _voice(buf: PackedFloat32Array, start: float, hold: float, hz: float, amp: float, attack: float, release: float, partials: Array) -> void:
	var n := buf.size()
	var first := int(start * RATE)
	if first >= n:
		return
	first = posmod(first, n)
	var total := mini(int((maxf(hold, 0.0) + attack + release) * RATE), n)
	var rise := 1.0 / maxf(attack * RATE, 1.0)
	var fall := 1.0 / maxf(release * RATE, 1.0)
	for partial: Array in partials:
		var f: float = hz * float(partial[0])
		if f > RATE * 0.45:
			continue
		var w := TAU * f / RATE
		var c := 2.0 * cos(w)
		var y1 := sin(-w)
		var y2 := sin(-2.0 * w)
		var gain: float = amp * float(partial[1])
		var fade := exp(-float(partial[2]) / RATE)
		var i := first
		for k in total:
			var y := c * y1 - y2
			y2 = y1
			y1 = y
			buf[i] += y * gain * minf(1.0, k * rise) * minf(1.0, (total - k) * fall)
			gain *= fade
			i += 1
			if i == n:
				i = 0


## A continuous tone over the whole stem with a slow swell that completes
## `cycles` times per stem. The pitch is rounded so it loops without a seam.
static func _drone(buf: PackedFloat32Array, hz: float, amp: float, cycles: int) -> void:
	var n := buf.size()
	var length := float(n) / RATE
	var f := maxf(1.0, roundf(hz * length)) / length
	var w := TAU * f / RATE
	var c := 2.0 * cos(w)
	var y1 := sin(-w)
	var y2 := sin(-2.0 * w)
	var detune := TAU * (f + 2.0 / length) / RATE
	var c2 := 2.0 * cos(detune)
	var z1 := sin(-detune)
	var z2 := sin(-2.0 * detune)
	var lw := TAU * cycles / float(n)
	var lc := 2.0 * cos(lw)
	var l1 := cos(-lw)
	var l2 := cos(-2.0 * lw)
	for i in n:
		var y := c * y1 - y2
		y2 = y1
		y1 = y
		var z := c2 * z1 - z2
		z2 = z1
		z1 = z
		var l := lc * l1 - l2
		l2 = l1
		l1 = l
		buf[i] += (y + z * 0.6) * amp * (0.7 - 0.3 * l)


## A soft low thump: a sine falling slightly in pitch with a quick decay.
static func _thump(buf: PackedFloat32Array, start: float, hz: float, amp: float, decay: float) -> void:
	var n := buf.size()
	var first := int(start * RATE)
	if first >= n:
		return
	var total := mini(int(5.0 / decay * RATE), n)
	var phase := 0.0
	var i := first
	for k in total:
		var t := float(k) / RATE
		phase += hz * (1.0 + 0.6 * exp(-t * 30.0)) / RATE
		buf[i] += sin(phase * TAU) * amp * exp(-t * decay) * minf(1.0, t * 400.0)
		i += 1
		if i == n:
			i = 0


static func _hiss(buf: PackedFloat32Array, rng: RandomNumberGenerator, start: float, length: float, cutoff: float, amp: float) -> void:
	var n := buf.size()
	var first := int(start * RATE)
	if first >= n:
		return
	var total := mini(int(length * RATE), n)
	var a := clampf(cutoff / RATE * TAU, 0.0, 1.0)
	var lp := 0.0
	var i := first
	for k in total:
		lp += (rng.randf_range(-1.0, 1.0) - lp) * a
		var t := float(k) / total
		buf[i] += lp * amp * 3.0 * (1.0 - t) * (1.0 - t)
		i += 1
		if i == n:
			i = 0


## One-pole low-pass, warmed on the stem's tail so the loop point stays smooth.
static func _lowpass(buf: PackedFloat32Array, cutoff: float) -> void:
	var n := buf.size()
	var a := 1.0 - exp(-TAU * cutoff / RATE)
	var lp := 0.0
	for i in range(maxi(0, n - 2048), n):
		lp += (buf[i] - lp) * a
	for i in n:
		lp += (buf[i] - lp) * a
		buf[i] = lp


## A feedback echo whose tail wraps around the loop. The second pass picks up
## the echoes of the stem's end that ring into its start.
static func _echo(buf: PackedFloat32Array, delay: float, feedback: float, mix: float) -> void:
	var n := buf.size()
	var d := int(delay * RATE)
	if d <= 0 or d >= n:
		return
	var wet := PackedFloat32Array()
	wet.resize(n)
	for _round in 2:
		var j := n - d
		for i in n:
			wet[i] = (buf[j] + wet[j]) * feedback
			j += 1
			if j == n:
				j = 0
	for i in n:
		buf[i] += wet[i] * mix


## Scale to a target RMS level in dBFS, never letting the peak pass `ceiling`.
static func _normalize(buf: PackedFloat32Array, level_db: float, ceiling: float) -> void:
	var peak := 0.0
	var energy := 0.0
	for s in buf:
		peak = maxf(peak, absf(s))
		energy += s * s
	if peak <= 0.0:
		return
	var rms := sqrt(energy / buf.size())
	var gain := minf(db_to_linear(level_db) / rms, ceiling / peak)
	for i in buf.size():
		buf[i] *= gain
