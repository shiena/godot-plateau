extends SceneTree

const Roads = preload("res://tests/roads.gd")
const Layer = preload("res://addons/plateau/plateau_road_layer.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ok := _export() and _extend() and _bend() and _profiles() and _tracks() and _history()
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
	view.regenerate(model)
	var high := view.get_surface(road.id).mesh.get_aabb().end.y
	view.free()
	if high < 0.19 or not Profile.configure(road, 0, 1, 0, 0, 0):
		return false
	if road.get_main_lane_count() != 1 or road.get_median_lane() or road.get_sidewalks().size() or not road.get_main_lanes()[0].get_is_reversed():
		return false
	return copy.get_main_lane_count() == 2 and copy.get_sidewalks().size() == 1 and is_equal_approx(copy.get_median_lane().calc_width(), 0.5)

func _bend() -> bool:
	var road := Roads.sample(1).get_roads()[0]
	const Paths = preload("res://addons/plateau/plateau_road_paths.gd")
	if not Paths.bend(road, [Vector3.LEFT*10,Vector3(-5,1,1),Vector3.ZERO]):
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
	ok = ok and exporter.save(node,"user://") == OK
	node.free()
	var data = JSON.parse_string(FileAccess.get_file_as_string("user://roadnetwork_track.geojson"))
	return ok and data.features.size() == 6 and exporter.tables.lane.size() == 6 and exporter.tables.node[0].geometry.coordinates[0] > 139
