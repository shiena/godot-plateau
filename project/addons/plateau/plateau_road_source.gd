@tool
extends RefCounted

## Use a common origin across the selected LOD1 files.
static func from_files(paths: PackedStringArray, zone: int) -> PLATEAURnModel:
	var options := PLATEAUMeshExtractOptions.new()
	options.min_lod = 1
	options.max_lod = 1
	options.coordinate_zone_id = zone
	options.export_appearance = false
	var rows: Array[PLATEAUMeshData] = []
	for path in paths:
		var city := PLATEAUCityModel.new()
		if not city.load(path):
			return null
		if rows.is_empty():
			options.reference_point = city.get_projected_center(zone)
		rows.append_array(city.extract_meshes(options))
	return PLATEAURnModel.create_from_mesh_data(rows)

static func from_selection(nodes: Array[Node], root: Node3D) -> PLATEAURnModel:
	var rows: Array[PLATEAUMeshData] = []
	var visited := {}
	for node in nodes:
		if node != root and not root.is_ancestor_of(node):
			continue
		var meshes := node.find_children("*", "MeshInstance3D", true, false)
		if node is MeshInstance3D:
			meshes.append(node)
		for mi: MeshInstance3D in meshes:
			if visited.has(mi) or not mi.mesh is ArrayMesh or not _lod1(mi):
				continue
			visited[mi] = true
			var local := root.global_transform.affine_inverse() * mi.global_transform
			_extract(mi, local, rows)
	return PLATEAURnModel.create_from_mesh_data(rows)

static func _lod1(node: Node) -> bool:
	while node:
		if node.name.begins_with("LOD") and node.name.substr(3).is_valid_int():
			return node.name == "LOD1"
		node = node.get_parent()
	return false

static func _extract(mi: MeshInstance3D, local: Transform3D, rows: Array[PLATEAUMeshData]) -> void:
	var source: PLATEAUMeshData = mi.get_meta("plateau_mesh_data") if mi.has_meta("plateau_mesh_data") else null
	var ids: Dictionary = mi.get_meta("city_objects", {})
	var features: Dictionary = mi.get_meta("plateau_features", {})
	var primary: String = mi.get_meta("gml_id", "")
	var kind: int = mi.get_meta("city_object_type", 0)
	if source:
		ids = source.get_city_object_index_map()
		features = source.get_features()
		primary = source.gml_id
		kind = source.city_object_type

	# Split area meshes by primary ID. Never treat unrelated faces as roads.
	var groups := {}
	for surface in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := mi.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices = arrays[Mesh.ARRAY_INDEX]
		var uv = arrays[Mesh.ARRAY_TEX_UV2]
		for i in range(0, indices.size() if indices != null else points.size(), 3):
			var id := primary
			if uv != null and not ids.is_empty():
				var first: int = indices[i] if indices != null else i
				id = ids.get(Vector2i(roundi(uv[first].x), -1), primary)
			var type: int = features.get(id, {}).get("city_object_type", kind if id == primary else 0)
			if id.is_empty() or not (type & PLATEAUMeshData.COT_Road):
				continue
			if not groups.has(id):
				groups[id] = PackedVector3Array()
			for j in 3:
				groups[id].append(points[indices[i + j] if indices != null else i + j])
	for id in groups:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = groups[id]
		var data := PLATEAUMeshData.new()
		data.gml_id = id
		data.city_object_type = PLATEAUMeshData.COT_Road
		data.transform = local
		data.mesh = ArrayMesh.new()
		data.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		rows.append(data)
