extends SceneTree

const Roads = preload("res://tests/roads.gd")

func _init() -> void:
	var ok := true
	ok = align_borders() and ok
	ok = split_lane() and ok
	print("road edit ok=", ok)
	quit(0 if ok else 1)

static func reload_model(model: PLATEAURnModel) -> PLATEAURnModel:
	return PLATEAURnModel.deserialize(bytes_to_var(var_to_bytes(model.serialize())))

func align_borders() -> bool:
	var model := Roads.sample(3)
	var road := model.get_roads()[0]
	var lane := road.get_main_lanes()[0]
	var original := lane.get_next_border()
	var reversed := original.reversed_way()
	lane.set_prev_border(lane.get_prev_border().reversed_way())
	lane.set_next_border(reversed)
	road.align_lane_borders()
	var aligned := lane.get_next_border()
	road.align_lane_borders()
	var ok := lane.get_prev_border().get_point(0) == lane.get_left_way().get_point(0)
	ok = ok and aligned.get_point(0) == original.get_point(0) and aligned == lane.get_next_border()
	ok = ok and aligned.is_same_line_reference(reversed) and reversed.get_point(0) != aligned.get_point(0)
	var copy := reload_model(model)
	var restored := copy.get_roads()[0]
	ok = ok and restored.get_gml_ids() == PackedStringArray(["west"])
	var row: Dictionary = model.serialize()
	row.roads[road.id].erase("gml_ids")
	return ok and PLATEAURnModel.deserialize(row).get_roads()[0].gml_id == "west"

func split_lane() -> bool:
	var model := Roads.sample(1)
	var road := model.get_roads()[0]
	var lane := road.get_main_lanes()[0]
	lane.set_attributes(PLATEAURnLane.LANE_ATTR_LEFT_TURN)
	lane.reverse()
	var left := lane.get_left_way()
	left.insert_point(1, left.get_lerp_point(0.3) + Vector3.UP)
	var border := lane.get_prev_border()
	border.insert_point(1, border.get_lerp_point(0.25))
	var parts := lane.split(2)
	var ok := parts.size() == 2 and road.get_main_lane_count() == 1
	ok = ok and parts[0].get_right_way() == parts[1].get_left_way()
	ok = ok and parts[0].get_prev_border().get_point_count() == 3
	ok = ok and is_equal_approx(parts[1].get_left_way().get_point(1).y, 0.5)
	ok = ok and parts[0].get_is_reversed() and parts[1].get_attributes() == lane.get_attributes()
	ok = ok and parts[0].get_parent_road() == null and parts[0].get_left_way() == left
	ok = ok and lane.split(1).is_empty() and lane.split(99999999).is_empty()
	ok = ok and PLATEAURnLane.new().split(2).is_empty()
	road.remove_main_lane(lane)
	for part in parts:
		road.add_main_lane(part)
	var saved := reload_model(model).get_roads()[0].get_main_lanes()
	return ok and saved[0].get_right_way() == saved[1].get_left_way() and lane.get_parent_road() == null
