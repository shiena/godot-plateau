extends RefCounted

const Writer = preload("plateau_tile_writer.gd")
const Portable = preload("plateau_portable.gd")

## Repack one generated entry without opening CityGML or overwriting the input.
static func optimize(source: String, destination: String) -> Error:
	if source.get_extension() != "tscn" or destination.get_extension() != "tscn":
		return ERR_INVALID_PARAMETER
	if FileAccess.file_exists(destination):
		return ERR_ALREADY_EXISTS
	if not FileAccess.file_exists(source):
		return ERR_FILE_NOT_FOUND
	var entry := ResourceLoader.load(source, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not entry:
		return ERR_FILE_CANT_READ
	var city := entry.instantiate()
	if not city:
		return ERR_FILE_CORRUPT
	if not city is Node3D or not city.has_method("tile_path") or city.get_child_count() != 0:
		city.free()
		return ERR_INVALID_DATA
	var err := _write(city, destination)
	city.free()
	return err

static func _write(city: Node3D, destination: String) -> Error:
	# A headless conversion must not disable threaded loading in the saved player.
	var threaded := bool(city.get("threaded_loading")) if "threaded_loading" in city else true
	var err := Writer.refresh_runtime(city)
	if err != OK:
		return err
	city.set("threaded_loading", threaded)
	var tiles: Array = city.catalog.tiles
	if tiles.is_empty():
		return ERR_INVALID_DATA
	var generation := "tiles_fast_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var folder := destination.get_base_dir().path_join(generation)
	if DirAccess.dir_exists_absolute(folder):
		return ERR_ALREADY_EXISTS
	err = DirAccess.make_dir_recursive_absolute(folder)
	if err != OK:
		return err
	for i in tiles.size():
		var tile: Dictionary = tiles[i]
		var address := str(tile.get("address", ""))
		if not address.is_valid_filename():
			return ERR_INVALID_DATA
		var target := folder.path_join(address + ".scn")
		if FileAccess.file_exists(target):
			return ERR_INVALID_DATA
		print("Repacking ", i+1, "/", tiles.size(), " ", address)
		var block: Node3D = city.instantiate_tile(tile)
		if not block:
			return ERR_FILE_CANT_READ
		block.remove_meta("plateau_transient_tile")
		block.scene_file_path = ""
		err = Writer._save_verified(block, target)
		if err != OK:
			return err
	var file := FileAccess.open(folder.path_join("catalog.json"), FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify(city.catalog, "\t", true, true)):
		return ERR_FILE_CANT_WRITE
	file.close()
	city.directory = generation
	var pending := folder.path_join("entry.tscn")
	err = Portable.save_scene(city, pending)
	if err != OK:
		return err
	if not Writer._check_entry(pending, city.catalog):
		return ERR_FILE_CORRUPT
	if FileAccess.file_exists(destination):
		return ERR_ALREADY_EXISTS
	return DirAccess.rename_absolute(pending, destination)
