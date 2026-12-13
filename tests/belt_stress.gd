extends SceneTree
## Explicit soak test, run with godot --headless --path . -s res://tests/belt_stress.gd
## Real outposts, fittings, storage, reservations, routing and movement. Each
## source is a preloaded bore hopper so supply cannot throttle this test.
const Outposts = preload("res://solar/outposts.gd")
const Economy = preload("res://solar/economy/progression.gd")
const PITCH := 2.8
const LINES := 12
const LENGTH := 48
const SECONDS := 600

# Represent a local work deck on Vesper and another on an orbiting planet.
class Decks:
	var centers: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	func nearest_body(_p: Vector3) -> int: return 0
	func center_of(i: int) -> Vector3: return centers[i]
	func body_count() -> int: return centers.size()
	func is_fractured(_i: int) -> bool: return false

var failed := 0
var deck := Decks.new()
var build := Outposts.new()
var eco := Economy.new()
var net := build.network

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.add_child(build)
	build.world = deck
	net.economy = eco
	_split_after_move()
	_interrupted_line()
	_merge_soak()
	_scale()
	print("BELT STRESS %s (%d failures)" % ["PASS" if failed == 0 else "FAIL", failed])
	quit(int(failed != 0))

func _check(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
		print("FAIL  ", label)
	else:
		print("  ok  ",label)

func _put(kind: String, pos: Vector3, body := 0) -> StaticBody3D:
	return build.place({"kind":kind, "pose":Transform3D(Basis.IDENTITY,pos), "body":body, "port_version":1})

func _clear() -> void:
	build.restore([])
	net.restore({})
	eco = Economy.new()
	net.economy = eco

func _shift(offset: Vector3, sources: Array) -> void:
	var previous := deck.centers.duplicate()
	deck.centers[1] += offset
	build.follow_worlds(previous)
	for site in sources:
		site.previous_pos = site.pos
		site.pos += offset
	net.follow_worlds(previous,deck.centers,sources)

func _reload(sources: Array) -> void:
	var data: Array = bytes_to_var(var_to_bytes([build.serialize(),net.serialize()]))
	build.restore(data[0])
	net.restore(data[1])
	net.step(0,build.pieces,sources)

func _split_after_move() -> void:
	var origin := Vector3(0,20,0)
	var split := origin + Vector3.FORWARD*PITCH
	_put("inlet",origin,1)
	_put("splitter",split,1)
	var right: int = _put("depot",split+Vector3.RIGHT*PITCH,1).get_meta("site")
	var straight: int = _put("depot",split+Vector3.FORWARD*PITCH,1).get_meta("site")
	var sources := [{"pos":origin,"body":1,"hopper":{"iron":2}}]
	net.step(.5,build.pieces,sources)
	var first: Vector3 = net.lots[0].pos
	var delta := Vector3(.2,3,2.45)
	_shift(delta,sources)
	_check(net.lots[0].pos.is_equal_approx(first+delta), "a moving world carries its in-flight parcels")
	_reload(sources)
	net.step(12,build.pieces,sources)
	var a: int = net.stored(build.sites[right])
	var b: int = net.stored(build.sites[straight])
	_check(a == 1 and b == 1, "splitter alternates despite movement and reload (%d/%d)" % [a,b])
	_clear()

func _interrupted_line() -> void:
	var origin := Vector3(0,30,0)
	var inlet := _put("inlet",origin)
	var join := origin+Vector3.FORWARD*PITCH
	var belt := _put("belt",join)
	var stock: int = _put("depot",origin+Vector3.FORWARD*PITCH*2).get_meta("site")
	var sources := [{"pos":origin+Vector3.RIGHT,"body":0,"hopper":{"iron":14}}]
	eco.cargo = {"gold":16}
	_check(net.load_backpack(inlet,build.pieces) == 16,"backpack feed reserves all 16 pending units")
	net.step(1.07,build.pieces,sources)
	build.reclaim(belt)
	_reload(sources)
	_check(net.salvage_count(0) == 16 and net.reserved.is_empty() and net.lots.is_empty() and net._feed.is_empty() and net.quantity(sources[0].hopper) == 14,"reloading a broken line reconciles pending manual and automatic freight")
	_put("belt",join)
	net.step(24,build.pieces,sources)
	var depot: StaticBody3D = build.sites[stock]
	_check(net.stored(depot) == 14 and eco.metric("freight_units") == 14, "repair drains the bore exactly once")
	build._remove_piece(depot)
	_reload(sources)
	var prior := eco.xp
	var recovered := net.recover_salvage(0)
	_check(recovered == 30 and net.recover_salvage(0) == 0 and eco.cargo == {"gold":16,"iron":14} and eco.xp-prior == 14+6, "collapsed depot and manual recovery conserve ore and assay XP")
	_clear()

func _merge_soak() -> void:
	# One hour at the eight-unit trunk rate, including player loading,
	# filter changes, interruptions and an advancing orbital frame.
	var upgrades := eco.serialize()
	upgrades.research = {"line_speed":true,"freight_trunk":true,"belt_bearings":true}
	eco.restore(upgrades)
	_check(net.rate() == 4.0,"trunk drive active")
	var origin := Vector3(0,60,0)
	var sources := []
	var supply := {"iron":0,"copper":0,"gold":0}
	var shipped := {}
	var inputs := []
	for i in 2:
		var sign_x := 2*i-1
		var pos := origin+Vector3.RIGHT*PITCH*sign_x
		var inlet := build.place({"kind":"inlet", "body":1, "port_version":1, "pose":Transform3D(Basis(Vector3.UP,sign_x*PI*.5),pos)})
		inputs.append(inlet.get_meta("site"))
		sources.append({"body":1,"pos":pos,"hopper":{}})
	_put("merger",origin,1)
	var filter: int = _put("filter",origin+Vector3.FORWARD*PITCH,1).get_meta("site")
	var link: int = _put("belt",origin+Vector3.FORWARD*PITCH*2,1).get_meta("site")
	var dest: int = _put("depot",origin+Vector3.FORWARD*PITCH*3,1).get_meta("site")
	var balanced := true
	var peak := 0
	for second in 3600:
		if second % 120 == 0:
			var mode := ["","iron","","copper"][int(second/120.0)%4] as String
			build.sites[filter].set_meta("filter",mode)
			net.dirty = true
		if second % 151 == 0: _reload(sources)
		if second % 300 == 27:
			var belt: StaticBody3D = build.sites[link]
			var position := belt.global_position
			build.reclaim(belt)
			net.step(0,build.pieces,sources)
			link = _put("belt",position,1).get_meta("site")
		if second % 9 == 0:
			eco.cargo = {"gold":8}
			supply.gold += net.load_backpack(build.sites[inputs[second%2]],build.pieces)
			eco.cargo.clear() # Unaccepted backpack units stay outside the test.
		for i in 2:
			var ore := "iron" if i == 0 else "copper"
			supply[ore] += 16 - int(sources[i].hopper.get(ore,0))
			sources[i].hopper[ore] = 16
		_shift(Vector3(.15,.04,.07) if second % 64 < 32 else Vector3(-.15,-.04,-.07),sources)
		# Mix 32 Hz slices with longer catch-up steps.
		var frames := 32 if second % 10 == 0 else 2
		for _frame in frames:
			net.step(1.0/frames,build.pieces,sources)
			peak = maxi(peak,net.lots.size())
		var depot: StaticBody3D = build.sites[dest]
		if second % 23 == 0:
			_drain(depot,shipped)
			var loaded: Dictionary = depot.get_meta("deposited")
			shipped.gold = int(shipped.get("gold",0))+int(loaded.get("gold",0))
			loaded.clear()
		var held: Dictionary = shipped.duplicate()
		for pile: Dictionary in [sources[0].hopper,sources[1].hopper,depot.get_meta("freight"),depot.get_meta("deposited")]:
			for ore in pile: held[ore] = int(held.get(ore,0))+pile[ore]
		for queue: Array in [net.lots,net._feed]:
			for lot in queue: held[lot.ore] = int(held.get(lot.ore,0))+lot.amount
		if net.salvage.has(1):
			for pile: Dictionary in net.salvage[1].values():
				for ore in pile: held[ore] = int(held.get(ore,0))+pile[ore]
		if held != supply or net.quantity(net.reserved) != net.lots.size()+net._feed.size():
			balanced = false
			print("  mismatch at %ds, supplied %s, held %s" % [second,supply,held])
			break
	var stock: StaticBody3D = build.sites[dest]
	var delivered: int = int(shipped.get("iron",0))+int(shipped.get("copper",0))+net.quantity(stock.get_meta("freight"))
	print("  merger 3600s, fresh %d, backpack %d, salvage %d, peak rolling %d" % [delivered,shipped.get("gold",0)+net.quantity(stock.get_meta("deposited")),net.salvage_count(1),peak])
	_check(balanced and delivered > 20000 and shipped.get("gold",0)>0 and delivered == eco.metric("freight_units"),"one hour of mixed intake, merger, changing filters, moving sites, broken lines and reloads balances every second")
	_clear()

func _scale() -> void:
	var sources := []
	var stocks := []
	var expected := 0
	var supplied := {}
	for i in LINES:
		var origin := Vector3(i*8,50,0)
		_put("inlet",origin)
		for j in LENGTH: _put("belt",origin+Vector3.FORWARD*PITCH*(j+1))
		stocks.append(_put("depot",origin+Vector3.FORWARD*PITCH*(LENGTH+1)))
		for offset in [-1,1]:
			var hopper := {"iron":200,"copper":200,"stone":200,"quartz":200}
			sources.append({"pos":origin+Vector3.RIGHT*offset,"body":0,"hopper":hopper})
			for ore in hopper:
				supplied[ore] = int(supplied.get(ore,0))+hopper[ore]
				expected += hopper[ore]
	var t := Time.get_ticks_usec()
	net.rebuild(build.pieces)
	print("  %d fittings, %d hoppers, graph built in %.2f ms" % [build.pieces.size(),sources.size(),(Time.get_ticks_usec()-t)*.001])
	var highwater := 0
	var saturated := true
	var sold := {}
	var totals_ok := true
	var times := PackedInt64Array()
	var timed := 0
	var stalled := 0
	# Measure 60 Hz running time separately from accelerated half-second
	# ticks. Leave storage blocked for two minutes before emptying it.
	for second in SECONDS:
		var frames := 60 if second < 60 else 2
		for frame in frames:
			var begin := Time.get_ticks_usec()
			net.step(1.0/frames,build.pieces,sources)
			var elapsed := Time.get_ticks_usec()-begin
			if frames == 60: times.append(elapsed)
			if second >= 110 and second < 220: stalled += elapsed
			timed += elapsed
		highwater = maxi(highwater,net.lots.size())
		if second % 37 == 0:
			var payload: Dictionary = bytes_to_var(var_to_bytes(net.serialize()))
			net.restore(payload)
			net.step(0,build.pieces,sources)
		var held := net.quantity(sold)
		for site in sources: held += net.quantity(site.hopper)
		for stock in stocks:
			held += net.stored(stock)
			if second >= 110 and second < 220:
				saturated = saturated and net.stored(stock) == net.capacity()
			if net.stored(stock)+int(net.reserved.get(stock.get_meta("site"),0)) > net.capacity():
				totals_ok = false
			if second >= 220 and second % 19 == 0:
				_drain(stock,sold)
		totals_ok = totals_ok and held+net.lots.size() == expected and net.quantity(net.reserved) == net.lots.size()
	times.sort()
	print("  %ds, %d peak in flight, %.1f ms step CPU, %.1f ms saturated, 60 Hz p95 %d us p99 %d us" % [SECONDS,highwater,timed*.001,stalled*.001,times[int(times.size()*.95)],times[int(times.size()*.99)]])
	_check(totals_ok and saturated,"all periodic stock and reservation checks passed with two minutes of backpressure")
	var fair := true
	for i in range(0,sources.size(),2):
		fair = fair and absi(net.quantity(sources[i].hopper)-net.quantity(sources[i+1].hopper)) <= 1
	_check(fair,"paired bores share each intake fairly through 17 traffic reloads")
	for _i in 30:
		net.step(40.0,build.pieces,sources)
		for stock in stocks: _drain(stock,sold)
		if net.quantity(sold) == expected: break
	_check(sold == supplied and eco.metric("freight_units") == expected and net.lots.is_empty() and net.reserved.is_empty(),"drained %d/%d units with exact minerals and delivery credit" % [net.quantity(sold),expected])

func _drain(stock: StaticBody3D, sold: Dictionary) -> void:
	var goods: Dictionary = stock.get_meta("freight")
	for ore in goods: sold[ore] = int(sold.get(ore,0))+goods[ore]
	goods.clear()
