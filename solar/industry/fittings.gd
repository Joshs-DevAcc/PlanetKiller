extends RefCounted
const Plans = preload("res://solar/industry/blueprints.gd")

static func dimensions(kind: String) -> Vector3:
	if kind in Plans.PANELS: return Vector3(2.8,0.18 if kind != "roof" else 0.42,2.8)
	if kind == "stairs": return Vector3(2.8,2.45,2.8)
	if kind == "support": return Vector3(.38,2.45,.38)
	if kind in Plans.WALLS: return Vector3(2.8,2.45,.22)
	if kind == "teleporter": return Vector3(2.2,.23,2.2)
	if kind == "depot": return Vector3(2.18,1.65,2.12)
	if kind == "collector": return Vector3(1.5,1.04,1.5)
	if kind in ["charger","workbench"]: return Vector3(1.6,1.18,1.15)
	return Vector3(.99,.42,2.4)

# A conveyor line may contain hundreds of copies. Bake the fixed details once
# per kit and reuse its mesh and collision shapes. Only the indicator is mutable.
static func install(builder, body: StaticBody3D, kind: String) -> void:
	if not builder.fitting_models.has(kind):
		var template := StaticBody3D.new()
		_furnish(builder,template,kind)
		var surfaces := {}
		var collision := []
		var indicator = template.get_meta("signal_lamp",null) if template.has_meta("signal_lamp") else null
		for child in template.get_children():
			if child is CollisionShape3D:
				collision.append([child.shape,child.transform])
			elif child is MeshInstance3D and child != indicator:
				var mat: Material = child.mesh.material
				if not surfaces.has(mat):
					var surface := SurfaceTool.new()
					surface.begin(Mesh.PRIMITIVE_TRIANGLES)
					surface.set_material(mat)
					surfaces[mat] = surface
				surfaces[mat].append_from(child.mesh,0,child.transform)
		var combined := ArrayMesh.new()
		for surface: SurfaceTool in surfaces.values(): surface.commit(combined)
		var model := {"mesh":combined,"collision":collision}
		if indicator:
			model["lamp"] = indicator.mesh
			model["pose"] = indicator.transform
		builder.fitting_models[kind] = model
		for child in template.get_children():
			if child is MeshInstance3D: child.mesh = null
		template.free()
	var model: Dictionary = builder.fitting_models[kind]
	var skin := MeshInstance3D.new()
	skin.mesh = model.mesh
	body.add_child(skin)
	for data in model.collision:
		var collider := CollisionShape3D.new()
		collider.shape = data[0]
		collider.transform = data[1]
		body.add_child(collider)
	if model.has("lamp"):
		var lamp := MeshInstance3D.new()
		lamp.mesh = model.lamp
		lamp.transform = model.pose
		body.add_child(lamp)
		body.set_meta("signal_lamp",lamp)

static func _furnish(builder, body: StaticBody3D, kind: String) -> void:
	var steel: Material = builder.steel
	var trim: Material = builder.trim
	var accent: Material = builder.signal_paint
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
	if kind in ["workbench","charger","collector","depot"]:
		builder._box(body,Vector3(size.x,.15,size.z),Vector3(0,.075,0),trim)
		builder._box(body,Vector3(size.x*.82,size.y-.21,size.z*.86),Vector3(0,size.y*.5,0),steel)
		builder._box(body,Vector3(size.x,.14,size.z),Vector3(0,size.y-.07,0),accent)
		for i in 3:
			builder._box(body,Vector3(size.x*.71,.045,.07),Vector3(0,.20+i*.15,size.z*.44),trim,false)
		if kind == "charger":
			for i in 3:
				builder._box(body,Vector3(.5,.08,.62),Vector3(0,1.25+.14*i,0),builder.online,false)
		if kind == "workbench":
			builder._box(body,Vector3(1.3,.35,.12),Vector3(0,1.34,-.49),trim)
	else:
		builder._box(body,Vector3(.99,.18,2.41),Vector3(0,.09,0),trim)
		for side in [-1,1]:
			builder._box(body,Vector3(.10,.22,2.4),Vector3(side*.49,.24,0),accent)
		if kind == "pipe":
			builder._box(body,Vector3(.72,.46,2.4),Vector3(0,.36,0),steel)
			for end in [-.95,0,.95]:
				builder._box(body,Vector3(.82,.54,.13),Vector3(0,.36,end),accent,false)
		else:
			for i in 7:
				builder._box(body,Vector3(.86,.10,.23),Vector3(0,.22,(i-3)*.35),steel,false)
			if kind in ["splitter","merger","junction","outlet"]:
				builder._box(body,Vector3(2.38,.18,.58),Vector3(0,.22,0),steel)
			if kind in ["filter","inlet"]:
				for side in [-1,1]:
					builder._box(body,Vector3(.11,.53,.19),Vector3(side*.42,.46,.43),accent,false)
				builder._box(body,Vector3(.95,.11,.19),Vector3(0,.73,.43),steel,false)
		for s in [-1,1]:
			var mark: MeshInstance3D = builder._box(body,Vector3(.08,.04,.48),Vector3(s*.14,size.y+.015,-.55),accent,false)
			mark.rotation.y = s*.60
	var lamp: MeshInstance3D = builder._box(body,Vector3(.32,.065,.20),Vector3(0,size.y+.055,.36),builder.standby,false)
	body.set_meta("signal_lamp",lamp)
