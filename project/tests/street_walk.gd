## Run in a project with only samples/street_walk and this script after import.
extends SceneTree

const ENTRY := "res://samples/street_walk/street_walk.tscn"

func _init() -> void:
	_run.call_deferred()

func _key(city: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	city._unhandled_input(event)

func _on_walk(point: Vector3, triangles: PackedVector2Array) -> bool:
	for face in range(0, triangles.size(), 3):
		if Geometry2D.point_is_inside_triangle(Vector2(point.x,point.z),
				triangles[face], triangles[face+1], triangles[face+2]):
			return true
	return false

func _route(city: Node) -> bool:
	var map: ArrayMesh = city.get_node("Shinjuku").mesh
	var arrays := map.surface_get_arrays(map.surface_find_by_name("Paving"))
	var triangles := PackedVector2Array()
	for i in arrays[Mesh.ARRAY_INDEX]:
		var p: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
		triangles.append(Vector2(p.x, p.z))
	for i in ceili(city.HALF * 4.0):
		var point: Vector3 = city.route(i * 0.5)
		if not _on_walk(point, triangles):
			print("Outside sidewalk at ", i * 0.5, " ", point)
			return false
	return city.route(0).is_equal_approx(city.route(city.HALF * 2))

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The walk test needs a renderer to sample the animated mesh.")
		quit(1)
		return
	var city = load(ENTRY).instantiate()
	var before := root.msaa_3d
	root.add_child(city)
	await process_frame
	city.set_process(false)
	var ok := _route(city)
	var actor = city.actor
	var surface: MeshInstance3D = actor.body
	var floor_min := INF
	var floor_max := -INF
	var max_height := 0.0
	for i in 40:
		actor.stride(i * actor.STRIDE / 40.0, true, 0.025)
		await RenderingServer.frame_post_draw
		var bounds := surface.bake_mesh_from_current_skeleton_pose().get_aabb()
		max_height = maxf(max_height, bounds.size.y * actor.scale.y)
		var bottom: float = bounds.position.y * actor.scale.y + actor.sole_offset
		floor_min = minf(floor_min, bottom)
		floor_max = maxf(floor_max, bottom)
	print("walk height=", max_height," sole bounds=",floor_min,"/",floor_max)
	ok = ok and max_height > 1.55 and max_height < 1.75 and floor_min >= -0.025 and floor_max < 0.025
	var camera: Camera3D = city.camera
	for d in [city.START, city.LENGTH - 1, city.LENGTH + city.HALF - 1]:
		city.distance = d
		city.reset_view()
		for i in 120:
			city._process(0.1)
			for h in [0.0, 1.65]:
				var p: Vector3 = actor.global_position + Vector3.UP * h
				if camera.is_position_behind(p) or not root.get_visible_rect().has_point(camera.unproject_position(p)):
					print("Off screen at ", city.distance, " h=",h)
					ok = false
					break
	# Sweep the orbit across a tree at a known position along the avenue.
	city.distance = 71.0 + 168.0
	city.reset_view()
	var shortest := 1.0
	for i in 72:
		city.orbit = i * TAU / 72
		city._update_view(0.1)
		shortest = minf(shortest, city.boom)
		ok = ok and camera.global_transform.is_finite()
	ok = ok and shortest > 0.0 and shortest < 1.0
	_key(city, KEY_SPACE)
	var stopped: float = city.distance
	city._process(0.5)
	ok = ok and city.distance == stopped
	_key(city, KEY_C)
	city._process(2.0)
	ok = ok and absf(angle_difference(city.orbit, 1.32)) < 0.05
	_key(city, KEY_R)
	ok = ok and city.walking and city.distance == city.START
	city.free()
	ok = ok and root.msaa_3d == before
	print("street walk ok=",ok)
	quit(0 if ok else 1)
