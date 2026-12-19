extends SceneTree

const TileProjection = preload("res://addons/plateau/plateau_tile_projection.gd")

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var before := root.world_3d.environment
	var source := Node3D.new()
	var target := Node3D.new()
	var base := MeshInstance3D.new()
	base.mesh = BoxMesh.new()
	target.add_child(base)
	root.add_child(target)
	var directions := [Vector3.UP, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
	var colors := [Color.RED, Color.BLUE, Color.GREEN, Color.MAGENTA, Color.YELLOW]
	for i in 5:
		var box := MeshInstance3D.new()
		box.mesh = BoxMesh.new()
		box.position = directions[i] * 0.6
		var mat := StandardMaterial3D.new()
		var image := Image.create(8,8,false,Image.FORMAT_RGB8)
		image.fill(colors[i])
		mat.albedo_texture = ImageTexture.create_from_image(image)
		box.material_override = mat
		source.add_child(box)
	var result := await TileProjection.bake(root, source, target, 64)
	var ok := result == OK and root.world_3d.environment == before
	if result == OK:
		var material := base.get_active_material(0) as ShaderMaterial
		var names := ["roof","east","west","north","south"]
		for i in 5:
			var tex: Texture2D = material.get_shader_parameter(names[i])
			var pixel := tex.get_image().get_pixel(32,32)
			print(names[i], " ", pixel)
			ok = ok and pixel.is_equal_approx(colors[i])
		target.position = Vector3(100,10,10)
		ok = ok and material.get_shader_parameter("to_block") == Transform3D.IDENTITY
	source.free()
	target.free()
	print("projection ok=",ok)
	quit(0 if ok else 1)
