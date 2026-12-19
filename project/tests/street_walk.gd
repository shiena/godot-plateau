## Requires samples/street_walk and addons/plateau/highlight, but no native SDK.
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

func _metadata(city: Node) -> bool:
	var mi: MeshInstance3D = city.get_node("Shinjuku")
	var ids: Dictionary = mi.get_meta("city_objects")
	var records: Dictionary = mi.get_meta("plateau_features")
	var landmarks: Dictionary = mi.mesh.get_meta("landmarks")
	var road: String = mi.mesh.get_meta("avenue_id")
	if records[road].attributes.get("gml:name") != "都道4号":
		return false
	var buildings := {}
	var arrays := mi.mesh.surface_get_arrays(mi.mesh.surface_find_by_name("Buildings"))
	for uv in arrays[Mesh.ARRAY_TEX_UV2]:
		var id: String = ids.get(Vector2i(uv), "")
		if not records.has(id):
			return false
		buildings[id] = true
	var labels := []
	for id in landmarks:
		if not buildings.has(id) or landmarks[id].size() < 4:
			return false
		var fields: Dictionary = records[id].attributes
		if fields.get("xAL:LocalityName") == "東京都新宿区西新宿二丁目":
			labels.append(fields.get("gml:name"))
	return labels.has("京王プラザホテル") and labels.has("新宿住友ビル") and labels.has("東京都庁第一本庁舎")

func _views(city: Node, records: Dictionary) -> bool:
	var map: Transform3D = city.get_node("Shinjuku").global_transform
	var point := Vector3(146.0, 1.7, -14.1)
	var camera: Camera3D = city.camera
	camera.position = point
	camera.look_at(Vector3(190, 4, -75), Vector3.UP)
	city.landmarks.update(point, camera, map, 0, true)
	var hotel: String = city.landmarks.current
	if records[hotel].attributes["gml:name"] != "京王プラザホテル":
		return false
	camera.look_at(Vector3(70, 4, 85), Vector3.UP)
	for i in 4:
		city.landmarks.update(point, camera, map, 0.2)
	if city.landmarks.current != hotel:
		return false
	for i in 4:
		city.landmarks.update(point, camera, map, 0.2)
	return records[city.landmarks.current].attributes["gml:name"] == "新宿住友ビル"

func _tour(city: Node) -> bool:
	var records: Dictionary = city.get_node("Shinjuku").get_meta("plateau_features")
	if not _views(city, records):
		print("Landmark camera selection failed")
		return false
	city.reset_view()
	var previous := ""
	var times := PackedInt32Array()
	var names := []
	for second in 640:
		for i in 5:
			city._process(0.2)
		var id: String = city.landmarks.current
		if not records.has(id):
			return false
		if previous != id:
			var label: String = records[id].attributes["gml:name"]
			print("landmark ", second, "s ", label)
			names.append(label)
			times.append(second)
			previous = id
	city.distance = city.START
	city.opening = 0.0
	city.orbit = 2.83
	city.reset_view()
	for i in range(1, times.size()):
		if times[i] - times[i-1] < 30:
			return false
	return names == ["京王プラザホテル", "新宿住友ビル", "東京都庁第一本庁舎", "新宿住友ビル", "京王プラザホテル"]

func _panel(city: Node) -> bool:
	city.get_node("Avenue").set_process(false)
	var panel = city.get_node("HUD/LandmarkPanel")
	var highlight = city.get_node("Highlight")
	var source = city.get_node("Shinjuku")
	var records: Dictionary = source.get_meta("plateau_features")
	var ok: bool = panel.title.text == "京王プラザホテル" and panel.address.text == "東京都新宿区西新宿二丁目"
	ok = ok and panel.details.text.contains("地上47階") and panel.details.text.contains("143.9 m")
	var hotel: String = highlight.selected_id
	var office := ""
	for id in records:
		if records[id].attributes.get("gml:name") == "新宿住友ビル":
			office = id
	panel.present(source, highlight, office, 0.13)
	ok = ok and highlight.selected_id == hotel and panel.title.text == "京王プラザホテル"
	ok = ok and is_equal_approx(panel.modulate.a, 0.5) and panel.modulate.a == highlight.opacity
	panel.present(source, highlight, office, 0.14)
	ok = ok and highlight.selected_id == office and panel.title.text == "新宿住友ビル"
	ok = ok and panel.modulate.a == 0 and highlight.opacity == 0
	panel.present(source, highlight, office, 0.30)
	ok = ok and panel.modulate.a == 1 and highlight.opacity == 1 and panel.details.text.contains("地上52階")
	panel.present(source, highlight, "", 0.30)
	ok = ok and not panel.visible and highlight.selected_id.is_empty()
	for view in [[210, 0.97], [61, -1.70], [-68, 1.10]]:
		city.character = city.Character.SOPHIA if view[0] == 61 else city.Character.GOBOT
		city.distance = view[0] - city.WEST
		city.orbit = view[1]
		city.pitch = -0.04
		city.zoom = 5.5
		city.reset_view()
		for i in 3:
			await RenderingServer.frame_post_draw
		for planter in city.get_node("Avenue").planters:
			ok = ok and not planter.grow(-0.01).has_point(city.camera.position)
		var id: String = city.landmarks.current
		ok = ok and highlight.selected_id == id and panel.title.text == records[id].attributes["gml:name"]
		ok = ok and panel.visible and not panel.details.text.contains("距離")
		ok = ok and panel.get_global_rect().end.x <= root.get_visible_rect().end.x
		# Compare the actual scene against the same frame with just the outline disabled.
		var with_line := root.get_texture().get_image()
		highlight.opacity = 0
		for i in 2:
			await RenderingServer.frame_post_draw
		var without := root.get_texture().get_image()
		var cyan := 0
		for y in range(0, with_line.get_height(), 2):
			for x in range(0, with_line.get_width(), 2):
				var c := with_line.get_pixel(x, y)
				if c.g - c.r > 0.2 and c.b - c.r > 0.2 and c.g > without.get_pixel(x, y).g + 0.06:
					cyan += 1
		print(panel.title.text, " visible outline samples=", cyan)
		ok = ok and cyan > 20
	city.distance = city.START
	city.get_node("Avenue").set_process(true)
	city.pitch = 0.13
	city.orbit = 2.83
	city.zoom = 4.45
	city.reset_view()
	return ok

func _gait(actor: Node3D) -> bool:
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
	print(actor.name, " walk height=", max_height," sole bounds=",floor_min,"/",floor_max)
	return max_height > 1.55 and max_height < 1.75 and floor_min >= -0.025 and floor_max < 0.025

func _switch(city: Node, expected: Node3D) -> bool:
	var distance: float = city.distance
	var walking: bool = city.walking
	var camera: Transform3D = city.camera.global_transform
	var previous: Node3D = city.actor
	var event := InputEventKey.new()
	event.keycode = KEY_TAB
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)
	await RenderingServer.frame_post_draw
	var pos: Vector3 = expected.global_position - Vector3.UP * expected.sole_offset
	return (city.actor == expected and expected.is_visible_in_tree() and not previous.visible
		and pos.is_equal_approx(city.route(distance)) and expected.rotation.y == previous.rotation.y
		and city.camera.global_transform == camera and city.walking == walking and city.distance == distance)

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
	var ok := _metadata(city) and _route(city) and _tour(city)
	ok = await _panel(city) and ok
	var actor: Node3D = city.get_node("Gobot")
	var sophia: Node3D = city.get_node("Sophia")
	ok = ok and city.actor == actor and actor.visible and not sophia.visible
	ok = await _gait(actor) and ok
	ok = await _switch(city, sophia) and ok
	ok = await _gait(sophia) and ok
	ok = await _switch(city, actor) and ok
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
	ok = await _switch(city, sophia) and ok
	ok = await _switch(city, actor) and ok
	ok = ok and actor.player.current_animation == "Idle"
	_key(city, KEY_C)
	city._process(2.0)
	ok = ok and absf(angle_difference(city.orbit, 1.32)) < 0.05
	_key(city, KEY_R)
	ok = ok and city.walking and city.distance == city.START
	ok = ok and actor.player.current_animation == "Walk"
	city.free()
	var alternate = load(ENTRY).instantiate()
	alternate.character = alternate.Character.SOPHIA
	root.add_child(alternate)
	await RenderingServer.frame_post_draw
	ok = ok and alternate.actor == alternate.get_node("Sophia") and not alternate.get_node("Gobot").visible
	alternate.free()
	await process_frame
	ok = ok and root.msaa_3d == before
	print("street walk ok=",ok)
	quit(0 if ok else 1)
