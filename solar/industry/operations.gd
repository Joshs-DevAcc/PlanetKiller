extends RefCounted
const Plans = preload("res://solar/industry/blueprints.gd")
const Catalog = preload("res://solar/economy/catalog.gd")
const Kits = preload("res://solar/industry/base_kits.gd")
const Services = preload("res://solar/industry/base_services.gd")
var target_id := 0
var group := "Construction"
## Build palette tabs. Every kit appears in exactly one.
const GROUPS := {
	"Construction": Plans.STRUCTURES,
	"Utility": ["lamp_post","floodlight","beacon","locker","medbay","jump_pad","turret","crusher"],
	"Decor": ["flag","planter","crates","mess_table","bench","antenna","wall_lamp","wall_shelf","banner","wall_screen","potted_fern","toolbox","lantern"],
	"Industry": ["inlet","belt","splitter","merger","junction","filter","outlet","collector","depot","workbench","charger","teleporter"],
}

## The next owned kit after slot `current` in hotbar order (step +1 or -1),
## wrapping around. The tool, the dynamite and the bore slot are skipped.
static func cycle_kit(slots: Array, current: int, items: Dictionary, step: int) -> int:
	var kits: Array = []
	for i in slots.size():
		if i >= 2 and slots[i] != "extractor" and int(items.get(slots[i],0)) > 0: kits.append(i)
	if kits.is_empty(): return current
	var at := kits.find(current)
	if at < 0: return kits[0] if step > 0 else kits[-1]
	return kits[posmod(at+signi(step),kits.size())]

func _page(game, title: String, hint: String, back := "close") -> VBoxContainer:
	game.pilot.set_active(false)
	var ui = game.ui
	ui._clear("industry")
	var page = ui._page_parent()
	var head = ui._row(page)
	ui._txt(head,title,30,ui.TEXT,true)
	ui._flex(head)
	ui._cmd(head,"Back",back)
	ui._txt(page,hint,16,ui.MUTED,false,true)
	ui._toasts()
	return page

func _list(ui,page) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var list: VBoxContainer = ui._stack(scroll,6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return list

func palette(game) -> void:
	var ui = game.ui
	var page := _page(game,"Build","Equip a kit, aim and click to place. R rotates, E reclaims, the mouse wheel switches between kits you own. Fabricate makes more right here.")
	var tabs = ui._row(page)
	for category in GROUPS:
		ui._cmd(tabs,category,"palette_group",category,group==category,true)
	ui._cmd(tabs,"Workshop","tab","craft")
	var list := _list(ui,page)
	var eco = game.economy
	for kind in GROUPS[group]:
		var count := int(eco.items.get(kind,0))
		var recipe: Dictionary = eco._recipe_row(kind)
		var row = ui._row(list)
		ui._cmd(row,Plans.label(kind),"kit_info",kind,false,true)
		ui._flex(row)
		var craft = ui._cmd(row,"Fabricate" if recipe.enabled else str(recipe.action),"palette_craft",kind,false,true)
		craft.disabled = not recipe.enabled
		var button = ui._cmd(row,"Equip · %d owned" % count if count else "No kits","equip_build",kind,count>0,true)
		button.disabled = count <= 0
		var made := int(Catalog.RECIPES[kind].get("count",1))
		ui._txt(list,"%s  ·  Cost: %s%s" % [Catalog.RECIPES[kind].desc,eco._cost_text(Catalog.RECIPES[kind].cost),"  (makes %d)" % made if made > 1 else ""],14,ui.MUTED,false,true)
		ui._rule(list)

func _target(game) -> StaticBody3D:
	var part: StaticBody3D = game.outposts.sites.get(target_id)
	if not is_instance_valid(part) or game.pilot.mode != "foot": return null
	if part.global_position.distance_to(game.pilot.global_position) > game.economy.stat("reach")+10.0: return null
	return part

func open(game, part: StaticBody3D) -> bool:
	var kind: String = part.get_meta("kit","")
	if kind in Plans.SERVICES: return _service(game, part, kind)
	if kind not in Plans.MACHINES: return false
	target_id = int(part.get_meta("site"))
	var ui = game.ui
	var page := _page(game,Plans.label(kind),Plans.RECIPES[kind].desc)
	var list := _list(ui,page)
	var displays := {}
	if kind in Plans.LINKS:
		displays.status = ui._txt(list,"",18,ui.MINT,true,true)
		var drive: float = game.outposts.network.rate()
		ui._txt(list,"Line capacity %.0f ore/s · conveyor speed %.1f m/s" % [2*drive,2.8*drive*maxf(1.0,game.economy.stat("freight_velocity"))],16,ui.MUTED,false,true)
		if kind in ["inlet","depot"]:
			displays.recover = ui._cmd(list,"Recover loose freight","recover_freight","",true)
	match kind:
		"inlet":
			displays.hopper = ui._txt(list,"",17,ui.TEXT,true)
			ui._txt(list,"Loads your highest-value accepted ore first. Backpack and bore ore share the belt. Anything the filter or stockpile cannot accept stays in your backpack.",16,ui.MUTED,false,true)
			ui._cmd(list,"Load backpack onto belt","feed_backpack","",true)
		"teleporter":
			var destinations: Array = game.outposts.destinations(part)
			if destinations.is_empty(): ui._txt(list,"Visit another world by shuttle and build a second phase pad.",18,ui.TEXT,false,true)
			for dest in destinations:
				ui._cmd(list,"Travel to "+dest.name,"pad_jump",str(dest.id),true)
		"charger":
			ui._cmd(list,"Charge suit and tools","charge_suit","",true)
		"filter":
			ui._cmd(list,"Accept all minerals","set_filter","",part.get_meta("filter")=="")
			for ore in Catalog.ORES: ui._cmd(list,Catalog.ORES[ore].name,"set_filter",ore,part.get_meta("filter")==ore,true)
		"depot":
			displays.stored = ui._txt(list,"",18,ui.TEXT,false,true)
			displays.minerals = ui._txt(list,"",16,ui.MUTED,false,true)
			ui._cmd(list,"Collect ore","stock_move","take",true)
			ui._cmd(list,"Deposit backpack","stock_move","deposit")
		"workbench":
			var depots := _depots(game,part)
			ui._txt(list,"%d adjacent stockpiles available" % depots.size(),16,ui.MINT)
			for row in _bench_rows(game.economy,depots):
				var line = ui._row(list)
				ui._cmd(line,row.title,"bench_info",row.id,false,true)
				ui._flex(line)
				var action = ui._cmd(line,row.action,"field_craft",row.id,row.enabled,true)
				action.disabled = not row.enabled
				ui._txt(list,row.detail,14,ui.MUTED,false,true)
				ui._rule(list)
		_:
			ui._txt(list,"Place the intake within 3.5 m of a bore. Snap the next belt to its output and the stockpile to the end. A splitter alternates between open branches.",16,ui.TEXT,false,true)
	if not displays.is_empty():
		_refresh_readouts(game,target_id,displays)
		var timer := Timer.new()
		timer.wait_time = .3
		list.add_child(timer)
		timer.timeout.connect(_refresh_readouts.bind(game,target_id,displays))
		timer.start()
	return true

## Right-click pages for base-building fixtures (lockers, med stations, crushers).
func _service(game, part: StaticBody3D, kind: String) -> bool:
	target_id = int(part.get_meta("site"))
	var ui = game.ui
	var page := _page(game,Plans.label(kind),Catalog.RECIPES[kind].desc)
	var list := _list(ui,page)
	match kind:
		"locker":
			var goods := PackedStringArray()
			var stock: Dictionary = part.get_meta("locker",{})
			for ore in Catalog.ORES:
				if int(stock.get(ore,0)) > 0: goods.append("%s ×%d" % [Catalog.ORES[ore].name,stock[ore]])
			ui._txt(list,"%d / %d units stored" % [Services.stored(part),Kits.LOCKER_CAPACITY],18,ui.TEXT,true)
			if not goods.is_empty(): ui._txt(list," / ".join(goods),16,ui.MUTED,false,true)
			ui._cmd(list,"Deposit backpack","locker_move","deposit",true)
			ui._cmd(list,"Take ore","locker_move","take")
			var loose: int = game.outposts.network.salvage_count(part.get_meta("home_body"))
			if loose > 0: ui._cmd(list,"Recover loose freight · %d units" % loose,"locker_move","salvage")
		"medbay":
			ui._txt(list,"Suit integrity %d / %d" % [roundi(game.suit.integrity),roundi(game.suit.max_integrity(game.economy))],18,ui.TEXT,true)
			ui._cmd(list,"Repair suit","medbay_heal","",true)
		"crusher":
			var stone := int(game.economy.cargo.get("stone",0))
			ui._txt(list,"%d basalt in your pack → %d iron" % [stone,stone/10*2],18,ui.TEXT,true)
			ui._cmd(list,"Crush basalt","crush","",true)
	return true

func _refresh_readouts(game, id: int, displays: Dictionary) -> void:
	var part := game.outposts.sites.get(id) as StaticBody3D
	if not is_instance_valid(part):
		displays.status.text = "Installation removed"
		if displays.has("recover"): displays.recover.hide()
		return
	var network = game.outposts.network
	displays.status.text = part.get_meta("status","Scanning connections…")
	if displays.has("recover"):
		var recoverable: int = network.salvage_count(part.get_meta("home_body"))
		displays.recover.visible = recoverable > 0
		displays.recover.text = "Recover loose freight · %d units" % recoverable
	if displays.has("hopper"):
		displays.hopper.text = "%d / %d units in the loading hopper" % [network.waiting_at(id),network.INTAKE_CAPACITY]
	if displays.has("stored"):
		displays.stored.text = "%d stored · %d incoming · %d capacity" % [network.stored(part),network.reserved.get(id,0),network.capacity()]
		var goods := PackedStringArray()
		for ore in Catalog.ORES:
			var n := int(part.get_meta("freight").get(ore,0))+int(part.get_meta("deposited").get(ore,0))
			if n > 0: goods.append("%s ×%d" % [Catalog.ORES[ore].name,n])
		displays.minerals.text = " / ".join(goods)
		displays.minerals.visible = not goods.is_empty()

func _bench_info(game, bench: StaticBody3D, id: String) -> void:
	var ui = game.ui
	var ledger = game.economy.get_script().new()
	ledger.set_world_count(game.world.body_count())
	ledger.restore(game.economy.serialize())
	ledger.vehicle_access = game.economy.vehicle_access
	ledger.cargo = _pool(game.economy,_depots(game,bench))
	var facts: Dictionary = ui.Facts.describe(ledger,"craft",id)
	var page := _page(game,facts.title,facts.what,"bench_back")
	var row: Dictionary = ledger._recipe_row(id)
	var button = ui._cmd(page,row.action,"field_craft",id,row.enabled)
	button.disabled = not row.enabled
	ui._fact_sheet(_list(ui,page),facts,false)

func _depots(game, bench: StaticBody3D) -> Array:
	var depots := []
	for p in game.outposts.pieces:
		if p.get_meta("kit") == "depot" and p.get_meta("home_body") == bench.get_meta("home_body") and p.global_position.distance_squared_to(bench.global_position) <= 12.25:
			depots.append(p)
	return depots

func _pool(economy, depots: Array) -> Dictionary:
	var pool: Dictionary = economy.cargo.duplicate()
	for depot in depots:
		for key in ["deposited","freight"]:
			var stock: Dictionary = depot.get_meta(key)
			for ore in stock: pool[ore] = int(pool.get(ore,0))+int(stock[ore])
	return pool

func _bench_rows(economy, depots: Array) -> Array:
	var pack: Dictionary = economy.cargo
	economy.cargo = _pool(economy,depots)
	var rows: Array = economy.rows("craft")
	economy.cargo = pack
	return rows

func bench_craft(economy, depots: Array, id: String) -> String:
	if not Catalog.RECIPES.has(id): return "Unavailable"
	var recipe: Dictionary = Catalog.RECIPES[id]
	var pooled := _pool(economy,depots)
	var extra := {}
	for ore in recipe.cost:
		var need := maxi(0,int(recipe.cost[ore])-economy.amount_of(ore))
		if int(pooled.get(ore,0))-int(economy.cargo.get(ore,0)) < need: return "Unavailable"
		if need > 0: extra[ore] = need
	for ore in extra: economy.cargo[ore] = int(economy.cargo.get(ore,0))+int(extra[ore])
	var result: String = economy.perform("craft",id)
	if result == "Unavailable":
		for ore in extra:
			economy.cargo[ore] -= extra[ore]
			if economy.cargo[ore] == 0: economy.cargo.erase(ore)
		return result
	for ore in extra:
		var left := int(extra[ore])
		for depot in depots:
			for key in ["deposited","freight"]:
				var stock: Dictionary = depot.get_meta(key)
				var take := mini(left,int(stock.get(ore,0)))
				if take <= 0: continue
				stock[ore] -= take
				if stock[ore] == 0: stock.erase(ore)
				left -= take
	return result

func command(game, action: String, arg: String) -> bool:
	match action:
		"palette_group":
			group = arg if GROUPS.has(arg) else "Construction"
			palette(game)
		"palette_craft":
			if arg in Plans.KITS:
				var result: String = game.economy.perform("craft",arg)
				game._notice(result)
				if result != "Unavailable":
					game.shift.note_action("craft",arg,result)
					game._sound("craft")
					game._save()
			palette(game)
		"kit_info":
			if arg in Plans.KITS: game.ui.show_recipe(arg)
		"bench_info","bench_back":
			var bench := _target(game)
			if not bench or bench.get_meta("kit") != "workbench":
				game._play()
			elif action == "bench_back": open(game,bench)
			elif Catalog.RECIPES.has(arg): _bench_info(game,bench,arg)
		"equip_build":
			if arg in Plans.KITS and int(game.economy.items.get(arg,0)) > 0:
				game.slot = game.SLOTS.find(arg)
				game.armed = false
				game.turns = 0
				game._play()
		"locker_move","medbay_heal","crush":
			var part := _target(game)
			if not part or part.get_meta("kit") not in Plans.SERVICES:
				game._play()
				game._notice("This installation is no longer available.")
				return true
			var result := ""
			match action:
				"locker_move":
					if arg == "salvage":
						var taken: int = game.outposts.network.recover_salvage(part.get_meta("home_body"))
						result = "Recovered %d units" % taken if taken > 0 else "Backpack full or nothing to recover"
					else: result = Services.locker_move(part,game.economy,arg=="deposit")
				"medbay_heal":
					game.suit.repair(game.economy)
					result = "Suit repaired to full integrity"
				"crush":
					var iron: int = Services.crush(game.economy)
					result = "Crushed basalt into %d iron" % iron if iron > 0 else "Carry at least 10 basalt to crush"
			game._sound("craft")
			open(game,part)
			game._notice(result)
			game._save()
		"stock_move","set_filter","charge_suit","pad_jump","field_craft","recover_freight","feed_backpack":
			var part := _target(game)
			if not part:
				game._play()
				game._notice("This installation is no longer available.")
				return true
			var kind: String = part.get_meta("kit")
			var result := ""
			if action == "stock_move" and kind == "depot":
				result = game.outposts.storage_transfer(part,game.economy,arg=="deposit")
			elif action == "feed_backpack" and kind == "inlet":
				var loaded: int = game.outposts.network.load_backpack(part,game.outposts.pieces)
				result = "%d backpack units queued for delivery" % loaded if loaded else "Nothing loaded. Check backpack ore, belt direction, filter and free storage."
			elif action == "recover_freight" and kind in ["inlet","depot"]:
				var taken: int = game.outposts.network.recover_salvage(part.get_meta("home_body"))
				result = "Recovered %d units" % taken if taken > 0 else "Backpack full or recovery bin empty"
			elif action == "set_filter" and kind == "filter" and (arg=="" or Catalog.ORES.has(arg)):
				part.set_meta("filter",arg)
				game.outposts.network.dirty = true
				result = "Filter set"
			elif action == "charge_suit" and kind == "charger":
				game.pilot.fuel = 100
				game.economy.tool_energy = game.economy.stat("tool_capacity")
				result = "Suit and tool batteries charged"
			elif action == "field_craft" and kind == "workbench":
				result = bench_craft(game.economy,_depots(game,part),arg)
				game.pilot.set_stats(game.economy)
				game.shift.note_action("craft",arg,result)
			elif action == "pad_jump" and kind == "teleporter" and game.economy.installed("phase_transit"):
				var arrival: Dictionary = game.outposts.arrival(part,int(arg))
				var source_body := int(part.get_meta("home_body",-1))
				if not arrival.is_empty() and game.pilot.arrive_at_pad(arrival.body,arrival.pose):
					game.economy.record_jump(source_body,int(arrival.body))
					game._play()
					game._cut_in(.4)
					game._save()
					return true
				result = "The destination is unavailable or its landing pad is obstructed."
			if _target(game): open(game,part)
			else: game._play()
			game._notice(result)
			game._save()
		_: return false
	return true
