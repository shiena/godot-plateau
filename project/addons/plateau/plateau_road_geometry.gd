@tool
extends RefCounted

## Apply edits to a detached model so validation failures leave the scene intact.
static func road_by_id(model: PLATEAURnModel, id: int) -> PLATEAURnRoad:
	for road in model.get_roads():
		if road.id == id:
			return road
	return null

static func side(lane: PLATEAURnLane, right: bool) -> PLATEAURnWay:
	return lane.get_right_way() if right else lane.get_left_way()

static func points(way: PLATEAURnWay) -> PackedVector3Array:
	var result := way.line_string.points
	if way.is_reversed:
		result.reverse()
	return result

static func _store(way: PLATEAURnWay, value: PackedVector3Array) -> void:
	if way.is_reversed:
		value.reverse()
	way.line_string.points = value

static func _boundaries(road: PLATEAURnRoad) -> Array[PLATEAURnWay]:
	var ways: Array[PLATEAURnWay] = []
	var lanes := road.get_main_lanes().duplicate()
	if road.get_median_lane():
		lanes.append(road.get_median_lane())
	for lane: PLATEAURnLane in lanes:
		ways.append_array([lane.get_left_way(), lane.get_right_way(), lane.get_prev_border(), lane.get_next_border()])
	for walk in road.get_sidewalks():
		ways.append_array([walk.get_inside_way(), walk.get_outside_way(), walk.get_start_edge_way(), walk.get_end_edge_way()])
	return ways

static func _valid(road: PLATEAURnRoad) -> bool:
	for lane in road.get_main_lanes():
		var left := lane.get_left_way()
		var right := lane.get_right_way()
		for way in [left, right]:
			for i in range(1, way.get_point_count()):
				if way.get_point(i - 1).distance_to(way.get_point(i)) < 0.01:
					return false
		# Reject collapsed or inverted strips, including folds at a moved vertex.
		var sign_y := 0.0
		var stations := preload("plateau_road_display.gd")._stations(left, right)
		for i in stations.size() - 1:
			var a := left.get_lerp_point(stations[i])
			var b := right.get_lerp_point(stations[i])
			var c := left.get_lerp_point(stations[i + 1])
			var d := right.get_lerp_point(stations[i + 1])
			var turn := (b - a).cross(c - a).y
			if turn * (d - b).cross(c - b).y <= 0 or sign_y * turn < 0:
				return false
			sign_y = turn
	return true

static func replace_side(road: PLATEAURnRoad, way: PLATEAURnWay, value: PackedVector3Array) -> bool:
	if value.size() < 2:
		return false
	for point in value:
		if not point.is_finite():
			return false
	var old := points(way)
	var moves := {}
	for end in [0, -1]:
		if old[end] != value[end]:
			moves[old[end]] = value[end]
	_store(way, value)
	if moves.is_empty():
		return _valid(road)
	var roads: Array[PLATEAURnRoad] = [road]
	var junctions: Array[PLATEAURnIntersection] = []
	for neighbor in [road.get_prev(), road.get_next()]:
		if neighbor is PLATEAURnRoad:
			roads.append(neighbor)
		elif neighbor is PLATEAURnIntersection:
			junctions.append(neighbor)
	# Adjacent strips may use distinct lines with coincident endpoints.
	var visited := {way.line_string: true}
	for candidate in roads:
		var touched := candidate == road
		for boundary in _boundaries(candidate):
			if not boundary or visited.has(boundary.line_string):
				continue
			visited[boundary.line_string] = true
			var vertices := boundary.line_string.points
			for end in [0, -1]:
				if moves.has(vertices[end]):
					vertices[end] = moves[vertices[end]]
					touched = true
			boundary.line_string.points = vertices
		if touched and not _valid(candidate):
			return false
	for junction in junctions:
		junction.build_tracks()
	return true

static func resize_lane(road: PLATEAURnRoad, lane: PLATEAURnLane, right: bool, width: float) -> bool:
	if width <= 0 or not is_finite(width):
		return false
	# A shared edge may not pass completely through the neighboring lane.
	var way := side(lane, right)
	var anchor := side(lane, not right)
	var value := points(way)
	var length := way.calc_length()
	if length <= 0.0:
		return false
	var distance := 0.0
	for i in value.size():
		if i:
			distance += way.get_point(i - 1).distance_to(way.get_point(i))
		var base := anchor.get_lerp_point(distance / length)
		value[i] = base + base.direction_to(value[i]) * width
	for adjacent in road.get_main_lanes():
		if adjacent == lane:
			continue
		for other_right in [false, true]:
			var shared := side(adjacent, other_right)
			if not shared.is_same_line_reference(way):
				continue
			var fixed := side(adjacent, not other_right)
			for end in [0, -1]:
				var t := 0.0 if end == 0 else 1.0
				if shared.is_reversed != way.is_reversed:
					t = 1.0 - t
				var base := fixed.get_lerp_point(t)
				if (value[end] - base).dot(shared.get_lerp_point(t) - base) <= 0:
					return false
	return replace_side(road, way, value)
