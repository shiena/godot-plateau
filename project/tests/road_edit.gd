extends SceneTree

const Roads = preload("res://tests/roads.gd")
const Display = preload("res://addons/plateau/plateau_road_display.gd")

func _init() -> void:
	var ok := true
	ok = align_borders() and ok
	ok = split_lane() and ok
	ok = split_by_width() and ok
	ok = merge_walks() and ok
	ok = merge_groups() and ok
	ok = make_junction() and ok
	ok = restore_junction() and ok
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

func split_by_width() -> bool:
	var model := Roads.sample(2)
	var ok := model.split_lanes_by_width(0.0) == 0 and model.split_lanes_by_width(NAN) == 0
	var loop := Roads.sample(1)
	var loop_road := loop.get_roads()[0]
	var loop_junction := PLATEAURnIntersection.new()
	loop.add_intersection(loop_junction)
	loop_road.set_prev(loop_junction)
	loop_road.set_next(loop_junction)
	ok = ok and loop.split_lanes_by_width(2.0) == 0 and loop_road.get_main_lane_count() == 1
	ok = ok and model.split_lanes_by_width(2.0) == 2 and model.split_lanes_by_width(2.0) == 0
	var road := model.get_roads()[0]
	var east := model.get_roads()[1]
	ok = ok and road.get_left_lane_count() == 1 and road.get_right_lane_count() == 1
	ok = ok and road.get_main_lanes()[0].get_next_lanes() == [east.get_main_lanes()[0]]
	ok = ok and east.get_main_lanes()[1].get_next_lanes() == [road.get_main_lanes()[1]]
	ok = ok and road.get_main_lanes()[0].get_right_way().is_same_line_reference(road.get_main_lanes()[1].get_right_way())
	var junction := Roads.sample(3)
	ok = ok and junction.split_lanes_by_width(2.0) == 3
	var saved := reload_model(junction)
	var node := saved.get_intersections()[0]
	ok = ok and node.get_tracks().size() == 6 and node.get_edges().size() == 6
	for edge in node.get_edges():
		ok = ok and edge.get_connected_lanes().size() == 1
	var west := saved.get_roads()[0].get_main_lanes()
	var turn := node.find_track(west[0].get_next_border(), saved.get_roads()[2].get_main_lanes()[0].get_prev_border())
	ok = ok and turn != null and turn.get_turn_type() == PLATEAURnTrack.TURN_RIGHT
	ok = ok and west[0].get_next_lanes().size() == 2 and west[1].get_prev_lanes().size() == 2
	var viewer := Display.new()
	viewer.regenerate(saved, PackedInt64Array(), Display.Crosswalk.ALL)
	var mesh := viewer.get_surface(node.id).mesh
	ok = ok and mesh.get_faces().size() > 0 and mesh.get_aabb().size.x <= 4.01
	viewer.free()
	ok = ok and saved.split_lanes_by_width(1.0, false) == 3
	ok = ok and node.get_tracks().is_empty() and node.get_edges().size() == 12
	node.build_tracks()
	return ok and node.get_tracks().size() == 24

static func way(a: Vector3, b: Vector3) -> PLATEAURnWay:
	return PLATEAURnWay.create(PLATEAURnLineString.create(PackedVector3Array([a, b])))

static func walk(a: float, b: float) -> PLATEAURnSideWalk:
	var result := PLATEAURnSideWalk.new()
	var start := Vector3.RIGHT * a
	var end := Vector3.RIGHT * b
	result.set_inside_way(way(start, end))
	result.set_outside_way(way(end + Vector3.BACK, start + Vector3.BACK))
	result.set_start_edge_way(way(start, start + Vector3.BACK))
	result.set_end_edge_way(way(end, end + Vector3.BACK))
	return result

func merge_walks() -> bool:
	var ok := true
	for reverse_first in [false, true]:
		for reverse_second in [false, true]:
			var first := walk(0, 1)
			var second := walk(1, 2)
			if reverse_first:
				first.reverse()
			if reverse_second:
				second.reverse()
			var original := second.get_outside_way()
			ok = ok and first.try_merge_neighbor(second) and original == second.get_outside_way()
			ok = ok and first.get_inside_way().get_point_count() == 3 and first.get_outside_way().calc_length() == 2
			ok = ok and first.get_start_edge_way().get_point(0).x == (2 if reverse_first else 0)
			var model := PLATEAURnModel.new()
			model.add_sidewalk(first)
			var saved := reload_model(model).get_sidewalks()[0]
			ok = ok and saved.get_outside_way().get_point(1) == Vector3(1, 0, 1)
	var left := walk(0, 1)
	var before := left.get_outside_way()
	var right := walk(1, 2)
	right.set_outside_way(way(Vector3(1, 2, 1), Vector3(2, 2, 1)))
	ok = ok and not left.try_merge_neighbor(right) and not left.try_merge_neighbor(walk(2, 3))
	return ok and not left.try_merge_neighbor(left) and left.get_outside_way() == before

static func chain(with_fork := false) -> PLATEAURnModel:
	var strips: Array[PLATEAUMeshData] = []
	for i in 3:
		strips.append(Roads.strip("piece%d" % i, Vector3.RIGHT * 10 * i, Vector3.RIGHT * 10 * (i + 1)))
	if with_fork:
		strips.append(Roads.strip("exit", Vector3.RIGHT * 30, Vector3.RIGHT * 40))
		strips.append(Roads.strip("turn", Vector3.RIGHT * 30, Vector3(30, 0, 10)))
	return PLATEAURnModel.create_from_mesh_data(strips)

func merge_groups() -> bool:
	var model := chain(true)
	var roads := model.get_roads()
	var first := roads[0]
	var last := roads[2]
	for i in 3:
		roads[i].add_sidewalk(walk(i * 10, (i + 1) * 10))
	var ok := model.split_lanes_by_width(2.0) == 5
	roads[1].reverse()
	ok = ok and model.merge_road_groups() == 2 and model.merge_road_groups() == 0
	ok = ok and first.get_main_lane_count() == 2 and first.get_merged_side_way(false).calc_length() == 30
	ok = ok and first.get_sidewalks().size() == 1 and first.get_sidewalks()[0].get_inside_way().calc_length() == 30
	ok = ok and last.get_next() == null and model.get_road_count() == 3
	var saved := reload_model(model)
	var merged := saved.get_roads()[0]
	var ids := PackedStringArray(["piece0", "piece1", "piece2"])
	ok = ok and merged.get_gml_ids() == ids and merged.gml_id == "piece0"
	ok = ok and merged.get_next() == saved.get_intersections()[0]
	ok = ok and merged.get_main_lanes()[0].get_next_lanes().size() == 2
	ok = ok and merged.get_main_lanes()[1].get_prev_lanes().size() == 2
	for edge in saved.get_intersections()[0].get_edges():
		ok = ok and edge.get_connected_lanes().size() == 1
	var viewer := Display.new()
	viewer.regenerate(saved)
	ok = ok and viewer.get_surface(merged.id).get_meta("gml_ids") == ids
	viewer.free()
	var mismatch := Roads.sample(2)
	mismatch.get_roads()[1].get_main_lanes()[0].set_attributes(PLATEAURnLane.LANE_ATTR_STRAIGHT)
	var before := mismatch.serialize()
	return ok and mismatch.merge_road_groups() == 0 and before == mismatch.serialize()

func make_junction() -> bool:
	var model := chain()
	var roads := model.get_roads()
	var mid := roads[1]
	var west := roads[0]
	var east := roads[2]
	mid.add_sidewalk(walk(10, 20))
	var ok := model.split_lanes_by_width(2.0) == 3
	var node := model.convert_road_to_intersection(mid)
	ok = ok and node != null and node.id == mid.id and node.gml_id == mid.gml_id
	ok = ok and mid.get_next() == null and west.get_next() == node and east.get_prev() == node
	ok = ok and node.get_edges().size() == 6 and node.get_tracks().size() == 2
	for track in node.get_tracks():
		var heading := track.get_to_border().get_lerp_point(0.5) - track.get_from_border().get_lerp_point(0.5)
		ok = ok and track.get_spline().get_point_out(0).normalized().dot(heading.normalized()) > 0.99
	ok = ok and west.get_main_lanes()[0].get_next_lanes() == [east.get_main_lanes()[0]]
	ok = ok and model.convert_road_to_intersection(mid) == null
	ok = ok and model.convert_road_to_intersection(west) == null
	var saved := reload_model(model)
	ok = ok and saved.get_road_count() == 2 and saved.get_intersection_count() == 1
	var restored := saved.get_intersections()[0]
	ok = ok and restored.get_edges().size() == 6 and restored.get_sidewalks().size() == 1
	ok = ok and restored.is_inside_2d(Vector3.RIGHT * 15) and not restored.is_inside_2d(Vector3.ZERO)
	var viewer := Display.new()
	viewer.regenerate(saved)
	ok = ok and viewer.get_surface(restored.id).mesh.get_aabb().size.x == 10
	viewer.free()
	var deferred := chain()
	var bare := deferred.convert_road_to_intersection(deferred.get_roads()[1], false)
	ok = ok and bare.get_tracks().is_empty()
	bare.build_tracks()
	return ok and bare.get_tracks().size() == 2 and saved.serialize() == model.serialize()

func restore_junction() -> bool:
	var model := chain()
	var ok := model.split_lanes_by_width(2.0) == 3
	var mid := model.get_roads()[1]
	mid.add_sidewalk(walk(10, 20))
	var lane := mid.get_main_lanes()[1]
	lane.set_attributes(PLATEAURnLane.LANE_ATTR_RIGHT_TURN)
	var edge := lane.get_left_way()
	edge.insert_point(1, edge.get_lerp_point(0.5) + Vector3.UP)
	model.convert_road_to_intersection(mid)
	var saved := reload_model(model)
	var junction := saved.get_intersections()[0]
	var road := saved.convert_intersection_to_road(junction)
	ok = ok and road != null and road.id == mid.id and saved.get_intersection_count() == 0
	ok = ok and road.get_prev().get_next() == road and road.get_next().get_prev() == road
	ok = ok and road.get_main_lanes()[1].get_left_way().get_point(1).y == 1
	ok = ok and road.get_main_lanes()[1].get_attributes() == lane.get_attributes()
	ok = ok and road.get_sidewalks().size() == 1 and road.get_gml_ids() == mid.get_gml_ids()
	ok = ok and saved.convert_intersection_to_road(junction) == null
	ok = ok and reload_model(saved).serialize() == saved.serialize()

	var fork := Roads.sample(3)
	var before := fork.serialize()
	ok = ok and fork.convert_intersection_to_road(fork.get_intersections()[0]) == null
	ok = ok and fork.serialize() == before

	var raw := chain()
	var center := raw.convert_road_to_intersection(raw.get_roads()[1])
	var data := raw.serialize()
	data.junctions[center.id].erase("source")
	var imported := PLATEAURnModel.deserialize(data)
	var link := imported.convert_intersection_to_road(imported.get_intersections()[0])
	ok = ok and link != null and link.get_merged_side_way(true).calc_length() == 10
	ok = ok and link.get_main_lanes()[0].get_next_lanes().size() == 1

	var remaining := Roads.sample(2)
	var cap := remaining.convert_road_to_intersection(remaining.get_roads()[0])
	var restored := remaining.convert_intersection_to_road(cap)
	return ok and restored.get_prev() == null and restored.get_next().get_prev() == restored
