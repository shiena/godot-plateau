extends SceneTree

const Writer = preload("res://addons/plateau/plateau_tile_writer.gd")

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var options := PLATEAUMeshExtractOptions.new()
	options.min_lod = 2
	options.max_lod = 2
	options.export_appearance = false
	var writer := Writer.new()
	writer.levels = true
	var entry := "user://camera_%d/city.tscn" % OS.get_process_id()
	var err := await writer.convert([OS.get_cmdline_user_args()[0]], entry, options)
	if err != OK:
		quit(1)
		return
	var city = load(entry).instantiate()
	var camera := Camera3D.new()
	root.add_child(camera)
	root.add_child(city)
	for frame in 12:
		await process_frame
	var ok: bool = city.usage().tiles > 1
	city.max_tiles = 1
	city.max_nodes = 4
	for frame in 12:
		await process_frame
	ok = ok and city.usage().tiles == 1 and city.usage().nodes <= 4
	var directory: String = city.directory
	var saved := FileAccess.get_sha256(entry)
	city.max_parallel_jobs = 3
	var script = city.get_script()
	ok = ok and Writer.refresh_runtime(city) == OK
	ok = ok and city.max_parallel_jobs == 3
	ok = ok and city.get_script() != script and city.directory == directory and city.max_nodes == 4
	ok = ok and FileAccess.get_sha256(entry) == saved
	await process_frame
	await process_frame
	city.max_tiles = 20
	city.max_nodes = 50000
	var last: Dictionary
	for tile in city.catalog.tiles:
		if tile.zoom_level == 11:
			last = tile
	last.address = "missing"
	for frame in 12:
		await process_frame
	ok = ok and city.usage().tiles == 1 and city.usage().failed == 1 and city.get_child(0).visible
	print("CHECK tile_replan ", city.usage(), " ok=", ok)
	city.free()
	camera.free()
	quit(0 if ok else 1)
