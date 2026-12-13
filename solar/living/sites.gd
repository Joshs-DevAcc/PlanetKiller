extends Node3D
## All coordinates are planet-local. Placement uses pristine geology only. Loading
## a mine invalidates its old foundations instead of rolling a fresh location.
const Art := preload("res://solar/living/art/collection.gd")
const REGIONS := [
	["Sandstone canyons","Copper mesas","Dry valleys"],
	["Glaciers","Ice caves","Frozen plains"],
	["Volcanic ridges","Ash fields","Sulfur vents"],
	["Alien forests","Mossy cliffs","Luminous caves"],
	["Golden dunes","Stone arches","Crystal deserts"],
	["Metallic cliffs","Magnetic formations","Impact basins"],
	["Giant fungal forests","Hanging gardens","Hollow hills"],
	["Glass forests","Basalt pillars","Volcanic caverns"],
	["Ice highlands","Volcanic barrens","Reef forests","Crystalline valleys","Ancient plateaus"]]
const SPECIES := [
	["Rock grazer","Dust runner"], ["Frost crawler","Snow glider"], ["Ember beetle","Cinder lizard"],
	["Brush grazer","Drift pollinator"], ["Sand burrower","Sailback"], ["Iron scavenger","Compass beetle"],
	["Tree climber","Luminous moth"], ["Obsidian crawler","Ash glider"], ["Crown titan","Reef leviathan"]]
const BUILDINGS := ["Frontier settlement","Polar field station","Geothermal exchange","Botanical lab","Sun temple","Nickel refinery","Spore dome","Buried city","Crown observatory"]
const LOGS := [
	"The final tram left carrying seed grain. The copper is still here.",
	"Every culvert points away from the sun. Snow once powered the coolant loop.",
	"Shift nine vented the turbines. The ash beneath the grates is still warm.",
	"A diagram shows roots tapping the crystal chambers for light.",
	"The lintels mark the day Ilyra eclipsed the entire valley.",
	"Ore carts ran uphill here on magnetic rails. The rails went first.",
	"Spore prints record a forest three times the height of these domes.",
	"The upper floors are gone. A street map continues below the basalt.",
	"Eight bands of marks describe the orbits overhead. The ninth marks this place."]
const INK := ["e98043","83e7ee","ff592d","8bdf94","f9c34c","53bcca","eaaaed","b38aff","7fffee"]
var terrain
var records: Array[Dictionary] = []
var parts: Array[Dictionary] = []
var material := ShaderMaterial.new()
var enabled := true

func setup(body, seed_value: int) -> void:
	terrain = body
	material.shader = preload("res://solar/living/salvage.gdshader")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ (0x1c39a7 + body.index * 5119)
	var count := 6 if body.index == 8 else rng.randi_range(2,4)
	for i in count + 2:
		var point := _location(rng,i)
		if point == Vector3.ZERO: continue
		var kind := "ruin" if i < count else ("fossil" if i == count else "geology")
		var title := "%s %02d" % [BUILDINGS[body.index],i+1]
		var story: String = LOGS[body.index]
		if kind == "fossil":
			title = "Spiral shell bed"
			story = "Stone has replaced the soft chambers. Each rib marks a season of growth."
		elif kind == "geology":
			title = "Resonant crystal fan"
			story = "The long facets grew toward a pocket of air before erosion exposed the seam."
		var site := {"id": "%s-%d" % [kind,i], "kind":kind,"point":point,"title":title,
			"region":REGIONS[body.index][body.biome_at(point)],"story":story}
		records.append(site)
		_build(site,rng)
	body.excavated.connect(_undermine)

func _location(rng: RandomNumberGenerator, index: int) -> Vector3:
	# Prefer a new province and flat land, with the first site a short walk
	# from the starter shelf. Reserve both cave mouths and the arch.
	var up := Vector3(0,.92,.38).normalized()
	var best := Vector3.ZERO
	var score := -INF
	for n in 100:
		var dir := Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
		if index == 0 and n < 64:
			dir = up.rotated(up.cross(Vector3.RIGHT).rotated(up,rng.randf()*TAU),rng.randf_range(.56,.85))
		if dir.dot(up) > .88: continue
		var p: Vector3 = terrain.surface(dir)
		if p.dot(dir) < terrain.radius - 3.6 or near_site(p,7.0): continue
		if terrain.cave_bounds.grow(2.0).has_point(p) or terrain.arch_bounds.grow(1.0).has_point(p): continue
		var frame: Transform3D = terrain.surface_frame(dir,0.0,0.0)
		var flat := frame.basis.y.dot(dir)
		if flat < .7: continue
		var weight := flat
		if terrain.biome_at(p) == index % REGIONS[terrain.index].size(): weight += .22
		if index == 0 and dir.dot(up) > .60: weight += .5
		if weight > score:
			best = p
			score = weight
			if score > 1.18: break
	return best

func standing(id: String) -> bool:
	for part in parts:
		if part.site == id and part.piece.collision_layer != 0: return true
	return false

func near_site(point: Vector3, distance: float) -> bool:
	for site in records:
		if point.distance_squared_to(site.point) < distance*distance: return true
	return false

func _build(site: Dictionary, rng: RandomNumberGenerator) -> void:
	var up: Vector3 = site.point.normalized()
	var right := up.cross(Vector3.FORWARD if absf(up.z)<.8 else Vector3.RIGHT).normalized().rotated(up,rng.randf()*TAU)
	var basis := Basis(right,up,right.cross(up))
	var tint := Color(INK[terrain.index])
	var ruin: bool = site.kind == "ruin"
	var layout: int = terrain.index
	if ruin and layout == 0 and site.id == "ruin-0":
		_settlement(site, basis, rng.seed)
		return
	var base := Color("384654") if layout in [0,1,2,5] else Color("968477")
	var stone := base.lightened(.23)
	for j in (5 if ruin else 1):
		var offset: Vector3 = [Vector3.ZERO,Vector3(-1.55,0,.3),Vector3(1.55,0,.3),Vector3(-1.6,0,2.1),Vector3(1.5,0,2.1)][j]
		var dir: Vector3 = (site.point+basis*offset).normalized()
		var foot: Vector3 = terrain.surface(dir)
		if foot.distance_to(site.point+basis*offset)>1.55: continue
		var anchor := foot - dir*.52
		if not terrain.solid_at(anchor):
			anchor = foot - dir*.80
			if not terrain.solid_at(anchor): continue
		var structure := StaticBody3D.new()
		structure.set_meta("site_id",site.id)
		structure.collision_mask = 0
		add_child(structure)
		structure.transform = Transform3D(basis,foot)
		var mesh := SurfaceTool.new()
		mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
		if not ruin:
			for k in 14:
				var phase := k*.49
				if site.kind == "fossil":
					var len := .08+k*.048
					_block(mesh,Vector3(cos(phase)*len,0,sin(phase)*len),Vector3(.34,.62,.095),Color("eacdad"),Basis(Vector3.UP,-phase))
				else:
					var angle := (k-6.5)*.12
					var height := rng.randf_range(.85,1.95)
					_block(mesh,Vector3(angle*.8,height*.28-.17,rng.randf_range(-.35,.35)),Vector3(.21,height,.24),tint.lightened(rng.randf()*.48),Basis(Vector3.BACK,-angle))
		else:
			_block(mesh,Vector3(0,-.33,0),Vector3(1.42,1.06,1.44),base)
			_block(mesh,Vector3(0,.21,0),Vector3(1.56,.14,1.54),stone)
			# Each freestanding module carries its own feet and service markings.
			for side in [-.57,.57]:
				_block(mesh,Vector3(side,-.30,-.68),Vector3(.15,.93,.21),base.darkened(.48))
				_block(mesh,Vector3(side,.07,-.79),Vector3(.115,.115,.02),tint)
			if j == 0:
				_block(mesh,Vector3(.43,1.15,.30),Vector3(.06,1.93,.06),base)
				_block(mesh,Vector3(.43,2.04,.30),Vector3(.13,.22,.13),Color("64efff"))
				for band in 3:
					_block(mesh,Vector3(.43,1.53+band*.13,.30),Vector3(.35-band*.06,.045,.06),tint)
				# A sloped register and three inset strips mark the archive.
				_block(mesh,Vector3(0,.59,0),Vector3(.75,.68,.53),base.darkened(.45))
				for line in 3:
					_block(mesh,Vector3(0,.53+line*.14,-.28),Vector3(.54-.08*line,.055,.05),tint)
				_block(mesh,Vector3(0,.98,0),Vector3(.95,.13,.68),tint,Basis(Vector3.RIGHT,.15))
			else:
				var h := rng.randf_range(1.2,2.0) if j == 3 else rng.randf_range(2.35,3.36)
				var mirror := 1.0 if j % 2 == 1 else -1.0
				if layout in [4,7,8]:
					# Interlocking weathered masonry. Only Ilyra keeps its crown.
					for k in 6:
						var width := 1.18 - .09*k
						_block(mesh,Vector3(0,.29+(k+.5)*h/6,0),Vector3(width,h/6-.024,width),stone if k%2 else base,Basis(Vector3.UP,rand_offset(j,k)))
					_block(mesh,Vector3(0,h+.32,0),Vector3(1.26,.26,1.04),tint if layout == 8 else stone)
					_block(mesh,Vector3(0,1.08,-.56),Vector3(.23,.23,.08),tint,Basis(Vector3.BACK,.785))
				elif layout in [2,5]:
					for k in 3:
						var pipe_h := h - k*.39
						_block(mesh,Vector3((k-1)*.39,pipe_h*.5,0),Vector3(.33,pipe_h,.57),base.lightened(.08*k))
						_block(mesh,Vector3((k-1)*.39,pipe_h-.19,0),Vector3(.38,.13,.65),tint)
					_block(mesh,Vector3(0,.57,0),Vector3(1.41,.53,.89),stone)
				elif layout in [3,6]:
					var a := Vector3(0,.2,0)
					for k in 5:
						var tilt := -.26*k*mirror
						var step := Vector3.UP.rotated(Vector3.BACK,tilt)*(h*.21)
						_block(mesh,a+step*.5,Vector3(.23,step.length()+.03,.38),tint if k == 3 else stone,Basis(Vector3.BACK,tilt))
						a += step
				else:
					# Ribbed cargo walls, faded stripes and a damaged sloping roof.
					_block(mesh,Vector3(0,.94,0),Vector3(.15,1.34,1.25),base.darkened(.43))
					for rib in 5:
						_block(mesh,Vector3(0,.96,(rib-2)*.23),Vector3(.24,1.20,.17),base.lightened(rib*.035))
					_block(mesh,Vector3(0,1.55,0),Vector3(.26,.115,1.27),tint)
					if j != 3:
						_block(mesh,Vector3(0,h*.5+.82,0),Vector3(.10,h-1.30,1.09),Color("183440"))
						for pane in [-.21,.21]:
							_block(mesh,Vector3(0,h*.5+.82,pane),Vector3(.16,h-1.28,.04),stone)
					else:
						_block(mesh,Vector3(mirror*.30,1.37,0),Vector3(.13,1.75,.074),base,Basis(Vector3.BACK,-mirror*.64))
					if j == 1:
						_block(mesh,Vector3(0,h+.75,.32),Vector3(.085,1.48,.085),stone)
						_block(mesh,Vector3(0,h+1.08,.32),Vector3(.72,.08,.11),base,Basis(Vector3.BACK,-.22))
						_block(mesh,Vector3(0,h+1.48,.32),Vector3(.13,.15,.13),Color("64efff"))
					for z in [-.56,.56]:
						_block(mesh,Vector3(0,h*.5+.22,z),Vector3(.19,h,.18),stone)
					_block(mesh,Vector3(0,.61,0),Vector3(.23,.72,1.16),base)
					_block(mesh,Vector3(.19*mirror,h+.16,0),Vector3(1.28,.19,1.55),stone,Basis(Vector3.BACK,mirror*.10))
					_block(mesh,Vector3(0,h-.20,0),Vector3(.28,.24,1.29),tint)
					for slat in 4:
						_block(mesh,Vector3(mirror*slat*.22,h+.30+slat*.022,0),Vector3(.115,.10,1.51),base)
		var shape := mesh.commit()
		var collider := CollisionShape3D.new()
		collider.shape = shape.create_trimesh_shape()
		structure.add_child(collider)
		if DisplayServer.get_name() != "headless":
			var model := MeshInstance3D.new()
			model.mesh = shape
			model.material_override = material
			model.visibility_range_end = 85
			structure.add_child(model)
		parts.append({"site":site.id,"piece":structure,"root":anchor,"pose":structure.transform,"fall":null})

# Keep the roof, slab and walls together, but seat and undermine each
# outbuilding separately. Clamp the spread to the reserved landing footprint.
func _settlement(site: Dictionary, frame: Basis, seed_value: int) -> void:
	var scene := Art.relic(0,seed_value,"High")
	var home: StaticBody3D
	var cabin: Transform3D = terrain.surface_frame(site.point.normalized(),.05,0.0)
	cabin.basis = Basis.looking_at(-frame.z,cabin.basis.y)
	for module: MeshInstance3D in scene.get_children():
		if module.name in ["Fence","Rubble"]: continue
		var shared := module.name in ["Slab","CabinWalls","RoofSheet"]
		if not shared or home == null:
			var pose := cabin
			if not shared:
				var offset := (frame*module.position).limit_length(3.6)
				var dir: Vector3 = (site.point+offset).normalized()
				pose = terrain.surface_frame(dir,.085,0.0)
				if pose.basis.y.dot(dir)<.70 or pose.origin.distance_to(site.point)>4.4: continue
			var anchor := pose.origin-pose.basis.y*.50
			if not terrain.solid_at(anchor): continue
			var piece := StaticBody3D.new()
			piece.set_meta("site_id",site.id)
			piece.collision_mask = 0
			add_child(piece)
			piece.transform = pose
			parts.append({"site":site.id,"piece":piece,"root":anchor,"pose":pose,"fall":null})
			if shared: home = piece
		var parent: StaticBody3D = home if shared else parts.back().piece
		var pose := module.transform
		if not shared: pose.origin = Vector3.ZERO
		var shape := CollisionShape3D.new()
		shape.shape = module.mesh.create_trimesh_shape()
		shape.transform = pose
		parent.add_child(shape)
		scene.remove_child(module)
		parent.add_child(module)
		module.transform = pose
		module.visibility_range_end = 85
	scene.free()

static func rand_offset(j: int,k: int) -> float:
	return sin(float(j*8+k))*.08

static func _block(st: SurfaceTool,p: Vector3,span: Vector3,tone: Color,rot := Basis.IDENTITY) -> void:
	var a := rot.x*span.x*.5
	var b := rot.y*span.y*.5
	var c := rot.z*span.z*.5
	var corners := [p-a-b-c,p+a-b-c,p+a+b-c,p-a+b-c,p-a-b+c,p+a-b+c,p+a+b+c,p-a+b+c]
	var indices := [0,1,2,0,2,3, 5,4,7,5,7,6, 1,5,6,1,6,2, 4,0,3,4,3,7, 3,2,6,3,6,7, 4,5,1,4,1,0]
	var uv := [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]
	for face in 6:
		var normal: Vector3 = [-rot.z,rot.z,rot.x,-rot.x,rot.y,-rot.y][face]
		for k in 6:
			st.set_color(tone)
			st.set_uv(uv[k])
			st.set_normal(normal)
			st.add_vertex(corners[indices[face*6+k]])

func _undermine(_points, _brush) -> void:
	refresh(true)

func refresh(animate := false) -> void:
	for part in parts:
		var piece: StaticBody3D = part.piece
		var intact: bool = enabled and terrain.solid_at(part.root)
		if animate and (piece.collision_layer != 0) == intact: continue
		if part.fall != null: part.fall.kill()
		piece.collision_layer = 1 if intact else 0
		piece.transform = part.pose
		piece.visible = intact
		if not intact and animate and DisplayServer.get_name() != "headless":
			piece.show()
			var pivot: Transform3D = part.pose
			var end := pivot.rotated_local(Vector3.RIGHT,.97)
			end.origin -= pivot.basis.y * 2.2
			part.fall = piece.create_tween()
			part.fall.tween_property(piece,"transform",end,.46).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			part.fall.tween_callback(piece.hide)
