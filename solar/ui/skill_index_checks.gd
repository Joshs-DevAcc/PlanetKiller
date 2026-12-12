extends RefCounted
## Departments, the Ready shelf, search and buy-all for the skill tree.
const Index = preload("res://solar/ui/skill_index.gd")
const SkillMap = preload("res://solar/ui/skill_map.gd")
const Progression = preload("res://solar/economy/progression.gd")
const Catalog = preload("res://solar/economy/catalog.gd")

static func run(check: Callable) -> void:
	var mapped := true
	for group in SkillMap.GROUPS:
		var homes := 0
		for department in Index.DEPARTMENTS:
			if department.groups.has(group):
				homes += 1
		mapped = mapped and homes == 1
	for id in Catalog.RESEARCH:
		mapped = mapped and Index.department_of(SkillMap.group_for(id)) != ""
	check.call(mapped and Index.DEPARTMENTS.size() == 6, "every research discipline belongs to exactly one of six departments")
	check.call(Index.DEPARTMENTS[0].name == "Weapons" and Index.DEPARTMENTS[0].groups[0] == "Weapons", "the Weapons department leads and hosts the gun discipline")
	var shown := true
	for department in Index.DEPARTMENTS:
		for group in Index.groups_in(department.name):
			shown = shown and Index.counts(Progression.new(), group).y > 0
	check.call(shown and not Index.groups_in("Tools").is_empty(), "departments list only disciplines that have skills")

	var eco := Progression.new()
	eco.credits = 300
	var shelf: Array = Index.shelf(eco)
	check.call(shelf.has("edge") and not shelf.has("harmonics") and not shelf.has("handle"), "the ready shelf lists open skills and hides ones with missing prerequisites")
	var sorted := true
	for i in range(1, shelf.size()):
		var a: Dictionary = Catalog.RESEARCH[shelf[i - 1]]
		var b: Dictionary = Catalog.RESEARCH[shelf[i]]
		var a_now: bool = Index.affordable(eco, shelf[i - 1])
		var b_now: bool = Index.affordable(eco, shelf[i])
		if a_now == b_now:
			sorted = sorted and int(a.cost) <= int(b.cost)
		else:
			sorted = sorted and a_now
	check.call(sorted, "the ready shelf puts affordable skills first, cheapest first")
	check.call(Index.ready_count(eco) > 0 and Index.ready_count(eco) <= shelf.size(), "the ready count counts skills you can buy this moment")

	var found: Array = Index.search(eco, "CARGO")
	check.call(found.has("pannier") and Index.search(eco, "").is_empty() and Index.search(eco, "   ").is_empty() and Index.search(eco, "zzqx").is_empty(), "search matches names, effects and disciplines without case and ignores blanks")

	var spender := Progression.new()
	spender.credits = 300
	var bought: Array = Index.buy_all(spender)
	check.call(not bought.is_empty() and spender.credits >= 0 and bought.has("edge") and Index.ready_count(spender) == 0, "buy all researches until nothing else is affordable and never overdraws")
	var cheapest_first := true
	for i in range(1, bought.size()):
		cheapest_first = cheapest_first and int(Catalog.RESEARCH[bought[i - 1]].cost) <= int(Catalog.RESEARCH[bought[i]].cost) or Catalog.RESEARCH[bought[i]].get("requires", []).has(bought[i - 1])
	check.call(cheapest_first, "buy all takes the cheapest open skill each time")
	var broke := Progression.new()
	broke.credits = 0
	check.call(Index.buy_all(broke).is_empty() and broke.credits == 0, "buy all with no credits buys nothing")
	var counts: Vector3i = Index.counts(spender, "Mining Tools")
	check.call(counts.x >= 1 and counts.y >= 11 and counts.x <= counts.y, "discipline counts report owned and total skills")
