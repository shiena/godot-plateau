@tool
extends RefCounted

const Paths = preload("plateau_road_paths.gd")
const Geo = preload("plateau_road_geometry.gd")
var geo := PLATEAUGeoReference.new()
var frame := Transform3D.IDENTITY
var tables := {}
var endpoints := {}
var incoming := {}
var outgoing := {}

func feature(table: String, properties: Dictionary, points: PackedVector3Array) -> void:
	var positions := []
	for point in points:
		positions.append(Array(geo.unproject_wgs84(frame * point)))
	var geometry := {"type": "Point" if points.size() == 1 else "LineString",
		"coordinates": positions[0] if points.size() == 1 else positions}
	tables[table].append({"type": "Feature", "properties": properties, "geometry": geometry})

func distance(points: PackedVector3Array) -> float:
	var length := 0.0
	for i in range(1,points.size()):
		length += (frame.basis*(points[i]-points[i-1])).length()
	return length * geo.unit_scale

func node_id(road: PLATEAURnRoad, end: bool, point: Vector3) -> int:
	var neighbor := road.get_next() if end else road.get_prev()
	if neighbor is PLATEAURnIntersection:
		return neighbor.id
	var key := Vector2i(road.id,-int(end)-1)
	if neighbor:
		key = Vector2i(mini(road.id,neighbor.id), maxi(road.id,neighbor.id))
	if not endpoints.has(key):
		var id := endpoints.size()+1
		while endpoints.has(id):
			id += 1
		endpoints[id] = true
		endpoints[key] = id
		feature("node", {"ID": "Node%d" % id}, [point])
	return endpoints[key]

func links(road: PLATEAURnRoad) -> void:
	var center := Geo.points(Paths.center(road))
	var start := node_id(road,false,center[0])
	var end := node_id(road,true,center[-1])
	for reverse in [false,true]:
		var lanes := road.get_main_lanes().filter(func(lane): return lane.get_is_reversed() == reverse or road.get_main_lane_count() == 1)
		if lanes.is_empty():
			continue
		if reverse:
			lanes.reverse()
			center.reverse()
		var number: int = tables.link.size()+1
		var up := end if reverse else start
		var down := start if reverse else end
		var suffix := "%d_%d_%d" % [number,up,down]
		var link := "Link"+suffix
		feature("link",{"ID":link,"UPNODE":"Node%d"%up,"DOWNNODE":"Node%d"%down,"LENGTH":distance(center),
			"LANENUM":lanes.size(),"RLANENUM":0,"RLANELENGTH":0,"LLANENUM":0,"LLANELENGTH":0,
			"PROHIBIT":"u_turn","TURNCONFIG":7,"TYPECONFIG":7,"GML_IDS":Array(road.get_gml_ids())},center)
		for i in lanes.size():
			var lane: PLATEAURnLane = lanes[i]
			var a := lane.get_left_way()
			var b := lane.get_right_way()
			var line := PackedVector3Array()
			for t in Paths.Profile.Display._stations(a,b):
				line.append(a.get_lerp_point(t).lerp(b.get_lerp_point(t),0.5))
			var flip: bool = reverse != lane.get_is_reversed()
			if flip:
				line.reverse()
			var record := {"id":link, "number":number, "pos":i, "road":road.id, "line":line}
			incoming[(lane.get_prev_border() if flip else lane.get_next_border()).line_string] = record
			outgoing[(lane.get_next_border() if flip else lane.get_prev_border()).line_string] = record
			feature("lane",{"ID":"Lane%s_%d"%[suffix,i],"LINKID":link,"LANEPOS":i,"LENGTH":distance(line),
				"WIDTH":distance([a.get_lerp_point(0.5),b.get_lerp_point(0.5)])},line)

func tracks(junction: PLATEAURnIntersection) -> void:
	var orders := {}
	for track in junction.get_tracks():
		var a: Dictionary = incoming.get(track.from_border.line_string,{})
		var b: Dictionary = outgoing.get(track.to_border.line_string,{})
		if a.is_empty() or b.is_empty() or not track.spline:
			continue
		var key := "%d_%d_%d" % [junction.id,a.number,b.number]
		var order: int = orders.get(key,0)
		orders[key] = order+1
		var line := Paths.sample(track.spline)
		if line.size() < 2:
			line = PackedVector3Array([a.line[-1], b.line[0]])
		feature("track",{"ID":"Track%s_%d"%[key,order],"ORDER":order,"UPLINKID":a.id,"UPLANEPOS":a.pos,
			"UPDISTANCE":0,"DOWNLINKID":b.id,"DOWNLANEPOS":b.pos,"DOWNDISTANCE":0,
			"LENGTH":distance(line),"TURNCONFIG":7,"TYPECONFIG":7},line)

func save(layer, folder: String) -> Error:
	if layer.zone_id < 1 or layer.zone_id > 19 or layer.unit_scale <= 0:
		return ERR_INVALID_PARAMETER
	geo.zone_id = layer.zone_id
	geo.reference_point = layer.reference_point
	geo.unit_scale = layer.unit_scale
	geo.coordinate_system = layer.coordinate_system
	frame = layer.source_transform.affine_inverse() * layer.transform
	endpoints.clear()
	incoming.clear()
	outgoing.clear()
	tables = {"node":[], "link":[], "lane":[], "track":[]}
	for junction in layer.model.get_intersections():
		endpoints[junction.id] = true
		feature("node",{"ID":"Node%d"%junction.id},[junction.get_center()])
	for road in layer.model.get_roads():
		links(road)
	for junction in layer.model.get_intersections():
		tracks(junction)
	for key in tables:
		var file := FileAccess.open(folder.path_join("roadnetwork_%s.geojson"%key),FileAccess.WRITE)
		if not file:
			return FileAccess.get_open_error()
		file.store_string(JSON.stringify({"type":"FeatureCollection","features":tables[key]},"",false,true))
		file.flush()
		if file.get_error() != OK:
			return file.get_error()
	return OK
