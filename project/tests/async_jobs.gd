extends SceneTree

signal detached_complete

var terrain := PLATEAUTerrain.new()
func _init() -> void:
	check.call_deferred()
func check() -> void:
	terrain.texture_width = 33
	terrain.texture_height = 33
	var plane := PLATEAUMeshData.new()
	plane.mesh = ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1,4,-1), Vector3(20,5,-1), Vector3(20,5,20), Vector3(-1,4,20)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3])
	plane.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var data: Array[PLATEAUMeshData] = [plane]
	var ok := true
	for i in 3:
		terrain.texture_width = 33
		terrain.generate_from_meshes_async(data)
		ok = ok and terrain.is_processing()
		terrain.texture_width = 21
		var result = await terrain.generate_completed
		ok = ok and result != null and result.width == 33 and data.size() == 1 and not terrain.is_processing()
	var source := OS.get_cmdline_user_args()[0]
	var model := PLATEAUCityModel.new()
	model.load_async(source)
	ok = ok and model.is_processing()
	var loaded = await model.load_completed
	ok = ok and loaded and not model.is_processing()
	var options := PLATEAUMeshExtractOptions.new()
	options.min_lod = 2
	options.max_lod = 2
	options.export_appearance = false
	for i in 3:
		options.mesh_granularity = 1
		model.extract_meshes_async(options)
		ok = ok and model.is_processing()
		options.mesh_granularity = 2
		var batch = await model.extract_completed
		print("CHECK batch=",batch.size()," children=", batch[0].get_child_count(), " processing=", model.is_processing())
		ok = ok and batch.size() == 1 and batch[0].get_child_count() == 8 and not model.is_processing()
	# Start another load directly inside the completion callback.
	var calls := []
	var on_loaded := func(success: bool):
		calls.append(success and not model.is_processing())
		if calls.size() == 1:
			model.load_async(source)
		else:
			detached_complete.emit()
	model.load_completed.connect(on_loaded)
	model.load_async(source)
	await detached_complete
	model.load_completed.disconnect(on_loaded)
	ok = ok and calls == [true, true]
	var observer := start_detached(source)
	await detached_complete
	await process_frame
	print("CHECK still alive=", observer.get_ref())
	ok = ok and observer.get_ref() == null
	print("CHECK async_jobs ok=", ok)
	quit(0 if ok else 1)


func start_detached(source: String) -> WeakRef:
	var model := PLATEAUCityModel.new()
	model.load_completed.connect(func(_ok): detached_complete.emit(), CONNECT_ONE_SHOT)
	model.load_async(source)
	return weakref(model)
