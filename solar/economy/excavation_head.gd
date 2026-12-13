extends RefCounted
## Apply head-specific strokes through the same destructible density edit as the starter pick.
const Catalog = preload("res://solar/economy/catalog.gd")

static func excavate(world, economy, body: int, face: Vector3, normal: Vector3, side: Vector3, blast: bool, mounted: bool, report: Dictionary) -> Dictionary:
	var radius: float = economy.stat("hover_radius" if mounted else ("blast_radius" if blast else "radius"))
	var depth := 0.3
	var pulses := 1
	var tool: String = economy.tool_id()
	if blast:
		depth += economy.stat("blast_depth")
		pulses += int(economy.stat("blast_stages"))
	elif not mounted:
		depth += economy.stat("penetration")
		pulses = int(Catalog.TOOLS[tool].get("pockets", 1))
	var start := face - normal * depth
	var axis := side.slide(normal)
	if axis.length_squared() < 0.001:
		axis = normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT)
	axis = axis.normalized()
	var points := PackedVector3Array()
	for pulse in pulses:
		var offset := -normal * pulse * radius * 0.88
		if not mounted and not blast and tool == "plasma_drill":
			offset = axis * [0.0,-1.0,1.0][pulse] * radius * 0.85
		points.append(start + offset)
	var yielded: Dictionary = world.mine_stroke(body, points, radius, report)
	# A fine cut can remove rock yet bank less than a whole unit of every ore.
	if not mounted and not blast and (not yielded.is_empty() or report.get("removed_samples",0) > 0):
		economy.record_powered_cut(tool, yielded)
		economy.tool_energy = maxf(0.0, economy.tool_energy - economy.tool_energy_cost())
		return economy.assay_cut(yielded)
	return yielded
