@tool
extends RefCounted

const Profile = preload("plateau_road_profile.gd")

## Use a common origin across the selected files.
static func from_files(paths: PackedStringArray, zone: int, geo := {}) -> PLATEAURnModel:
	var options := PLATEAUMeshExtractOptions.new()
	options.min_lod = 1
	options.max_lod = 3
	options.mesh_granularity = 1
	options.coordinate_zone_id = zone
	options.export_appearance = false
	var rows := {}
	for path in paths:
		var city := PLATEAUCityModel.new()
		if not city.load(path):
			return null
		if rows.is_empty():
			options.reference_point = city.get_projected_center(zone)
			geo.merge({"zone": zone, "origin": options.reference_point}, true)
		for item in city.extract_meshes(options):
			_collect(item, Transform3D.IDENTITY, 0, rows)
	return _build(rows)

static func _collect(data: PLATEAUMeshData, parent: Transform3D, lod: int, rows: Dictionary) -> void:
	if data.name.begins_with("LOD"):
		lod = data.name.substr(3).to_int()
	var local := parent * data.transform
	if data.mesh and lod in [1, 2, 3]:
		_extract(null, local, rows, lod, data)
	for child in data.get_children():
		_collect(child, local, lod, rows)


static func from_selection(nodes: Array[Node], root: Node3D, geo := {}) -> PLATEAURnModel:
	var rows := {}
	var visited := {}
	for node in nodes:
		if node != root and not root.is_ancestor_of(node):
			continue
		var meshes := node.find_children("*", "MeshInstance3D", true, false)
		if node is MeshInstance3D:
			meshes.append(node)
		for mi: MeshInstance3D in meshes:
			if visited.has(mi) or not mi.mesh is ArrayMesh or _lod(mi) not in [1, 2, 3]:
				continue
			visited[mi] = true
			var local := root.global_transform.affine_inverse() * mi.global_transform
			var parent: Node = mi
			while parent and not parent.has_meta("plateau_zone_id"):
				parent = parent.get_parent()
			if parent is Node3D:
				var frame := {"zone": parent.get_meta("plateau_zone_id"), "origin": parent.get_meta("plateau_reference_point", Vector3.ZERO),
					"system": parent.get_meta("plateau_coordinate_system", 3), "scale": parent.get_meta("plateau_unit_scale", 1.0), "transform": root.global_transform.affine_inverse() * parent.global_transform}
				if not geo.is_empty() and geo != frame:
					return null
				geo.merge(frame)
			_extract(mi, local, rows, _lod(mi))
	return _build(rows)

static func _lod(node: Node) -> int:
	while node:
		if node.name.begins_with("LOD") and node.name.substr(3).is_valid_int():
			return node.name.substr(3).to_int()
		node = node.get_parent()
	return 0

static func _extract(mi: MeshInstance3D, local: Transform3D, rows: Dictionary, lod: int, source: PLATEAUMeshData = null) -> void:
	if mi and mi.has_meta("plateau_mesh_data"):
		source = mi.get_meta("plateau_mesh_data")
	var ids: Dictionary = source.get_city_object_index_map() if source else mi.get_meta("city_objects", {})
	var features: Dictionary = source.get_features() if source else mi.get_meta("plateau_features", {})
	var primary: String = source.gml_id if source else mi.get_meta("gml_id", "")
	var kind: int = source.city_object_type if source else mi.get_meta("city_object_type", 0)
	var mesh: ArrayMesh = source.mesh if source else mi.mesh
	for surface in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices = arrays[Mesh.ARRAY_INDEX]
		var uv = arrays[Mesh.ARRAY_TEX_UV2]
		for i in range(0, indices.size() if indices != null else points.size(), 3):
			var id := primary
			var child := primary
			if uv != null and not ids.is_empty():
				var first: int = indices[i] if indices != null else i
				var key := Vector2i(uv[first].round())
				id = ids.get(Vector2i(key.x, -1), primary)
				child = ids.get(key, primary)
			var type: int = features.get(id, {}).get("city_object_type", kind if id == primary else 0)
			if id.is_empty() or not (type & PLATEAUMeshData.COT_Road):
				continue
			if not rows.has(id):
				rows[id] = {}
			if not rows[id].has(lod):
				rows[id][lod] = {"points": PackedVector3Array(), "areas": {}}
			var row: Dictionary = rows[id][lod]
			for j in 3:
				row.points.append(local * points[indices[i+j] if indices != null else i+j])
			if lod > 1:
				var attrs: Dictionary = features.get(child, {}).get("attributes", {})
				if child == primary:
					attrs = source.attributes if source else mi.get_meta("attributes", {})
				var a: Vector3 = row.points[-3]
				var b: Vector3 = row.points[-2]
				var c: Vector3 = row.points[-1]
				if not row.areas.has(child):
					row.areas[child] = {"kind": str(attrs.get("tran:function", "")), "point": (a+b+c)/3, "area": 0.0}
				row.areas[child].area += absf((b-a).cross(c-a).y) * 0.5

static func _build(rows: Dictionary) -> PLATEAURnModel:
	var meshes: Array[PLATEAUMeshData] = []
	for id in rows:
		# Prefer the continuous footprint for topology and detailed areas for widths.
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = rows[id][rows[id].keys().min()].points
		var data := PLATEAUMeshData.new()
		data.gml_id = id
		data.city_object_type = PLATEAUMeshData.COT_Road
		data.mesh = ArrayMesh.new()
		data.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		meshes.append(data)
	var model := PLATEAURnModel.create_from_mesh_data(meshes)
	for road in model.get_roads():
		var levels: Dictionary = rows[road.gml_id]
		Profile.infer(road, levels[levels.keys().max()].areas)
	return model
