## Pass the absolute path of libplateau/data/日本語パステスト after --.
extends SceneTree

const Portable = preload("res://addons/plateau/plateau_portable.gd")
const Codes = preload("res://addons/plateau/localization/plateau_codelist.gd")

func _init() -> void:
	_run.call_deferred()

func _names(model: PLATEAUCityModel, path: String) -> bool:
	# Use a temporary copy to exercise both named and unnamed features.
	var source := FileAccess.get_file_as_string(path)
	# The copy lives outside the source dataset and has no relative codelists.
	var codes := RegEx.create_from_string(' codeSpace="[^"]*"')
	source = codes.sub(source, "", true)
	var id := "BLD_0772bfd9-fa36-4747-ad0f-1e57f883f745"
	var start := '<bldg:Building gml:id="' + id + '">'
	var named := ProjectSettings.globalize_path("user://53392642_bldg_6697_%d.gml" % OS.get_process_id())
	var output := FileAccess.open(named, FileAccess.WRITE)
	var list_path := "Building_usage_%d.xml" % OS.get_process_id()
	var local_list := named.get_base_dir().path_join(list_path)
	var lists := path.get_base_dir().path_join("../../codelists").simplify_path()
	var original := lists.path_join("Building_usage.xml")
	if DirAccess.copy_absolute(original, local_list) != OK:
		return false
	var usage := '<bldg:usage codeSpace="%s">%%s</bldg:usage>' % list_path
	output.store_string(source.replace(start, start
		+ "<gml:name>北 &amp; 南</gml:name><gml:name>Second</gml:name>"
		+ usage % "403" + usage % "401"))
	output.close()
	model.load_async(named)
	var loaded: bool = await model.load_completed
	DirAccess.remove_absolute(named)
	DirAccess.remove_absolute(local_list)
	if not loaded:
		return false
	var record := model.get_city_object_attributes(id)
	if record.get("gml:name") != "北 & 南" or record.get("xAL:LocalityName") != "東京都大田区羽田空港二丁目":
		return false
	var entries := Codes.codes_for(record, "bldg:usage")
	if entries.size() != 2 or entries[0].code_space != list_path or entries[0].code != "403" or entries[1].code != "401":
		return false
	if Codes.read_codelist(original).get("403") != "宿泊施設" or Codes.read_codelist(lists.path_join("Common_prefecture.xml")).get("01") != "北海道":
		return false
	entries[0].code = "099"
	if model.get_city_object_attributes(id)["plateau:codes"][0].code != "403":
		return false
	var options := PLATEAUMeshExtractOptions.new()
	options.mesh_granularity = 2
	options.grid_count_of_side = 1
	options.export_appearance = false
	options.min_lod = 1
	options.max_lod = 1
	var meshes := model.extract_meshes(options)
	var part: PLATEAUMeshData = meshes[0].get_child(0)
	var attributes: Dictionary = part.attributes if part.gml_id == id else part.get_features()[id].attributes
	return attributes == model.get_city_object_attributes(id)

func _run() -> void:
	var path := OS.get_cmdline_user_args()[0].path_join("udx/bldg/53392642_bldg_6697_op2.gml")
	var model := PLATEAUCityModel.new()
	if not await _names(model, path) or not model.load(path):
		quit(1)
		return
	var options := PLATEAUMeshExtractOptions.new()
	options.mesh_granularity = 2
	options.grid_count_of_side = 1
	options.export_appearance = false
	var geo := PLATEAUGeoReference.new()
	geo.zone_id = 9
	options.reference_point = model.get_projected_center(9)
	var importer := PLATEAUImporter.new()
	importer.generate_collision = true
	var ok := true
	for lod in [1, 2]:
		options.min_lod = lod
		options.max_lod = lod
		var node := importer.import_to_portable_scene(model.extract_meshes(options), "City", geo, options, path)
		var dest := "user://merged-%d.scn" % OS.get_process_id()
		if Portable.save_scene(node, dest, ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
		node.free()
		var saved := ResourceLoader.load(dest, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dest))
		node = saved.instantiate()
		root.add_child(node)
		await physics_frame
		await physics_frame
		var meshes := node.find_children("*", "MeshInstance3D", true, false)
		ok = ok and meshes.size() == 1
		var buildings := {}
		var parts := {}
		var picked := {}
		for mi in meshes:
			var shape: ConcavePolygonShape3D = mi.get_child(0).get_child(0).shape
			var vertices := shape.get_faces()
			for face in range(vertices.size() / 3):
				var part := Portable.get_gml_id_from_face(mi, face)
				var building := Portable.get_gml_id_from_face(mi, face, true)
				if part.is_empty() or building.is_empty():
					ok = false
					continue
				if not picked.has(building):
					var a: Vector3 = mi.to_global(vertices[face*3])
					var b: Vector3 = mi.to_global(vertices[face*3+1])
					var c: Vector3 = mi.to_global(vertices[face*3+2])
					var middle := (a+b+c)/3
					var step := (c-a).cross(b-a).normalized()*0.05
					if not step.is_zero_approx():
						var ray := PhysicsRayQueryParameters3D.create(middle+step,middle-step)
						var hit := root.world_3d.direct_space_state.intersect_ray(ray)
						if not hit.is_empty() and hit.face_index >= 0:
							var id := Portable.get_gml_id_from_face(mi,hit.face_index,true)
							if id == building:
								picked[id] = true
				if not buildings.has(building):
					var record := Portable.get_feature(mi, building)
					ok = ok and not record.attributes.has("gml:name")
					var codes := Codes.codes_for(record.attributes, "uro:buildingDetails/uro:BuildingDetails/uro:prefecture")
					ok = ok and codes.size() == 1 and codes[0].code == "13"
					ok = ok and codes[0].code_space == "../../codelists/Common_prefecture.xml"
					ok = ok and Codes.codes_for(record.attributes, "bldg:usage").is_empty()
					ok = ok and record.attributes.has("xAL:LocalityName")
					ok = ok and record.get("attributes") == model.get_city_object_attributes(building)
					ok = ok and Portable.find_by_gml_id(node, building) == mi
				if not parts.has(part):
					ok = ok and Portable.get_feature(mi, part).get("city_object_type") == model.get_city_object_type(part)
				buildings[building] = true
				parts[part] = true
		print("LOD", lod, " buildings=", buildings.size(), " features=", parts.size(), " raycast=", picked.size())
		ok = ok and picked.size() == 8 and buildings.size() == 8 and parts.size() == (8 if lod == 1 else 540)
		node.free()
	importer.free()
	quit(0 if ok else 1)
