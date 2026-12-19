extends SceneTree

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var src := OS.get_cmdline_user_args()[0]
	var city := PLATEAUCityModelScene.new()
	root.add_child(city)
	var options := PLATEAUMeshExtractOptions.new()
	options.export_appearance = false
	options.grid_count_of_side = 1
	options.min_lod = 2
	options.max_lod = 2
	var ok := true
	for g in [0, 1, 2]:
		options.mesh_granularity = g
		var part := city.import_gml(src, options)
		ok = ok and part != null and city.get_gml_transforms().size() == 1
		ok = ok and city.get_lods(part) == PackedInt32Array([2]) and city.get_city_objects(part, 4).is_empty()
		var meshes := city.get_city_objects(part, 2)
		ok = ok and meshes.size() == [540, 8, 1][g]
		var faces := 0
		for mi in meshes:
			faces += mi.mesh.get_faces().size() / 3
			ok = ok and mi.owner == city and mi.has_meta("city_objects")
		ok = ok and faces == 1884
		print("CHECK granularity=", g, " count=", meshes.size(), " faces=", faces, " ok=", ok)
		if g == 1 and not meshes.is_empty():
			ok = ok and city.find_mesh_data_by_gml_id(meshes[0].get_meta("gml_id")) != null
	ok = ok and city.reload_gml(city.get_gml_transform(src)) and city.get_child_count() == 1
	city.free()
	print("CHECK scene_hierarchy ok=", ok)
	quit(0 if ok else 1)
