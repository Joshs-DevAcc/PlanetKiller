extends RefCounted
const Library = preload("res://solar/saves/expeditions.gd")

static func run(game,check: Callable) -> void:
	var dir := "user://library-check-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(dir)
	var library := Library.new()
	library.legacy = dir.path_join("solar-frontier-v1.save")
	library.root = dir.path_join("slots")
	var snapshot: Dictionary = game.snapshot()
	for path in [library.legacy+".bak",dir.path_join("solar-voyage-123-45.save")]:
		var file := FileAccess.open(path,FileAccess.WRITE)
		file.store_var(snapshot)
		file.close()
	library.open_library()
	library.open_library()
	var active := library.list_slots(false)
	var archives := library.list_slots(true)
	check.call(active.size()==1 and archives.size()==1,"legacy backup and archived voyages migrate once and keep their status")
	if not active.is_empty():
		var id: String = active[0].id
		library.save(id,snapshot,3720)
		var row: Dictionary = library.list_slots(false)[0]
		check.call(row.seconds == 3720 and row.level == game.economy.level and row.location == "Orbital station" and row.played > 0 and row.has("skills"),"save previews show location, playtime, research and last played")
		library.save(id,snapshot,3700,true)
		var auto_path := library.root.path_join(id).path_join("autosave")
		var interrupted := FileAccess.open(auto_path,FileAccess.READ_WRITE)
		interrupted.resize(interrupted.get_length()-7)
		interrupted.close()
		var shown: Dictionary = library.list_slots(false)[0]
		var actual := library.read_state(id)
		check.call(library.recovered and shown.seconds == actual.preview.seconds and shown.seconds == 0.0, "an interrupted autosave previews the same fallback that will load")
		library.save(id,snapshot,4100)
		var changed := FileAccess.open(auto_path,FileAccess.READ_WRITE)
		var old_reader: Dictionary = changed.get_var(false)
		var payload_offset := changed.get_position()
		check.call(old_reader.seconds == 4100 and changed.get_var(false).world == snapshot.world, "checksummed expeditions still use the original two-Variant layout")
		changed.seek(payload_offset + 8)
		var byte := changed.get_8()
		changed.seek(payload_offset + 8)
		changed.store_8(byte ^ 1)
		changed.close()
		var backup := library.read_state(id)
		check.call(library.recovered and backup.preview.seconds == 0.0 and backup.data.world == snapshot.world, "a flipped payload byte falls back before decoding and keeps the last good terrain")
		for path in [auto_path,auto_path+".bak"]:
			var damaged := FileAccess.open(path,FileAccess.WRITE)
			damaged.store_var({"interrupted":true})
			damaged.close()
		var surviving: Dictionary = library.list_slots(false)[0]
		check.call(not surviving.can_resume and surviving.seconds == 3700 and library.read_state(id,library.points(id)[0].id).data.world == snapshot.world,"a manual checkpoint can recover an expedition after both rolling saves are damaged")
		library.erase(id)
		library.open_library()
		check.call(library.list_slots(false).is_empty(),"deleting a migrated expedition does not resurrect the legacy copy")
	check.call(not library.erase("../") and not library.rename("unknown","outside"),"slot operations require a real library ID")
	clean_fixture(dir)
	clean_fixture(game.save_path.get_base_dir())

static func clean_fixture(dir: String) -> void:
	# Only recurse into scratch directories created by these regression fixtures.
	if not (dir.begins_with("user://library-check-") or dir.begins_with("user://solar-test-") or dir.begins_with("user://shift-test-")) or ".." in dir:
		return
	var folder := DirAccess.open(dir)
	if folder:
		for child in folder.get_directories():
			clean_fixture(dir.path_join(child))
		for file in folder.get_files():
			folder.remove(file)
		folder = null
		DirAccess.remove_absolute(dir)
