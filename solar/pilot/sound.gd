extends Node
## Small synthesized contact and engine loops keep the flight audio self-contained.

const RATE := 16000
var _motor := AudioStreamPlayer.new()
var _impact := AudioStreamPlayer.new()
var _demand := 0.0
var _pitch := 1.0

func _ready() -> void:
	_motor.stream = _render(true)
	_motor.bus = "Vehicles"
	_motor.volume_db = -68.0
	add_child(_motor)
	_impact.stream = _render(false)
	_impact.bus = "Tools"
	_impact.volume_db = -24.0
	add_child(_impact)

func _render(loop: bool) -> AudioStreamWAV:
	var frames := RATE if loop else int(RATE*.24)
	var bytes := PackedByteArray()
	bytes.resize(frames*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7169
	var low_noise := 0.0
	for i in range(frames):
		var t := float(i)/RATE
		low_noise = lerpf(low_noise,rng.randf_range(-1,1),.11)
		var v: float
		if loop:
			v = sin(TAU*49.0*t + .36*sin(TAU*7.0*t))*.22 + sin(TAU*98.0*t)*.13 + low_noise*.32
			# Taper only the random component at the join. All oscillators end in phase.
			if i < 140 or i > frames-140:
				v *= minf(1.0,float(mini(i,frames-i))/140.0)
		else:
			v = .40*sin(TAU*(96.0*t + 2.6*(1.0-exp(-40.0*t))))*exp(-29.0*t)
			v += .36*sin(TAU*713.0*t)*exp(-41.0*t) + .55*low_noise*exp(-17.0*t)
		bytes.encode_s16(i*2,int(clampf(v,-1,1)*28000))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = bytes
	if loop:
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clip.loop_end = frames
	return clip

func power(amount: float, mode: String) -> void:
	_demand = clampf(amount, 0.0, 1.0)
	var base := .85 if mode == "hovercraft" else 1.3 if mode == "foot" else .67
	_pitch = base + _demand * .31

func _process(delta: float) -> void:
	var audible := _demand > .025
	var target := lerpf(-35.0, -24.0, _demand) if audible else -68.0
	if audible and not _motor.playing:
		_motor.volume_db = -68.0
		_motor.play()
	_motor.volume_db = move_toward(_motor.volume_db, target, delta * (150.0 if audible else 110.0))
	_motor.pitch_scale = lerpf(_motor.pitch_scale, _pitch, 1.0 - exp(-delta * 7.0))
	if not audible and _motor.volume_db <= -67.9:
		_motor.stop()

func strike() -> void:
	if not _impact.playing:
		_impact.play()
