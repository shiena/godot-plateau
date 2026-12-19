extends SceneTree

func _init() -> void:
	var model := PLATEAUCityModel.new()
	var ok := model.load(OS.get_cmdline_user_args()[0])
	var options := PLATEAUMeshExtractOptions.new()
	options.reference_point = model.get_projected_center(9)
	options.min_lod = 2
	options.max_lod = 2
	var converter := PLATEAUGranularityConverter.new()
	var expected := {}
	for granularity in [0, 1, 2, 3]:
		var stack: Array = Array(converter.convert(model, options, granularity))
		var faces := 0
		var meshes := 0
		var ids := {}
		var textured := false
		while not stack.is_empty():
			var md: PLATEAUMeshData = stack.pop_back()
			stack.append_array(md.get_children())
			if not md.mesh:
				continue
			meshes += 1
			faces += md.mesh.get_faces().size() / 3
			for surface in md.mesh.get_surface_count():
				var material = md.mesh.surface_get_material(surface)
				textured = textured or (material != null and material.albedo_texture != null)
				var uv = md.mesh.surface_get_arrays(surface)[Mesh.ARRAY_TEX_UV2]
				if uv == null:
					ok = false
					continue
				for point in uv:
					var id := md.get_gml_id_from_uv(point)
					ok = ok and not id.is_empty()
					ids[id] = true
		if granularity == 0:
			expected = ids
		if granularity < 3:
			ok = ok and meshes == [540, 8, 1][granularity]
		ok = ok and options.mesh_granularity == 1 and textured and faces == 1884 and ids == expected and ids.size() == 540
		print("CHECK granularity=", granularity, " meshes=", meshes, " faces=", faces, " ids=", ids.size(), " textured=", textured, " ok=", ok)
	quit(0 if ok else 1)
