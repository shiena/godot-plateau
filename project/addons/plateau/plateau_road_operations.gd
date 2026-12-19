@tool
extends RefCounted

## Split the same lane along a continuous strip. The caller owns a draft;
## do not publish a partial result if a seam cannot be matched.
static func split(start: PLATEAURnRoad, index: int, count: int) -> bool:
	var indices := {start: index}
	var queue: Array[PLATEAURnRoad] = [start]
	var lanes := start.get_main_lane_count()
	if lanes + count - 1 > 64:
		return false
	var cursor := 0
	while cursor < queue.size():
		var road := queue[cursor]
		cursor += 1
		for end in [false, true]:
			var neighbor := road.get_next() if end else road.get_prev()
			if not neighbor is PLATEAURnRoad:
				continue
			if neighbor.get_main_lane_count() != lanes:
				return false
			var at_end: bool = neighbor.get_next() == road
			if at_end == (neighbor.get_prev() == road):
				return false
			var adjacent: int = lanes - indices[road] - 1 if end == at_end else indices[road]
			if indices.has(neighbor):
				if indices[neighbor] != adjacent:
					return false
				continue
			indices[neighbor] = adjacent
			queue.append(neighbor)

	var rebuild := {}
	for road in queue:
		var all := road.get_main_lanes().duplicate()
		var lane: PLATEAURnLane = all[indices[road]]
		var parts := lane.split(count)
		if parts.size() != count:
			return false
		if lane.get_is_reversed():
			parts.reverse()
		for current in all:
			road.remove_main_lane(current)
		for current in all:
			if current == lane:
				for part in parts:
					road.add_main_lane(part)
			else:
				road.add_main_lane(current)
		for end in [false, true]:
			var junction := road.get_next() if end else road.get_prev()
			if not junction is PLATEAURnIntersection:
				continue
			var next: bool = end != lane.get_is_reversed()
			var border := lane.get_next_border() if next else lane.get_prev_border()
			var matched := false
			for edge in junction.get_borders():
				if edge.get_road() == road and border.is_same_line_reference(edge.get_border()):
					junction.remove_edge(edge)
					matched = true
			if not matched:
				return false
			for part in parts:
				var edge := PLATEAURnIntersectionEdge.new()
				edge.set_road(road)
				edge.set_border(part.get_next_border() if next else part.get_prev_border())
				junction.add_edge(edge)
			rebuild[junction] = true
	for junction in rebuild:
		junction.build_tracks()
	return true

static func _line(a: Vector3, b: Vector3) -> PLATEAURnWay:
	return PLATEAURnWay.create(PLATEAURnLineString.create(PackedVector3Array([a, b])))

static func _offset(way: PLATEAURnWay, index: int, width: float) -> Vector3:
	var a := way.get_point(maxi(0, index - 1))
	var b := way.get_point(mini(way.get_point_count() - 1, index + 1))
	return (b - a).cross(Vector3.UP).normalized() * width

static func add_walk(road: PLATEAURnRoad, left: bool, index: int, width: float) -> bool:
	var way := road.get_merged_side_way(left)
	if not way or index < 0 or index + 1 >= way.get_point_count():
		return false
	var a := way.get_point(index)
	var b := way.get_point(index + 1)
	for existing in road.get_sidewalks():
		var inside := existing.get_inside_way()
		if not inside:
			continue
		for i in inside.get_point_count() - 1:
			var p := inside.get_point(i)
			var q := inside.get_point(i + 1)
			if (p.is_equal_approx(a) and q.is_equal_approx(b)) or (p.is_equal_approx(b) and q.is_equal_approx(a)):
				return false
	var signed_width := -width if left else width
	var c := a + _offset(way, index, signed_width)
	var d := b + _offset(way, index + 1, signed_width)
	if (b - a).dot(d - c) <= 0 or a.is_equal_approx(c) or b.is_equal_approx(d):
		return false
	var walk := PLATEAURnSideWalk.new()
	walk.set_lane_type(int(PLATEAURnSideWalk.SIDEWALK_LEFT_LANE if left else PLATEAURnSideWalk.SIDEWALK_RIGHT_LANE))
	walk.set_inside_way(_line(a, b))
	walk.set_outside_way(_line(c, d))
	walk.set_start_edge_way(_line(a, c))
	walk.set_end_edge_way(_line(b, d))
	road.add_sidewalk(walk)
	return true

static func merge_walks(road: PLATEAURnRoad, index: int) -> bool:
	var walks := road.get_sidewalks()
	if index < 0 or index >= walks.size():
		return false
	for i in walks.size():
		if i != index and walks[index].try_merge_neighbor(walks[i]):
			walks.remove_at(i)
			return true
	return false
