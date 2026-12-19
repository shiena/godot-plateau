extends SceneTree

const Roads = preload("res://tests/roads.gd")
const Layer = preload("res://addons/plateau/plateau_road_layer.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ok := _tracks()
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
