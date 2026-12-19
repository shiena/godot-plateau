extends SceneTree

const Writer = preload("res://addons/plateau/plateau_tile_writer.gd")

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var entry := "res://textures/city.tscn"
	if args[1] != "read":
		var writer := Writer.new()
		writer.compress_opaque = args[1] == "on"
		var options := PLATEAUMeshExtractOptions.new()
		options.min_lod = 2
		options.max_lod = 2
		options.export_appearance = true
		var src := args[0].path_join("udx/bldg/53392642_bldg_6697_op2.gml")
		print("s3tc=", OS.has_feature("s3tc"), " write=",await writer.convert([src],entry,options))
		quit()
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0,300,0)
	camera.rotation_degrees.x = -90
	var start := Time.get_ticks_usec()
	var city = load(entry).instantiate()
	var block: Node3D = city.instantiate_tile(city.catalog.tiles[0])
	root.add_child(block)
	var duration := Time.get_ticks_usec() - start
	await process_frame
	await process_frame
	var data := 0
	var seen := {}
	var compressed := 0
	var gpu := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	var peak := OS.get_static_memory_peak_usage()
	for mi in block.find_children("*","MeshInstance3D",true,false):
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(s)
			if mat is StandardMaterial3D and mat.albedo_texture and not seen.has(mat.albedo_texture):
				seen[mat.albedo_texture] = true
				var image: Image = mat.albedo_texture.get_image()
				data += image.get_data_size()
				if image.is_compressed():
					compressed += 1
					if image.decompress() != OK:
						quit(1)
						return
				var exported := "user://tile_export_%d.png" % OS.get_process_id()
				if image.save_png(exported) != OK:
					quit(1)
					return
				DirAccess.remove_absolute(exported)
	var alpha := Image.create(8,8,false,Image.FORMAT_RGBA8)
	alpha.fill(Color(1,0,0,0.5))
	var tex := ImageTexture.create_from_image(alpha)
	var ok := Writer.compress_texture(tex) == tex and data > 0
	print("images=",seen.size()," compressed=",compressed," bytes=",data," gpu=",gpu," peak=",peak," us=",duration," ok=",ok)
	city.free()
	block.free()
	camera.free()
	quit(0 if ok else 1)
