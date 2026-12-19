## Run with a renderer. A cyan outline must only touch the selected rectangle.
extends SceneTree

const Highlight = preload("res://addons/plateau/highlight/plateau_highlight.gd")

func _init() -> void:
	_run.call_deferred()

func _rect(mesh: ArrayMesh, offset: float, id: int, indexed: bool) -> void:
	var pts := PackedVector3Array([Vector3(-1, -1, 0), Vector3(-1, 1, 0),
		Vector3(1, 1, 0), Vector3(1, -1, 0)])
	var indices := PackedInt32Array([0, 1, 2, 2, 3, 0])
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	for i in (4 if indexed else 6):
		vertices.append(pts[i if indexed else indices[i]] + Vector3.RIGHT * offset)
		uv.append(Vector2(id, 3))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV2] = uv
	if indexed:
		arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

func _scan() -> Vector2i:
	for i in 3:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var count := Vector2i.ZERO
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.g - c.r > 0.25 and c.b - c.r > 0.25:
				count[int(x >= image.get_width() * 0.5)] += 1
	print("outline pixels ", count)
	return count

func _run() -> void:
	root.size = Vector2i(400, 300)
	var camera := Camera3D.new()
	camera.position.z = 6
	camera.set_orthogonal(6, 0.1, 20)
	root.add_child(camera)
	var mi := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	_rect(mesh, -1.5, 0, true)
	_rect(mesh, 1.5, 1, false)
	mi.mesh = mesh
	mi.set_meta("city_objects", {Vector2i(0,-1): "left", Vector2i(0,3): "wall", Vector2i(1,-1): "right"})
	root.add_child(mi)
	var highlighter := Highlight.new()
	root.add_child(highlighter)
	var ok := highlighter.select_feature(mi, "left")
	var pixels := await _scan()
	ok = ok and pixels.x > 250 and pixels.x < 2200 and pixels.y == 0
	ok = highlighter.select_feature(mi, "right") and ok
	pixels = await _scan()
	ok = ok and pixels.y > 250 and pixels.y < 2200 and pixels.x == 0
	var cover := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(2.25, 2.25, 0.2)
	cover.mesh = box
	cover.position = Vector3(1.5, 0, 1)
	root.add_child(cover)
	ok = await _scan() == Vector2i.ZERO and ok
	ok = highlighter.select_feature(mi, "wall") and ok
	ok = (await _scan()).x > 250 and ok
	ok = not highlighter.select_feature(mi, "missing") and ok
	ok = await _scan() == Vector2i.ZERO and ok
	camera.set_perspective(60, 0.1, 20)
	mi.position.x = 0.25
	ok = highlighter.select_feature(mi, "left") and ok
	ok = (await _scan()).x > 150 and ok
	mi.free()
	ok = await _scan() == Vector2i.ZERO and highlighter.selected_id == "" and ok
	cover.set_meta("gml_id", "box")
	ok = highlighter.select_feature(cover, "box") and ok
	highlighter.clear()
	ok = await _scan() == Vector2i.ZERO and ok
	print("highlight ok=", ok)
	quit(0 if ok else 1)
