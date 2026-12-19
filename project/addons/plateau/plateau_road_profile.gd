@tool
extends RefCounted

const Display = preload("plateau_road_display.gd")
const Ops = preload("plateau_road_operations.gd")

static func way(points: PackedVector3Array) -> PLATEAURnWay:
	return PLATEAURnWay.create(PLATEAURnLineString.create(points))

static func lane(a: PLATEAURnWay, b: PLATEAURnWay) -> PLATEAURnLane:
	var result := PLATEAURnLane.new()
	result.set_left_way(a)
	result.set_right_way(b)
	result.set_prev_border(Ops._line(a.get_point(0), b.get_point(0)))
	result.set_next_border(Ops._line(a.get_point(a.get_point_count()-1), b.get_point(b.get_point_count()-1)))
	return result

static func walk(road: PLATEAURnRoad, inside: PLATEAURnWay, outside: PLATEAURnWay, left: bool) -> void:
	var path := PLATEAURnSideWalk.new()
	path.set_lane_type(int(PLATEAURnSideWalk.SIDEWALK_LEFT_LANE if left else PLATEAURnSideWalk.SIDEWALK_RIGHT_LANE))
	# Curb edits propagate the old-to-new vertex mapping to the sidewalk.
	path.set_inside_way(way(preload("plateau_road_geometry.gd").points(inside)))
	path.set_outside_way(outside)
	path.set_start_edge_way(Ops._line(inside.get_point(0), outside.get_point(0)))
	path.set_end_edge_way(Ops._line(inside.get_point(inside.get_point_count()-1), outside.get_point(outside.get_point_count()-1)))
	road.add_sidewalk(path)

# Widths are measured in the local cross section. Share boundaries and
# preserve existing border identities wherever the lane order survives.
static func configure(road: PLATEAURnRoad, forward: int, backward: int, median: float, left_walk: float, right_walk: float, inset := false, one_way := true) -> bool:
	var count := forward + backward
	if minf(median,minf(left_walk,right_walk)) < 0 or mini(forward,backward) < 0 or count < 1 or count > 64 or (median > 0 and mini(forward, backward) == 0):
		return false
	var left := road.get_merged_side_way(true)
	var right := road.get_merged_side_way(false)
	var sections := []
	for i in count + 1 + int(median > 0):
		sections.append(PackedVector3Array())
	var outer_l := PackedVector3Array()
	var outer_r := PackedVector3Array()
	for t in Display._stations(left, right):
		var a := left.get_lerp_point(t)
		var b := right.get_lerp_point(t)
		var dir := a.direction_to(b)
		if inset:
			a += dir * left_walk
			b -= dir * right_walk
		var width := ((b-a).dot(dir) - median) / count
		if width < 0.25:
			return false
		outer_l.append(a - dir * left_walk)
		outer_r.append(b + dir * right_walk)
		for i in sections.size():
			var after := median > 0 and i > forward
			sections[i].append(a + dir * (width * (i - int(after)) + (median if after else 0.0)))
	var boundaries := sections.map(way)
	var previous := road.get_main_lanes().duplicate()
	for old in previous:
		road.remove_main_lane(old)
	road.set_median_lane(null)
	for i in boundaries.size() - 1:
		var part := lane(boundaries[i], boundaries[i+1])
		if median > 0 and i == forward:
			road.set_median_lane(part)
			continue
		var index := road.get_main_lane_count()
		if index < previous.size():
			var old: PLATEAURnLane = previous[index]
			if old.get_is_reversed():
				old.reverse()
			for end in [false, true]:
				var border := old.get_next_border() if end else old.get_prev_border()
				var points := (part.get_next_border() if end else part.get_prev_border()).get_line_string().get_points()
				if border.is_reversed:
					points.reverse()
				border.get_line_string().set_points(points)
			part.set_prev_border(old.get_prev_border())
			part.set_next_border(old.get_next_border())
			part.set_attributes(old.get_attributes())
		var flags := part.get_attributes() & ~PLATEAURnLane.LANE_ATTR_ONE_WAY
		if count == 1 and one_way:
			flags |= PLATEAURnLane.LANE_ATTR_ONE_WAY
		part.set_attributes(flags)
		if index >= forward:
			part.reverse()
		road.add_main_lane(part)
	road.get_sidewalks().clear()
	if left_walk > 0:
		walk(road, boundaries.front(), way(outer_l), true)
	if right_walk > 0:
		walk(road, boundaries.back(), way(outer_r), false)
	for end in [false, true]:
		var junction := road.get_next() if end else road.get_prev()
		if junction is PLATEAURnIntersection:
			for edge in junction.get_borders():
				if edge.get_road() == road:
					junction.remove_edge(edge)
			for part in road.get_main_lanes():
				var edge := PLATEAURnIntersectionEdge.new()
				edge.set_road(road)
				edge.set_border(part.get_next_border() if end != part.get_is_reversed() else part.get_prev_border())
				junction.add_edge(edge)
			junction.build_tracks()
	return true

static func infer(road: PLATEAURnRoad, areas: Dictionary) -> void:
	var base := road.get_main_lanes()[0]
	var left := base.get_left_way()
	var right := base.get_right_way()
	var length := (left.calc_length() + right.calc_length()) * 0.5
	if length <= 0:
		return
	var widths := Vector2.ZERO
	var median := 0.0
	var lanes := 0
	for id in areas:
		var info: Dictionary = areas[id]
		var kind: String = info.kind
		var width: float = info.area / length
		if "歩道" in kind or kind in ["自転車道", "自転車歩行者道", "植栽", "植樹帯", "sidewalk"]:
			var p: Vector3 = info.point
			widths[int(left.get_lerp_point(0.5).distance_squared_to(p) > right.get_lerp_point(0.5).distance_squared_to(p))] += width
		elif kind in ["島", "交通島", "中央帯", "median"]:
			median += width
		elif kind in ["車線", "lane"]:
			lanes += 1
	if areas.is_empty() and base.calc_width() >= 10.0:
		widths = Vector2.ONE * minf(2.5, (base.calc_width() - 6.0) * 0.5)
	if widths == Vector2.ZERO and median == 0 and lanes < 2:
		return
	lanes = maxi(lanes, 2 if median > 0 or base.calc_width() - widths.x - widths.y >= 5.5 else 1)
	configure(road, ceili(lanes * 0.5), floori(lanes * 0.5), median, widths.x, widths.y, true, false)
