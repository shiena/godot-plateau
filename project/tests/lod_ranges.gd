extends SceneTree

func _init() -> void:
	var city := PLATEAUInstancedCityModel.new()
	city.lod_disable_in_editor = false
	city.lod2_distance = 50
	city.lod1_distance = 100
	var branch := Node3D.new()
	city.add_child(branch)
	var groups := [[], [], []]
	for lod in [3, 2, 1, 0]:
		var level := Node3D.new()
		level.name = "LOD%d" % lod
		branch.add_child(level)
		for i in 3:
			if i == 0 and lod != 1 or i == 1 and lod not in [1, 2]:
				continue
			var mesh := MeshInstance3D.new()
			mesh.set_meta("gml_id", "building_%d" % i)
			level.add_child(mesh)
			groups[i].append(mesh)
	city.apply_lod_settings()
	var ok := true
	for group in groups:
		var start := 0.0
		for mesh in group:
			ok = ok and is_equal_approx(mesh.visibility_range_begin, start)
			start = mesh.visibility_range_end
			ok = ok and (start > mesh.visibility_range_begin if mesh != group.back() else start == 0)
	ok = ok and groups[1][1].visibility_range_begin == 50
	city.reset_lod_settings()
	ok = ok and groups[1][1].visibility_range_begin == 0
	city.free()
	print("CHECK lod_ranges ok=", ok)
	quit(0 if ok else 1)
