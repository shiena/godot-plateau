extends SceneTree

const Roads = preload("res://tests/roads.gd")
const Layer = preload("res://addons/plateau/plateau_road_layer.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ok := await _server()
	ok = ok and _fbx() and _terrain() and _adjust() and _map() and _export() and _extend() and _bend() and _profiles() and _tracks() and _history()
	print("parity ok=", ok)
	quit(0 if ok else 1)

func _tracks() -> bool:
	var model := Roads.sample(3)
	var junction := model.get_intersections()[0]
	var edit := junction.get_tracks()[0]
	edit.spline.add_point(Vector3(1, 2, 3), Vector3.ZERO, Vector3.ZERO, 1)
	junction.remove_track(junction.get_tracks()[1])
	junction.build_tracks()
	model = PLATEAURnModel.deserialize(model.serialize())
	junction = model.get_intersections()[0]
	junction.build_tracks()
	var angle := -INF
	for edge in junction.get_edges():
		var v := edge.calc_center() - junction.get_center()
		if atan2(v.z, v.x) < angle:
			return false
		angle = atan2(v.z, v.x)
	for track in junction.get_tracks():
		if track.spline.point_count == 3:
			return junction.get_tracks().size() == 5 and track.spline.get_point_position(1) == Vector3(1, 2, 3)
	return false

func _history() -> bool:
	var node := Layer.new()
	node.network_data = var_to_bytes(Roads.sample(2).serialize())
	root.add_child(node)
	var before := node.network_data
	if node.crossing_plan(0, true, true, false).size():
		return false
	var draft := node.editable_copy()
	var roads := draft.get_roads()
	var other := node.get_surface(roads[1].id).mesh
	var line := roads[0].get_main_lanes()[0].get_left_way().get_line_string()
	var points := line.get_points()
	points.insert(1, points[0].lerp(points[1], 0.5) + Vector3.UP)
	line.set_points(points)
	var pair := node.history_pair(draft.serialize())
	node.apply_history(pair[0])
	var ok := node.network_data != before and other == node.get_surface(roads[1].id).mesh
	node.apply_history(pair[1])
	ok = ok and node.network_data == before and var_to_bytes(pair).size() < before.size()
	node.free()
	return ok

const Profile = preload("res://addons/plateau/plateau_road_profile.gd")

func _profiles() -> bool:
	var model := Roads.sample(3)
	var road := model.get_roads()[0]
	Profile.infer(road, {"a": {"kind": "歩道", "area": 8.0, "point": Vector3(-5,0,2)},
		"b": {"kind": "中央帯", "area": 5.0}})
	var copy := PLATEAURnModel.deserialize(model.serialize()).get_roads()[0]
	var view := Layer.new()
	view.median_height = 0.27
	view.regenerate(model)
	var high := view.get_surface(road.id).mesh.get_aabb().end.y
	view.free()
	if not is_equal_approx(high,0.27) or not Profile.configure(road, 0, 1, 0, 0, 0):
		return false
	if road.get_main_lane_count() != 1 or road.get_median_lane() or road.get_sidewalks().size() or not road.get_main_lanes()[0].get_is_reversed():
		return false
	if model.get_intersections()[0].get_tracks().size() != 4:
		return false
	return copy.get_main_lane_count() == 2 and copy.get_sidewalks().size() == 1 and is_equal_approx(copy.get_median_lane().calc_width(), 0.5)

func _bend() -> bool:
	var road := Roads.sample(1).get_roads()[0]
	const Paths = preload("res://addons/plateau/plateau_road_paths.gd")
	if not Profile.configure(road,1,0,0,1,0):
		return false
	if not Paths.Geo.resize_lane(road,road.get_main_lanes()[0],false,4.5):
		return false
	var walk := road.get_sidewalks()[0]
	if not is_equal_approx(walk.get_start_edge_way().calc_length(),1.0):
		return false
	if not Paths.bend(road, [Paths.center(road).get_point(0),Vector3(-5,1,1),Paths.center(road).get_point(1)]):
		return false
	return Paths.center(road).get_lerp_point(0.5).y > 0.9

func _extend() -> bool:
	const Extension = preload("res://addons/plateau/plateau_road_extend.gd")
	for shape in 3:
		var model := Roads.sample(1)
		var id := Extension.extend(model, model.get_roads()[0], false, shape, 0.2, 16.0)
		var saved := PLATEAURnModel.deserialize(model.serialize())
		if not id or saved.get_road_count() != shape+2:
			return false
		if shape and saved.get_intersections()[0].get_tracks().size() != (shape+2)*(shape+1):
			return false
	return true

func _export() -> bool:
	var node := Layer.new()
	node.network_data = var_to_bytes(Roads.sample(3).serialize())
	root.add_child(node)
	var exporter := preload("res://addons/plateau/plateau_road_export.gd").new()
	var ok := exporter.save(node,"user://") == ERR_INVALID_PARAMETER
	node.zone_id = 9
	var junction := node.model.get_intersections()[0]
	node.signal_plans[junction.id] = preload("res://addons/plateau/plateau_signals.gd").defaults(junction)
	ok = ok and exporter.save(node,"user://") == OK
	ok = ok and exporter.tables.signallight.size() == 3 and exporter.tables.signalstep.size() == 6
	ok = ok and exporter.tables.signalcontroler[0].properties.INITCYCLE == 99
	ok = ok and exporter.tables.signalstep[0].properties.GREEN.contains("->")
	node.free()
	var data = JSON.parse_string(FileAccess.get_file_as_string("user://roadnetwork_track.geojson"))
	return ok and data.features.size() == 6 and exporter.tables.lane.size() == 6 and exporter.tables.node[0].geometry.coordinates[0] > 139

func _map() -> bool:
	const Converter = preload("res://addons/plateau/plateau_converter_dialog.gd")
	const Writer = preload("res://addons/plateau/plateau_tile_writer.gd")
	var options := PLATEAUMeshExtractOptions.new()
	var rules := {"tran":[2,3,false]}
	Writer.apply_options(options,"53392642_tran_6697_op.gml",rules,[0,1,true])
	if options.min_lod != 2 or options.max_lod != 3 or options.export_appearance:
		return false
	Writer.apply_options(options,"53392642_bldg_6697_op.gml",rules,[0,1,true])
	if options.min_lod != 0 or options.max_lod != 1 or not options.export_appearance:
		return false
	var dialog := Converter.create_dialog()
	var grid: GridContainer = dialog.find_child("MeshCodeGrid",true,false)
	var area = dialog.find_child("AreaMap",true,false)
	for code in ["53392642", "53392643"]:
		var item := CheckBox.new()
		item.text = code
		grid.add_child(item)
	area.size = Vector2(400,200)
	area.rebuild()
	area.select(Rect2(10,10,100,100),true)
	var ok: bool = grid.get_child(0).button_pressed and not grid.get_child(1).button_pressed
	area.filter("53392643")
	ok = ok and not grid.get_child(0).visible
	dialog.free()
	return ok

var downloaded := ""

func _serve(mock: TCPServer, base: String) -> void:
	var deadline := Time.get_ticks_msec()+6000
	while mock.is_listening() and Time.get_ticks_msec() < deadline:
		await process_frame
		if not mock.is_connection_available():
			continue
		var peer := mock.take_connection()
		var request := ""
		while not "\r\n\r\n" in request and Time.get_ticks_msec() < deadline:
			await process_frame
			peer.poll()
			request += peer.get_string(peer.get_available_bytes()) if peer.get_available_bytes() else ""
		var body := FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0].path_join("udx/tran/533925_tran_6697_op.gml"))
		if "GET /sdk/datasets " in request:
			body = JSON.stringify({"data":[{"title":"Tokyo","data":[{"id":"city","title":"City"}]}]})
		elif "/files " in request:
			body = JSON.stringify({"tran":[{"code":"533925","url":base+"/533925_tran_6697_op.gml"}]})
		peer.put_data(("HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Length: %d\r\n\r\n%s" % [body.to_utf8_buffer().size(),body]).to_utf8_buffer())
		peer.disconnect_from_host()

func _server() -> bool:
	var mock := TCPServer.new()
	if mock.listen(0,"127.0.0.1") != OK:
		return false
	var client := preload("res://addons/plateau/plateau_server.gd").new()
	client.setup()
	root.add_child(client)
	client.request.timeout = 4
	client.endpoint.text = "http://127.0.0.1:%d" % mock.get_local_port()
	_serve(mock,client.endpoint.text)
	client.ready_folder.connect(func(path): downloaded = path)
	await client.fetch()
	if client.files.item_count:
		client.files.select(0)
		await client.download_selected()
	mock.stop()
	await process_frame
	client.free()
	if downloaded.is_empty():
		return false
	const Converter = preload("res://addons/plateau/plateau_converter_dialog.gd")
	var source := PLATEAUDatasetSource.create_local(downloaded)
	var files := source.get_gml_files(Converter.PACKAGE_ALL)
	if not source.is_valid() or files.size() != 1:
		return false
	var dialog := Converter.create_dialog()
	var city := PLATEAUInstancedCityModel.new()
	var options := PLATEAUMeshExtractOptions.new()
	options.export_appearance = false
	var paths: Array[String] = [files[0].get_path()]
	var err := Converter._build_import(city,paths,options,true,"",dialog.find_child("ProgressBar",true,false),
		dialog.find_child("ProgressLabel",true,false),false,{"tran":[1,1,false]})
	var loaded := err == OK and not city.find_children("*","MeshInstance3D",true,false).is_empty()
	city.free()
	dialog.free()
	return loaded

func _adjust() -> bool:
	const Adjust = preload("res://addons/plateau/plateau_adjust.gd")
	var parent := Node3D.new()
	root.add_child(parent)
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = Roads.strip("road",Vector3.ZERO,Vector3.RIGHT*10).mesh
		mi.position.z = 10*i
		mi.set_meta("gml_id","road%d"%i)
		mi.set_meta("city_object_type",PLATEAUMeshData.COT_Road)
		mi.set_meta("attributes",{"road":{"class":str(i)}})
		parent.add_child(mi)
	parent.set_meta("plateau_gml_path","53392642_tran_6697_op.gml")
	if Adjust.meshes([parent],"tran").size() != 2 or not Adjust.meshes([parent],"bldg").is_empty():
		return false
	var group := Adjust.regroup(parent.get_children(),parent.global_transform,2)
	root.add_child(group)
	var merged := group.get_child(0) as MeshInstance3D
	var mat := StandardMaterial3D.new()
	merged.mesh = Adjust.material_mesh(merged,mat,PLATEAUMeshData.COT_Road,"road/class","1")
	var ok := merged.mesh.get_surface_count() == 2 and merged.mesh.surface_get_material(1) == mat
	ok = ok and Adjust.Portable.get_gml_id_from_face(merged,2) == "road1"
	var split := Adjust.regroup([merged],Transform3D.IDENTITY,1)
	ok = ok and split.get_child_count() == 2 and split.get_child(1).get_meta("attributes").road["class"] == "1"
	split.free()
	group.free()
	parent.free()
	return ok

func _terrain() -> bool:
	const Adjust = preload("res://addons/plateau/plateau_adjust.gd")
	var source := MeshInstance3D.new()
	source.mesh = Roads.strip("base",Vector3.LEFT*12,Vector3.RIGHT*10).mesh
	source.position = Vector3(2,6,1)
	source.scale.z = 3
	root.add_child(source)
	var target := MeshInstance3D.new()
	target.mesh = Roads.strip("target",Vector3.LEFT*4,Vector3.RIGHT*4).mesh
	target.position.y = 2
	root.add_child(target)
	var terrain := Adjust.heightmap([source],33)
	var changes := Adjust.align([target],terrain,0.5)
	var ok := terrain.generate_mesh() != null and changes.has(target)
	if ok:
		ok = absf(changes[target].get_aabb().position.y-4.5) < 0.02
	source.free()
	target.free()
	return ok

func _fbx() -> bool:
	var strip := Roads.strip("road",Vector3.ZERO,Vector3.RIGHT*10)
	var arrays := strip.mesh.surface_get_arrays(0)
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN])
	strip.mesh.clear_surfaces()
	strip.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var image := Image.create(4,4,false,Image.FORMAT_RGBA8)
	image.fill(Color.CORAL)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(image)
	strip.mesh.surface_set_material(0,mat)
	var path := "user://strip.fbx"
	var exporter := preload("res://addons/plateau/plateau_fbx.gd").new()
	if exporter.save([strip],path) != OK:
		return false
	# Register the exported PNG as the editor import pass would do.
	var texture_path := path.get_basename()+"_110.png"
	var pixels := Image.load_from_file(texture_path)
	if not pixels or pixels.get_size() != Vector2i(4,4):
		return false
	var texture := ImageTexture.create_from_image(pixels)
	texture.take_over_path(texture_path)
	var doc := FBXDocument.new()
	var state := FBXState.new()
	state.handle_binary_image = GLTFState.HANDLE_BINARY_EMBED_AS_UNCOMPRESSED
	if doc.append_from_file(path,state) != OK:
		return false
	var scene := doc.generate_scene(state)
	if not scene:
		return false
	var meshes := scene.find_children("*","MeshInstance3D",true,false)
	var ok: bool = meshes.size() == 1 and meshes[0].mesh.get_faces().size() == 6 and is_equal_approx(meshes[0].mesh.get_aabb().size.x,10)
	if ok:
		var material: StandardMaterial3D = meshes[0].get_active_material(0)
		ok = material != null and material.albedo_texture != null
	scene.free()
	return ok
