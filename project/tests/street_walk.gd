## Requires the walk sample plus the highlight and localization folders from the add-on.
extends SceneTree

const ENTRY := "res://samples/street_walk/street_walk.tscn"
const Loop = preload("res://samples/street_walk/block_loop.gd")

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
	var buildings := map.surface_get_arrays(map.surface_find_by_name("Buildings"))
	var low := PackedVector2Array()
	var indices: PackedInt32Array = buildings[Mesh.ARRAY_INDEX]
	var points: PackedVector3Array = buildings[Mesh.ARRAY_VERTEX]
	for face in range(0, indices.size(), 3):
		var a := points[indices[face]]
		var b := points[indices[face + 1]]
		var c := points[indices[face + 2]]
		if maxf(a.y, maxf(b.y, c.y)) < 2.2 and absf((b-a).cross(c-a).y) > 0.0001:
			low.append_array(PackedVector2Array([Vector2(a.x,a.z), Vector2(b.x,b.z), Vector2(c.x,c.z)]))
	var used := {}
	var avenue := city.get_node("Avenue")
	for i in ceili(Loop.LAP * 4.0):
		var point: Vector3 = city.route(i * 0.25)
		var next: Vector3 = city.route(i * 0.25 + 0.25)
		var pos := Vector2(point.x, point.z)
		if absf(point.distance_to(next) - 0.25) > 0.001 or _on_walk(point, low):
			print("Blocked or discontinuous route at ", point)
			return false
		for tree in avenue.obstacles:
			if pos.distance_to(tree) < 0.65:
				print("Obstacle at ", point)
				return false
		for planter in avenue.planters:
			if planter.grow(0.4).has_point(point):
				print("Planter at ", point)
				return false
		if not city.district.intersect_segment(point + Vector3.UP * 0.01, point + Vector3.UP * 2).is_empty():
			print("Insufficient clearance at ", point)
			return false
		if _on_walk(point, triangles):
			continue
		var found := false
		for crossing in Loop.CROSSINGS:
			if crossing.has_point(pos):
				used[crossing] = true
				found = true
		if not found:
			print("Outside sidewalk and crossings at ", point)
			return false
	print("Loop length=", Loop.LAP, " crossings=", used.size())
	for d in [0.0, Loop.START, Loop.HALF, Loop.LAP]:
		var point: Vector3 = city.route(d)
		var before: Vector3 = city.route(d - 0.05)
		var after: Vector3 = city.route(d + 0.05)
		if not point.is_equal_approx(city.route(d + Loop.LAP)) or before.direction_to(point).dot(point.direction_to(after)) < 0.999:
			return false
	return used.size() == Loop.CROSSINGS.size()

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

func _face_visible(city: Node) -> bool:
	var actor: Node3D = city.actor
	var camera: Camera3D = city.camera
	var face := actor.global_position + Vector3.UP * 1.32
	var front := actor.global_basis.z.normalized()
	return (front.dot(face.direction_to(camera.global_position)) > 0.80
		and camera.is_position_in_frustum(face)
		and city.district.intersect_segment(face, camera.global_position).is_empty())

func _tour(city: Node) -> bool:
	var records: Dictionary = city.get_node("Shinjuku").get_meta("plateau_features")
	if not _views(city, records):
		print("Landmark camera selection failed")
		return false
	# Face the hotel from the narrow eastern sidewalk at local z = -98.
	city.distance = Loop.LONG + Loop.TURN + (Loop.NORTH - Loop.RADIUS + 98.0)
	city.orbit = -PI * 0.5
	city.reset_view()
	var clipped: bool = city.camera.position.x > 242.7 and city.boom < 1.0
	city.orbit = city.VIEWS[0]
	if not clipped:
		print("Camera passed into a building ",city.camera.position)
		return false
	var previous := ""
	var times := PackedInt32Array()
	var names := []
	city.distance = city.START
	city.reset_view()
	for second in ceili(Loop.LAP / city.WALK_SPEED):
		for i in 5:
			city._process(0.2)
			if not _face_visible(city):
				print("Face hidden at ", city.distance, " ",city.camera.position)
				return false
		var id: String = city.landmarks.current
		if not records.has(id):
			print("Missing label at ", second, " ",city.distance)
			return false
		if previous != id:
			var label: String = records[id].attributes["gml:name"]
			print("landmark ", second, "s ", label)
			names.append(label)
			times.append(second)
			previous = id
	city.distance = city.START
	city.orbit = city.VIEWS[0]
	city.reset_view()
	for i in range(1, times.size()):
		if times[i] - times[i-1] < 30:
			return false
	return names == ["京王プラザホテル", "新宿ＮＳビル", "東京都庁第一本庁舎", "新宿住友ビル", "京王プラザホテル"]

func _panel(city: Node) -> bool:
	city.get_node("Avenue").set_process(false)
	var panel = city.get_node("HUD/LandmarkPanel")
	var highlight = city.get_node("Highlight")
	var source = city.get_node("Shinjuku")
	var records: Dictionary = source.get_meta("plateau_features")
	var ok: bool = panel.title.text == "京王プラザホテル" and panel.address.text == "東京都新宿区西新宿二丁目"
	ok = ok and panel.details.text.contains("地上47階") and panel.details.text.contains("143.9 m")
	var hotel: String = highlight.selected_id
	var original := root.size
	root.size = Vector2i(640, 360)
	city.set_language("en")
	ok = ok and panel.title.text == "Keio Plaza Hotel Tokyo" and panel.details.text.contains("Accommodation")
	ok = ok and panel.address.text == "Nishi-Shinjuku 2-chome, Shinjuku, Tokyo"
	ok = ok and panel.details.text.contains("47 floors") and panel.details.text.contains("Height 143.9 m")
	var landmarks: Dictionary = source.mesh.get_meta("landmarks")
	ok = ok and landmarks.size() == 8
	for id in landmarks:
		var fields: Dictionary = records[id].attributes
		panel.present(source, highlight, id, 0.0, true)
		for frame in 3:
			await RenderingServer.frame_post_draw
		ok = ok and highlight.selected_id == id and panel.title.text != fields["gml:name"]
		ok = ok and panel.address.text.begins_with("Nishi-Shinjuku ") and not panel.details.text.contains(fields["bldg:usage"])
		ok = ok and panel.details.text.contains("floors") and panel.details.text.contains("Height")
		ok = ok and root.get_visible_rect().encloses(panel.get_global_rect())
		for label in [panel.title, panel.address, panel.details]:
			ok = ok and panel.get_global_rect().grow(1).encloses(label.get_global_rect())
	print("English landmark labels=", landmarks.size(), " ok=", ok)
	root.size = original
	panel.present(source, highlight, hotel, 0.0, true)
	city.set_language("ja")
	var office := ""
	for id in records:
		if records[id].attributes.get("gml:name") == "新宿住友ビル":
			office = id
	panel.present(source, highlight, office, 0.13)
	ok = ok and highlight.selected_id == hotel and panel.title.text == "京王プラザホテル"
	ok = ok and is_equal_approx(panel.modulate.a, 0.5) and panel.modulate.a == highlight.opacity
	city.set_language("en")
	ok = ok and panel.title.text == "Keio Plaza Hotel Tokyo" and highlight.selected_id == hotel
	ok = ok and is_equal_approx(panel.modulate.a, 0.5) and panel.modulate.a == highlight.opacity
	city.set_language("ja")
	panel.present(source, highlight, office, 0.14)
	ok = ok and highlight.selected_id == office and panel.title.text == "新宿住友ビル"
	ok = ok and panel.modulate.a == 0 and highlight.opacity == 0
	panel.present(source, highlight, office, 0.30)
	ok = ok and panel.modulate.a == 1 and highlight.opacity == 1 and panel.details.text.contains("地上52階")
	panel.present(source, highlight, "", 0.30)
	ok = ok and not panel.visible and highlight.selected_id.is_empty()
	var start := Loop.WEST + Loop.RADIUS
	for view in [[210 - start, 0.97], [61 - start, -1.70], [663.0, -1.58], [-68 - start, 1.10]]:
		city.character = city.Character.SOPHIA if view[1] < 0 else city.Character.GOBOT
		city.distance = view[0]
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
	city.pitch = city.DEFAULT_PITCH
	city.orbit = city.VIEWS[0]
	city.zoom = city.DEFAULT_ZOOM
	city.reset_view()
	return ok

func _gait(actor: Node3D) -> bool:
	var surface: MeshInstance3D = actor.body
	var floor_min := INF
	var floor_max := -INF
	var max_height := 0.0
	for i in 40:
		actor.stride(i / 40.0, true, false, 0.025)
		await RenderingServer.frame_post_draw
		var bounds := surface.bake_mesh_from_current_skeleton_pose().get_aabb()
		max_height = maxf(max_height, bounds.size.y * actor.scale.y)
		var bottom: float = bounds.position.y * actor.scale.y + actor.sole_offset
		floor_min = minf(floor_min, bottom)
		floor_max = maxf(floor_max, bottom)
	print(actor.name, " walk height=", max_height," sole bounds=",floor_min,"/",floor_max)
	return max_height > 1.55 and max_height < 1.75 and floor_min >= -0.025 and floor_max < 0.025

func _run_cycle(actor: Node3D) -> bool:
	var lowest := INF
	var highest := -INF
	for i in 60:
		actor.stride(i / 60.0, true, true, 0.01)
		await RenderingServer.frame_post_draw
		var mesh: ArrayMesh = actor.body.bake_mesh_from_current_skeleton_pose()
		var sole: float = mesh.get_aabb().position.y * actor.scale.y + actor.sole_offset
		lowest = minf(lowest, sole)
		highest = maxf(highest, sole)
	print(actor.name, " run sole bounds=", lowest, "/", highest)
	return absf(lowest) < 0.025 and highest > 0.08 and highest < 0.28

func _language(city: Node) -> bool:
	var controls = city.get_node("HUD/Controls")
	var panel = city.get_node("HUD/LandmarkPanel")
	var highlight = city.get_node("Highlight")
	var selected: String = highlight.selected_id
	var view: Transform3D = city.camera.global_transform
	var position: float = city.distance
	var global_locale := TranslationServer.get_locale()
	_press(KEY_L)
	var ok: bool = controls._language.text == "日本語" and panel.title.text == "Keio Plaza Hotel Tokyo"
	ok = ok and controls._speed.text == "Run" and controls._pause.text == "Pause"
	ok = await _controls(city) and ok
	_key(city, KEY_SPACE)
	_key(city, KEY_P)
	ok = ok and controls._speed.text == "Walk" and controls._pause.text == "Resume"
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = controls._language.get_global_rect().get_center()
		click.pressed = down
		root.push_input(click, true)
		ok = ok and not city.dragging
	ok = ok and controls._language.text == "English" and panel.title.text == "京王プラザホテル"
	ok = ok and controls._speed.text == "歩く" and controls._pause.text == "再開"
	ok = ok and city.dashing and not city.moving and city.distance == position
	ok = ok and city.camera.global_transform == view and highlight.selected_id == selected
	ok = ok and TranslationServer.get_locale() == global_locale
	_key(city, KEY_R)
	print("Language key and button ok=", ok)
	return ok

func _controls(city: Node) -> bool:
	var bar = city.get_node("HUD/Controls")
	var original := root.size
	var ok := true
	for resolution in [Vector2i(640, 360), Vector2i(1280, 720)]:
		root.size = resolution
		for frame in 3:
			await RenderingServer.frame_post_draw
		var bounds: Rect2 = bar.get_global_rect()
		var screen := root.get_visible_rect()
		var labels: Array = bar.find_children("*", "Label", true, false)
		var captions := {}
		for label in labels:
			if label.text in ["S", "Tab"]:
				captions[label.text] = label.get_parent().get_child(1).text
		ok = ok and captions.get("S") == ("Character" if city.labels.locale == "en" else "キャラ切替")
		ok = ok and captions.get("Tab") == ("Toggle UI" if city.labels.locale == "en" else "UI表示切替")
		ok = ok and labels.size() == 17 and screen.encloses(bounds)
		ok = ok and bounds.grow(1).encloses(bar._language.get_global_rect())
		ok = ok and bounds.position.y >= screen.size.y * 0.82
		ok = ok and absf(bounds.get_center().x - screen.get_center().x) < 1.0
		for label in labels:
			ok = ok and bounds.grow(1).encloses(label.get_global_rect())
			ok = ok and label.mouse_filter == Control.MOUSE_FILTER_IGNORE
		print("Control hints ", screen.size, " ", bounds, " ok=", ok)
	root.size = original
	await RenderingServer.frame_post_draw
	return ok

func _dash(city: Node, gobot: Node3D, sophia: Node3D) -> bool:
	_key(city, KEY_R)
	var controls = city.get_node("HUD/Controls")
	var start: float = city.distance
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	root.push_input(space)
	space.echo = true
	root.push_input(space)
	space.pressed = false
	space.echo = false
	root.push_input(space)
	city._process(1.0)
	var ok: bool = city.dashing and city.moving and gobot.player.current_animation == "Run"
	ok = ok and controls._speed.text == "歩く" and controls._pause.text == "一時停止"
	ok = ok and is_equal_approx(city.distance - start, city.DASH_SPEED)
	ok = await _run_cycle(gobot) and ok
	ok = await _switch(city, sophia) and ok
	ok = ok and city.dashing and sophia.running
	ok = await _run_cycle(sophia) and ok
	_key(city, KEY_P)
	var stopped: float = city.distance
	city._process(1.0)
	ok = ok and not sophia.running and city.distance == stopped and city.dashing
	ok = ok and controls._pause.text == "再開"
	_key(city, KEY_P)
	city._process(0.2)
	ok = ok and sophia.running and city.distance > stopped
	_key(city, KEY_SPACE)
	var resumed: float = city.distance
	city._process(1.0)
	ok = ok and not city.dashing and not sophia.running and is_equal_approx(city.distance - resumed, city.WALK_SPEED)
	ok = ok and controls._speed.text == "ダッシュ" and controls._pause.text == "一時停止"
	ok = await _switch(city, gobot) and ok
	ok = ok and gobot.player.current_animation == "Walk"
	_key(city, KEY_SPACE)
	for i in ceili(Loop.LAP / city.DASH_SPEED * 10.0):
		city._process(0.1)
		if not _face_visible(city):
			print("Sprint camera lost face at ", city.distance)
			return false
	_key(city, KEY_R)
	return ok and city.moving and not city.dashing and city.distance == city.START and _face_visible(city)

func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	event.echo = true
	root.push_input(event)
	event.echo = false
	event.pressed = false
	root.push_input(event)

func _toggle_ui(city: Node) -> bool:
	var controls = city.get_node("HUD/Controls")
	var panel = city.get_node("HUD/LandmarkPanel")
	var highlight = city.get_node("Highlight")
	var actor: Node3D = city.actor
	var start: float = city.distance
	_press(KEY_TAB)
	await RenderingServer.frame_post_draw
	var ok: bool = city.actor == actor and city.distance == start and city.moving
	ok = ok and not controls.is_visible_in_tree() and not panel.is_visible_in_tree()
	ok = ok and not highlight.is_visible_in_tree()
	city._process(0.2)
	ok = ok and city.distance > start
	_press(KEY_P)
	_press(KEY_L)
	ok = await _switch(city, city.get_node("Sophia")) and ok
	ok = ok and not controls.is_visible_in_tree() and not city.moving
	_press(KEY_TAB)
	await RenderingServer.frame_post_draw
	ok = ok and controls.is_visible_in_tree() and panel.is_visible_in_tree()
	ok = ok and highlight.is_visible_in_tree() and highlight.selected_id == city.landmarks.current
	ok = ok and city.actor == city.get_node("Sophia") and not city.moving
	ok = ok and controls._pause.text == "Resume" and panel.title.text == "Keio Plaza Hotel Tokyo"
	_press(KEY_L)
	_press(KEY_R)
	ok = await _switch(city, actor) and ok
	print("Tab toggles UI and S switches characters ok=", ok)
	return ok

func _switch(city: Node, expected: Node3D) -> bool:
	var distance: float = city.distance
	var moving: bool = city.moving
	var camera: Transform3D = city.camera.global_transform
	var previous: Node3D = city.actor
	_press(KEY_S)
	await RenderingServer.frame_post_draw
	var pos: Vector3 = expected.global_position - Vector3.UP * expected.sole_offset
	return (city.actor == expected and expected.is_visible_in_tree() and not previous.visible
		and pos.is_equal_approx(city.route(distance)) and expected.rotation.y == previous.rotation.y
		and city.camera.global_transform == camera and city.moving == moving and city.distance == distance)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The walk test needs a renderer to sample the animated mesh.")
		quit(1)
		return
	var previous_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("ja_JP")
	var city = load(ENTRY).instantiate()
	var before := root.msaa_3d
	root.add_child(city)
	await process_frame
	city.set_process(false)
	var ok := _metadata(city) and _route(city) and _tour(city)
	ok = await _panel(city) and ok
	ok = await _language(city) and ok
	ok = await _toggle_ui(city) and ok
	ok = await _controls(city) and ok
	var actor: Node3D = city.get_node("Gobot")
	var sophia: Node3D = city.get_node("Sophia")
	ok = ok and city.actor == actor and actor.visible and not sophia.visible
	ok = await _gait(actor) and ok
	ok = await _switch(city, sophia) and ok
	ok = await _gait(sophia) and ok
	ok = await _switch(city, actor) and ok
	ok = await _dash(city, actor, sophia) and ok
	var camera: Camera3D = city.camera
	for d in [city.START, Loop.LONG - 1, Loop.HALF - Loop.TURN - 1,
			Loop.HALF + Loop.LONG - 1, Loop.LAP - Loop.TURN - 1]:
		city.distance = d
		city.reset_view()
		for i in 180:
			city._process(0.1)
			for h in [0.0, 1.65]:
				var p: Vector3 = actor.global_position + Vector3.UP * h
				if camera.is_position_behind(p) or not root.get_visible_rect().has_point(camera.unproject_position(p)):
					print("Off screen at ", city.distance, " h=",h)
					ok = false
					break
	# Sweep the orbit across a tree at a known position along the avenue.
	city.distance = city.START - 2.0
	city.reset_view()
	var shortest := 1.0
	for i in 72:
		city.orbit = i * TAU / 72
		city._update_view(0.1)
		shortest = minf(shortest, city.boom)
		ok = ok and camera.global_transform.is_finite()
	ok = ok and shortest > 0.0 and shortest < 1.0
	_key(city, KEY_P)
	var stopped: float = city.distance
	city._process(0.5)
	ok = ok and city.distance == stopped
	ok = await _switch(city, sophia) and ok
	ok = await _switch(city, actor) and ok
	ok = ok and actor.player.current_animation == "Idle"
	_key(city, KEY_C)
	city._process(2.0)
	ok = ok and absf(angle_difference(city.orbit, 1.32)) < 0.05
	_key(city, KEY_C)
	city._process(2.0)
	ok = ok and absf(angle_difference(city.orbit, 0)) < 0.05
	_key(city, KEY_C)
	city._process(2.0)
	ok = ok and _face_visible(city)
	_key(city, KEY_R)
	ok = ok and city.moving and city.distance == city.START
	ok = ok and actor.player.current_animation == "Walk"
	city.free()
	TranslationServer.set_locale("en_US")
	var alternate = load(ENTRY).instantiate()
	alternate.character = alternate.Character.SOPHIA
	root.add_child(alternate)
	await RenderingServer.frame_post_draw
	ok = ok and alternate.actor == alternate.get_node("Sophia") and not alternate.get_node("Gobot").visible
	ok = ok and alternate.get_node("HUD/LandmarkPanel").title.text == "Keio Plaza Hotel Tokyo"
	ok = ok and alternate.get_node("HUD/Controls")._pause.text == "Pause"
	TranslationServer.set_locale(previous_locale)
	alternate.free()
	await process_frame
	ok = ok and root.msaa_3d == before
	print("street walk ok=",ok)
	quit(0 if ok else 1)
