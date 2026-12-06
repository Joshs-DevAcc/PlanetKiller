extends RefCounted
## The First Shift: an optional guide through one complete loop on Vesper.
## Deploy, mine, claim the first contract, spend the earnings, then fly home.
## Every step is judged from live game state, so actions taken early or out of
## order are recognised and the guide simply moves past them.

const Catalog = preload("res://solar/economy/catalog.gd")
const SAMPLE := 8
const STEPS := [
	{"id": "deploy", "title": "Deploy to Vesper"},
	{"id": "mine", "title": "Mine 8 ore"},
	{"id": "claim", "title": "Claim the first contract"},
	{"id": "choose", "title": "Spend your first earnings"},
	{"id": "board", "title": "Board the shuttle"},
	{"id": "home", "title": "Fly home to the station"},
]
# Cheap first-level skills, in the order a new pilot benefits from them.
const FIRST_SKILLS := ["pannier", "edge", "baffles", "drive"]
const FIRST_RECIPES := ["floor", "dynamite", "wall", "door", "alloy_pick"]

var status := "active"  # active, complete
var hidden := false
var flags := {"landed": false, "sold": false, "spent": false, "boarded": false, "docked": false}

func done(eco) -> Array:
	return [
		flags.landed or eco.has_landed(0),
		eco.metric("mined") >= SAMPLE,
		eco.claimed("first_cut"),
		flags.spent or eco.research_count() > 0 or eco.batches() > 0,
		flags.boarded or flags.docked,
		flags.docked,
	]

func current(eco) -> int:
	var marks := done(eco)
	for i in marks.size():
		if not marks[i]:
			return i
	return marks.size()

## Watch the pilot and ledger. Returns the titles of steps finished since the last call.
func observe(eco, at_station: bool, mode: String, body: int) -> Array:
	if status == "complete":
		return []
	var before := done(eco)
	if not at_station and mode != "shuttle" and body == 0:
		flags.landed = true
	# Boarding and docking only count once the pilot has something to bring home.
	if flags.landed and eco.metric("mined") >= SAMPLE:
		if mode == "shuttle":
			flags.boarded = true
		if at_station:
			flags.docked = true
	var after := done(eco)
	var finished := []
	for i in after.size():
		if after[i] and not before[i]:
			finished.append(STEPS[i].title)
	if current(eco) >= STEPS.size():
		status = "complete"
		hidden = false
	return finished

## Record what a menu action actually did.
func note_action(tab: String, id: String, result: String) -> void:
	if result == "Unavailable":
		return
	if tab == "market" and id.begins_with("sell_"):
		flags.sold = true
	elif tab in ["research", "craft"] or (tab == "market" and id.begins_with("buy_")):
		flags.spent = true

## What the interface should show right now. `place` is "station", "deck", "surface" or "shuttle".
func guide(eco, place: String, vesper_cleared: float) -> Dictionary:
	var marks := done(eco)
	var steps := []
	for i in STEPS.size():
		steps.append([STEPS[i].title, marks[i]])
	var result := {"active": status == "active", "hidden": hidden, "steps": steps, "buttons": [], "rows": [], "step": current(eco), "total": STEPS.size()}
	if status == "complete":
		result.title = "Shift complete"
		result.text = next_goal(eco, vesper_cleared)
		result.label = "FIRST SHIFT  ·  DONE"
		return result
	var step: int = result.step
	result.label = "FIRST SHIFT  ·  %d / %d" % [step + 1, STEPS.size()]
	result.title = STEPS[step].title
	match STEPS[step].id:
		"deploy":
			result.buttons = ["Deploy to Vesper"]
			if place == "station":
				result.text = "Your shuttle is fuelled. Press Deploy to Vesper to land on the first world."
			elif place == "deck":
				result.text = "Press Tab for station services, then choose Deploy to Vesper."
			else:
				result.text = "Land on Vesper. Press M and pick Vesper, or fly back and deploy from the station."
		"mine":
			var mined: int = mini(eco.metric("mined"), SAMPLE)
			# The counter keeps its own line and non-breaking spaces so it never wraps as "0 /" + "8 ore".
			var counter := "\n%d\u00a0/\u00a0%d\u00a0ore" % [mined, SAMPLE]
			if place == "surface":
				result.text = "Left-click rock to cut it. Ore lands in your cargo." + counter
				if mined == 0:
					result.text += "\nRight-click a rock face to scan what it is worth."
			else:
				result.text = "Get back to Vesper's surface and mine." + counter
		"claim":
			result.buttons = ["Contracts"]
			result.rows = ["first_cut"]
			var pay: int = eco.contract_pay("first_cut")
			result.text = "Press Tab, open Contracts and claim First core sample for %d cr." % pay
			if flags.sold:
				result.text = "You already sold your ore. The contract still counts it: press Tab, open Contracts and claim First core sample for %d cr." % pay
		"choose":
			var advice := economic_choice(eco)
			result.text = advice.text
			result.buttons = advice.buttons
			result.rows = advice.rows
		"board":
			if place == "station" or place == "deck":
				result.text = "You are already home. This step is done the next time you board your shuttle."
			else:
				result.text = "Stand under open sky and press F to board your shuttle."
		"home":
			result.buttons = ["Fly home to the station"]
			if place == "shuttle":
				result.text = "Press M and choose Fly home to the station. The shift ends when you dock."
			else:
				result.text = "Press F under open sky to board, then M and Fly home to the station."
	return result

## Pick one upgrade the pilot can reach by selling, and one recipe their own ore can pay for.
func economic_choice(eco) -> Dictionary:
	var credits: int = eco.credits
	var sale: int = eco.cargo_value()
	var skill := ""
	for id in FIRST_SKILLS:
		if not eco.installed(id) and eco.level >= int(Catalog.RESEARCH[id].level) and int(Catalog.RESEARCH[id].cost) <= credits + sale:
			skill = id
			break
	var recipe := ""
	for id in FIRST_RECIPES:
		if eco.can_fabricate(id) and not (Catalog.RECIPES[id].get("equipment", false) and eco.tool_id() != "pick"):
			recipe = id
			break
	var buttons := []
	var rows := []
	var parts := PackedStringArray()
	if not skill.is_empty():
		var upgrade: Dictionary = Catalog.RESEARCH[skill]
		if credits >= int(upgrade.cost):
			parts.append("research %s (%d cr, %s) in the Skill tree" % [upgrade.name, upgrade.cost, str(upgrade.desc).to_lower()])
			buttons.append("Skill tree")
		else:
			parts.append("sell your ore in the Market (worth %d cr) and research %s for %d cr" % [sale, upgrade.name, upgrade.cost])
			buttons.append("Market")
			buttons.append("Skill tree")
			rows.append("sell_all")
	if not recipe.is_empty():
		var rec: Dictionary = Catalog.RECIPES[recipe]
		parts.append("keep %s for %s in the Workshop" % [_cost(rec.cost), rec.name])
		buttons.append("Workshop")
		buttons.append("Construction" if recipe in ["floor", "wall", "door", "window"] else ("Charges" if recipe == "dynamite" else "Equipment"))
		rows.append(recipe)
	var lead := "You have %d cr" % credits
	if sale > 0:
		lead += " and ore worth %d cr" % sale
	if parts.is_empty():
		var cheapest: Dictionary = Catalog.RESEARCH[FIRST_SKILLS[0]]
		return {"text": "%s. Mine a little more: %s costs %d cr, and Deck panels need 3 Basalt." % [lead, cheapest.name, cheapest.cost], "buttons": [], "rows": []}
	var text := "%s. Choose one: %s." % [lead, " — or ".join(parts)]
	return {"text": text, "buttons": buttons, "rows": rows}

## One concrete reason to go back down.
func next_goal(eco, vesper_cleared: float) -> String:
	if not eco.has_vehicle("hovercraft"):
		var rec: Dictionary = Catalog.RECIPES.hovercraft
		var parts := PackedStringArray()
		for ore in rec.cost:
			parts.append("%s %d/%d" % [Catalog.ORES[ore].name, int(eco.cargo.get(ore, 0)), rec.cost[ore]])
		var need := "Reach level %d (you are level %d) and carry " % [rec.level, eco.level] if eco.level < int(rec.level) else "Carry "
		return "Next goal: the Skimrunner hovercraft. %s%s home to the Workshop, or buy it for %d cr. Go back down to mine Iron, Copper and Rose quartz." % [need, ", ".join(parts), eco.stock_price("hovercraft")]
	if vesper_cleared < 0.5:
		return "Next goal: excavate 50%% of Vesper to open the route to Rime. Vesper is %.1f%% cleared." % (vesper_cleared * 100.0)
	return "Next goal: the route to Rime is open. Board the shuttle, press M and fly to Rime. Each later world opens once half of the world before it is dug out."

func _cost(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for ore in cost:
		parts.append("%d %s" % [cost[ore], Catalog.ORES[ore].name])
	return " + ".join(parts)

func show(visible: bool) -> void:
	hidden = not visible

func serialize() -> Dictionary:
	return {"version": 1, "status": status, "hidden": hidden, "flags": flags.duplicate()}

func restore(data: Variant) -> void:
	if not data is Dictionary:
		return
	status = "complete" if data.get("status") == "complete" else "active"
	hidden = data.get("hidden", false) == true
	var saved: Variant = data.get("flags", {})
	if saved is Dictionary:
		for key in flags:
			flags[key] = saved.get(key, false) == true

## Saves from before the guide existed belong to pilots who already know the loop.
## Keep the guide out of their way; the handbook can bring it back.
func adopt_existing_save() -> void:
	hidden = true
