extends SceneTree

static func strip(id: String, a: Vector3, b: Vector3) -> PLATEAUMeshData:
	var road := PLATEAUMeshData.new()
	road.set_gml_id(id)
	road.mesh = ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var width := (b-a).normalized().cross(Vector3.UP)*2
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([a-width, a+width, b+width, b-width])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3])
	road.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return road

static func sample(count: int) -> PLATEAURnModel:
	var rows: Array[PLATEAUMeshData] = [
		strip("west",Vector3.LEFT*10,Vector3.ZERO),
		strip("east",Vector3.ZERO,Vector3.RIGHT*10),
		strip("south",Vector3.ZERO,Vector3.BACK*10),
		strip("bridge",Vector3.UP*10,Vector3(10,10,0))]
	rows.resize(count)
	return PLATEAURnModel.create_from_mesh_data(rows)

func _init() -> void:
	var straight := sample(2)
	var ok := straight.get_road_count() == 2 and straight.get_intersection_count() == 0
	var west := straight.get_roads()[0]
	var east := straight.get_roads()[1]
	ok = ok and west.get_next() == east and east.get_prev() == west
	ok = ok and west.get_main_lanes()[0].get_next_lanes()[0] == east.get_main_lanes()[0]
	var junction := sample(4)
	ok = ok and junction.get_road_count() == 4 and junction.get_intersection_count() == 1
	ok = ok and junction.get_intersections()[0].get_tracks().size() == 6
	ok = ok and junction.get_roads()[0].get_main_lanes()[0].get_next_lanes().size() == 2
	ok = ok and junction.get_roads()[3].get_prev() == null
	var dir := OS.get_cmdline_user_args()[0].path_join("tile_test/tran")
	var options := PLATEAUMeshExtractOptions.new()
	options.min_lod = 1
	options.max_lod = 1
	options.export_appearance = false
	var features: Array[PLATEAUMeshData] = []
	for path in DirAccess.get_files_at(dir):
		var model := PLATEAUCityModel.new()
		if not model.load(dir.path_join(path)):
			quit(1)
			return
		if features.is_empty():
			options.reference_point = model.get_projected_center(9)
		features.append_array(model.extract_meshes(options))
	var real := PLATEAURnModel.create_from_mesh_data(features)
	var connected := 0
	var ids := {}
	for road in real.get_roads():
		if road.get_prev() or road.get_next():
			connected += 1
		ok = ok and not road.gml_id.is_empty()
		ids[road.gml_id] = true
	ok = ok and connected > 0
	var split := real.split_lanes_by_width(3.0)
	var edited := PLATEAURnModel.deserialize(bytes_to_var(var_to_bytes(real.serialize())))
	ok = ok and split > 0 and edited.get_road_count() == real.get_road_count()
	var absorbed := edited.merge_road_groups()
	edited = PLATEAURnModel.deserialize(bytes_to_var(var_to_bytes(edited.serialize())))
	var retained := {}
	for road in edited.get_roads():
		for id in road.get_gml_ids():
			retained[id] = true
	ok = ok and retained == ids and absorbed > 0 and edited.get_road_count() + absorbed == real.get_road_count()
	for junction_node in edited.get_intersections():
		for edge in junction_node.get_borders():
			ok = ok and edge.get_connected_lanes().size() == 1
	print("roads split=", split, " absorbed=", absorbed, " retained=", retained.size(), "/", ids.size())
	print("roads=",real.get_road_count()," connected=",connected," junctions=",real.get_intersection_count()," ok=",ok)
	quit(0 if ok else 1)
