extends RefCounted
## Living Worlds art collection: the one file gameplay preloads.
##
##     const LivingArt := preload("res://solar/living/art/collection.gd")
##     var grazer := LivingArt.specimen(0, 0, "High")      # Vesper ledgeback grazer
##     var plant := LivingArt.vegetation(0, 2, 1234)        # Vesper highland clump
##     var ruin := LivingArt.relic(0, 99)                   # Vesper frontier settlement
##
## Conventions: +Y up, -Z forward, origin at the feet or footprint centre, metres.
## Nothing collides. Meshes are pooled: every animal, plant and ruin module of a
## kind shares one ArrayMesh and one of two shader materials, and per-instance
## shader parameters carry decay, frost and tint.
##
## World ids follow solar/world/system.gd NAMES: 0 Vesper, 1 Rime, 2 Cinder,
## 3 Verdance, 4 Aurelia, 5 Ferrum, 6 Canopy, 7 Obsidia, 8 Ilyra.
## Species 0 and 1 per world. Biomes 0-2 (Ilyra 0-4).
## Quality: "Low", "Medium", "High", "Ultra" (the Settings preset names);
## "Custom" and unknown names use Medium.

const Kit := preload("res://solar/living/art/mesh_kit.gd")
const Bestiary := preload("res://solar/living/art/bestiary.gd")
const Flora := preload("res://solar/living/art/flora_art.gd")
const Relics := preload("res://solar/living/art/relic_art.gd")
const Atmosphere := preload("res://solar/living/art/atmosphere.gd")

const WORLD_NAMES := ["Vesper", "Rime", "Cinder", "Verdance", "Aurelia", "Ferrum", "Canopy", "Obsidia", "Ilyra"]
const SPECIES_PER_WORLD := 2
## Metres shown by the scale bar on each journal plate.
const PLATE_SCALE := [[1.0, 1.0], [1.0, 0.1], [0.1, 0.1], [1.0, 0.1], [1.0, 1.0], [1.0, 0.1], [0.1, 0.1], [1.0, 0.1], [5.0, 5.0]]
const POSE_STATES := ["walk", "rest", "graze", "fly", "flee"]

## Journal and spawning facts per species. Gameplay owns real names and numbers;
## these are the art team's suggestions and what each model was drawn for.
const SPECIES := [
	[{"key": "ledgeback_grazer", "name": "Ledgeback grazer", "role": "rock grazer", "plan": "quad", "herd": [3, 7], "habitat": "Mesa ledges and lichen-streaked scree", "note": "Scrapes lichen from sandstone with a broad horn lip. Rests in rows along ledges where its banded back plates pass for weathered rock."},
	 {"key": "dust_runner", "name": "Dust runner", "role": "dust runner", "plan": "biped", "herd": [2, 5], "habitat": "Open pans between the mesas", "note": "A light biped that outruns the afternoon gusts. The fringe on its neck stands up when it bolts, flashing pale undersides to the rest of the flock."}],
	[{"key": "frost_crawler", "name": "Frost crawler", "role": "frost crawler", "plan": "hexapod", "herd": [1, 4], "habitat": "Crystal fields and blue ice seams", "note": "Six-legged and slow, it grows ice spines along its back from its own breath and sheds them in a ring when it settles to rest."},
	 {"key": "snow_glider", "name": "Snow glider", "role": "snow glider", "plan": "flier", "herd": [2, 6], "habitat": "Wind-scoured ridgelines", "note": "Long pale wings and twin tail streamers let it ride the katabatic wind for hours with barely a beat."}],
	[{"key": "ember_beetle", "name": "Ember beetle", "role": "ember beetle", "plan": "hexapod", "herd": [3, 9], "habitat": "Warm clinker fields near the rings' shadow", "note": "Stores heat under cracked wing cases. The seams glow brighter as the beetle warms and fade while it rests."},
	 {"key": "cinder_lizard", "name": "Cinder lizard", "role": "lizard", "plan": "sprawl", "herd": [1, 3], "habitat": "Basalt shelves and vent rims", "note": "Basks with its throat fan open on hot rock, then sprints flat to the ground between vents."}],
	[{"key": "mossback_grazer", "name": "Mossback herd grazer", "role": "herd grazer", "plan": "quad", "herd": [5, 12], "habitat": "Folded meadow ridges", "note": "Tall, long-necked and patient. Moss and small flowers take root in the felt on its back, so each herd carries its own garden."},
	 {"key": "lantern_pollinator", "name": "Lantern pollinator", "role": "pollinator", "plan": "insect_flier", "herd": [3, 8], "habitat": "Flowering meadows", "note": "Hovers on four wings with a softly lit abdomen, visiting blooms along a fixed circuit each day."}],
	[{"key": "dune_burrower", "name": "Dune burrower", "role": "sand burrower", "plan": "serpent", "herd": [1, 2], "habitat": "Dune slopes and buried temple courts", "note": "Swims through loose sand behind a shovel-plated head. A ripple and a line of scales are usually all a surveyor sees."},
	 {"key": "sailback", "name": "Sailback", "role": "sailback", "plan": "quad", "herd": [2, 5], "habitat": "Dune crests at dawn", "note": "Turns its veined dorsal sail to the low sun to warm up, and edge-on to the wind to cool down."}],
	[{"key": "iron_scavenger", "name": "Iron scavenger", "role": "iron scavenger", "plan": "quad", "herd": [2, 4], "habitat": "Escarpment talus and spoil heaps", "note": "Lean and wary. It chews oxidised scree for minerals and its spines take on a metallic sheen as it ages."},
	 {"key": "compass_beetle", "name": "Compass beetle", "role": "compass beetle", "plan": "hexapod", "herd": [4, 10], "habitat": "Nickel flats", "note": "A lodestone horn keeps it pointed toward the world's north pole whenever it stops. Surveyors used them before charts."}],
	[{"key": "bough_climber", "name": "Bough climber", "role": "tree climber", "plan": "sprawl", "herd": [1, 4], "habitat": "Trunks and the forest floor", "note": "Wide-eyed and long-fingered, it grips bark with a coiled tail and drops to the ferns to feed at dusk."},
	 {"key": "luminous_moth", "name": "Luminous moth", "role": "luminous moth", "plan": "insect_flier", "herd": [3, 10], "habitat": "Understory clearings", "note": "Its wing eyespots glow in the green dark beneath the canopy. Clouds of them drift toward work lamps."}],
	[{"key": "glass_crawler", "name": "Glass crawler", "role": "crawler", "plan": "hexapod", "herd": [1, 3], "habitat": "Obsidian flows and vent fields", "note": "Shards of volcanic glass grow from its carapace like a cut gemstone. It clicks across cooled flows at night."},
	 {"key": "ash_glider", "name": "Ash glider", "role": "ash glider", "plan": "flier", "herd": [2, 5], "habitat": "Rising thermals over the ridges", "note": "Soot-dark membranes with ember-lit trailing edges. It circles the ash plumes and rarely lands."}],
	[{"key": "crown_titan", "name": "Crown titan", "role": "crown titan", "plan": "quad", "herd": [1, 2], "habitat": "Crown meadows and ice highlands", "note": "The largest animal in the system. Aether crystals grow from its back in a crown that brightens as it calls."},
	 {"key": "reef_leviathan", "name": "Reef leviathan", "role": "reef leviathan", "plan": "swimmer", "herd": [1, 1], "habitat": "Above the aether reefs", "note": "Drifts through the dense air over the reef groves on broad fins, trailing lit filaments that the reef seems to answer."}],
]

## A posed animal (CreatureRig). Call pose(phase, state, speed) each frame.
static func specimen(world_id: int, species: int, quality: String) -> Node3D:
	var rig := Bestiary.build(world_id, species, quality)
	rig.set_meta("info", info(world_id, species))
	return rig

## One plant clump at the origin. quality scales its visibility distance.
static func vegetation(world_id: int, biome: int, seed_value: int, quality := "Medium") -> Node3D:
	return Flora.build(world_id, biome, seed_value, quality)

## One ruin set piece for the world's theme, varied by seed.
static func relic(world_id: int, seed_value: int, quality := "Medium") -> Node3D:
	return Relics.build(world_id, seed_value, quality)

static func info(world_id: int, species: int) -> Dictionary:
	var d: Dictionary = SPECIES[clampi(world_id, 0, 8)][clampi(species, 0, 1)].duplicate()
	d["world"] = WORLD_NAMES[clampi(world_id, 0, 8)]
	d["plate"] = journal_plate_path(world_id, species)
	d["plate_scale_m"] = PLATE_SCALE[clampi(world_id, 0, 8)][clampi(species, 0, 1)]
	return d

static func biome_count(world_id: int) -> int:
	return Flora.biome_count(world_id)

## Plant kinds and their pooled meshes for a biome, for MultiMesh placement.
static func vegetation_kinds(world_id: int, biome: int) -> Array[Dictionary]:
	return Flora.kinds(world_id, biome)

## A single merged, static mesh of an animal in its standing pose for herds
## beyond the far distance (MultiMesh friendly). Cached.
static func distant_mesh(world_id: int, species: int) -> ArrayMesh:
	var key := "distant/%d/%d" % [world_id, species]
	return Kit.cached(key, func(st):
		var rig := Bestiary.build(world_id, species, "Low")
		rig.instant = true
		rig.pose(0.0, "walk", 0.0)
		for m in rig.meshes():
			if not (m is MeshInstance3D) or (m as MeshInstance3D).mesh == null:
				continue
			var coarse: bool = m.get_meta("coarse", false)
			if not coarse and (int(m.get_meta("tier", 0)) != 0 or m.get_meta("fine", false)):
				continue  # fine twins and ornaments
			var mi := m as MeshInstance3D
			var x := _relative(rig, mi)
			# Re-emit through the kit so the merged mesh keeps flat normals and colours.
			var arrays := mi.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var flip := x.basis.determinant() < 0.0
			for i in range(0, verts.size(), 3):
				# Stored order is a, c, b (see Kit.tri).
				var a := x * verts[i]
				var c := x * verts[i + 1]
				var b := x * verts[i + 2]
				if flip:
					Kit.tri(st, a, c, b, cols[i])
				else:
					Kit.tri(st, a, b, c, cols[i])
		rig.free())

static func _relative(root: Node3D, n: Node3D) -> Transform3D:
	var x := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			x = (cur as Node3D).transform * x
		cur = cur.get_parent()
	return x

## Applies planet degradation (0 healthy, 1 the world is breaking apart) to
## every mesh under node: colours drain toward ash, soot and dust settle on
## upward faces, glows dim and plants droop.
static func degrade(node: Node, progress: float) -> void:
	var p := clampf(progress, 0.0, 1.0)
	var plant := node.has_meta("kind")
	_each_geometry(node, func(g: GeometryInstance3D):
		g.set_instance_shader_parameter("decay", p)
		if plant:
			g.set_instance_shader_parameter("wilt", smoothstep(0.35, 1.0, p)))

## Rime on upward faces (Rime, Ilyra highlands, or any cold snap).
static func frost(node: Node, amount: float) -> void:
	_each_geometry(node, func(g: GeometryInstance3D): g.set_instance_shader_parameter("frost", clampf(amount, 0.0, 1.0)))

## Per-instance colour multiplier, e.g. to vary individuals in a herd.
static func tint(node: Node, color: Color) -> void:
	_each_geometry(node, func(g: GeometryInstance3D): g.set_instance_shader_parameter("tint", color))

## Slow breathing of emissive paint (titan crowns, moths, reef plants).
static func pulse(node: Node, amount: float) -> void:
	_each_geometry(node, func(g: GeometryInstance3D): g.set_instance_shader_parameter("pulse", clampf(amount, 0.0, 1.0)))

static func _each_geometry(node: Node, fn: Callable) -> void:
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			fn.call(n)
		stack.append_array(n.get_children())

## Weather particles to parent to the camera (see atmosphere.gd).
static func weather(world_id: int, biome: int, quality := "Medium") -> Node3D:
	return Atmosphere.weather(world_id, biome, quality)

## Lighting and fog suggestions per world, biome and degradation progress.
static func mood(world_id: int, biome: int, progress := 0.0) -> Dictionary:
	return Atmosphere.mood(world_id, biome, progress)

const JOURNAL_KEYS := ["vesper", "rime", "cinder", "verdance", "aurelia", "ferrum", "canopy", "obsidia", "ilyra"]

## Ink-and-wash field plate for the journal (1024x576, no text). The scale bar
## length in metres is in journal/scale_bars.json and info()["plate_scale_m"].
static func journal_plate(world_id: int, species: int) -> Texture2D:
	return load(journal_plate_path(world_id, species)) as Texture2D

static func journal_plate_path(world_id: int, species: int) -> String:
	return "res://solar/living/art/journal/%s_%d.png" % [JOURNAL_KEYS[clampi(world_id, 0, 8)], clampi(species, 0, 1)]

## Builds every mesh for a world up front so the first herd does not hitch.
static func prewarm(world_id: int, quality := "Medium") -> void:
	for s in SPECIES_PER_WORLD:
		var rig := specimen(world_id, s, quality)
		rig.free()
		distant_mesh(world_id, s)
	for b in biome_count(world_id):
		Flora.kinds(world_id, b)
	relic(world_id, 0, quality).free()

static func pooled_mesh_count() -> int:
	return Kit.cache_size()
