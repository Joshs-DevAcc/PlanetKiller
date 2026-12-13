extends RefCounted
## Checks for free decor placement (decor_snap.gd): deck corners, wall and
## rock mounts, tabletops, overlap and support rules. Run from kit_checks.

static func run(build, world, check: Callable) -> void:
	var center: Vector3 = world.center_of(0)
	var point: Vector3 = world.surface_point(0, Vector3(-0.35, 1, 0.3).normalized())
	var deck = build.place(build.layout("floor", {"position": point, "normal": (point - center).normalized()}, center, Vector3.FORWARD, 0))
	check.call(deck != null, "a test deck for decor placement")
	if deck == null: return
	var frame: Transform3D = deck.global_transform
	var up: Vector3 = frame.basis.y
	var aim := func(host, local: Vector3, kind: String, turns := 0) -> Dictionary:
		return build.layout(kind, {"collider": host, "position": host.global_transform * local, "normal": host.global_basis.y}, center, Vector3.FORWARD, turns)
	var corner: Dictionary = aim.call(deck, Vector3(1.3, 0.18, -1.3), "lamp_post")
	var at: Vector3 = frame.affine_inverse() * corner.get("pose", Transform3D()).origin if not corner.is_empty() else Vector3.ZERO
	check.call(not corner.is_empty() and at.x > 0.9 and at.z < -0.9 and absf(at.y - 0.18) < 0.01 and absf(at.x) + 0.25 <= 1.4, "a lamp post aimed at a deck corner stands in that corner, inside the deck")
	var fern_plan: Dictionary = aim.call(deck, Vector3(-0.7, 0.18, 0.35), "potted_fern")
	var fern = build.place(fern_plan)
	check.call(fern.get_meta("parent") == deck.get_meta("site") and (frame.affine_inverse() * fern.global_position).distance_to(Vector3(-0.7, 0.18, 0.35)) < 0.01, "small decor snaps to the deck grid where it is aimed")
	check.call(aim.call(deck, Vector3(-0.72, 0.18, 0.33), "toolbox").is_empty(), "two pieces cannot stand inside each other")
	check.call(aim.call(deck, Vector3(0, 0.18, 0), "wall_lamp").is_empty(), "a wall sconce cannot stand on a floor")
	var deck_b = build.place(build.layout("floor", {"collider": deck, "position": frame * Vector3(0, 0.18, 1.3), "normal": up}, center, Vector3.FORWARD, 0))
	var first = build.place(aim.call(deck_b, Vector3(-0.35, 0.18, 0.0), "locker"))
	check.call(first != null and aim.call(deck_b, Vector3(0.0, 0.18, 0.0), "locker").is_empty() and not aim.call(deck_b, Vector3(0.0, 0.18, 0.95), "toolbox").is_empty(), "a second locker one grid step away is refused, but a toolbox beside it fits")
	var wall = build.place(build.layout("wall", {"collider": deck, "position": frame * Vector3(0, 0.18, -1.3), "normal": up}, center, Vector3.FORWARD, 0))
	var inside: float = signf((wall.global_transform.affine_inverse() * deck.global_position).z)
	var sconce_plan: Dictionary = aim.call(wall, Vector3(0.5, 1.63, inside * 0.08), "wall_lamp")
	var mount: Vector3 = wall.global_transform.affine_inverse() * sconce_plan.get("pose", Transform3D()).origin if not sconce_plan.is_empty() else Vector3.ZERO
	check.call(not sconce_plan.is_empty() and absf(mount.y - 1.6) < 0.06 and absf(mount.x - 0.35) < 0.01 and signf(mount.z) == inside and sconce_plan.pose.basis.z.dot(wall.global_basis.z * inside) > 0.99, "a wall sconce hangs on the aimed face of a wall at the aimed height")
	var sconce = build.place(sconce_plan)
	check.call(sconce.get_meta("parent") == wall.get_meta("site") and not build.reclaim_hint(wall).is_empty(), "a wall holding decor cannot be reclaimed first")
	var shelf = build.place(aim.call(wall, Vector3(-0.7, 1.1, inside * 0.08), "wall_shelf"))
	var lantern: Dictionary = aim.call(shelf, Vector3(0.1, 0.0, 0.17), "lantern")
	var on_shelf: Vector3 = shelf.global_transform.affine_inverse() * lantern.get("pose", Transform3D()).origin if not lantern.is_empty() else Vector3.ONE
	check.call(not lantern.is_empty() and absf(on_shelf.y) < 0.01 and absf(on_shelf.z - 0.17) < 0.02 and lantern.parent == shelf.get_meta("site"), "a lantern sits on top of a wall shelf")
	var rail = build.place(build.layout("railing", {"collider": deck, "position": frame * Vector3(1.3, 0.18, 0), "normal": up}, center, Vector3.FORWARD, 0))
	check.call(aim.call(rail, Vector3(0, 0.6, 0.07), "banner").is_empty() and not aim.call(rail, Vector3(0, 0.6, 0.07), "wall_lamp").is_empty(), "a banner is too tall for a railing but a sconce fits")
	var table = build.place(build.layout("mess_table", {"position": world.surface_point(0, Vector3(-0.1, 1, 0.45).normalized()), "normal": (world.surface_point(0, Vector3(-0.1, 1, 0.45).normalized()) - center).normalized()}, center, Vector3.FORWARD, 0))
	var box: Dictionary = aim.call(table, Vector3(0.3, 0.82, 0.1), "toolbox")
	var on_table: Vector3 = table.global_transform.affine_inverse() * box.get("pose", Transform3D()).origin if not box.is_empty() else Vector3.ZERO
	check.call(not box.is_empty() and absf(on_table.y - 0.825) < 0.01 and absf(on_table.x - 0.3) < 0.01, "a toolbox sits on a mess table where it is aimed")
	var post: Dictionary = aim.call(table, Vector3(0.3, 0.82, 0.1), "lamp_post")
	check.call(post.is_empty() or (table.global_transform.affine_inverse() * post.pose.origin).y < 0.5, "a lamp post never stands on a table top")
	var ground: Vector3 = world.surface_point(0, Vector3(0.3, 1, 0.2).normalized())
	var radial: Vector3 = (ground - center).normalized()
	check.call(build.layout("banner", {"position": ground, "normal": radial}, center, Vector3.FORWARD, 0).is_empty(), "wall mounts refuse flat ground")
	var side := radial.cross(Vector3.FORWARD).normalized()
	var rock: Dictionary = build.layout("wall_lamp", {"position": ground, "normal": side}, center, Vector3.FORWARD, 0)
	check.call(not rock.is_empty() and rock.anchored and rock.pose.basis.z.dot(side) > 0.99 and rock.pose.basis.y.dot(radial) > 0.99, "a sconce hangs upright on a steep rock face")
	var saved: Array = build.serialize()
	var poses := {}
	for record in saved: poses[record.site] = record.pose
	build.restore(saved)
	var kept: bool = build.serialize().size() == saved.size()
	for record in build.serialize():
		kept = kept and poses.get(record.site, Transform3D()).is_equal_approx(record.pose)
	check.call(kept and poses.has(sconce.get_meta("site")), "wall and deck decor survive a save and reload in place")
	build.restore([])
	var embedded = build.place({"kind": "wall_lamp", "pose": Transform3D(Basis.looking_at(-radial, side), ground), "body": 0, "anchored": true})
	var floating = build.place({"kind": "wall_lamp", "pose": Transform3D(Basis.looking_at(-radial, side), ground + radial * 6.0), "body": 0, "anchored": true})
	build.checked_mass.clear()
	build.validate_supports()
	check.call(is_instance_valid(embedded) and embedded in build.pieces and floating not in build.pieces, "a rock-mounted sconce stays while rock is behind it and falls without")
