@tool
extends Node3D

## Pass model IDs to rebuild only the selected roads and their junctions.
enum Crosswalk { ALL, EXISTING, NONE }

var pavement := StandardMaterial3D.new()
var paint := StandardMaterial3D.new()
var sidewalk := StandardMaterial3D.new()
var _instances := {}
var _crossings := {}

func _init() -> void:
	sidewalk.albedo_color = Color(0.5, 0.54, 0.57)
	pavement.albedo_color = Color(0.23,0.24,0.25)
	paint.albedo_color = Color(0.95,0.94,0.9)

func get_surface(id: int) -> MeshInstance3D:
	return _instances.get(id)

func set_crossing(road_id: int, at_end: bool, present: bool) -> void:
	var key := Vector2i(road_id, int(at_end))
	if present:
		_crossings[key] = true
	else:
		_crossings.erase(key)

func regenerate(model: PLATEAURnModel, selected := PackedInt64Array(), mode := Crosswalk.EXISTING) -> void:
	var affected := {}
	for road in model.get_roads():
		if not selected.is_empty() and not selected.has(road.id):
			continue
		affected[road.id] = true
		for neighbor in [road.get_prev(),road.get_next()]:
			if neighbor is PLATEAURnIntersection:
				affected[neighbor.id] = true
	for junction in model.get_intersections():
		if selected.is_empty() or selected.has(junction.id):
			affected[junction.id] = true
			for edge in junction.get_edges():
				var arm := edge.get_road()
				if arm:
					affected[arm.id] = true
	for road in model.get_roads():
		if affected.has(road.id):
			_update_road(road,mode)
	for junction in model.get_intersections():
		if affected.has(junction.id):
			_update_junction(junction)
	for id in _instances.keys():
		if not affected.has(id) and (selected.is_empty() or selected.has(id)):
			_instances[id].free()
			_instances.erase(id)

# Include every edited corner, even when the opposite side has fewer vertices.
static func _stations(left: PLATEAURnWay, right: PLATEAURnWay) -> Array:
	var offsets := {0.0: true, 1.0: true}
	for way: PLATEAURnWay in [left, right]:
		var length := way.calc_length()
		if length <= 0.0:
			continue
		var distance := 0.0
		for i in range(1, way.get_point_count() - 1):
			distance += way.get_point(i - 1).distance_to(way.get_point(i))
			offsets[clampf(distance / length, 0.0, 1.0)] = true
	var result := offsets.keys()
	result.sort()
	return result

func _update_road(road: PLATEAURnRoad, mode: Crosswalk) -> void:
	var roadbed := PackedVector3Array()
	var markings := PackedVector3Array()
	for lane in road.get_main_lanes():
		var left := lane.get_left_way()
		var right := lane.get_right_way()
		if not left or not right:
			continue
		var stations := _stations(left, right)
		for i in stations.size() - 1:
			var start: float = stations[i]
			var finish: float = stations[i + 1]
			var a := left.get_lerp_point(start)
			var b := right.get_lerp_point(start)
			var c := left.get_lerp_point(finish)
			var d := right.get_lerp_point(finish)
			_quad(roadbed,a,b,c,d)
			var lift := Vector3.UP*0.02
			_quad(markings,a+lift,a+(b-a).normalized()*0.1+lift,c+lift,c+(d-c).normalized()*0.1+lift)
			_quad(markings,b+lift,b+(a-b).normalized()*0.1+lift,d+lift,d+(c-d).normalized()*0.1+lift)
		for at_end in [false,true]:
			var neighbor := road.get_next() if at_end else road.get_prev()
			if not neighbor is PLATEAURnIntersection:
				continue
			if mode != Crosswalk.EXISTING:
				set_crossing(road.id,at_end,mode == Crosswalk.ALL)
			if not _crossings.has(Vector2i(road.id,int(at_end))):
				continue
			var t := 1.0 if at_end != lane.get_is_reversed() else 0.0
			var l := left.get_lerp_point(t)
			var r := right.get_lerp_point(t)
			var next_t := 0.9 if t == 1.0 else 0.1
			var forward := (left.get_lerp_point(next_t)+right.get_lerp_point(next_t)-l-r).normalized()
			var stripes := maxi(1,floori(l.distance_to(r)/0.8))
			var depth := minf(3.0,left.get_point(0).distance_to(left.get_point(left.get_point_count()-1))*0.35)
			for i in stripes:
				var p := l.lerp(r,(i+0.25)/stripes) + Vector3.UP*0.03
				var q := l.lerp(r,(i+0.75)/stripes) + Vector3.UP*0.03
				_quad(markings,p,q,p+forward*depth,q+forward*depth)
	_publish(road,roadbed,markings)

func _update_junction(junction: PLATEAURnIntersection) -> void:
	var outline := PackedVector2Array()
	var heights := {}
	for edge in junction.get_edges():
		var road := edge.get_road()
		if not road:
			var border := edge.get_border()
			if border:
				for i in border.get_point_count():
					var p := border.get_point(i)
					var key := Vector2(p.x, p.z)
					heights[key] = p.y
					outline.append(key)
			continue
		for lane in edge.get_connected_lanes():
			var t := 1.0 if (road.get_next() == junction) != lane.get_is_reversed() else 0.0
			for way in [lane.get_left_way(),lane.get_right_way()]:
				if way:
					var point: Vector3 = way.get_lerp_point(t)
					var xz := Vector2(point.x,point.z)
					heights[xz] = point.y
					outline.append(xz)
	var triangles := PackedVector3Array()
	if outline.size() >= 3:
		var hull := Geometry2D.convex_hull(outline)
		for i in range(1,hull.size()-2):
			var a := hull[0]
			var b := hull[i]
			var c := hull[i+1]
			_triangle(triangles,Vector3(a.x,heights[a],a.y),Vector3(b.x,heights[b],b.y),Vector3(c.x,heights[c],c.y))
	_publish(junction,triangles,PackedVector3Array())

static func _triangle(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	var y := (b-a).cross(c-a).y
	if is_zero_approx(y):
		return
	out.append(a)
	out.append(b if y < 0 else c)
	out.append(c if y < 0 else b)

static func _quad(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_triangle(out,a,b,c)
	_triangle(out,b,d,c)

func _publish(item: PLATEAURnRoadBase, geometry: PackedVector3Array, markings: PackedVector3Array) -> void:
	var mesh := ArrayMesh.new()
	var footpath := PackedVector3Array()
	for walk in item.get_sidewalks():
		var inside: PLATEAURnWay = walk.get_inside_way()
		var outside: PLATEAURnWay = walk.get_outside_way()
		if not inside or not outside:
			continue
		var stations := _stations(inside, outside)
		for i in stations.size() - 1:
			var a: float = stations[i]
			var b: float = stations[i + 1]
			_quad(footpath, inside.get_lerp_point(a), outside.get_lerp_point(a),
					inside.get_lerp_point(b), outside.get_lerp_point(b))
	var surfaces := [geometry, markings, footpath]
	var materials := [pavement, paint, sidewalk]
	for part in surfaces.size():
		var points: PackedVector3Array = surfaces[part]
		if points.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		var normals := PackedVector3Array()
		normals.resize(points.size())
		normals.fill(Vector3.UP)
		arrays[Mesh.ARRAY_NORMAL] = normals
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(mesh.get_surface_count()-1,materials[part])
	var mi := get_surface(item.id)
	if not mi:
		mi = MeshInstance3D.new()
		mi.name = "Road_%d" % item.id
		add_child(mi)
		_instances[item.id] = mi
	mi.mesh = mesh
	mi.set_meta("gml_id",item.gml_id)
	mi.set_meta("gml_ids",item.get_gml_ids())
	mi.set_meta("road_id",item.id)
