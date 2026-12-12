extends Node
## Global game state (autoloaded as "Game"): money, backpack and upgrade levels.

signal money_changed(amount: int)
signal backpack_changed
signal upgraded(kind: String)
signal toast(text: String)
signal health_changed(health: float, max_health: float)
signal player_hurt(amount: float)
signal player_died
signal storage_changed
signal goal_completed(index: int)
signal contract_changed

var money := 0
## Material id -> amount (floats, since digging removes partial blocks).
var backpack := {}
var tool_level := 0
var dig_level := 0
var backpack_level := 0
var weapon_level := 0
var armor_level := 0
var refinery_level := 0
var medbay_level := 0
var jetpack_level := 0
var jet_recharge_level := 0
## Jetpack fuel, in seconds of thrust.
var jet_fuel := 0.0
## Base storage: id -> whole count. Unlimited. Crafting and building take from here first.
var storage := {}
## Ids that the sell pad moves to storage instead of selling.
var keep := {Blocks.LOG: true}
## Lifetime stats, for goals.
var stats := {"earned": 0, "logs": 0, "crafted": 0, "built": 0, "max_depth": 0, "iron_bars": 0}
var goal_index := 0
## The contract you've taken (empty when none), the board's offers, and how many you've done.
var contract := {}
var contract_offers := []
var contracts_done := 0
var _contract_rng := RandomNumberGenerator.new()
## Player settings (saved apart from the game in user://settings.cfg).
var settings := {"volume": 0.8, "mouse_sensitivity": 1.0, "fov": 75.0, "fullscreen": false,
	"compact_survey": true, "volume_tools": 0.75, "volume_machinery": 0.72,
	"volume_vehicles": 0.75, "volume_world": 0.8, "volume_interface": 0.85}
const SETTINGS_FILE := "user://settings.cfg"
## Where the Mine Beacon is (Vector3.INF when none is placed).
var beacon_position := Vector3.INF
## True while build mode is on (mining and shooting are off).
var building := false
## Drill tank: level (0 = none), its hopper (id -> float), where it is parked,
## whether you're driving it, and whether "clear passage" mode throws spoil away.
var tank_level := 0
var spike_level := 0
var splitter_level := 0
var hauler_level := 0
## What the hauler bot is carrying (id -> float).
var hauler_cargo := {}
var tank_cargo := {}
var tank_position := Vector3.INF
var tank_yaw := 0.0
var driving := false
var tank_discard := false
var health := 100.0
var kills := 0
## How far away you can mine, in blocks.
var reach := 5.5
## True while a menu (like the shop) has the mouse.
var ui_open := false
## Selects the depth milestones and contract catalogue for the loaded terrain.
var legacy_quarry := false


func _ready() -> void:
	_setup_input()
	load_settings()
	_contract_rng.randomize()
	refresh_offers()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_FILE) == OK:
		for k in settings:
			settings[k] = cfg.get_value("settings", k, settings[k])
	apply_settings.call_deferred()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in settings:
		cfg.set_value("settings", k, settings[k])
	cfg.save(SETTINGS_FILE)


func apply_settings() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(settings["volume"], 0.0001)))
	AudioServer.set_bus_mute(0, float(settings["volume"]) <= 0.001)
	var cam := get_viewport().get_camera_3d()
	if cam:
		cam.fov = settings["fov"]
	if DisplayServer.get_name() != "headless" and not solar_owns_window(get_tree().current_scene):
		var full: bool = settings["fullscreen"]
		var mode := DisplayServer.window_get_mode()
		var is_full := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if full != is_full:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)


## Solar Frontier keeps its own settings file; while its scene runs, the legacy
## settings must not fight it over the window mode.
static func solar_owns_window(scene: Node) -> bool:
	return scene != null and scene.scene_file_path.begins_with("res://solar/")


# --- Upgrades -------------------------------------------------------------------

func tool() -> Dictionary:
	return Upgrades.TOOLS[tool_level]


func dig_radius() -> float:
	return Upgrades.DIG_SIZE[dig_level]["radius"]


func weapon() -> Dictionary:
	return Upgrades.WEAPONS[weapon_level]


func sell_multiplier() -> float:
	return 1.0 + Upgrades.REFINERY[refinery_level]["sell_bonus"]


func regen_rate() -> float:
	return Upgrades.MED_BAY[medbay_level]["regen"]


func base_heal_rate() -> float:
	return Upgrades.MED_BAY[medbay_level]["base_heal"]


func tank() -> Dictionary:
	return Upgrades.TANKS[tank_level]


func tank_cargo_amount() -> float:
	var total := 0.0
	for id in tank_cargo:
		total += tank_cargo[id]
	return total


func tank_cargo_value() -> int:
	var total := 0.0
	for id in tank_cargo:
		if not keep.get(id, false):
			total += tank_cargo[id] * Blocks.value(id)
	return floori(total * sell_multiplier())


## Adds drilled material to the tank's hopper. Returns false when it's full.
func add_tank_cargo(amounts: Dictionary) -> bool:
	var cap: float = tank()["hopper"]
	for id in amounts:
		if not Blocks.is_collectable(id) or amounts[id] <= 0.0:
			continue
		var room := cap - tank_cargo_amount()
		if room <= 0.0:
			return false
		tank_cargo[id] = tank_cargo.get(id, 0.0) + minf(amounts[id], room)
		if id == Blocks.LOG:
			stats["logs"] += amounts[id]
	return tank_cargo_amount() < cap - 0.01


## Sells the tank's hopper the same way the sell pad sells your backpack
## (kept items go to storage). Returns the money earned.
func sell_tank_cargo() -> int:
	var earned := sell_load(tank_cargo)
	tank_cargo = {}
	return earned


## Sells any load (id -> amount) like the sell pad: kept items go to storage.
## Empties the dictionary. Returns the money earned.
func sell_load(load: Dictionary) -> int:
	if load.is_empty():
		return 0
	var carried := backpack
	backpack = load
	var earned := sell_all()
	load.clear()
	backpack = carried
	backpack_changed.emit()
	return earned


func jetpack() -> Dictionary:
	return Upgrades.JETPACK[jetpack_level]


func jet_recharge() -> float:
	return Upgrades.JET_RECHARGE[jet_recharge_level]["recharge"]


func spend(amount: int) -> bool:
	if money < amount:
		return false
	money -= amount
	money_changed.emit(money)
	return true


func max_health() -> float:
	return Upgrades.ARMOR[armor_level]["health"]


func damage_player(amount: float) -> void:
	if health <= 0.0:
		return
	if driving:
		amount *= 1.0 - tank()["armor"]
	health = maxf(health - amount, 0.0)
	player_hurt.emit(amount)
	health_changed.emit(health, max_health())
	if health <= 0.0:
		player_died.emit()


func heal_player(amount: float) -> void:
	var before := health
	health = minf(health + amount, max_health())
	if health != before:
		health_changed.emit(health, max_health())


func add_money(amount: int) -> void:
	money += amount
	money_changed.emit(money)


func backpack_capacity() -> int:
	return Upgrades.BACKPACK[backpack_level]["capacity"]


## The upgrade ladders by name, for the shop.
func ladder(kind: String) -> Array:
	match kind:
		"tool": return Upgrades.TOOLS
		"dig": return Upgrades.DIG_SIZE
		"backpack": return Upgrades.BACKPACK
		"weapon": return Upgrades.WEAPONS
		"armor": return Upgrades.ARMOR
		"refinery": return Upgrades.REFINERY
		"medbay": return Upgrades.MED_BAY
		"jetpack": return Upgrades.JETPACK
		"jet_recharge": return Upgrades.JET_RECHARGE
		"tank": return Upgrades.TANKS
		"spike": return Upgrades.SPIKES
		"splitter": return Upgrades.SPLITTERS
		"hauler": return Upgrades.HAULERS
	return []


func level(kind: String) -> int:
	match kind:
		"tool": return tool_level
		"dig": return dig_level
		"backpack": return backpack_level
		"weapon": return weapon_level
		"armor": return armor_level
		"refinery": return refinery_level
		"medbay": return medbay_level
		"jetpack": return jetpack_level
		"jet_recharge": return jet_recharge_level
		"tank": return tank_level
		"spike": return spike_level
		"splitter": return splitter_level
		"hauler": return hauler_level
	return 0


## Next level's entry, or an empty dictionary when maxed.
func next_upgrade(kind: String) -> Dictionary:
	var l := ladder(kind)
	var next := level(kind) + 1
	return l[next] if next < l.size() else {}


func buy(kind: String) -> bool:
	var next := next_upgrade(kind)
	if next.is_empty() or money < next["cost"] or not has_materials(next.get("materials", {})):
		return false
	money -= next["cost"]
	take_materials(next.get("materials", {}))
	match kind:
		"tool": tool_level += 1
		"dig": dig_level += 1
		"backpack": backpack_level += 1
		"weapon": weapon_level += 1
		"refinery": refinery_level += 1
		"medbay": medbay_level += 1
		"jetpack":
			jetpack_level += 1
			jet_fuel = jetpack()["fuel"]
		"jet_recharge": jet_recharge_level += 1
		"tank": tank_level += 1
		"spike": spike_level += 1
		"splitter": splitter_level += 1
		"hauler": hauler_level += 1
		"armor":
			armor_level += 1
			health = max_health()
			health_changed.emit(health, max_health())
	money_changed.emit(money)
	upgraded.emit(kind)
	return true


# --- Backpack -------------------------------------------------------------------

func backpack_amount() -> float:
	var total := 0.0
	for id in backpack:
		total += backpack[id]
	return total


func backpack_count() -> int:
	return floori(backpack_amount())


func backpack_value() -> int:
	var total := 0.0
	for id in backpack:
		if not keep.get(id, false):
			total += backpack[id] * Blocks.value(id)
	return floori(total * sell_multiplier())


func is_backpack_full() -> bool:
	return backpack_amount() >= backpack_capacity() - 0.01


## Adds dug material. Anything past the backpack's capacity is lost.
func add_materials(amounts: Dictionary) -> void:
	for id in amounts:
		if not Blocks.is_collectable(id) or amounts[id] <= 0.0:
			continue
		if id == Blocks.LOG:
			stats["logs"] += amounts[id]
		var room := backpack_capacity() - backpack_amount()
		if room <= 0.0:
			break
		backpack[id] = backpack.get(id, 0.0) + minf(amounts[id], room)
	backpack_changed.emit()


## Sells everything in the backpack. Returns the money earned.
func sell_all() -> int:
	# Kept materials (like logs) go to storage instead.
	var stored := 0
	for id in backpack.keys():
		if keep.get(id, false):
			var whole := floori(backpack[id] + 0.001)
			if whole > 0:
				storage[id] = storage.get(id, 0) + whole
				stored += whole
			backpack.erase(id)
	var count := backpack_count()
	var earned := backpack_value()
	if stored > 0:
		storage_changed.emit()
	if earned <= 0 and count == 0:
		if stored > 0:
			backpack_changed.emit()
			toast.emit("Stored %d kept items" % stored)
		return 0
	for id in backpack:
		contract_event("sell", id, backpack[id])
	backpack.clear()
	add_earnings(earned)
	Sfx.play("sell")
	backpack_changed.emit()
	var text := "Sold %d blocks for $%d" % [count, earned]
	if stored > 0:
		text += "  (stored %d kept items)" % stored
	toast.emit(text)
	return earned


## Money from selling: counts toward the "earned" goals.
func add_earnings(amount: int) -> void:
	stats["earned"] += amount
	add_money(amount)


# --- Storage, materials and crafting ------------------------------------------------

## How many whole units of an id you have, in storage plus backpack.
func material_count(id: int) -> int:
	return storage.get(id, 0) + floori(backpack.get(id, 0.0) + 0.001)


func has_materials(mats: Dictionary) -> bool:
	for id in mats:
		if material_count(id) < mats[id]:
			return false
	return true


## Takes materials from storage first, then the backpack. Call has_materials first.
func take_materials(mats: Dictionary) -> void:
	if mats.is_empty():
		return
	for id in mats:
		var need: int = mats[id]
		var from_storage: int = mini(need, storage.get(id, 0))
		if from_storage > 0:
			storage[id] -= from_storage
			if storage[id] <= 0:
				storage.erase(id)
			need -= from_storage
		if need > 0:
			backpack[id] = backpack.get(id, 0.0) - need
			if backpack[id] <= 0.001:
				backpack.erase(id)
	storage_changed.emit()
	backpack_changed.emit()


func give_materials(mats: Dictionary) -> void:
	for id in mats:
		storage[id] = storage.get(id, 0) + mats[id]
	storage_changed.emit()


## Crafts a recipe (see recipes.gd) up to times times. Returns how many were made.
func craft(recipe: Dictionary, times := 1) -> int:
	var made := 0
	for i in times:
		if not has_materials(recipe["inputs"]):
			break
		take_materials(recipe["inputs"])
		give_materials(recipe["outputs"])
		for id in recipe["outputs"]:
			stats["crafted"] += recipe["outputs"][id]
			if id == Blocks.IRON_BAR:
				stats["iron_bars"] += recipe["outputs"][id]
		made += 1
	return made


## Sells up to count of an id from storage. Returns the money earned.
func sell_from_storage(id: int, count: int) -> int:
	count = mini(count, storage.get(id, 0))
	if count <= 0:
		return 0
	storage[id] -= count
	if storage[id] <= 0:
		storage.erase(id)
	var earned := floori(count * Blocks.value(id) * sell_multiplier())
	add_earnings(earned)
	storage_changed.emit()
	return earned


## Moves everything whole out of the backpack into storage.
func store_backpack() -> int:
	var moved := 0
	for id in backpack.keys():
		var whole := floori(backpack[id] + 0.001)
		if whole > 0:
			storage[id] = storage.get(id, 0) + whole
			moved += whole
			backpack[id] -= whole
			if backpack[id] <= 0.001:
				backpack.erase(id)
	backpack_changed.emit()
	storage_changed.emit()
	return moved


# --- Goals ----------------------------------------------------------------------------

func current_goal() -> Dictionary:
	return Goals.for_world(goal_index, legacy_quarry)


func goal_progress(goal: Dictionary) -> int:
	match goal["stat"]:
		"earned", "logs", "crafted", "built", "iron_bars": return int(stats[goal["stat"]])
		"depth": return int(stats["max_depth"])
		"kills": return kills
		"tool": return tool_level
		"jetpack": return jetpack_level
	return 0


func _process(_delta: float) -> void:
	var goal := current_goal()
	if not goal.is_empty() and goal_progress(goal) >= goal["target"]:
		goal_index += 1
		add_money(goal["reward"])
		toast.emit("Goal done: %s  (+$%d)" % [goal["text"], goal["reward"]])
		goal_completed.emit(goal_index - 1)


# --- Contracts ------------------------------------------------------------------------

func refresh_offers() -> void:
	contract_offers = Contracts.make_offers(stats["max_depth"], splitter_level > 0, _contract_rng, legacy_quarry)
	contract_changed.emit()


func accept_contract(index: int) -> bool:
	if not contract.is_empty() or index < 0 or index >= contract_offers.size():
		return false
	contract = contract_offers[index]
	contract_offers.remove_at(index)
	contract_changed.emit()
	toast.emit("Contract taken: %s" % contract["text"])
	return true


func abandon_contract() -> void:
	if contract.is_empty():
		return
	contract = {}
	refresh_offers()


## Something happened that a contract might count. kind is "sell", "kill", "cave" or
## "split" (see Contracts); id is the material (or depth for caves).
func contract_event(kind: String, id: int, amount: float) -> void:
	if contract.is_empty() or contract["kind"] != kind:
		return
	match kind:
		"sell":
			if id != contract["id"]:
				return
			contract["progress"] += amount
		"kill":
			contract["progress"] += amount
		"cave":
			if amount >= contract["id"]:
				contract["progress"] = 1.0
		"split":
			if id != contract["id"]:
				return
			contract["progress"] = maxf(contract["progress"], amount)
	contract_changed.emit()
	if contract["progress"] >= contract["target"] - 0.01:
		_finish_contract()


## Hands materials over for a "deliver" contract (from storage, then the backpack).
func turn_in_contract() -> bool:
	if contract.is_empty() or contract["kind"] != "deliver":
		return false
	var need := {contract["id"]: int(contract["target"])}
	if not has_materials(need):
		return false
	take_materials(need)
	contract["progress"] = contract["target"]
	_finish_contract()
	return true


func _finish_contract() -> void:
	var done := contract
	contract = {}
	contracts_done += 1
	add_money(done["reward"])
	toast.emit("Contract done: %s  (+$%d)" % [done["text"], done["reward"]])
	goal_completed.emit(-1)
	refresh_offers()


func show_toast(text: String) -> void:
	toast.emit(text)


# --- Saving ----------------------------------------------------------------------

func to_save() -> Dictionary:
	var bp := {}
	for id in backpack:
		bp[str(id)] = backpack[id]
	return {
		"money": money, "backpack": bp, "health": health, "kills": kills,
		"tool_level": tool_level, "dig_level": dig_level, "backpack_level": backpack_level,
		"weapon_level": weapon_level, "armor_level": armor_level,
		"tank_level": tank_level, "spike_level": spike_level, "splitter_level": splitter_level,
		"hauler_level": hauler_level, "hauler_cargo": _int_keys_to_str(hauler_cargo), "tank_cargo": _int_keys_to_str(tank_cargo), "tank_yaw": tank_yaw,
		"tank_position": [tank_position.x, tank_position.y, tank_position.z] if tank_position != Vector3.INF else [],
		"refinery_level": refinery_level, "medbay_level": medbay_level,
		"jetpack_level": jetpack_level, "jet_recharge_level": jet_recharge_level,
		"storage": _int_keys_to_str(storage), "keep": _int_keys_to_str(keep),
		"stats": stats, "goal_index": goal_index,
		"contract": contract, "contract_offers": contract_offers, "contracts_done": contracts_done,
		"beacon": [beacon_position.x, beacon_position.y, beacon_position.z] if beacon_position != Vector3.INF else [],
	}


func from_save(d: Dictionary) -> void:
	money = int(d.get("money", 0))
	kills = int(d.get("kills", 0))
	tool_level = clampi(int(d.get("tool_level", 0)), 0, Upgrades.TOOLS.size() - 1)
	dig_level = clampi(int(d.get("dig_level", 0)), 0, Upgrades.DIG_SIZE.size() - 1)
	backpack_level = clampi(int(d.get("backpack_level", 0)), 0, Upgrades.BACKPACK.size() - 1)
	weapon_level = clampi(int(d.get("weapon_level", 0)), 0, Upgrades.WEAPONS.size() - 1)
	armor_level = clampi(int(d.get("armor_level", 0)), 0, Upgrades.ARMOR.size() - 1)
	refinery_level = clampi(int(d.get("refinery_level", 0)), 0, Upgrades.REFINERY.size() - 1)
	medbay_level = clampi(int(d.get("medbay_level", 0)), 0, Upgrades.MED_BAY.size() - 1)
	jetpack_level = clampi(int(d.get("jetpack_level", 0)), 0, Upgrades.JETPACK.size() - 1)
	jet_recharge_level = clampi(int(d.get("jet_recharge_level", 0)), 0, Upgrades.JET_RECHARGE.size() - 1)
	tank_level = clampi(int(d.get("tank_level", 0)), 0, Upgrades.TANKS.size() - 1)
	spike_level = clampi(int(d.get("spike_level", 0)), 0, Upgrades.SPIKES.size() - 1)
	hauler_level = clampi(int(d.get("hauler_level", 0)), 0, Upgrades.HAULERS.size() - 1)
	splitter_level = clampi(int(d.get("splitter_level", 0)), 0, Upgrades.SPLITTERS.size() - 1)
	contract = Contracts.from_save(d.get("contract", {}))
	contracts_done = int(d.get("contracts_done", 0))
	contract_offers = []
	for o in d.get("contract_offers", []):
		var c := Contracts.from_save(o)
		if not c.is_empty():
			contract_offers.append(c)
	hauler_cargo.clear()
	var hc: Dictionary = d.get("hauler_cargo", {})
	for k in hc:
		if int(k) < Blocks.DEFS.size():
			hauler_cargo[int(k)] = float(hc[k])
	tank_cargo.clear()
	var tc: Dictionary = d.get("tank_cargo", {})
	for k in tc:
		if int(k) < Blocks.DEFS.size():
			tank_cargo[int(k)] = float(tc[k])
	var tp: Array = d.get("tank_position", [])
	tank_position = Vector3(tp[0], tp[1], tp[2]) if tp.size() == 3 else Vector3.INF
	tank_yaw = float(d.get("tank_yaw", 0.0))
	driving = false
	tank_discard = false
	jet_fuel = jetpack()["fuel"]
	storage.clear()
	var st: Dictionary = d.get("storage", {})
	for k in st:
		if int(k) < Blocks.DEFS.size():
			storage[int(k)] = int(st[k])
	keep = {Blocks.LOG: true}
	if d.has("keep"):
		keep.clear()
		for k in d["keep"]:
			keep[int(k)] = bool(d["keep"][k])
	stats = {"earned": 0, "logs": 0, "crafted": 0, "built": 0, "max_depth": 0, "iron_bars": 0}
	var saved_stats: Dictionary = d.get("stats", {})
	for k in saved_stats:
		stats[k] = saved_stats[k]
	for k in stats:
		stats[k] = int(stats[k])
	goal_index = clampi(int(d.get("goal_index", 0)), 0, Goals.LIST.size())
	backpack.clear()
	var bp: Dictionary = d.get("backpack", {})
	for k in bp:
		backpack[int(k)] = float(bp[k])
	var b: Array = d.get("beacon", [])
	beacon_position = Vector3(b[0], b[1], b[2]) if b.size() == 3 else Vector3.INF
	health = clampf(float(d.get("health", max_health())), 1.0, max_health())
	money_changed.emit(money)
	backpack_changed.emit()
	health_changed.emit(health, max_health())
	storage_changed.emit()
	if contract_offers.is_empty():
		refresh_offers()
	contract_changed.emit()


func _int_keys_to_str(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[str(k)] = d[k]
	return out


## Back to a fresh start (used for "Start over").
func reset() -> void:
	legacy_quarry = false
	from_save({})


# --- Input ----------------------------------------------------------------------

func _setup_input() -> void:
	_add_keys("move_forward", [KEY_W, KEY_UP])
	_add_keys("move_back", [KEY_S, KEY_DOWN])
	_add_keys("move_left", [KEY_A, KEY_LEFT])
	_add_keys("move_right", [KEY_D, KEY_RIGHT])
	_add_keys("jump", [KEY_SPACE])
	_add_keys("sprint", [KEY_SHIFT])
	_add_keys("recall", [KEY_R])
	_add_keys("interact", [KEY_E])
	_add_keys("build_mode", [KEY_B])
	_add_keys("rotate", [KEY_Q])
	_add_keys("beacon", [KEY_T])
	_add_keys("inventory", [KEY_I, KEY_TAB])
	_add_keys("survey_map", [KEY_M])
	_add_keys("survey_compact", [KEY_N])
	_add_keys("vehicle", [KEY_F])
	_add_keys("spike", [KEY_G])
	_add_keys("split", [KEY_V])
	_add_keys("haul", [KEY_H])
	_add_keys("clear_mode", [KEY_C])
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
		var right := InputEventMouseButton.new()
		right.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("attack", right)
	if not InputMap.has_action("mine"):
		InputMap.add_action("mine")
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("mine", mouse)


func _add_keys(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)
