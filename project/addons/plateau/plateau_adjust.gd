@tool
extends RefCounted

const Portable = preload("plateau_portable.gd")

static func meshes(nodes: Array, package := "", lod := -1) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	var seen := {}
	for root in nodes:
		var candidates: Array = root.find_children("*","MeshInstance3D",true,false)
		if root is MeshInstance3D:
			candidates.append(root)
		for mi: MeshInstance3D in candidates:
			if seen.has(mi) or not mi.mesh is ArrayMesh:
				continue
			var node: Node = mi
			var in_package := package.is_empty()
			var in_lod := lod < 0
			while node:
				var filename := str(node.get_meta("plateau_source_gml",node.name)).get_file()
				in_package = in_package or ("_"+package+"_") in ("_"+filename+"_")
				in_lod = in_lod or node.name == "LOD%d" % lod
				node = node.get_parent()
			if in_package and in_lod:
				result.append(mi)
				seen[mi] = true
	return result

static func matches(feature: Dictionary, mask: int, key: String, value: String) -> bool:
	if mask and not (int(feature.get("city_object_type",0)) & mask):
		return false
	if key.is_empty():
		return true
	var attrs = feature.get("attributes",{})
	for name in key.split("/"):
		if not attrs is Dictionary or not attrs.has(name):
			return false
		attrs = attrs[name]
	return str(attrs) == value

static func ids(mi: MeshInstance3D, uv, index: int) -> Array:
	var primary := Portable.get_gml_id(mi)
	var child := primary
	if uv != null:
		var map: Dictionary = mi.get_meta("city_objects",{})
		var pair := Vector2i(uv[index].round())
		primary = map.get(Vector2i(pair.x,-1),primary)
		child = map.get(pair,primary)
	return [primary,child]

static func indices(arrays: Array) -> PackedInt32Array:
	if arrays[Mesh.ARRAY_INDEX] != null:
		return arrays[Mesh.ARRAY_INDEX]
	return PackedInt32Array(range(arrays[Mesh.ARRAY_VERTEX].size()))

# Split index buffers so an attribute never recolors unrelated triangles.
static func material_mesh(mi: MeshInstance3D, material: Material, mask := 0, key := "", value := "") -> ArrayMesh:
	var output := ArrayMesh.new()
	var changed := false
	var cache := {}
	for s in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return null
		var arrays := mi.mesh.surface_get_arrays(s)
		var faces := indices(arrays)
		var buckets := [PackedInt32Array(),PackedInt32Array()]
		for i in range(0,faces.size(),3):
			var names := ids(mi, arrays[Mesh.ARRAY_TEX_UV2],faces[i])
			var id: String = names[1]
			if not cache.has(id):
				cache[id] = matches(Portable.get_feature(mi,id),mask,key,value) or matches(Portable.get_feature(mi,names[0]),mask,key,value)
			var bucket := int(cache[id])
			for j in 3:
				buckets[bucket].append(faces[i+j])
		for b in 2:
			if buckets[b].is_empty():
				continue
			if output.get_surface_count() >= 256:
				return null
			changed = changed or b == 1
			arrays[Mesh.ARRAY_INDEX] = buckets[b]
			output.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			output.surface_set_material(output.get_surface_count()-1,material if b else mi.get_active_material(s))
	return output if changed else null

# Re-index UV2 across inputs, including meshes that reuse the same local ID.
static func regroup(inputs: Array, space: Transform3D, mode: int) -> Node3D:
	var groups := {}
	for mi: MeshInstance3D in inputs:
		var local := space.affine_inverse()*mi.global_transform
		var normal := local.basis.inverse().transposed()
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				return null
			var arrays := mi.mesh.surface_get_arrays(s)
			var faces := indices(arrays)
			var mat := mi.get_active_material(s)
			for i in range(0,faces.size(),3):
				var names := ids(mi,arrays[Mesh.ARRAY_TEX_UV2],faces[i])
				if names[0].is_empty():
					return null
				var key: String = [names[1],names[0],"Area"][mode]
				if not groups.has(key):
					groups[key] = {"ids":{}, "records":{}, "map":{}, "builders":{}}
				var group: Dictionary = groups[key]
				for id in names:
					if group.ids.has(id):
						continue
					group.ids[id] = group.ids.size()
					group.records[id] = Portable.get_feature(mi,id)
				var pair := Vector2i(group.ids[names[0]], -1 if names[1] == names[0] else group.ids[names[1]])
				group.map[Vector2i(pair.x,-1)] = names[0]
				group.map[pair] = names[1]
				if not group.builders.has(mat):
					if group.builders.size() >= 256:
						return null
					var builder := SurfaceTool.new()
					builder.begin(Mesh.PRIMITIVE_TRIANGLES)
					builder.set_material(mat)
					group.builders[mat] = builder
				var tool: SurfaceTool = group.builders[mat]
				for j in 3:
					var index := faces[i+j]
					tool.set_uv2(Vector2(pair))
					tool.set_uv(arrays[Mesh.ARRAY_TEX_UV][index] if arrays[Mesh.ARRAY_TEX_UV] != null else Vector2.ZERO)
					tool.set_normal((normal * arrays[Mesh.ARRAY_NORMAL][index]).normalized() if arrays[Mesh.ARRAY_NORMAL] != null else Vector3.UP)
					tool.add_vertex(local*arrays[Mesh.ARRAY_VERTEX][index])
	var branch := Node3D.new()
	branch.name = "Regrouped"
	for key in groups:
		var group: Dictionary = groups[key]
		var node := MeshInstance3D.new()
		node.name = str(key).validate_node_name()
		var mesh := ArrayMesh.new()
		for tool in group.builders.values():
			tool.index()
			tool.commit(mesh)
		node.mesh = mesh
		var id: String = group.ids.keys()[0] if mode == 2 else key
		node.set_meta("gml_id",id)
		node.set_meta("city_object_type",group.records[id].get("city_object_type",0))
		node.set_meta("attributes",group.records[id].get("attributes",{}))
		node.set_meta("city_objects",group.map)
		node.set_meta("plateau_features",group.records)
		branch.add_child(node,true)
	return branch

static func transformed(mesh: ArrayMesh, transform: Transform3D) -> ArrayMesh:
	var result := ArrayMesh.new()
	var normal := transform.basis.inverse().transposed()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		arrays[Mesh.ARRAY_VERTEX] = transform * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		if arrays[Mesh.ARRAY_NORMAL] != null:
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for i in normals.size():
				normals[i] = (normal*normals[i]).normalized()
			arrays[Mesh.ARRAY_NORMAL] = normals
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		result.surface_set_material(s,mesh.surface_get_material(s))
	return result

static func heightmap(items: Array, resolution: int) -> PLATEAUHeightMapData:
	var inputs: Array[PLATEAUMeshData] = []
	for mi in items:
		var data := PLATEAUMeshData.new()
		data.mesh = transformed(mi.mesh, mi.global_transform)
		inputs.append(data)
	if inputs.is_empty():
		return null
	var terrain := PLATEAUTerrain.new()
	terrain.texture_width = resolution
	terrain.texture_height = resolution
	return terrain.generate_from_meshes(inputs)

static func align(items: Array, surface: PLATEAUHeightMapData, offset: float) -> Dictionary:
	var changes := {}
	var aligner := PLATEAUHeightMapAligner.new()
	aligner.height_offset = offset
	aligner.add_heightmap(surface)
	for mi: MeshInstance3D in items:
		var data := PLATEAUMeshData.new()
		data.mesh = transformed(mi.mesh,mi.global_transform)
		for s in data.mesh.get_surface_count():
			data.mesh.surface_set_material(s,mi.get_active_material(s))
		var inputs: Array[PLATEAUMeshData] = [data]
		var output := aligner.align(inputs)
		if output.is_empty() or not output[0].mesh:
			return {}
		changes[mi] = transformed(output[0].mesh,mi.global_transform.affine_inverse())
	return changes
