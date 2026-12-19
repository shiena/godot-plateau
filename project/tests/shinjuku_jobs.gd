## Pass a Shinjuku building GML path and a repetition count after --.
extends SceneTree

func _init() -> void:
	_run.call_deferred()

func _collect(batch: Array, output: Array[PLATEAUMeshData]) -> void:
	for part in batch:
		if part.mesh:
			output.append(part)
		_collect(part.get_children(), output)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var source := args[0]
	var iterations := maxi(1, args[1].to_int())
	var model := PLATEAUCityModel.new()
	var options := PLATEAUMeshExtractOptions.new()
	options.min_lod = 1
	options.max_lod = 1
	options.mesh_granularity = 2
	options.grid_count_of_side = 1
	options.export_appearance = false
	var terrain := PLATEAUTerrain.new()
	terrain.texture_width = 513
	terrain.texture_height = 513
	var baseline := PackedByteArray()
	var ok := true
	for i in iterations:
		var start := Time.get_ticks_usec()
		model.load_async(source)
		var loaded: bool = await model.load_completed
		var load_us := Time.get_ticks_usec() - start
		if not loaded or model.is_processing():
			ok = false
			break
		options.reference_point = model.get_projected_center(9)
		start = Time.get_ticks_usec()
		model.extract_meshes_async(options)
		var batch: Array = await model.extract_completed
		var extract_us := Time.get_ticks_usec() - start
		var parts: Array[PLATEAUMeshData] = []
		_collect(batch, parts)
		if parts.is_empty() or model.is_processing():
			ok = false
			break
		start = Time.get_ticks_usec()
		terrain.generate_from_meshes_async(parts)
		var heightmap: PLATEAUHeightMapData = await terrain.generate_completed
		var terrain_us := Time.get_ticks_usec() - start
		if not heightmap or terrain.is_processing():
			ok = false
			break
		var data := heightmap.get_heightmap_raw()
		if i == 0:
			baseline = data
		ok = ok and not data.is_empty() and data == baseline and heightmap.width == 513
		print("sample=", i, " load_us=", load_us, " extract_us=", extract_us,
			" terrain_us=", terrain_us, " meshes=", parts.size(), " bytes=", data.size(), " hash=", hash(data))
	print("static_peak=", OS.get_static_memory_peak_usage(), " jobs ok=", ok)
	quit(0 if ok else 1)
