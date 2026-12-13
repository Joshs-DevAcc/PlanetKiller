class_name SaveGame
extends RefCounted
## Saves and loads your progress: money, upgrades, backpack, everything you built,
## and the whole terrain (so holes you dug stay dug).
##
## Files go in Godot's user folder. On Windows that is
## %APPDATA%\Godot\app_userdata\Planet Killer\

const DIR := "user://"
const ROUND_SLOT := "round_planet/"
const SLOT_FILE := "world_slot.cfg"
const STATE_FILE := "save.json"
const WORLD_FILE := "world.bin"
## Bump when the world format changes so old terrain saves are ignored.
const VERSION := 1
# Optional survey data follows the terrain arrays and the listening-spike mask.
# Keeping it with the terrain makes the marks and the holes one snapshot.
const SURVEY_TAG := 0x53525631


static func has_save(dir := DIR) -> bool:
	return FileAccess.file_exists(dir + STATE_FILE)


static func active_directory(save_root := DIR) -> String:
	var config := ConfigFile.new()
	if config.load(save_root + SLOT_FILE) == OK and config.get_value("worlds", "round_planet", false) == true:
		return save_root + ROUND_SLOT
	return save_root


## The selector is created only for a paired quarry and round planet. Its
## existence also remembers the original slot's quarry shape after Start over.
static func select_slot(round_planet: bool, save_root := DIR) -> bool:
	if DirAccess.make_dir_recursive_absolute(save_root) != OK:
		return false
	var config := ConfigFile.new()
	config.set_value("worlds", "round_planet", round_planet)
	var path := save_root + SLOT_FILE
	return config.save(path + ".new") == OK and DirAccess.rename_absolute(path + ".new", path) == OK


## A partial or unreadable destination must never be mistaken for an empty slot.
static func can_visit(dir: String, quarry: bool) -> bool:
	if DirAccess.make_dir_recursive_absolute(dir) != OK or not _recover_save(dir):
		return false
	if not has_save(dir):
		return not quarry and not FileAccess.file_exists(dir + WORLD_FILE)
	var state := load_state(dir)
	if state.is_empty() or is_legacy_quarry(state) != quarry:
		return false
	var size_m := WorldConfig.LEGACY_WORLD_SIZE if quarry else WorldConfig.WORLD_SIZE
	var grid := Vector3i((size_m / WorldConfig.VOXEL_SIZE).round())
	return load_world(grid.x * grid.y * grid.z, dir).size() >= 2


## Every untagged world predates the spherical generator.
static func is_legacy_quarry(state: Dictionary) -> bool:
	return not state.is_empty() and state.get("world_shape", "quarry") == "quarry"


static func save(world: VoxelWorld, builder: BaseBuilder, seed_value: int, dir := DIR) -> bool:
	if DirAccess.make_dir_recursive_absolute(dir) != OK or not _recover_save(dir):
		return false
	var state := {
		"version": VERSION,
		"seed": seed_value,
		"world_shape": "quarry" if world.legacy_quarry else "sphere",
		"grid": [world.size.x, world.size.y, world.size.z],
		"game": Game.to_save(),
		"pieces": builder.to_save(),
		"saved_at": Time.get_datetime_string_from_system(),
	}
	var state_path := dir + STATE_FILE
	var world_path := dir + WORLD_FILE
	var f := FileAccess.open(state_path + ".new", FileAccess.WRITE)
	if f == null:
		push_warning("Could not write save: %s" % error_string(FileAccess.get_open_error()))
		return false
	var state_bytes := JSON.stringify(state, "\t").to_utf8_buffer()
	f.store_buffer(state_bytes)
	f.flush()
	var state_written := f.get_error() == OK and f.get_length() == state_bytes.size()
	f.close()
	if not state_written:
		return false

	var w := FileAccess.open(world_path + ".new", FileAccess.WRITE)
	if w == null:
		return false
	w.store_32(VERSION)
	var expected_bytes := 4
	for arr: PackedByteArray in [world.density, world.material]:
		var packed := arr.compress(FileAccess.COMPRESSION_ZSTD)
		if packed.is_empty():
			return false
		w.store_32(arr.size())
		w.store_32(packed.size())
		w.store_buffer(packed)
		expected_bytes += 8 + packed.size()
	# Keep the coarse listening-spike grid in its original position in the file.
	var mask := PackedByteArray()
	if not world.dug_mask.is_empty():
		mask = world.dug_mask.compress(FileAccess.COMPRESSION_ZSTD)
		if mask.is_empty():
			return false
	w.store_32(world.dug_mask.size())
	w.store_32(mask.size())
	w.store_buffer(mask)
	var survey_marks := world.survey_excavated.compress(FileAccess.COMPRESSION_ZSTD)
	if survey_marks.is_empty():
		return false
	w.store_32(SURVEY_TAG)
	w.store_double(world.survey_original_m3)
	w.store_32(survey_marks.size())
	w.store_buffer(survey_marks)
	expected_bytes += 8 + mask.size() + 16 + survey_marks.size()
	w.flush()
	var terrain_written := w.get_error() == OK and w.get_length() == expected_bytes
	w.close()
	if not terrain_written:
		return false
	# Publish the state last. If Godot or the machine stops between renames,
	# the still-staged state tells the next load to restore the previous terrain.
	if FileAccess.file_exists(world_path) and DirAccess.rename_absolute(world_path, world_path + ".prev") != OK:
		return false
	if DirAccess.rename_absolute(world_path + ".new", world_path) != OK \
			or DirAccess.rename_absolute(state_path + ".new", state_path) != OK:
		_recover_save(dir)
		return false
	if FileAccess.file_exists(world_path + ".prev"):
		DirAccess.remove_absolute(world_path + ".prev")
	return true


static func _recover_save(dir: String) -> bool:
	var current := dir + WORLD_FILE
	var previous := current + ".prev"
	if not FileAccess.file_exists(previous):
		return true
	if FileAccess.file_exists(dir + STATE_FILE + ".new") or not FileAccess.file_exists(current):
		return DirAccess.rename_absolute(previous, current) == OK
	return DirAccess.remove_absolute(previous) == OK


## The saved state (game, pieces, seed), or {} when there is none.
static func load_state(dir := DIR) -> Dictionary:
	if not _recover_save(dir) or not has_save(dir):
		return {}
	var text := FileAccess.get_file_as_string(dir + STATE_FILE)
	var data = JSON.parse_string(text)
	return data if data is Dictionary else {}


## Returns the terrain arrays and, when present, the listening-spike mask.
## Older terrain files load without survey metadata.
static func load_world(expected_size: int, dir := DIR, survey: Dictionary = {}) -> Array:
	survey.clear()
	if not _recover_save(dir):
		return []
	var w := FileAccess.open(dir + WORLD_FILE, FileAccess.READ)
	if w == null or w.get_32() != VERSION:
		return []
	var out := []
	for i in 2:
		var raw_size := w.get_32()
		var packed_size := w.get_32()
		if raw_size != expected_size:
			return []
		var arr := w.get_buffer(packed_size).decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
		if arr.size() != raw_size:
			return []
		out.append(arr)
	if w.get_length() - w.get_position() < 4:
		return out
	var next := w.get_32()
	if next != SURVEY_TAG:
		if w.get_length() - w.get_position() < 4:
			return out
		var mask_packed := w.get_32()
		if mask_packed > w.get_length() - w.get_position():
			return out
		var mask_bytes := w.get_buffer(mask_packed)
		var coarse_dims := Vector3i((WorldConfig.WORLD_SIZE / VoxelWorld.DUG_CELL).ceil())
		var old_dims := Vector3i((WorldConfig.LEGACY_WORLD_SIZE / VoxelWorld.DUG_CELL).ceil())
		if next in [coarse_dims.x * coarse_dims.y * coarse_dims.z, old_dims.x * old_dims.y * old_dims.z] and mask_packed > 0:
			var coarse := mask_bytes.decompress(next, FileAccess.COMPRESSION_ZSTD)
			if coarse.size() == next:
				out.append(coarse)
		if w.get_length() - w.get_position() < 4 or w.get_32() != SURVEY_TAG:
			return out
	if w.get_length() - w.get_position() < 12:
		return out
	var original_m3 := w.get_double()
	var byte_count := w.get_32()
	if byte_count > 0 and byte_count == w.get_length() - w.get_position():
		var mask_size := ceili(expected_size / 8.0)
		var marks := w.get_buffer(byte_count).decompress(mask_size, FileAccess.COMPRESSION_ZSTD)
		if marks.size() == mask_size:
			survey["original_m3"] = original_m3
			survey["excavated"] = marks
	return out


static func delete(dir := DIR) -> bool:
	for file in [WORLD_FILE + ".prev", STATE_FILE + ".new", WORLD_FILE + ".new", WORLD_FILE, STATE_FILE]:
		if FileAccess.file_exists(dir + file):
			if DirAccess.remove_absolute(dir + file) != OK:
				return false
	return true
