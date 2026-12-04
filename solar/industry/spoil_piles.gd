extends RefCounted
## Loose yield is kept once, in planet-local piles. Only collecting a pile
## awards cargo, saleable resources and collection XP.
const Catalog = preload("res://solar/economy/catalog.gd")
const Specimen = preload("res://solar/industry/mineral_sample.gd")
const LAYER := 4
const MERGE_DISTANCE := 2.0
const OFFSETS := [Vector3(-.17,0,.10), Vector3(.14,.03,.09), Vector3(.03,.09,-.14)]

var _piles := {}

static func remainder(yielded: Dictionary, taken: Dictionary) -> Dictionary:
	var rest := {}
	for id in yielded:
		if not yielded[id] is int: continue
		var quantity := int(yielded[id]) - int(taken.get(id, 0))
		if quantity > 0 and Catalog.ORES.has(id):
			rest[id] = quantity
	return rest

static func units(ore: Dictionary) -> int:
	var total := 0
	for count in ore.values():
		total += int(count)
	return total

func deposit(world, body: int, from: Vector3, ore: Dictionary) -> void:
	if ore.is_empty(): return
	var terrain: Node3D = world.bodies[body]
	var local := terrain.to_local(from)
	var landing := _resting_place(terrain,local)
	var pile: StaticBody3D = null
	for candidate: StaticBody3D in _piles:
		if candidate.get_parent() == terrain and Vector3(candidate.get_meta("rest")).distance_squared_to(landing) <= MERGE_DISTANCE * MERGE_DISTANCE:
			pile = candidate
			break
	if not pile:
		pile = _make(terrain, body, landing)
	var stock: Dictionary = _piles[pile]
	for id in ore:
		stock[id] = int(stock.get(id,0)) + int(ore[id])
	_display(pile)
	var chip: MeshInstance3D = pile.get_node("EjectedChip")
	if chip.visible: return
	chip.mesh = Specimen.mesh_for(str(ore.keys()[0]))
	chip.position = pile.to_local(from)
	chip.visible = true
	var flight := pile.create_tween()
	var start := chip.position
	var duration := clampf(.2+sqrt(start.length())*.18,.32,1.5)
	flight.tween_method(func(t: float):
		chip.position = start.lerp(Vector3.ZERO,t) + Vector3.UP * (.32*sin(PI*t))
		chip.rotation.x = t*2.8, 0.0,1.0,duration)
	flight.tween_callback(chip.hide)

# Intersect the edited field from the release point, including inside caves.
# A ray from orbit would catch the roof. Collision meshes may be a frame behind.
func _resting_place(terrain, release: Vector3) -> Vector3:
	var up := release.normalized()
	var high := release.length()
	if high < .1: return release
	for step in 6:
		if terrain._sample(up*high) < terrain.ISO: break
		high += .5
	var low := high - .5
	while low > 0 and terrain._sample(up*low) < terrain.ISO:
		high = low
		low -= .5
	if low <= 0: return up * .16
	for step in 5:
		var mid := (high+low)*.5
		if terrain._sample(up*mid) >= terrain.ISO: low = mid
		else: high = mid
	return up * ((low+high)*.5+.15)

func _settle(pockets: PackedVector3Array, brush: float, terrain: Node3D) -> void:
	var reach := brush + 1.25
	for pile: StaticBody3D in _piles:
		if pile.get_parent() != terrain: continue
		var old: Vector3 = pile.get_meta("rest")
		for cut in pockets:
			if cut.distance_squared_to(old) > reach*reach: continue
			var next := _resting_place(terrain,old)
			var fall := old.distance_to(next)
			if fall > .08:
				if pile.has_meta("fall"):
					var prior: Tween = pile.get_meta("fall")
					prior.kill()
				var tween := pile.create_tween()
				pile.set_meta("rest",next)
				pile.set_meta("fall",tween)
				tween.tween_property(pile,"position",next,minf(.95,sqrt(fall)*.32)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			break

func _make(terrain: Node3D, body: int, local: Vector3) -> StaticBody3D:
	var pile := StaticBody3D.new()
	pile.name = "LooseOre"
	pile.collision_layer = LAYER
	pile.collision_mask = 0
	pile.set_meta("spoil_world",body)
	pile.set_meta("rest",local)
	var on_cut := _settle.bind(terrain)
	if not terrain.is_connected("excavated",on_cut):
		terrain.connect("excavated",on_cut)
	terrain.add_child(pile)
	pile.position = local
	var up := local.normalized()
	if not up.is_zero_approx():
		pile.quaternion = Quaternion(Vector3.UP,up)
	var shape := CollisionShape3D.new()
	var bounds := SphereShape3D.new()
	bounds.radius = .47
	shape.shape = bounds
	pile.add_child(shape)
	for offset: Vector3 in OFFSETS:
		var piece := MeshInstance3D.new()
		piece.position = offset
		piece.scale = Vector3.ONE * 1.65
		piece.rotation.y = offset.x * 13.0
		pile.add_child(piece)
	var chip := MeshInstance3D.new()
	chip.name = "EjectedChip"
	chip.hide()
	pile.add_child(chip)
	_piles[pile] = {}
	pile.tree_exiting.connect(func(): _piles.erase(pile),CONNECT_ONE_SHOT)
	return pile

func _display(pile: StaticBody3D) -> void:
	var ores: Array = _piles[pile].keys()
	ores.sort_custom(func(a, b): return int(Catalog.ORES[a].price) > int(Catalog.ORES[b].price))
	for i in OFFSETS.size():
		var piece: MeshInstance3D = pile.get_child(i+1)
		piece.mesh = Specimen.mesh_for(ores[i % ores.size()])

func has_piles() -> bool:
	return not _piles.is_empty()

func amount(pile: Object) -> int:
	return units(_piles.get(pile,{}))

func collect(pile: Object, economy) -> String:
	var stock: Dictionary = _piles[pile]
	var taken: Dictionary = economy.collect(stock, int(pile.get_meta("spoil_world")))
	var remaining := remainder(stock, taken)
	if remaining.is_empty():
		_remove(pile)
	else:
		_piles[pile] = remaining
		_display(pile)
	if taken.is_empty(): return "Pack full · %d units remain in the pile" % units(remaining)
	return "Recovered %d loose ore · %d left" % [units(taken),units(remaining)]

func _remove(pile: StaticBody3D) -> void:
	_piles.erase(pile)
	pile.collision_layer = 0
	pile.hide()
	pile.queue_free()

func retire_body(body: int) -> void:
	for pile: StaticBody3D in _piles.keys():
		if pile.get_meta("spoil_world") == body:
			_remove(pile)

func serialize() -> Array:
	var data := []
	for pile: StaticBody3D in _piles:
		data.append({"body":pile.get_meta("spoil_world"),"local":pile.get_meta("rest"),"ore":_piles[pile].duplicate()})
	return data

func restore(world, data: Array) -> void:
	for pile: StaticBody3D in _piles.keys():
		_remove(pile)
	for entry in data:
		if not entry is Dictionary: continue
		var body := int(entry.get("body",-1))
		var local = entry.get("local")
		if body < 0 or body >= world.body_count() or not local is Vector3 or not local.is_finite(): continue
		if world.is_fractured(body) or not entry.get("ore") is Dictionary: continue
		var stock := remainder(entry.ore,{})
		if stock.is_empty(): continue
		var pile := _make(world.bodies[body],body,local)
		_piles[pile] = stock
		_display(pile)
