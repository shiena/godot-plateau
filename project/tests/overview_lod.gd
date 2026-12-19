extends SceneTree

const Writer = preload("res://addons/plateau/plateau_tile_writer.gd")

func _init() -> void:
	var source := OS.get_cmdline_user_args()[0]
	var options := PLATEAUMeshExtractOptions.new()
	options.min_lod = 1
	options.max_lod = 2
	options.export_appearance = false
	options.grid_count_of_side = 1
	var ok := true
	for g in [0, 1, 2]:
		options.mesh_granularity = g
		var writer := Writer.new()
		writer.levels = true
		var path := "user://overview_%d_%d/demo.tscn" % [OS.get_process_id(), g]
		var err := await writer.convert([source], path, options)
		if err != OK:
			quit(1)
			return
		var city = load(path).instantiate()
		var faces := 0
		for tile in city.catalog.tiles:
			if tile.zoom_level != 9:
				continue
			var block = city.instantiate_tile(tile)
			ok = ok and block.get_child(0).name == "LOD1"
			for mi in block.find_children("*", "MeshInstance3D", true, false):
				faces += mi.mesh.get_faces().size()/3
			block.free()
		city.free()
		ok = ok and faces == 296
		print("CHECK overview granularity=", g, " faces=", faces, " ok=", ok)
	quit(0 if ok else 1)
