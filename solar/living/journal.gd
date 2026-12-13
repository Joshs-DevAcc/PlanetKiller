extends RefCounted

const Sites = preload("res://solar/living/sites.gd")
var discoveries := {}
var _delay := 0.0

func clear() -> void:
	discoveries.clear()
	_delay = 0.0

func observe(body: int, species_id: int, point: Vector3) -> void:
	var key := "%d/wild-%d" % [body,species_id]
	if not discoveries.has(key):
		discoveries[key] = point

func survey(world, id: int, position: Vector3, delta: float) -> void:
	_delay -= delta
	if _delay > 0.0 or not world.sites.has(id) or world.is_fractured(id): return
	_delay = .35
	var here: Vector3 = position - world.center_of(id)
	for site in world.sites[id].records:
		if here.distance_squared_to(site.point) > 30.25: continue
		var key := "%d/%s" % [id,site.id]
		if not discoveries.has(key) and world.sites[id].standing(site.id):
			discoveries[key] = site.point

func salvage(world, id: int, collider: Object, eco) -> String:
	if not world.sites.has(id) or world.is_fractured(id) or not is_instance_valid(collider):
		return "No signal"
	if collider.get_parent() != world.sites[id] or collider.collision_layer == 0:
		return "No signal"
	for site in world.sites[id].records:
		if site.id != collider.get_meta("site_id",""): continue
		var key := "%d/%s" % [id,site.id]
		discoveries[key] = site.point
		if site.kind != "ruin":
			return "Logged · %s · M → Expedition Journal" % site.title
		if discoveries.has(key+"/claimed"):
			return "%s · Archive recovered" % site.title
		var first := not has_blueprint()
		discoveries[key+"/claimed"] = true
		eco.items["floor"] = int(eco.items.get("floor",0))+2
		eco.items["belt"] = int(eco.items.get("belt",0))+1
		return "+2 deck panels · +1 belt" + (" · Field shelter plan unlocked in Journal" if first else " · Log recovered")
	return "No signal"

func has_blueprint() -> bool:
	for key in discoveries:
		if key.ends_with("/claimed"): return true
	return false

func has_trim() -> bool:
	for key in discoveries:
		if "/fossil-" in key: return true
	return false

# A portable variant of the deck panel recipe. Only loose backpack ore is used.
func can_fabricate(eco) -> bool:
	return has_blueprint() and int(eco.cargo.get("stone",0)) >= 3 and int(eco.cargo.get("iron",0)) >= 2

func fabricate(eco) -> bool:
	if not can_fabricate(eco): return false
	eco._remove_ore("stone",3)
	eco._remove_ore("iron",2)
	for part in ["floor","floor","wall","window"]:
		eco.items[part] = int(eco.items.get(part,0))+1
	return true

func pages(world, id: int) -> Array:
	var rows := []
	if not world.sites.has(id): return rows
	for site in world.sites[id].records:
		var key := "%d/%s" % [id,site.id]
		if not discoveries.has(key): continue
		var note: String = site.story
		if site.kind == "ruin":
			if discoveries.has(key+"/claimed"):
				note += "   •   Salvaged"
			elif world.is_fractured(id) or not world.sites[id].standing(site.id):
				note += "   •   Site lost"
			else:
				note += "   •   Right-click the structure on foot for salvage."
		elif site.kind == "fossil":
			note += "   •   Amber journal trim unlocked"
		rows.append([site.title,site.region,note,site.point])
	for species in 2:
		var key := "%d/wild-%d" % [id,species]
		if not discoveries.has(key): continue
		var at: Vector3 = discoveries[key]
		rows.append([Sites.SPECIES[id][species],"Wildlife",
			"First sighting in %s." % Sites.REGIONS[id][world.bodies[id].biome_at(at)],at])
	return rows

func serialize() -> Dictionary:
	return discoveries.duplicate()

func restore(state: Variant,world) -> void:
	clear()
	if not state is Dictionary: return
	for id in world.sites:
		for site in world.sites[id].records:
			var key := "%d/%s" % [id,site.id]
			if not state.has(key): continue
			discoveries[key] = site.point
			if site.kind == "ruin" and state.get(key+"/claimed") == true:
				discoveries[key+"/claimed"] = true
		for species in 2:
			var key := "%d/wild-%d" % [id,species]
			var at: Variant = state.get(key)
			if at is Vector3 and at.is_finite(): discoveries[key] = at
