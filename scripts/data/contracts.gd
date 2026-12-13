class_name Contracts
extends RefCounted
## Contracts are side jobs posted on the board at the base (walk up and press E). You
## take one at a time; it pays when done. Offers are made from how deep you've been,
## so the jobs grow with you.
##
## A contract is a Dictionary:
##   kind      "sell"    sell target blocks of ore id
##             "deliver" hand target of item id over at the board (bars, bricks, logs)
##             "cave"    stand in a natural cave (one you didn't dig) id meters deep
##             "kill"    defeat target monsters
##             "split"   peel target blocks of ore in one Seam Splitter strike
##   id, target, progress, reward, text

const OFFERS := 3


## Makes a fresh set of offers. depth = deepest you've been (m).
static func make_offers(depth: float, has_splitter: bool, rng: RandomNumberGenerator, legacy := false) -> Array:
	var kinds := ["sell", "sell", "deliver", "cave", "kill"]
	if has_splitter:
		kinds.append("split")
	var offers := []
	var used := {}
	while offers.size() < OFFERS:
		var kind: String = kinds[rng.randi() % kinds.size()]
		var c := make(kind, depth, rng, legacy)
		var key := "%s:%d" % [c["kind"], c["id"]]
		if used.has(key):
			continue
		used[key] = true
		offers.append(c)
	return offers


static func make(kind: String, depth: float, rng: RandomNumberGenerator, legacy := false) -> Dictionary:
	var reach := maxf(depth, 8.0) + 6.0 if legacy else maxf(depth, 1.0) + 3.0
	var c := {"kind": kind, "id": 0, "target": 1.0, "progress": 0.0, "reward": 0, "text": ""}
	match kind:
		"sell":
			var id := _pick_ore(reach, rng, legacy)
			var n := float(rng.randi_range(6, 14)) * (1.0 + depth / 40.0)
			n = roundf(n * 20.0 / maxf(Blocks.value(id), 8.0))
			n = maxf(n, 3.0)
			c["id"] = id
			c["target"] = n
			c["reward"] = roundi(n * Blocks.value(id) * 0.8 + 40.0)
			c["text"] = "Sell %d %s" % [n, Blocks.block_name(id)]
		"deliver":
			var items := [Blocks.LOG, Blocks.PLANKS, Blocks.STONE_BRICK]
			if depth >= (10.0 if legacy else 4.0):
				items.append(Blocks.IRON_BAR)
			if depth >= (22.0 if legacy else 7.0):
				items.append(Blocks.GOLD_BAR)
			var id: int = items[rng.randi() % items.size()]
			var n := float(rng.randi_range(2, 5))
			if id == Blocks.PLANKS or id == Blocks.LOG:
				n *= 4.0
			c["id"] = id
			c["target"] = n
			c["reward"] = roundi(n * maxf(Blocks.value(id), 2.0) * 1.8 + 50.0)
			c["text"] = "Deliver %d %s to the board" % [n, Blocks.block_name(id)]
		"cave":
			var d := roundi(clampf(depth + rng.randf_range(0.0, 12.0), 8.0, 85.0))
			if not legacy:
				d = roundi(clampf(depth + rng.randf_range(0.0, 3.0), 5.0, 14.0))
			c["id"] = d
			c["reward"] = 60 + d * 8
			c["text"] = "Explore a natural cave %dm deep" % d
		"kill":
			var n := rng.randi_range(2, 4) + int(depth / 15.0)
			c["target"] = float(n)
			c["reward"] = roundi(n * 30.0 * (1.0 + depth / 30.0))
			c["text"] = "Defeat %d monsters" % n
		"split":
			var id := _pick_ore(reach, rng, legacy)
			var n := float(rng.randi_range(2, 5))
			c["id"] = id
			c["target"] = n
			c["reward"] = roundi(n * Blocks.value(id) * 2.5 + 60.0)
			c["text"] = "Split %d %s in one strike" % [n, Blocks.block_name(id)]
	return c


## A random ore you can reach by now.
static func _pick_ore(reach: float, rng: RandomNumberGenerator, legacy: bool) -> int:
	var choices: Array[int] = []
	for ore in (WorldConfig.LEGACY_ORES if legacy else WorldConfig.ORES):
		if ore["min_depth"] <= reach:
			choices.append(ore["id"])
	return choices[rng.randi() % choices.size()]


## Fixes up a contract loaded from a save (JSON turns ints into floats).
static func from_save(d: Dictionary) -> Dictionary:
	if not d.has("kind"):
		return {}
	return {
		"kind": str(d["kind"]), "id": int(d.get("id", 0)), "target": float(d.get("target", 1.0)),
		"progress": float(d.get("progress", 0.0)), "reward": int(d.get("reward", 0)), "text": str(d.get("text", "")),
	}
