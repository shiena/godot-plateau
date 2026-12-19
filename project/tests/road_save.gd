extends SceneTree

const Roads = preload("res://tests/roads.gd")

func _init() -> void:
	var model := Roads.sample(4)
	var road := model.get_roads()[0]
	var lane := road.get_main_lanes()[0]
	var left := lane.get_left_way()
	var points := left.get_line_string().points
	for i in points.size():
		points[i] += Vector3.FORWARD
	left.get_line_string().points = points
	var ok := left.insert_point(1,points[0].lerp(points[1],0.5))
	ok = ok and not left.insert_point(-1,Vector3.ZERO)
	ok = ok and not PLATEAURnWay.new().insert_point(0,Vector3.ZERO)
	var walk := PLATEAURnSideWalk.new()
	walk.set_inside_way(left)
	walk.set_outside_way(lane.get_right_way())
	road.add_sidewalk(walk)
	var data := model.serialize()
	var saved: Dictionary = bytes_to_var(var_to_bytes(data))
	var copy := PLATEAURnModel.deserialize(saved)
	var loaded := copy.get_roads()[0]
	var restored := loaded.get_main_lanes()[0]
	ok = ok and loaded.gml_id == "west" and restored.get_left_way().get_point_count() == 3
	ok = ok and loaded.get_sidewalks()[0].get_inside_way() == restored.get_left_way()
	ok = ok and is_equal_approx(lane.calc_width(),restored.calc_width())
	ok = ok and restored.get_next_lanes().size() == 2 and copy.get_intersections()[0].get_tracks().size() == 6
	ok = ok and copy.serialize() == saved
	var old := PLATEAURnModel.deserialize({"factory_version":"old"})
	ok = ok and old.get_factory_version() == "old" and old.get_road_count() == 0
	saved.roads[road.id].next = 999
	saved.roads[road.id].lanes[0].left = 999
	var bad := PLATEAURnModel.deserialize(saved).get_roads()[0]
	ok = ok and bad.get_next() == null and bad.get_main_lane_count() == 0
	print("road roundtrip ok=",ok, " width=",restored.calc_width())
	quit(0 if ok else 1)
