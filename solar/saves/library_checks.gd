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
