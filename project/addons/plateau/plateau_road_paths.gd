@tool
extends HFlowContainer

const Profile = preload("plateau_road_profile.gd")
const Geo = preload("plateau_road_geometry.gd")


var panel
var paths := OptionButton.new()
var points := OptionButton.new()
var debug := CheckBox.new()
var remove: Button
var restore: Button
var entries := []

func setup(owner_panel) -> void:
	panel = owner_panel
	name = "Paths"
	add_child(paths)
	add_child(points)
	paths.item_selected.connect(func(_i): sync_points())
	points.item_selected.connect(func(_i): panel.plugin.update_overlays())
	panel._button(self, "Insert", "Insert", edit.bind("Insert"))
	panel._button(self, "Delete", "Delete point", edit.bind("Delete"))
	remove = panel._button(self, "Block", "Block turn", edit.bind("Block"))
	restore = panel._button(self, "Allow", "Add turn", edit.bind("Allow"))
	debug.text = "Show connections"
	add_child(debug)
	debug.toggled.connect(func(_b): panel.plugin.update_overlays())

static func center(road: PLATEAURnRoad) -> PLATEAURnWay:
	var a := road.get_merged_side_way(true)
	var b := road.get_merged_side_way(false)
	var result := PackedVector3Array()
	for t in Profile.Display._stations(a,b):
		result.append(a.get_lerp_point(t).lerp(b.get_lerp_point(t),0.5))
	return Profile.way(result)

static func curve(value: PackedVector3Array) -> Curve3D:
	var result := Curve3D.new()
	for i in value.size():
		var tangent := (value[mini(i+1,value.size()-1)] - value[maxi(i-1,0)])/6.0
		result.add_point(value[i], -tangent, tangent)
	return result

static func sample(spline: Curve3D) -> PackedVector3Array:
	var result := PackedVector3Array()
	if spline.point_count < 2:
		return result
	for i in (spline.point_count-1)*12:
		result.append(spline.samplef(i/12.0))
	result.append(spline.get_point_position(spline.point_count-1))
	return result

static func station(curb: PLATEAURnWay, point: Vector3) -> float:
	var offset := 0.0
	var result := 0.0
	var best := INF
	for i in curb.get_point_count()-1:
		var a := curb.get_point(i)
		var b := curb.get_point(i+1)
		var p := Geometry3D.get_closest_point_to_segment(point,a,b)
		var distance := p.distance_squared_to(point)
		if distance < best:
			result = offset + p.distance_to(a)
			best = distance
		offset += a.distance_to(b)
	return result / maxf(offset,0.001)

static func bend(road: PLATEAURnRoad, value: PackedVector3Array) -> bool:
	var old := center(road)
	var spline := curve(value)
	var visited := {}
	var lanes := road.get_main_lanes().duplicate()
	if road.get_median_lane():
		lanes.append(road.get_median_lane())
	var paths_to_move := []
	for part in lanes:
		paths_to_move.append([part.get_left_way(), part.get_is_reversed()])
		paths_to_move.append([part.get_right_way(), part.get_is_reversed()])
	for walk in road.get_sidewalks():
		var inside := walk.get_inside_way()
		var curb := road.get_merged_side_way(walk.get_lane_type() == PLATEAURnSideWalk.SIDEWALK_LEFT_LANE)
		var start := station(curb,inside.get_lerp_point(0))
		var end := station(curb,inside.get_lerp_point(1))
		for side in [inside, walk.get_outside_way()]:
			paths_to_move.append([side, false, start, end])
	for pair in paths_to_move:
		var side: PLATEAURnWay = pair[0]
		if visited.has(side.line_string):
			continue
		var aligned := side.reversed_way() if pair[1] else side
		var result := PackedVector3Array()
		var steps := clampi(ceili(spline.get_baked_length()/1.5), 8, 256)
		for i in steps + 1:
			var t := float(i)/steps
			var pos := lerpf(pair[2],pair[3],t) if pair.size() > 2 else t
			result.append(aligned.get_lerp_point(t) + spline.sample_baked(pos*spline.get_baked_length(), true) - old.get_lerp_point(pos))
		visited[side.line_string] = [aligned, result]
	for pair in visited.values():
		Geo._store(pair[0], pair[1])
	for walk in road.get_sidewalks():
		var inside := walk.get_inside_way()
		var outside := walk.get_outside_way()
		walk.set_start_edge_way(Profile.Ops._line(inside.get_lerp_point(0),outside.get_lerp_point(0)))
		walk.set_end_edge_way(Profile.Ops._line(inside.get_lerp_point(1),outside.get_lerp_point(1)))
	for neighbor in [road.get_prev(), road.get_next()]:
		if neighbor is PLATEAURnIntersection:
			neighbor.build_tracks()
	return Geo._valid(road)

func sync(item: PLATEAURnRoadBase) -> void:
	var index := paths.selected
	paths.clear()
	entries.clear()
	if item is PLATEAURnRoad:
		paths.add_item("Center spline")
		entries.append({"kind": "road", "way": center(item)})
	elif item is PLATEAURnIntersection:
		var edges: Array = item.get_edges()
		for i in edges.size():
			var edge: PLATEAURnIntersectionEdge = edges[i]
			if not edge.get_road():
				paths.add_item("Outline %d" % (i+1))
				entries.append({"kind": "outline", "i": i, "way": edge.border})
				continue
			var next: PLATEAURnIntersectionEdge = edges[(i+1)%edges.size()]
			if next.get_road():
				var a := edge.border.get_lerp_point(1)
				var b := next.border.get_lerp_point(0)
				if not a.is_equal_approx(b):
					paths.add_item("Corner %d" % (i+1))
					entries.append({"kind": "corner", "way": Profile.way([a,b])})
			if not (edge.get_flow_type() & PLATEAURnIntersectionEdge.FLOW_INBOUND):
				continue
			for j in edges.size():
				var other: PLATEAURnIntersectionEdge = edges[j]
				if not other.get_road() or edge.get_road() == other.get_road() or not (other.get_flow_type() & PLATEAURnIntersectionEdge.FLOW_OUTBOUND):
					continue
				var track: PLATEAURnTrack = item.find_track(edge.border, other.border)
				var value := PackedVector3Array()
				if track and track.spline:
					for k in track.spline.point_count:
						value.append(track.spline.get_point_position(k))
				else:
					value = PackedVector3Array([edge.calc_center(), other.calc_center()])
				paths.add_item("%d.%d → %d.%d%s" % [edge.get_road().id,i,other.get_road().id,j,"" if track else " blocked"])
				entries.append({"kind": "track" if track else "blocked", "i": i, "j": j, "way": Profile.way(value)})
	if entries.size():
		paths.select(clampi(index,0,entries.size()-1))
	sync_points()

func way() -> PLATEAURnWay:
	return entries[paths.selected].way if paths.selected >= 0 else null

func sync_points() -> void:
	points.clear()
	var selected := way()
	if selected:
		for i in selected.get_point_count():
			points.add_item("Point %d" % (i+1))
	remove.visible = selected != null and entries[paths.selected].kind == "track"
	restore.visible = selected != null and entries[paths.selected].kind == "blocked"
	panel._cancel_drag()

func edit(action: String) -> void:
	if not way():
		return
	var entry: Dictionary = entries[paths.selected]
	var draft: PLATEAURnModel = panel.layer.editable_copy()
	var value := Geo.points(way())
	var i := points.selected
	if action == "Insert":
		i = mini(i+1,value.size()-1)
		value.insert(i,value[i-1].lerp(value[i],0.5))
	elif action in ["Delete", "Move"]:
		if i <= 0 or i == value.size()-1:
			panel.notice("Connection points are fixed. Insert an intermediate point.", true)
			return
		if action == "Delete":
			value.remove_at(i)
		else:
			value[i] = panel.handles.preview
	if entry.kind == "road":
		if not bend(Geo.road_by_id(draft, panel.layer.selected_id),value):
			panel.notice("The curve would fold a lane.", true)
			return
	else:
		for junction in draft.get_intersections():
			if junction.id != panel.layer.selected_id:
				continue
			var edges := junction.get_edges()
			if entry.kind == "corner":
				var edge := PLATEAURnIntersectionEdge.new()
				edge.border = Profile.way(value)
				junction.add_edge(edge)
				junction.align()
			elif entry.kind == "outline":
				Geo._store(edges[entry.i].border,value)
			else:
				var a: PLATEAURnWay = edges[entry.i].border
				var b: PLATEAURnWay = edges[entry.j].border
				var track := junction.find_track(a,b)
				if action == "Block" and track:
					junction.remove_track(track)
				elif track or action == "Allow":
					if not track:
						track = PLATEAURnTrack.new()
						track.from_border = a
						track.to_border = b
						junction.add_track(track)
					track.spline = curve(value)
	panel.commit_model(action + " path", draft)
	if points.item_count:
		points.select(mini(i, points.item_count-1))

func draw(overlay: Control) -> void:
	if way():
		panel.handles.draw(overlay, panel.layer, way(), points.selected)
	if not debug.button_pressed:
		return
	for view in 4:
		var viewport := EditorInterface.get_editor_viewport_3d(view)
		if not viewport or not overlay.get_parent().is_ancestor_of(viewport):
			continue
		var camera := viewport.get_camera_3d()
		if not camera:
			return
		var item = panel.layer.items.get(panel.layer.selected_id)
		if item is PLATEAURnRoad:
			for lane in item.get_main_lanes():
				var line := PackedVector3Array()
				for i in 11:
					line.append(lane.get_left_way().get_lerp_point(i/10.0).lerp(lane.get_right_way().get_lerp_point(i/10.0),0.5))
				_draw_line(overlay,camera,line,Color.YELLOW)
			for neighbor in [item.get_prev(),item.get_next()]:
				if neighbor:
					var end := 1.0 if neighbor == item.get_next() else 0.0
					var b: Vector3 = neighbor.get_center() if neighbor is PLATEAURnIntersection else center(neighbor).get_lerp_point(0.5)
					_draw_line(overlay,camera,[center(item).get_lerp_point(end),b],Color.LIME_GREEN)
		elif item is PLATEAURnIntersection:
			for track in item.get_tracks():
				if track.spline:
					_draw_line(overlay,camera,sample(track.spline),Color.ORANGE)
		return

func _draw_line(overlay: Control, camera: Camera3D, line: PackedVector3Array, color: Color) -> void:
	var screen := PackedVector2Array()
	for point in line:
		var world: Vector3 = panel.layer.to_global(point)
		if camera.is_position_behind(world):
			return
		screen.append(camera.unproject_position(world))
	if screen.size() < 2:
		return
	overlay.draw_polyline(screen,color,2,true)
	var i := floori(screen.size()*0.5)
	var dir := screen[i].direction_to(screen[i-1])
	for sign_value in [-1,1]:
		overlay.draw_line(screen[i],screen[i]+dir.rotated(0.5*sign_value)*11,color,2,true)
