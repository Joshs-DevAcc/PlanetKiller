extends RefCounted
const Plans = preload("res://solar/industry/blueprints.gd")
const Machinery = preload("res://solar/industry/field_machinery.gd")
const Sample = preload("res://solar/industry/mineral_sample.gd")
const Kits = preload("res://solar/industry/base_kits.gd")

static func set_flow(part: StaticBody3D, active: bool) -> void:
	if not part.has_meta("moving_deck"): return
	var deck: MeshInstance3D = part.get_meta("moving_deck")
	var surface: int = deck.get_meta("tread_surface")
	var plant = part.get_parent()
	var drive: ShaderMaterial
	if plant.has_meta("tread_drive"): drive = plant.get_meta("tread_drive")
	if active:
		if not drive:
			drive = Machinery.tread(0.0).duplicate()
			plant.set_meta("tread_drive",drive)
		deck.set_surface_override_material(surface,drive)
	elif drive and deck.get_surface_override_material(surface) == drive:
		deck.set_surface_override_material(surface,Machinery.tread(plant.network.belt_distance))

static func set_bin_fill(part: StaticBody3D, total: int, capacity: int) -> void:
	if part.has_meta("fill_gauge"):
		var gauge: MeshInstance3D = part.get_meta("fill_gauge")
		gauge.visible = total > 0
		gauge.position.y = 0.76 + 0.53 * clampf(float(total) / maxi(1,capacity), 0.0, 1.0)
		if total <= 0: return
		var stock: Dictionary = part.get_meta("freight",{})
		var supplies: Dictionary = part.get_meta("deposited",{})
		# Up to five specimens on the moving tray, sampled proportionally from
		# the actual contents. Emptying a bin also hides its presentation.
		var layout := [Vector2(0,0),Vector2(-.32,-.25),Vector2(.31,.23),Vector2(-.33,.28),Vector2(.32,-.28)]
		var count := mini(total,layout.size())
		var index := 0
		var seen := 0
		for ore: String in Sample.Body.MATERIALS:
			seen += int(stock.get(ore,0)) + int(supplies.get(ore,0))
			while index < count and (index + 0.5) * total / count < seen:
				var chip: MeshInstance3D
				if gauge.get_child_count() <= index:
					chip = MeshInstance3D.new()
					gauge.add_child(chip)
				else: chip = gauge.get_child(index)
				chip.mesh = Sample.mesh_for(ore)
				chip.position = Vector3(layout[index].x,.14,layout[index].y)
				chip.rotation.y = 2.4 * index
				chip.show()
				index += 1
		for i in range(index,gauge.get_child_count()): gauge.get_child(i).hide()

static func dimensions(kind: String) -> Vector3:
	if Kits.SIZES.has(kind): return Kits.SIZES[kind]
	if kind in Plans.PANELS: return Vector3(2.8,0.18 if kind != "roof" else 0.42,2.8)
	if kind == "stairs": return Vector3(2.8,2.45,2.8)
	if kind == "support": return Vector3(.38,2.45,.38)
	if kind in Plans.WALLS: return Vector3(2.8,2.45,.22)
	if kind == "teleporter": return Vector3(2.2,.23,2.2)
	if kind == "extractor": return Vector3(4.0,1.85,1.7)
	if kind == "depot": return Vector3(2.8,1.52,2.8)
	if kind == "collector": return Vector3(2.8,1.24,2.8)
	if kind in ["merger","splitter","junction","outlet"]: return Vector3(2.8,.51,2.8)
	if kind == "filter": return Vector3(1.18,1.06,2.8)
	if kind == "inlet": return Vector3(1.18,.78,2.8)
	if kind in ["charger","workbench"]: return Vector3(1.67,1.42,1.15)
	return Vector3(1.13,.45,2.8)

# Bake static material surfaces and collision once per fitting geometry. Flowing
# tread, lamp and stockpile level share meshes across the entire installation.
const Beacon = preload("res://solar/industry/status_beacon.gd")

static func install(builder, body: StaticBody3D, kind: String) -> void:
	var bend := signi(int(body.get_meta("bend",0))) if kind == "belt" else 0
	var key := kind if bend == 0 else "%s/%d" % [kind,bend]
	if not builder.fitting_models.has(key):
		var template := StaticBody3D.new()
		_furnish(builder,template,kind,bend)
		var surfaces := {}
		var collision := []
		var model := {"collision":collision}
		var movable := {}
		for special in ["signal_lamp","fill_gauge"]:
			if template.has_meta(special):
				var indicator: MeshInstance3D = template.get_meta(special)
				movable[indicator] = true
				model[special] = [indicator.mesh,indicator.transform]
		for child in template.get_children():
			if child is CollisionShape3D:
				collision.append([child.shape,child.transform])
			elif child is MeshInstance3D and not movable.has(child):
				var mat: Material = child.mesh.surface_get_material(0)
				if not surfaces.has(mat):
					var surface := SurfaceTool.new()
					surface.begin(Mesh.PRIMITIVE_TRIANGLES)
					surface.set_material(mat)
					surfaces[mat] = surface
				surfaces[mat].append_from(child.mesh,0,child.transform)
		var combined := ArrayMesh.new()
		for mat: Material in surfaces:
			if mat == Machinery.tread(0): model["tread_surface"] = combined.get_surface_count()
			surfaces[mat].commit(combined)
		model["mesh"] = combined
		builder.fitting_models[key] = model
		for child in template.get_children():
			if child is MeshInstance3D: child.mesh = null
		template.free()
	var model: Dictionary = builder.fitting_models[key]
	var skin := MeshInstance3D.new()
	skin.mesh = model.mesh
	body.add_child(skin)
	if model.has("tread_surface"):
		skin.set_meta("tread_surface",model.tread_surface)
		body.set_meta("moving_deck",skin)
	for data in model.collision:
		var collider := CollisionShape3D.new()
		collider.shape = data[0]
		collider.transform = data[1]
		body.add_child(collider)
	for special in ["signal_lamp","fill_gauge"]:
		if model.has(special):
			var part := MeshInstance3D.new()
			part.mesh = model[special][0]
			part.transform = model[special][1]
			body.add_child(part)
			body.set_meta(special,part)
			if special == "signal_lamp":
				Beacon.attach(body,part.transform.origin,kind != "belt")
	if body.has_meta("fill_gauge"): set_bin_fill(body,0,1)

static func _furnish(builder, body: StaticBody3D, kind: String, bend: int) -> void:
	var steel: Material = builder.steel
	var trim: Material = builder.trim
	var accent: Material = builder.signal_paint
	if Kits.SIZES.has(kind):
		Kits.furnish(builder, body, kind)
		return
	if kind in Plans.PANELS:
		builder._box(body, Vector3(2.8,.13,2.8),Vector3(0,.065,0),trim)
		match kind:
			"grate", "platform", "mount":
				for i in 8:
					builder._box(body, Vector3(2.65,.05,.18),Vector3(0,.15,(i-3.5)*.345),steel,false)
				for s in [-1,1]:
					builder._box(body,Vector3(.09,.08,2.75),Vector3(s*1.29,.15,0),accent,false)
				if kind == "mount":
					builder._box(body,Vector3(1.65,.10,1.65),Vector3(0,.18,0),steel)
			"ceiling","roof":
				for i in 5:
					var h := .05 if kind == "ceiling" else .06 + .07*(2-absi(i-2))
					builder._box(body,Vector3(.54,h,2.76),Vector3((i-2)*.55,.13+h*.5,0),steel)
		return
	if kind == "stairs":
		for i in 10:
			var h := (i+1)*.245
			builder._box(body,Vector3(2.65,h,.28),Vector3(0,h*.5,1.26-i*.28),steel,false)
			builder._box(body,Vector3(2.61,.025,.045),Vector3(0,h,1.375-i*.28),accent,false)
		# Smooth wedge collision lets the character controller climb each visible tread.
		var wedge := ConvexPolygonShape3D.new()
		wedge.points = PackedVector3Array([Vector3(-1.34,0,1.4),Vector3(1.34,0,1.4),Vector3(-1.34,0,-1.4),Vector3(1.34,0,-1.4),Vector3(-1.34,2.45,-1.4),Vector3(1.34,2.45,-1.4)])
		var collision := CollisionShape3D.new()
		collision.shape = wedge
		body.add_child(collision)
		return
	if kind in ["bulkhead","support"]:
		var span := 2.8 if kind == "bulkhead" else .32
		builder._box(body,Vector3(span,2.45,.22),Vector3(0,1.225,0),steel)
		for i in 4:
			builder._box(body,Vector3(span+.02,.085,.29),Vector3(0,.12+i*.73,0),accent if i == 3 else trim,false)
		return
	var size := dimensions(kind)
	if kind == "teleporter":
		builder._box(body,size,Vector3.UP*size.y*.5,steel)
		for s in [-1,1]:
			builder._box(body,Vector3(.1,.08,2.12),Vector3(s*.92,.24,0),builder.online,false)
			builder._box(body,Vector3(.18,1.04,.2),Vector3(s*.96,.52,.93),trim)
		return
	Machinery.furnish(builder,body,kind,bend)
