extends RefCounted
## One directory per expedition. The small preview and matching simulation state
## rotate together, so listing the library never decodes planet density buffers.
const Worlds = preload("res://solar/world/system.gd")
var root := "user://expeditions"
var legacy := "user://solar-frontier-v1.save"
var recovered := false
var _damaged_primaries := {}

func _id() -> String:
	return Crypto.new().generate_random_bytes(12).hex_encode()

func _safe(id: String) -> bool:
	return id.length() == 24 and id.is_valid_hex_number(false) and id == id.to_lower()

func _path(id: String) -> String:
	return root.path_join(id)

# store_var writes a four-byte size followed by an encoded Variant. Check that
# the whole record exists before decoding it or offering it for resume.
func _record_size(file: FileAccess) -> int:
	if file.get_length() - file.get_position() < 4: return 0
	var length := file.get_32()
	if length < 4 or length > file.get_length() - file.get_position(): return 0
	return length

func _next(file: FileAccess, digest := PackedByteArray()) -> Dictionary:
	var length := _record_size(file)
	if length == 0: return {}
	var bytes := file.get_buffer(length)
	if bytes.size() != length or (not digest.is_empty() and digest != _checksum(bytes)):
		return {}
	var value: Variant = bytes_to_var(bytes)
	return value if value is Dictionary else {}

func _checksum(bytes: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish()

func _record(path: String, backup := true, paired := false) -> Dictionary:
	for candidate in [path, path + ".bak"] if backup else [path]:
		if FileAccess.file_exists(candidate):
			var file := FileAccess.open(candidate, FileAccess.READ)
			if file:
				var value := _next(file)
				if paired and (not _valid_preview(value) or _record_size(file) == 0):
					continue
				if not value.is_empty(): return value
	return {}

func _write(path: String, first: Dictionary, second := {}, keep_backup := true) -> bool:
	var temp := path + ".new"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		return false
	if second.is_empty():
		file.store_var(first)
	else:
		# Keep the original two-Variant layout readable by older builds. Hash
		# the exact saved bytes once, so dictionary ordering cannot affect it.
		var bytes := var_to_bytes(second)
		if bytes.is_empty(): return false
		first = first.duplicate()
		first.payload_sha256 = _checksum(bytes)
		file.store_var(first)
		file.store_32(bytes.size())
		file.store_buffer(bytes)
	file.flush()
	var err := file.get_error()
	file.close()
	if err != OK:
		return false
	if keep_backup and FileAccess.file_exists(path):
		if DirAccess.rename_absolute(path, path + ".bak") != OK:
			return false
	return DirAccess.rename_absolute(temp, path) == OK

func _meta(id: String) -> Dictionary:
	if not _safe(id):
		return {}
	var path := _path(id).path_join("details")
	for candidate in [path,path + ".bak"]:
		var meta := _record(candidate,false)
		if meta.get("archived") is bool and meta.get("name") is String:
			return meta
	return {}

static func valid(data: Variant) -> bool:
	if not data is Dictionary or not data.get("world") is Dictionary: return false
	if data.get("version") == 4:
		if not Worlds.valid_volumes(data.world): return false
	elif not data.get("version") in [1,2,3] or not data.world.get("layout",0) in [0,1,2]:
		return false
	return data.get("economy") is Dictionary and data.get("pilot") is Dictionary and data.get("structures",[]) is Array and data.get("cores",[]) is Array and data.get("extractors",[]) is Array and data.get("shift",{}) is Dictionary and data.get("freight",{}) is Dictionary

func _preview(data: Dictionary, seconds: float, stamp: int) -> Dictionary:
	var pilot: Dictionary = data.pilot
	var world_id := clampi(int(pilot.get("body",0)),0,Worlds.NAMES.size()-1)
	var research: Variant = data.economy.get("research",{})
	var skills: Dictionary = research if research is Dictionary else {}
	return {"location":"Orbital station" if pilot.get("station",false) else Worlds.NAMES[world_id],
		"level":int(data.economy.get("level",1)), "skills":skills.values().count(true),
		"seconds":seconds, "played":stamp}

func _valid_preview(value: Variant) -> bool:
	return value is Dictionary and value.get("played") is int and value.get("location") is String and value.get("level") is int and value.get("skills") is int and (value.get("seconds") is float or value.get("seconds") is int)

func _create(id: String, title: String, data: Dictionary, archived: bool, stamp: int) -> bool:
	if DirAccess.make_dir_recursive_absolute(_path(id)) != OK:
		return false
	var dir := _path(id)
	if not _write(dir.path_join("autosave"),_preview(data,0.0,stamp),data):
		return false
	return _write(dir.path_join("details"), {"name":title,"archived":archived})

func create(title: String, data: Dictionary) -> String:
	var id := _id()
	var name := title.strip_edges().left(60)
	if name.is_empty():
		name = "Expedition %s" % str(data.world.get("seed",id.left(6)))
	return id if _create(id,name,data,false,int(Time.get_unix_time_from_system())) else ""

func open_library() -> void:
	if DirAccess.make_dir_recursive_absolute(root) != OK:
		return
	var sources := PackedStringArray([legacy])
	var dir := DirAccess.open(legacy.get_base_dir())
	if dir:
		for filename in dir.get_files():
			if filename.begins_with("solar-voyage-") and filename.ends_with(".save"):
				sources.append(legacy.get_base_dir().path_join(filename))
	var imported := _record(root.path_join("imports"))
	for source in sources:
		if imported.has(source):
			continue
		var data := {}
		var stamp := 0
		for path in [source,source + ".bak"]:
			var candidate := _record(path,false)
			if valid(candidate):
				data = candidate
				stamp = FileAccess.get_modified_time(path)
				break
		if data.is_empty():
			continue
		var id := source.sha256_text().left(24)
		var archived := source != legacy
		var title := "Recovered voyage %s" % str(data.world.get("seed",id.left(6))) if archived else "Original expedition"
		if not _meta(id).is_empty() or _create(id,title,data,archived,stamp):
			imported[source] = id
			_write(root.path_join("imports"),imported)

func list_slots(archived: bool) -> Array:
	var rows := []
	var dir := DirAccess.open(root)
	if not dir:
		return rows
	for id in dir.get_directories():
		var meta := _meta(id)
		if meta.is_empty() or bool(meta.get("archived",false)) != archived:
			continue
		var path := _path(id).path_join("autosave")
		var preview := _record(path,true,true)
		var can_resume := _valid_preview(preview)
		if not can_resume:
			var checkpoints := points(id)
			if checkpoints.is_empty():
				preview = {"played":int(FileAccess.get_modified_time(_path(id).path_join("details")))}
			else:
				preview = checkpoints[0].duplicate()
		preview.can_resume = can_resume
		preview.merge(meta,true)
		preview.id = id
		rows.append(preview)
	rows.sort_custom(func(a,b): return a.played > b.played if a.played != b.played else a.id < b.id)
	return rows

func display_name(id: String) -> String:
	return str(_meta(id).get("name",""))

func most_recent() -> String:
	var id := str(_record(root.path_join("current")).get("id",""))
	var meta := _meta(id)
	var rows := list_slots(false)
	if not meta.is_empty() and not meta.archived:
		for row in rows:
			if row.id == id and row.can_resume: return id
	for row in rows:
		if row.can_resume: return row.id
	return ""

func select(id: String) -> bool:
	var meta := _meta(id)
	return not meta.is_empty() and not meta.archived and _write(root.path_join("current"),{"id":id})

func rename(id: String, title: String) -> bool:
	var meta := _meta(id)
	var name := title.strip_edges().left(60)
	if meta.is_empty() or name.is_empty():
		return false
	meta.name = name
	return _write(_path(id).path_join("details"),meta)

func archive(id: String, value: bool) -> bool:
	var meta := _meta(id)
	if meta.is_empty():
		return false
	meta.archived = value
	return _write(_path(id).path_join("details"),meta)

func read_state(id: String, point := "") -> Dictionary:
	if _meta(id).is_empty() or (point != "" and not _safe(point)):
		return {}
	var path := _path(id).path_join("autosave" if point.is_empty() else "point-" + point)
	for candidate in [path,path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var file := FileAccess.open(candidate,FileAccess.READ)
		if not file or file.get_length() < 8:
			continue
		var preview := _next(file)
		if not _valid_preview(preview): continue
		var digest: Variant = preview.get("payload_sha256",PackedByteArray())
		if not digest is PackedByteArray: continue
		var data := _next(file,digest)
		if valid(data):
			if point.is_empty():
				recovered = candidate != path
				if recovered: _damaged_primaries[id] = true
				else: _damaged_primaries.erase(id)
			return {"data":data,"preview":preview}
	if point.is_empty(): _damaged_primaries[id] = true
	return {}

func save(id: String, data: Dictionary, seconds: float, manual := false, label := "") -> bool:
	var meta := _meta(id)
	if meta.is_empty() or meta.archived:
		return false
	var preview := _preview(data,seconds,int(Time.get_unix_time_from_system()))
	if not label.is_empty(): preview.label = label
	var file := "point-" + _id() if manual else "autosave"
	var ok := _write(_path(id).path_join(file),preview,data,not _damaged_primaries.has(id) and not manual)
	if ok and not manual:
		_damaged_primaries.erase(id)
		recovered = false
	return ok

func points(id: String) -> Array:
	var rows := []
	if _meta(id).is_empty():
		return rows
	var dir := DirAccess.open(_path(id))
	if not dir: return rows
	for file in dir.get_files():
		if file.begins_with("point-") and _safe(file.trim_prefix("point-")):
			var meta := _record(_path(id).path_join(file),false,true)
			if _valid_preview(meta):
				meta.id = file.trim_prefix("point-")
				rows.append(meta)
	rows.sort_custom(func(a,b): return a.played > b.played if a.played != b.played else a.id < b.id)
	return rows

func erase(id: String) -> bool:
	if _meta(id).is_empty():
		return false
	# Move the entire slot out of the library first. A partial cleanup cannot
	# leave a selectable slot with half its checkpoints missing.
	var trash := root.path_join(".removed-" + id)
	if DirAccess.rename_absolute(_path(id),trash) != OK:
		return false
	var dir := DirAccess.open(trash)
	if not dir: return true
	for file in dir.get_files():
		dir.remove(file)
	dir = null
	DirAccess.remove_absolute(trash)
	return true
