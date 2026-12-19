extends SceneTree

func _init() -> void:
	var model := PLATEAUCityModel.new()
	var ok := model.load(OS.get_cmdline_user_args()[0])
	var scene := PLATEAUCityModelScene.new()
	var geo := PLATEAUGeoReference.new()
	scene.set_geo_reference(geo)
	for axis in [0, 1, 2, 3]:
		var options := PLATEAUMeshExtractOptions.new()
		options.coordinate_system = axis
		options.reference_point = model.get_projected_center(9, axis)
		options.min_lod = 2
		options.max_lod = 2
		options.export_appearance = false
		var rows := model.index_meshes(options)
		var box: AABB = rows[0].bounds
		for row in rows:
			box = box.merge(row.bounds)
		geo.coordinate_system = axis
		geo.reference_point = options.reference_point
		var expected := model.get_source_center()
		ok = ok and box.get_center().length() < 1.0 and absf(expected.x - scene.get_latitude()) < 0.00002
		ok = ok and absf(expected.y - scene.get_longitude()) < 0.00002
		print("CHECK axis=", axis, " bounds=", box.get_center(), " ok=", ok)
	scene.free()
	quit(0 if ok else 1)
