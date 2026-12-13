extends RefCounted
## Plain lookups behind the skill tree screen: which department a discipline sits
## in, what can be researched right now, search, and buy-all. No UI here, so the
## rules can be checked headlessly.
const Catalog = preload("res://solar/economy/catalog.gd")
const SkillMap = preload("res://solar/ui/skill_map.gd")

## Six departments replace the old fourteen-row rail. Disciplines keep their
## names (they are what Catalog branches resolve to), departments only group them.
const DEPARTMENTS := [
	{"name": "Weapons", "groups": ["Weapons", "Weapons and Destruction"]},
	{"name": "Tools", "groups": ["Mining Tools", "Power Systems", "Geology and Prospecting"]},
	{"name": "Suit", "groups": ["Cargo and Inventory", "Character Mobility", "Jetpack Technology"]},
	{"name": "Industry", "groups": ["Industrial Equipment", "Automation and Logistics", "Base Construction"]},
	{"name": "Vehicles", "groups": ["Hovercraft", "Flight and Space Travel"]},
	{"name": "Science", "groups": ["Advanced Technology", "Trade and Commerce"]},
]

static func department_of(group: String) -> String:
	for department in DEPARTMENTS:
		if department.groups.has(group):
			return department.name
	return ""

## The department's disciplines that have at least one skill.
static func groups_in(department: String) -> Array:
	var result := []
	for entry in DEPARTMENTS:
		if entry.name != department:
			continue
		for group in entry.groups:
			for id in Catalog.RESEARCH:
				if SkillMap.group_for(id) == group:
					result.append(group)
					break
	return result

static func short_name(group: String) -> String:
	var at := SkillMap.GROUPS.find(group)
	return SkillMap.SHORT_NAMES[at] if at >= 0 else group

static func _rows(eco) -> Dictionary:
	var rows := {}
	for row in eco.rows("research"):
		rows[row.id] = row
	return rows

static func affordable(eco, id: String) -> bool:
	return int(Catalog.RESEARCH[id].cost) <= int(eco.credits)

## Open skills: not installed, every prerequisite installed. Affordable and
## buyable ones first, then by price.
static func shelf(eco) -> Array:
	var rows := _rows(eco)
	var open := []
	for id in Catalog.RESEARCH:
		var row: Dictionary = rows[id]
		if row.action == "Installed":
			continue
		var met := true
		for parent in Catalog.RESEARCH[id].get("requires", []):
			met = met and rows.has(parent) and rows[parent].action == "Installed"
		if met:
			open.append(id)
	open.sort_custom(func(a, b):
		var a_now: bool = rows[a].enabled
		var b_now: bool = rows[b].enabled
		if a_now != b_now:
			return a_now
		var ca := int(Catalog.RESEARCH[a].cost)
		var cb := int(Catalog.RESEARCH[b].cost)
		return ca < cb if ca != cb else str(Catalog.RESEARCH[a].name) < str(Catalog.RESEARCH[b].name))
	return open

static func ready_count(eco, department := "") -> int:
	var count := 0
	for row in eco.rows("research"):
		if row.enabled and (department == "" or department_of(SkillMap.group_for(row.id)) == department):
			count += 1
	return count

## Case-insensitive match on name, effect text and discipline.
static func search(eco, text: String) -> Array:
	var needle := text.strip_edges().to_lower()
	if needle.is_empty():
		return []
	var hits := []
	for id in Catalog.RESEARCH:
		var entry: Dictionary = Catalog.RESEARCH[id]
		var haystack := "%s %s %s %s" % [entry.name, entry.desc, SkillMap.group_for(id), short_name(SkillMap.group_for(id))]
		if haystack.to_lower().contains(needle):
			hits.append(id)
	var rows := _rows(eco)
	hits.sort_custom(func(a, b):
		var a_rank := 0 if rows[a].enabled else (2 if rows[a].action == "Installed" else 1)
		var b_rank := 0 if rows[b].enabled else (2 if rows[b].action == "Installed" else 1)
		if a_rank != b_rank:
			return a_rank < b_rank
		return int(Catalog.RESEARCH[a].cost) < int(Catalog.RESEARCH[b].cost))
	return hits

## Researches the cheapest buyable skill until none is left. Returns the ids bought.
static func buy_all(eco) -> Array:
	var bought := []
	for guard in Catalog.RESEARCH.size():
		var shelf_now := shelf(eco)
		if shelf_now.is_empty() or not _rows(eco)[shelf_now[0]].enabled:
			break
		var id: String = shelf_now[0]
		if eco.perform("research", id) == "Unavailable":
			break
		bought.append(id)
	return bought

## x = installed, y = total, z = buyable now.
static func counts(eco, group: String) -> Vector3i:
	var result := Vector3i.ZERO
	for row in eco.rows("research"):
		if SkillMap.group_for(row.id) != group:
			continue
		result.y += 1
		if row.action == "Installed":
			result.x += 1
		elif row.enabled:
			result.z += 1
	return result
