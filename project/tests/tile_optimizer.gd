extends SceneTree

const Optimizer = preload("res://addons/plateau/plateau_tile_optimizer.gd")
const Portable = preload("res://addons/plateau/plateau_portable.gd")
const Writer = preload("res://addons/plateau/plateau_tile_writer.gd")

func _check_order(folder: String) -> bool:
	var catalog := {"tiles": []}
	for size in [20, 8, 40, 10, 30]:
		var address := str(size)
		# The editor scans this temporary project later in the same test run.
		var block := Node3D.new()
		block.set_meta("payload", "x".repeat(size * 256))
		var err := Portable.save_scene(block, folder.path_join(address + ".scn"))
		block.free()
		if err != OK:
			return false
		catalog.tiles.append({"zoom_level": 11 if size == 8 else 9, "address": address})
	if Writer.save_catalog(catalog, folder) != OK:
		return false
	var addresses := []
	for tile in catalog.tiles:
		addresses.append(tile.address)
	return addresses == ["10", "8", "40", "30", "20"]

func _init() -> void:
	var path := "user://optimizer_%d/" % OS.get_process_id()
	var source := path + "original.tscn"
	var output := path + "new/fast.tscn"
	var old := path + "old"
	DirAccess.make_dir_recursive_absolute(old)
	var city = load("res://district/city.tscn").instantiate()
	var tile: Dictionary = city.catalog.tiles[0]
	var block: Node3D = city.instantiate_tile(tile)
	block.scene_file_path = ""
	block.remove_meta("plateau_transient_tile")
	var mesh := block.find_children("*", "MeshInstance3D", true, false)[0]
	mesh.set_meta("attributes", {"name":"新宿", "nested":{"levels":[1, 2]}})
	var expected := Writer._signature(block, true)
	var input_tile := old.path_join(tile.address + ".scn")
	var ok := Portable.save_scene(block, input_tile) == OK
	block.free()
	city.directory = "old"
	city.catalog.tiles = [tile]
	city.catalog.levels = false
	city.threaded_loading = true
	city.parallel_reads = 3
	city.overview_reads = 5
	city.parallel_disposals = 3
	city.max_nodes = 9876
	ok = ok and Portable.save_scene(city, source) == OK
	city.free()
	var before := [FileAccess.get_sha256(source), FileAccess.get_sha256(input_tile)]
	ok = ok and Optimizer.optimize(source, source) == ERR_ALREADY_EXISTS
	ok = ok and Optimizer.optimize(source, output) == OK
	if not ok:
		quit(1)
		return
	var fast = load(output).instantiate()
	ok = ok and fast.threaded_loading and fast.parallel_reads == 3 and fast.overview_reads == 5 and fast.max_nodes == 9876
	ok = ok and fast.parallel_disposals == 3
	ok = ok and fast.directory != "old" and fast.catalog.tiles.size() == 1
	var file := FileAccess.open(fast.tile_path(tile), FileAccess.READ)
	ok = ok and file.get_buffer(4).get_string_from_ascii() == "RSCC"
	file.close()
	ok = ok and before == [FileAccess.get_sha256(source), FileAccess.get_sha256(input_tile)]
	# The new scene must also open when the original tile is gone.
	DirAccess.remove_absolute(input_tile)
	var restored: Node3D = fast.instantiate_tile(tile)
	ok = ok and restored != null and Writer._signature(restored, true) == expected
	if restored:
		restored.free()
	fast.free()
	var failed := path + "failed.tscn"
	ok = ok and Optimizer.optimize(source, failed) != OK and not FileAccess.file_exists(failed)
	ok = ok and Optimizer.optimize(source, output) == ERR_ALREADY_EXISTS
	ok = ok and _check_order(old)
	print("optimized tiles ok=", ok)
	quit(0 if ok else 1)
