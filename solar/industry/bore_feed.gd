extends Node3D
## A returning sample becomes visible only after the density field yielded that
## mineral. The hopper and freight simulation retain ownership of every unit.
const Sample = preload("res://solar/industry/mineral_sample.gd")
const DURATION := 0.46
const LIMIT := 3
var _chips: Array[MeshInstance3D] = []
var _ages: Array[float] = []

func _ready() -> void:
	set_process(false)

func cut(obtained: Dictionary) -> void:
	var index := 0
	for ore: String in obtained:
		if int(obtained[ore]) < 1: continue
		if index == LIMIT: break
		if index >= _chips.size():
			var chip := MeshInstance3D.new()
			_chips.append(chip)
			_ages.append(DURATION)
			add_child(chip)
		var chip := _chips[index]
		chip.mesh = Sample.mesh_for(ore)
		chip.position = Vector3(0,.14,0)
		chip.scale = Vector3.ONE*.74
		chip.show()
		_ages[index] = -index*.046
		index += 1
	if index: set_process(true)

func _process(delta: float) -> void:
	var live := false
	for i in _chips.size():
		_ages[i] += delta
		var t := clampf(_ages[i]/DURATION,0.0,1.0)
		var chip := _chips[i]
		chip.visible = _ages[i] >= 0.0 and t < 1.0
		if t >= 1.0: continue
		live = true
		var x := (i-0.7)*.13*sin(t*PI)
		chip.position = Vector3(x,lerpf(.14,.80,t)+.45*sin(t*PI),.03+.59*t)
		chip.rotation = Vector3(.5+t*2.0,i+t*3.2,0)
	if not live: set_process(false)
