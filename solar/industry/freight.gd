extends RefCounted
## Topology is rebuilt on construction/removal. Each one-second dispatch shares
## capacity across all bores, with atomic source-to-stockpile transfers.
const Plans = preload("res://solar/industry/blueprints.gd")
const REACH := 3.5
var nodes := {}
var edges := {}
var bins := {}
var reachable := {}
var dirty := true
var turn := 0
var economy
var online: Material
var standby: Material
var busy: Material

func _cell(point: Vector3) -> Vector3i:
	return Vector3i((point/REACH).floor())

func _near(point: Vector3) -> Array:
	var found := []
	var cell := _cell(point)
	for x in range(-1,2):
		for y in range(-1,2):
			for z in range(-1,2):
				for id in bins.get(cell+Vector3i(x,y,z),[]):
					var other: StaticBody3D = nodes[id]
					if point.distance_squared_to(other.global_position) <= REACH*REACH:
						found.append(id)
	return found

func port_accepts(kind: String, dir: Vector3, output: bool) -> bool:
	if absf(dir.y) > .59: return false
	if kind in ["collector","junction"]: return true
	if kind == "depot": return not output
	var forward := -dir.z
	if kind == "inlet": return output and forward > .73
	if output and kind in ["splitter","outlet"]: return forward > .73 or absf(dir.x) > .73
	if not output and kind == "merger": return forward < -.73 or absf(dir.x) > .73
	return forward > .73 if output else forward < -.73

func rebuild(pieces: Array) -> void:
	nodes.clear()
	edges.clear()
	bins.clear()
	reachable.clear()
	for part: StaticBody3D in pieces:
		if part.get_meta("kit") not in Plans.LINKS: continue
		var id: int = part.get_meta("site")
		nodes[id] = part
		edges[id] = []
		var cell := _cell(part.global_position)
		if not bins.has(cell): bins[cell] = []
		bins[cell].append(id)
	var reverse := {}
	for id in nodes:
		reverse[id] = []
	for id in nodes:
		var part: StaticBody3D = nodes[id]
		for other_id in _near(part.global_position):
			if other_id == id: continue
			var other: StaticBody3D = nodes[other_id]
			if part.get_meta("home_body") != other.get_meta("home_body"): continue
			var dir := part.global_position.direction_to(other.global_position)
			if port_accepts(part.get_meta("kit"),part.global_basis.inverse()*dir,true) and port_accepts(other.get_meta("kit"),other.global_basis.inverse()*-dir,false):
				edges[id].append(other_id)
				reverse[other_id].append(id)
	# Reverse traversal marks every port with a possible route through a collector.
	var queue := []
	var seen := {}
	for id in nodes:
		if nodes[id].get_meta("kit") == "depot":
			queue.append(Vector2i(id,0))
	var cursor := 0
	while cursor < queue.size():
		var state: Vector2i = queue[cursor]
		cursor += 1
		if seen.has(state): continue
		seen[state] = true
		var collected: bool = state.y == 1 or nodes[state.x].get_meta("kit") == "collector"
		if collected or nodes[state.x].get_meta("kit") == "depot":
			reachable[state.x] = true
		for prev in reverse[state.x]:
			queue.append(Vector2i(prev,int(collected)))
	dirty = false

static func quantity(stock: Dictionary) -> int:
	var total := 0
	for count in stock.values(): total += int(count)
	return total

func capacity() -> int:
	return maxi(1, roundi(economy.stat("storage_capacity"))) if economy else 96

func free_space(part: StaticBody3D) -> int:
	return maxi(0, capacity() - quantity(part.get_meta("freight")) - quantity(part.get_meta("deposited")))

func _route(start: int, ore: String, remaining: Dictionary) -> Array:
	var first := Vector2i(start,0)
	var queue := [first]
	var parents := {first:Vector2i(-1,-1)}
	var cursor := 0
	while cursor < queue.size():
		var state: Vector2i = queue[cursor]
		cursor += 1
		var part: StaticBody3D = nodes[state.x]
		var kind: String = part.get_meta("kit")
		if remaining[state.x] <= 0: continue
		if kind == "filter" and part.get_meta("filter","") not in ["",ore]: continue
		if kind == "depot":
			if state.y == 0 or free_space(part) <= 0: continue
			var path := []
			while state.x >= 0:
				path.append(state.x)
				state = parents[state]
			path.reverse()
			return path
		var nexts: Array = edges[state.x]
		for i in nexts.size():
			var next_id: int = nexts[(i+turn)%nexts.size()]
			var next := Vector2i(next_id,1 if state.y == 1 or kind == "collector" else 0)
			if not parents.has(next):
				parents[next] = state
				queue.append(next)
	return []

func _set_signal(part: StaticBody3D, status: String, mat: Material) -> void:
	if part.get_meta("status","") == status: return
	part.set_meta("status",status)
	var lamp: MeshInstance3D = part.get_meta("signal_lamp")
	lamp.material_override = mat

func dispatch(pieces: Array, sources: Array) -> void:
	if dirty: rebuild(pieces)
	if nodes.is_empty(): return
	var remaining := {}
	var moved := {}
	var rate := maxf(1.0, economy.stat("freight_rate"))
	for id in nodes:
		var kind: String = nodes[id].get_meta("kit")
		var throughput := 2 if kind == "belt" else (5 if kind == "pipe" else 8)
		remaining[id] = maxi(1, int(rate*throughput))
	for i in sources.size():
		var site: Dictionary = sources[(turn+i)%sources.size()]
		if site.hopper.is_empty() or site.get("stop","") == "Foundation excavated": continue
		var nearby := _near(site.pos)
		for intake in nearby:
			var part: StaticBody3D = nodes[intake]
			if not reachable.has(intake) or part.get_meta("kit") != "inlet" or part.get_meta("home_body") != site.body:
				continue
			var ores: Array = site.hopper.keys()
			for j in ores.size():
				var ore: String = ores[(turn+j)%ores.size()]
				while int(site.hopper.get(ore,0)) > 0 and remaining[intake] > 0:
					var path := _route(intake,ore,remaining)
					if path.is_empty(): break
					var dest: StaticBody3D = nodes[path.back()]
					var amount := mini(int(site.hopper[ore]),free_space(dest))
					var unique_path := {}
					for id in path:
						unique_path[id] = true
						amount = mini(amount,remaining[id])
					for id in unique_path:
						remaining[id] -= amount
						moved[id] = true
					var stock: Dictionary = dest.get_meta("freight")
					stock[ore] = int(stock.get(ore,0)) + amount
					economy.record_export(amount)
					site.hopper[ore] -= amount
					if site.hopper[ore] == 0: site.hopper.erase(ore)
	for id in nodes:
		var part: StaticBody3D = nodes[id]
		if part.get_meta("kit") == "depot" and free_space(part) == 0:
			_set_signal(part,"Stockpile full",busy)
		elif moved.has(id):
			_set_signal(part,"Moving ore",online)
		elif reachable.has(id):
			_set_signal(part,"Connected · waiting for ore or downstream room",standby)
		else:
			_set_signal(part,"No route through a collector to storage",busy)
	turn += 1
