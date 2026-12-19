extends SceneTree

const Edit = preload("res://addons/plateau/plateau_tile_edit.gd")
const Portable = preload("res://addons/plateau/plateau_portable.gd")

func _init() -> void:
	var entry := "res://district/city.tscn"
	var paths := OS.get_cmdline_user_args()
	if paths.size() == 2:
		entry = "res://lod3/city.tscn"
		var writer := preload("res://addons/plateau/plateau_tile_writer.gd").new()
		var options := PLATEAUMeshExtractOptions.new()
		options.min_lod = 3
		options.max_lod = 3
		options.export_appearance = false
		if (await writer.convert(paths,entry,options)) != OK:
			quit(1)
			return
	var city = load(entry).instantiate()
	var org: String = city.tile_path(city.catalog.tiles[0])
	var sibling: String = city.tile_path(city.catalog.tiles[1])
	var orig_sha := FileAccess.get_sha256(org)
	var other_sha := FileAccess.get_sha256(sibling)
	var path := "user://road_%d.scn" % OS.get_process_id()
	DirAccess.copy_absolute(org,path)
	if paths.size() != 2:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.PURPLE
		var result := Edit.adjust_all(city,"recolored",mat,0,"","")
		if result != OK:
			print("Batch failed ",error_string(result))
			quit(1)
			return
		city.directory = "recolored"
		for tile in city.catalog.tiles:
			var updated = city.instantiate_tile(tile)
			var mesh = updated.find_children("*","MeshInstance3D",true,false)[0]
			if mesh.get_active_material(0).albedo_color != Color.PURPLE:
				quit(1)
				return
			updated.free()
	city.free()
	var valid := true
	var first_image := ""
	var hash_before := ""
	for i in 3:
		var scene := ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
		var block := scene.instantiate() as Node3D
		var mi: MeshInstance3D = block.find_children("*","MeshInstance3D",true,false)[0]
		if i == 0:
			var material := StandardMaterial3D.new()
			material.albedo_color = Color.RED
			var image := Image.create(8,8,false,Image.FORMAT_RGBA8)
			image.fill(Color.YELLOW)
			material.albedo_texture = ImageTexture.create_from_image(image)
			mi.material_override = material
		else:
			var mat := mi.get_active_material(0) as StandardMaterial3D
			valid = valid and mat.albedo_color == Color.RED and mat.albedo_texture.get_image().get_pixel(0,0) == Color.YELLOW
			if i == 1:
				first_image = path.get_base_dir().path_join(str(mat.get_meta("plateau_material_asset")).get_base_dir()).path_join("image_0.res")
				hash_before = FileAccess.get_sha256(first_image)
			valid = valid and not Portable.get_gml_id_from_face(mi,0).is_empty()
		if i < 2:
			var err := Edit.save(block, path)
			if err != OK:
				print(error_string(err))
				quit(1)
				return
		block.free()
	valid = valid and orig_sha == FileAccess.get_sha256(org) and other_sha == FileAccess.get_sha256(sibling)
	valid = valid and not hash_before.is_empty() and hash_before == FileAccess.get_sha256(first_image)
	print("rebuild twice ok=",valid)
	quit(0 if valid else 1)
