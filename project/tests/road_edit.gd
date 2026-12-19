extends SceneTree

const Roads = preload("res://tests/roads.gd")

func _init() -> void:
	var ok := true
	ok = align_borders() and ok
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
