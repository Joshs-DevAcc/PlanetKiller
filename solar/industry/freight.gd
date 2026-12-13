extends RefCounted
## The hopper, traveling lot and stockpile own a unit in turn. Destination
## reservations leave room for arrivals even when the player deposits supplies.
const Beacon = preload("res://solar/industry/status_beacon.gd")
const Plans = preload("res://solar/industry/blueprints.gd")
const Ports = preload("res://solar/industry/belt_ports.gd")
const Rail = preload("res://solar/industry/conveyor_path.gd")
const Fittings = preload("res://solar/industry/fittings.gd")
const Catalog = preload("res://solar/economy/catalog.gd")
const REACH := 3.5
const DECK_HEIGHT := 0.49
const BASE_SPEED := 2.8
const PITCH := 0.5
const INTAKE_CAPACITY := 16

var nodes := {}
var edges := {}
var bins := {}
var _moving_ports: Array[int] = []
var _depots: Array[StaticBody3D] = []
var reachable := {}
var dirty := true
var turn := 0
var economy
var online: Material
var standby: Material
var busy: Material
var belt_distance := 0.0
var lots: Array[Dictionary] = []
var _feed: Array[Dictionary] = []
var reserved := {}
var salvage := {}
var _needs_reconcile := true
var _clock := 0.0
var _serial := 1
var _switches := {}
var _source_order := {}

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

# Connections are rigid within a planet. Update only the lookup cells a moving
# fitting crosses. Rebuilding the graph here would interrupt ore in transit.
func follow_worlds(previous: Array[Vector3], centers: Array[Vector3], sources: Array) -> void:
	if not dirty:
		for id in _moving_ports:
			var part: StaticBody3D = nodes[id]
			var old: Vector3i = part.get_meta("freight_cell")
			var cell := _cell(part.global_position)
			if old == cell: continue
			bins[old].erase(id)
			if bins[old].is_empty(): bins.erase(old)
			if not bins.has(cell): bins[cell] = []
			bins[cell].append(id)
			part.set_meta("freight_cell",cell)
	for site in sources:
		var old: Vector3 = site.previous_pos
		if old != site.pos and _source_order.has(old):
			_source_order[site.pos] = _source_order[old]
			_source_order.erase(old)
	for queue: Array in [lots,_feed]:
		for lot: Dictionary in queue:
			var body: int = lot.body
			if body <= 0: continue
			if not lot.has("local_source"):
				lot.local_source = Vector3(lot.source) - previous[body]
			lot.source = centers[body] + Vector3(lot.local_source)
			# Endpoints stay fixed for the entire leg. A waiting load may ride
			# a planet all the way around its orbit before a slot opens.
			if not lot.has("local_leg"):
				var anchors := {}
				for key in ["start","center","end"]:
					if lot.has(key): anchors[key] = Vector3(lot[key]) - previous[body]
				lot.local_leg = anchors
			for key in lot.local_leg:
				lot[key] = centers[body] + Vector3(lot.local_leg[key])
			if lot.get("last_carried") != lot.pos:
				lot.local_pos = Vector3(lot.pos)-previous[body]
			lot.pos = centers[body] + Vector3(lot.local_pos)
			lot.last_carried = lot.pos


func port_accepts(kind: String, dir: Vector3, output: bool) -> bool:
	return Ports.accepts(kind,dir,output)

func rebuild(pieces: Array) -> void:
	nodes.clear()
	edges.clear()
	bins.clear()
	reachable.clear()
	_moving_ports.clear()
	_depots.clear()
	var reverse := {}
	for part: StaticBody3D in pieces:
		if part.get_meta("kit") not in Plans.LINKS: continue
		var id: int = part.get_meta("site")
		nodes[id] = part
		edges[id] = []
		reverse[id] = []
		var cell := _cell(part.global_position)
		part.set_meta("freight_cell",cell)
		if not bins.has(cell): bins[cell] = []
		bins[cell].append(id)
	for id in nodes:
		var part: StaticBody3D = nodes[id]
		for next in _near(part.global_position):
			if next == id or not Ports.connects(part,nodes[next]): continue
			edges[id].append(next)
			reverse[next].append(id)
		# Saved splitter cursors index the exits. Spatial bins shift during
		# an orbit, so always order exits by persistent construction ID.
		edges[id].sort()
	# The graph is rigid until the next rebuild. Only intake sockets need
	# proximity lookups while planets move, not every individual belt.
	bins.clear()
	var queue := []
	for id in nodes:
		var part: StaticBody3D = nodes[id]
		var kind: String = part.get_meta("kit")
		if kind == "inlet" or (kind == "belt" and part.get_meta("coupled",false)):
			var cell: Vector3i = part.get_meta("freight_cell")
			if not bins.has(cell): bins[cell] = []
			bins[cell].append(id)
			if int(part.get_meta("home_body")) > 0: _moving_ports.append(id)
		if kind == "depot":
			_depots.append(part)
			reachable[id] = true
			queue.append(id)
	var cursor := 0
	while cursor < queue.size():
		var id: int = queue[cursor]
		cursor += 1
		for prev in reverse[id]:
			if not reachable.has(prev):
				reachable[prev] = true
				queue.append(prev)
	for id in _switches.keys():
		if not nodes.has(id): _switches.erase(id)
	dirty = false
	_needs_reconcile = true

static func quantity(stock: Dictionary) -> int:
	var total := 0
	for count in stock.values(): total += int(count)
	return total

func capacity() -> int:
	return maxi(1, roundi(economy.stat("storage_capacity"))) if economy else 96

func stored(part: StaticBody3D) -> int:
	return quantity(part.get_meta("freight")) + quantity(part.get_meta("deposited"))

func free_space(part: StaticBody3D) -> int:
	return maxi(0, capacity() - stored(part) - int(reserved.get(part.get_meta("site"),0)))

func rate() -> float:
	return maxf(1.0,economy.stat("freight_rate")) if economy else 1.0

func _accepts_ore(part: StaticBody3D, ore: String) -> bool:
	return part.get_meta("kit") != "filter" or part.get_meta("filter","") in ["",ore]

func _route(start: int, ore: String, used: Dictionary) -> PackedInt32Array:
	# Depth-first port selection honours each splitter's rotation even when
	# its branches have different lengths. Closed, full or filtered exits yield.
	var stack := [start]
	var parent := {start:-1}
	while not stack.is_empty():
		var id: int = stack.pop_back()
		if used.has(id) or not reachable.has(id): continue
		var part: StaticBody3D = nodes[id]
		if not _accepts_ore(part,ore): continue
		if part.get_meta("kit") == "depot":
			if free_space(part) <= 0: continue
			var path := PackedInt32Array()
			while id >= 0:
				path.append(id)
				id = parent[id]
			path.reverse()
			return path
		var nexts: Array = edges[id]
		for i in range(nexts.size()-1,-1,-1):
			var next: int = nexts[(int(_switches.get(id,0))+i)%nexts.size()]
			if not parent.has(next):
				parent[next] = id
				stack.append(next)
	return PackedInt32Array()

func _center(part: StaticBody3D) -> Vector3:
	return part.global_transform * (Vector3.UP*DECK_HEIGHT)

func _prepare_leg(lot: Dictionary) -> void:
	lot.erase("local_leg")
	var path: PackedInt32Array = lot.path
	var index: int = lot.index
	var part: StaticBody3D = nodes[path[index]]
	var at := _center(part)
	var target := at
	var up := part.global_basis.y
	if index + 1 < path.size():
		var next: StaticBody3D = nodes[path[index+1]]
		target = at.lerp(_center(next),.5)
		up = (up+next.global_basis.y).normalized()
	lot.end = target
	lot.end_up = up
	lot.center = at
	lot.straight = part.get_meta("kit") == "belt" and part.get_meta("bend",0) == 0
	if lot.straight:
		lot.length = maxf(.05,lot.start.distance_to(target))
		return
	var mid := _point(lot,part,.5)
	lot.length = maxf(.05,lot.start.distance_to(mid) + mid.distance_to(target))

func _point(lot: Dictionary, part: StaticBody3D, t: float) -> Vector3:
	var a: Vector3 = lot.start
	var b: Vector3 = lot.end
	if part.get_meta("kit") == "belt":
		var pose := part.global_transform
		var bend := int(part.get_meta("bend",0))
		var height := Vector3.UP*DECK_HEIGHT
		var offset_a := a - pose*(Rail.point(bend,0.0)+height)
		var offset_b := b - pose*(Rail.point(bend,1.0)+height)
		return pose*(Rail.point(bend,t)+height) + offset_a.lerp(offset_b,t)
	var center: Vector3 = lot.center
	return a.lerp(center,t).lerp(center.lerp(b,t),t)

func _make_lot(site: Dictionary, ore: String, path: PackedInt32Array, assayed: bool) -> Dictionary:
	var first: StaticBody3D = nodes[path[0]]
	var up := first.global_basis.y
	var mouth: Vector3 = site.pos + up*.8
	var rig := site.get("rig") as Node3D
	if is_instance_valid(rig):
		up = rig.global_basis.y
		mouth = rig.global_transform*Vector3(0,.80,.62)
	var lot := {"id":_serial,"body":int(site.body),"source":site.pos,"path":path,"assayed":assayed,
		"ore":ore,"amount":1,"index":0,"t":0.0,"start":mouth,"start_up":up,"pos":mouth,"up":up}
	_serial += 1
	for i in range(path.size()-1):
		var id := path[i]
		if edges[id].size() > 1: _switches[id] = edges[id].find(path[i+1])+1
	var dest := path[path.size()-1]
	reserved[dest] = int(reserved.get(dest,0))+1
	return lot

func _roll(lot: Dictionary, used: Dictionary) -> void:
	_prepare_leg(lot)
	lots.append(lot)
	for id in lot.path: used[id] = true

func waiting_at(id: int) -> int:
	var n := 0
	for lot in _feed:
		if lot.path[0] == id: n += lot.amount
	return n

func load_backpack(part: StaticBody3D, pieces: Array) -> int:
	if dirty: rebuild(pieces)
	var id: int = part.get_meta("site")
	if nodes.get(id) != part or part.get_meta("kit") != "inlet": return 0
	var room := INTAKE_CAPACITY-waiting_at(id)
	var source := {"body":part.get_meta("home_body"),"pos":part.global_position}
	var accepted := 0
	for ore in Catalog.ASSAY_PRIORITY:
		while room > 0 and int(economy.cargo.get(ore,0)) > 0:
			var path := _route(id,ore,{})
			if path.is_empty(): break
			_feed.append(_make_lot(source,ore,path,true))
			economy.cargo[ore] -= 1
			if economy.cargo[ore] == 0: economy.cargo.erase(ore)
			room -= 1
			accepted += 1
	return accepted

func _feed_manual(used: Dictionary) -> void:
	var i := 0
	while i < _feed.size():
		var lot := _feed[i]
		var available := true
		for id in lot.path:
			if used.has(id):
				available = false
				break
		if available:
			_roll(lot,used)
			_feed.remove_at(i)
		else:
			i += 1

func _older_source(a: Dictionary, b: Dictionary) -> bool:
	var left: Vector2i = _source_order.get(a.pos,Vector2i.ZERO)
	var right: Vector2i = _source_order.get(b.pos,Vector2i.ZERO)
	return left.x < right.x

func _receives_bore(part: StaticBody3D, site: Dictionary) -> bool:
	if part.get_meta("home_body") != site.body: return false
	var kind: String = part.get_meta("kit")
	if kind == "inlet": return true
	if kind != "belt" or not part.get_meta("coupled",false) or not is_instance_valid(site.get("rig")): return false
	var rig: StaticBody3D = site.rig
	var spout := rig.global_transform * Vector3(0,Ports.DECK_HEIGHT,.66)
	return Ports.socket(part.global_transform,2).distance_to(spout) <= Ports.SOCKET_GAP and part.global_basis.z.dot(rig.global_basis.z) < -.65

func _admit(sources: Array) -> void:
	var used := {}
	if turn % 2 == 0: _feed_manual(used)
	# Avoid traversing every route for every ore type during backpressure.
	# Existing manual loads have already reserved space and must still roll.
	if not sources.is_empty():
		for depot in _depots:
			if free_space(depot) > 0:
				_feed_bores(sources,used)
				break
	if turn % 2 == 1: _feed_manual(used)
	turn += 1

func _feed_bores(sources: Array, used: Dictionary) -> void:
	# A loader can take every other slot on this line. The bore waiting longest
	# gets the next open slot, independently of unrelated machines' tick parity.
	if _source_order.size() > sources.size():
		var present := {}
		for source in sources: present[source.pos] = true
		for key in _source_order.keys():
			if not present.has(key): _source_order.erase(key)
	var ordered := sources.duplicate()
	ordered.sort_custom(_older_source)
	for site: Dictionary in ordered:
		if site.hopper.is_empty() or site.get("stop","") == "Foundation excavated": continue
		for intake in _near(site.pos):
			var part: StaticBody3D = nodes[intake]
			if not reachable.has(intake) or not _receives_bore(part,site): continue
			var ores: Array = site.hopper.keys()
			var order: Vector2i = _source_order.get(site.pos,Vector2i.ZERO)
			for j in ores.size():
				var ore: String = ores[(order.y+j)%ores.size()]
				if int(site.hopper.get(ore,0)) <= 0: continue
				var path := _route(intake,ore,used)
				if path.is_empty(): continue
				_roll(_make_lot(site,ore,path,false),used)
				_source_order[site.pos] = Vector2i(_serial,order.y+j+1)
				site.hopper[ore] -= 1
				if site.hopper[ore] == 0: site.hopper.erase(ore)
				break

func _reserve_release(lot: Dictionary) -> void:
	var path: PackedInt32Array = lot.path
	var dest := path[path.size()-1]
	var count := int(reserved.get(dest,0))-int(lot.amount)
	if count <= 0: reserved.erase(dest)
	else: reserved[dest] = count

func _salvage(body: int, category: String, ore: String, count: int) -> void:
	if not salvage.has(body): salvage[body] = {"fresh":{},"assayed":{}}
	var stock: Dictionary = salvage[body][category]
	stock[ore] = int(stock.get(ore,0))+count

func salvage_depot(part: StaticBody3D) -> void:
	if part.get_meta("kit") != "depot": return
	for key in ["freight","deposited"]:
		var stock: Dictionary = part.get_meta(key)
		for ore in stock:
			_salvage(part.get_meta("home_body"),"fresh" if key == "freight" else "assayed",ore,stock[ore])
		stock.clear()

func salvage_count(body: int) -> int:
	if not salvage.has(body): return 0
	return quantity(salvage[body].fresh)+quantity(salvage[body].assayed)

func recover_salvage(body: int) -> int:
	if not salvage.has(body): return 0
	var record: Dictionary = salvage[body]
	var moved := 0
	for ore in record.assayed.keys():
		var room := maxi(0,int(economy.hold_capacity())-economy.cargo_used())
		var take := mini(int(record.assayed[ore]),room)
		if take <= 0: break
		var pack_room := maxi(0,int(economy.stat("cargo_capacity"))-quantity(economy.cargo))
		var carried := mini(take,pack_room)
		if carried: economy.cargo[ore] = int(economy.cargo.get(ore,0))+carried
		if take > carried: economy.vehicle_cargo[ore] = int(economy.vehicle_cargo.get(ore,0))+take-carried
		record.assayed[ore] -= take
		if record.assayed[ore] == 0: record.assayed.erase(ore)
		moved += take
	var taken: Dictionary = economy.collect(record.fresh,body)
	for ore in taken:
		record.fresh[ore] -= int(taken[ore])
		if record.fresh[ore] == 0: record.fresh.erase(ore)
		moved += int(taken[ore])
	if salvage_count(body)==0: salvage.erase(body)
	return moved

func _refund(lot: Dictionary, sources: Array) -> void:
	_reserve_release(lot)
	if lot.assayed:
		_salvage(lot.body,"assayed",lot.ore,lot.amount)
		return
	for site in sources:
		if site.body == lot.body and Vector3(site.pos).distance_squared_to(lot.source) < 0.0001:
			var capacity_left := maxi(0,int(economy.stat("bore_capacity"))-quantity(site.hopper))
			var put_back := mini(int(lot.amount),capacity_left)
			if put_back > 0: site.hopper[lot.ore] = int(site.hopper.get(lot.ore,0))+put_back
			if put_back < lot.amount: _salvage(lot.body,"fresh",lot.ore,lot.amount-put_back)
			return
	_salvage(lot.body,"fresh",lot.ore,lot.amount)

func _path_valid(lot: Dictionary) -> bool:
	var path: PackedInt32Array = lot.path
	for i in range(lot.index,path.size()):
		var id := path[i]
		if not nodes.has(id): return false
		var part: StaticBody3D = nodes[id]
		if part.get_meta("home_body") != lot.body or not _accepts_ore(part,lot.ore): return false
		if i+1 < path.size() and path[i+1] not in edges[id]: return false
	return nodes[path[path.size()-1]].get_meta("kit") == "depot"

func _reconcile(sources: Array) -> void:
	for queue: Array in [lots,_feed]:
		for i in range(queue.size()-1,-1,-1):
			var lot: Dictionary = queue[i]
			if not _path_valid(lot):
				_refund(lot,sources)
				queue.remove_at(i)
			else:
				_prepare_leg(lot)

func _advance(lot: Dictionary, meters: float) -> bool:
	var path: PackedInt32Array = lot.path
	while true:
		var left := (1.0-float(lot.t))*float(lot.length)
		if meters < left:
			lot.t += meters/float(lot.length)
			# On straight belts the rail and endpoint corrections are both
			# linear. Interpolating the actual anchors gives the same pose.
			lot.pos = lot.start.lerp(lot.end,lot.t) if lot.straight else _point(lot,nodes[path[lot.index]],lot.t)
			lot.up = Vector3(lot.start_up).lerp(lot.end_up,lot.t).normalized()
			return false
		meters -= left
		lot.index += 1
		if lot.index == path.size():
			_reserve_release(lot)
			var part: StaticBody3D = nodes[path[-1]]
			var stock: Dictionary = part.get_meta("deposited" if lot.assayed else "freight")
			stock[lot.ore] = int(stock.get(lot.ore,0))+int(lot.amount)
			if economy and not lot.assayed: economy.record_export(lot.amount)
			return true
		lot.start = lot.end
		lot.start_up = lot.end_up
		lot.t = 0.0
		_prepare_leg(lot)
	return false

func _signals(sources: Array, speed: float) -> void:
	var moving := {}
	for lot in lots: moving[lot.path[lot.index]] = true
	var supplied := {}
	for site in sources:
		for id in _near(site.pos):
			if _receives_bore(nodes[id],site):
				supplied[id] = true
	for id in nodes:
		var part: StaticBody3D = nodes[id]
		var kind: String = part.get_meta("kit")
		var status := "Connected · waiting for ore"
		var paint := standby
		var running := moving.has(id)
		if kind == "depot" and stored(part) >= capacity():
			status = "Stockpile full"
			paint = busy
		elif running:
			status = "Moving ore"
			paint = online
		elif not reachable.has(id):
			status = "No route to storage · snap the next belt toward a stockpile"
			paint = busy
		elif kind == "inlet" and waiting_at(id)>0:
			status = "%d backpack units queued" % waiting_at(id)
		elif kind == "inlet" and not supplied.has(id):
			status = "Ready for backpack ore or a bore within 3.5 m"
			paint = busy
		elif kind == "depot" and reserved.has(id):
			status = "%d units approaching" % int(reserved[id])
		elif kind == "inlet":
			status = "Connected · waiting for accepted ore or stockpile space"
		if kind == "depot": Fittings.set_bin_fill(part,stored(part),capacity())
		if part.get_meta("status","") != status or part.get_meta("flow_speed",0.0) != speed:
			part.set_meta("status",status)
			part.set_meta("flow_speed",speed)
			var lamp := part.get_meta("signal_lamp") as MeshInstance3D
			lamp.material_override = paint
			var state := Beacon.IDLE
			if running: state = Beacon.OPERATING
			elif status == "Stockpile full": state = Beacon.FULL
			elif not reachable.has(id): state = Beacon.DISCONNECTED
			Beacon.show_state(part,state)
			Fittings.set_flow(part,running)

func step(delta: float, pieces: Array, sources: Array) -> void:
	if dirty: rebuild(pieces)
	var changed := _needs_reconcile
	if _needs_reconcile:
		_reconcile(sources)
		_needs_reconcile = false
	if nodes.is_empty(): return
	var drive := rate()
	var speed := drive * (maxf(1.0,economy.stat("freight_velocity")) if economy else 1.0)
	var interval := PITCH/drive
	_clock = minf(_clock,interval)
	var elapsed := maxf(delta,0.0)
	# Shared physical belt phase for the renderer; stops when simulation stops.
	belt_distance = fposmod(belt_distance + elapsed * BASE_SPEED * speed,224.0)
	# Split long frames at release boundaries. New lots spend only their real
	# remaining frame time in transit. The simulation advances only during play.
	while elapsed > .000001:
		var slice := minf(elapsed,maxf(0.0,interval-_clock))
		for i in range(lots.size()-1,-1,-1):
			if _advance(lots[i],slice*BASE_SPEED*speed): lots.remove_at(i)
		_clock += slice
		elapsed -= slice
		if _clock >= interval-.000001:
			_clock = 0
			_admit(sources)
			changed = true
	if changed: _signals(sources,speed)

func retire_body(body: int) -> void:
	for queue: Array in [lots,_feed]:
		for i in range(queue.size()-1,-1,-1):
			if queue[i].body == body:
				_reserve_release(queue[i])
				queue.remove_at(i)
	salvage.erase(body)
	dirty = true

func serialize() -> Dictionary:
	var packets := []
	for queue: Array in [lots,_feed]:
		for lot in queue:
			var row := {}
			for key in ["id","body","source","path","ore","amount","assayed","index","t","start","start_up","pos","up"]:
				row[key] = lot[key]
			if is_same(queue,_feed): row.queued = true
			packets.append(row)
	return {"lots":packets,"salvage":salvage.duplicate(true),"clock":_clock,"turn":turn,"serial":_serial,"switches":_switches.duplicate(),"source_order":_source_order.duplicate()}

func restore(data: Variant) -> void:
	lots.clear()
	_feed.clear()
	reserved.clear()
	salvage.clear()
	_switches.clear()
	_source_order.clear()
	_serial = 1
	_clock = 0
	turn = 0
	dirty = true
	if not data is Dictionary: return
	_clock = clampf(float(data.get("clock",0.0)),0.0,PITCH)
	turn = maxi(0,int(data.get("turn",0)))
	_serial = maxi(1,int(data.get("serial",1)))
	var switches: Variant = data.get("switches",{})
	if switches is Dictionary:
		for key in switches:
			if key is int: _switches[key] = maxi(0,int(switches[key]))
	var feeders: Variant = data.get("source_order",{})
	if feeders is Dictionary:
		for pos in feeders:
			if pos is Vector3 and pos.is_finite() and feeders[pos] is Vector2i:
				_source_order[pos] = Vector2i(maxi(0,feeders[pos].x),maxi(0,feeders[pos].y))
	var saved: Variant = data.get("salvage",{})
	if saved is Dictionary:
		for body in saved:
			if not body is int or not saved[body] is Dictionary: continue
			for kind in ["fresh","assayed"]:
				var goods: Variant = saved[body].get(kind,{})
				if goods is Dictionary:
					for ore in goods:
						if Catalog.ORES.has(ore) and goods[ore] is int and goods[ore] > 0:
							_salvage(body,kind,ore,goods[ore])
	var packets: Variant = data.get("lots",[])
	if not packets is Array: return
	for row in packets:
		if not row is Dictionary or not Catalog.ORES.has(row.get("ore","")): continue
		if not row.get("path") is PackedInt32Array or row.path.is_empty(): continue
		var index := int(row.get("index",-1))
		if index < 0 or index >= row.path.size() or int(row.get("amount",0)) <= 0: continue
		var valid := true
		for key in ["source","start","pos","up","start_up"]:
			if not row.get(key) is Vector3 or not row[key].is_finite(): valid = false
		if not valid: continue
		var lot: Dictionary = row.duplicate()
		lot.t = clampf(float(lot.get("t",0)),0,1)
		lot.id = int(lot.get("id",_serial))
		_serial = maxi(_serial,lot.id+1)
		lot.assayed = bool(row.get("assayed",false))
		if row.get("queued",false) and lot.assayed: _feed.append(lot)
		else: lots.append(lot)
		var dest: int = lot.path[lot.path.size()-1]
		reserved[dest] = int(reserved.get(dest,0))+int(lot.amount)
