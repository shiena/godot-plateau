extends SceneTree

const Portable = preload("res://addons/plateau/plateau_portable.gd")

func _init() -> void:
	var terrain := PLATEAUTerrain.new()
	terrain.texture_width = 33
	terrain.texture_height = 33
	var plane := PLATEAUMeshData.new()
	plane.mesh = ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1,4,-1), Vector3(20,5,-1), Vector3(20,5,20), Vector3(-1,4,20)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3])
	plane.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var aligner := PLATEAUHeightMapAligner.new()
	aligner.max_edge_length = 3
	aligner.height_offset = 0
	var heightmap := terrain.generate_from_mesh(plane)
	if not heightmap:
		quit(1)
		return
	aligner.add_heightmap(heightmap)
	var groups: Array[PLATEAUMeshData] = []
	var materials := [StandardMaterial3D.new(), StandardMaterial3D.new()]
	for i in 2:
		var group := PLATEAUMeshData.new()
		group.name = "block%d" % i
		var child := PLATEAUMeshData.new()
		child.name = "road"
		child.set_gml_id("road%d" % i)
		child.set_attributes({"block": i})
		child.mesh = ArrayMesh.new()
		for s in 2:
			var x := 1 + 9 * s
			arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(x,0,1), Vector3(x+7,0,1), Vector3(x,0,8)])
			arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2])
			arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
			var id := Vector2(i,s)
			arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([id,id,id])
			child.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			child.mesh.surface_set_material(s, materials[s])
		group.add_child(child)
		groups.append(group)
	var ok := true
	for step in 2:
		groups = aligner.align(groups)
		ok = ok and groups.size() == 2
		for i in groups.size():
			var child := groups[i].get_child(0)
			ok = ok and child.get_gml_id() == "road%d" % i and child.get_attributes().block == i
			ok = ok and child.mesh.get_surface_count() == 2
			for s in child.mesh.get_surface_count():
				var data := child.mesh.surface_get_arrays(s)
				ok = ok and child.mesh.surface_get_material(s) == materials[s]
				ok = ok and data[Mesh.ARRAY_INDEX].size() > 3
				for j in data[Mesh.ARRAY_VERTEX].size():
					var v: Vector3 = data[Mesh.ARRAY_VERTEX][j]
					ok = ok and v.y >= 3.99 and v.y <= 5.01
					ok = ok and data[Mesh.ARRAY_TEX_UV2][j] == Vector2(i,s)
					ok = ok and is_equal_approx(data[Mesh.ARRAY_TEX_UV][j].y, (v.z-1)/7)
					ok = ok and data[Mesh.ARRAY_NORMAL][j].y > 0
	var importer := PLATEAUImporter.new()
	var scene := importer.import_to_portable_scene(groups, "City", PLATEAUGeoReference.new(), PLATEAUMeshExtractOptions.new(), "")
	var dest := "user://aligned-%d.scn" % OS.get_process_id()
	ok = ok and Portable.save_scene(scene, dest) == OK
	scene.free()
	importer.free()
	if ok:
		scene = (ResourceLoader.load(dest, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
		for i in 2:
			var mi := Portable.find_by_gml_id(scene, "road%d" % i)
			ok = ok and mi != null and Portable.get_feature(mi, "road%d" % i).attributes.block == i
		scene.free()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dest))
	print("aligned surfaces ok=", ok)
	quit(0 if ok else 1)
