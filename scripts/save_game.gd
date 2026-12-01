class_name SaveGame
extends RefCounted
## Saves and loads your progress: money, upgrades, backpack, everything you built,
## and the whole terrain (so holes you dug stay dug).
##
## Files go in Godot's user folder. On Windows that is
## %APPDATA%\Godot\app_userdata\Planet Killer\

const DIR := "user://"
const STATE_FILE := "save.json"
const WORLD_FILE := "world.bin"
## Bump when the world format changes so old terrain saves are ignored.
const VERSION := 1
# Optional survey data follows the terrain arrays and the listening-spike mask.
# Keeping it with the terrain makes the marks and the holes one snapshot.
const SURVEY_TAG := 0x53525631


static func has_save(dir := DIR) -> bool:
	return FileAccess.file_exists(dir + STATE_FILE)


static func save(world: VoxelWorld, builder: BaseBuilder, seed_value: int, dir := DIR) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var state := {
		"version": VERSION,
		"seed": seed_value,
		"grid": [world.size.x, world.size.y, world.size.z],
		"game": Game.to_save(),
		"pieces": builder.to_save(),
		"saved_at": Time.get_datetime_string_from_system(),
	}
	var f := FileAccess.open(dir + STATE_FILE, FileAccess.WRITE)
	if f == null:
		push_warning("Could not write save: %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(JSON.stringify(state, "\t"))
	f.close()

	var w := FileAccess.open(dir + WORLD_FILE, FileAccess.WRITE)
	if w == null:
		return false
	w.store_32(VERSION)
	for arr: PackedByteArray in [world.density, world.material]:
		var packed := arr.compress(FileAccess.COMPRESSION_ZSTD)
		w.store_32(arr.size())
		w.store_32(packed.size())
		w.store_buffer(packed)
	# Keep the coarse listening-spike grid in its original position in the file.
	var mask := PackedByteArray()
	if not world.dug_mask.is_empty():
		mask = world.dug_mask.compress(FileAccess.COMPRESSION_ZSTD)
	w.store_32(world.dug_mask.size())
	w.store_32(mask.size())
	w.store_buffer(mask)
	var survey_marks := world.survey_excavated.compress(FileAccess.COMPRESSION_ZSTD)
	w.store_32(SURVEY_TAG)
	w.store_double(world.survey_original_m3)
	w.store_32(survey_marks.size())
	w.store_buffer(survey_marks)
	w.close()
	return true


## The saved state (game, pieces, seed), or {} when there is none.
static func load_state(dir := DIR) -> Dictionary:
	if not has_save(dir):
		return {}
	var text := FileAccess.get_file_as_string(dir + STATE_FILE)
	var data = JSON.parse_string(text)
	return data if data is Dictionary else {}


## Returns the terrain arrays and, when present, the listening-spike mask.
## Older terrain files load without survey metadata.
static func load_world(expected_size: int, dir := DIR, survey: Dictionary = {}) -> Array:
	survey.clear()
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
		if next == coarse_dims.x * coarse_dims.y * coarse_dims.z and mask_packed > 0:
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


static func delete(dir := DIR) -> void:
	for file in [STATE_FILE, WORLD_FILE]:
		if FileAccess.file_exists(dir + file):
			DirAccess.remove_absolute(dir + file)
