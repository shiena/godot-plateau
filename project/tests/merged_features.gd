## Pass the absolute path of libplateau/data/日本語パステスト after --.
extends SceneTree

const Portable = preload("res://addons/plateau/plateau_portable.gd")

func _init() -> void:
	var path := OS.get_cmdline_user_args()[0].path_join("udx/bldg/53392642_bldg_6697_op2.gml")
	var model := PLATEAUCityModel.new()
	if not model.load(path):
		quit(1)
		return
	var options := PLATEAUMeshExtractOptions.new()
	options.mesh_granularity = 2
	options.grid_count_of_side = 1
	options.export_appearance = false
	var geo := PLATEAUGeoReference.new()
	geo.zone_id = 9
	options.reference_point = geo.project(model.get_center_point(9))
	var importer := PLATEAUImporter.new()
	importer.generate_collision = true
	var ok := true
	for lod in [1, 2]:
		options.min_lod = lod
		options.max_lod = lod
		var node := importer.import_to_portable_scene(model.extract_meshes(options), "City", geo, options, path)
		var dest := "user://merged-%d.scn" % OS.get_process_id()
		if Portable.save_scene(node, dest) != OK:
			quit(1)
			return
		node.free()
		var saved := ResourceLoader.load(dest, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dest))
		node = saved.instantiate()
		var meshes := node.find_children("*", "MeshInstance3D", true, false)
		ok = ok and meshes.size() == 1
		var buildings := {}
		var parts := {}
		for mi in meshes:
			var shape: ConcavePolygonShape3D = mi.get_child(0).get_child(0).shape
			for face in range(shape.get_faces().size() / 3):
				var part := Portable.get_gml_id_from_face(mi, face)
				var building := Portable.get_gml_id_from_face(mi, face, true)
				if part.is_empty() or building.is_empty():
					ok = false
					continue
				if not buildings.has(building):
					var record := Portable.get_feature(mi, building)
					ok = ok and record.get("attributes") == model.get_city_object_attributes(building)
					ok = ok and Portable.find_by_gml_id(node, building) == mi
				if not parts.has(part):
					ok = ok and Portable.get_feature(mi, part).get("city_object_type") == model.get_city_object_type(part)
				buildings[building] = true
				parts[part] = true
		print("LOD", lod, " buildings=", buildings.size(), " features=", parts.size())
		ok = ok and buildings.size() == 8 and parts.size() == (8 if lod == 1 else 540)
		node.free()
	importer.free()
	quit(0 if ok else 1)
