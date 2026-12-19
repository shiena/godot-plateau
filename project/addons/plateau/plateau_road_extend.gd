@tool
extends HFlowContainer

const Profile = preload("plateau_road_profile.gd")
const Geo = preload("plateau_road_geometry.gd")
var panel
var endpoint := OptionButton.new()
var kind := OptionButton.new()
var angle := SpinBox.new()
var distance := SpinBox.new()
var preview: Node3D
var draft: PLATEAURnModel
var created := 0

func setup(host) -> void:
	panel = host
	name = "Extend"
	endpoint.add_item("End")
	endpoint.add_item("Start")
	for title in ["Road", "T junction", "Crossroads"]:
		kind.add_item(title)
	for menu in [endpoint, kind]:
		add_child(menu)
		menu.item_selected.connect(func(_i): cancel())
	angle.min_value = -75
	angle.max_value = 75
	angle.suffix = "°"
	distance.min_value = 2
	distance.max_value = 500
	distance.value = 20
	distance.suffix = "m"
	for field in [angle, distance]:
		add_child(field)
		field.value_changed.connect(func(_x): cancel())
	panel._button(self, "Preview", "Preview", show_preview)
	panel._button(self, "Confirm", "Create", confirm)
	panel._button(self, "Cancel", "Cancel", cancel)
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			cancel())

static func attach(junction: PLATEAURnIntersection, road: PLATEAURnRoad, end: bool) -> void:
	if end:
		road.set_next(junction)
	else:
		road.set_prev(junction)
	for part in road.get_main_lanes():
		var edge := PLATEAURnIntersectionEdge.new()
		edge.set_road(road)
		edge.border = part.get_next_border() if end != part.get_is_reversed() else part.get_prev_border()
		junction.add_edge(edge)

static func extend(model: PLATEAURnModel, road: PLATEAURnRoad, end: bool, shape: int, turn: float, length: float) -> int:
	if not road or (road.get_next() if end else road.get_prev()):
		return 0
	var t := 1.0 if end else 0.0
	var a := road.get_merged_side_way(end).get_lerp_point(t)
	var b := road.get_merged_side_way(not end).get_lerp_point(t)
	var half := (b-a)*0.5
	var origin := a+half
	var heading := Vector3.UP.cross(half).normalized()
	var radius := half.length()*1.5
	if radius < 0.1:
		return 0
	var junction: PLATEAURnIntersection
	var angles := [0.0]
	if shape:
		junction = PLATEAURnIntersection.new()
		model.add_intersection(junction)
		attach(junction,road,end)
		angles = [-PI/2, PI/2] if shape == 1 else [-PI/2, 0.0, PI/2]
	var first := 0
	for offset in angles:
		var direction := heading.rotated(Vector3.UP, turn+offset)
		var across := half.rotated(Vector3.UP, turn+offset)
		var start := origin + (heading + direction)*radius if junction else origin
		var dest := start + direction*length
		var base := across if junction else half
		var arm := PLATEAURnRoad.new()
		arm.add_main_lane(Profile.lane(Profile.way([start-base,dest-across]),Profile.way([start+base,dest+across])))
		if not Geo._valid(arm):
			return 0
		model.add_road(arm)
		if not first:
			first = arm.id
		if junction:
			attach(junction,arm,false)
		else:
			if end:
				road.set_next(arm)
			else:
				road.set_prev(arm)
			arm.set_prev(road)
	if junction:
		junction.build_tracks()
	return first

func cancel() -> void:
	if is_instance_valid(preview):
		preview.free()
	preview = null
	draft = null
	created = 0

func show_preview() -> void:
	cancel()
	if not panel._road():
		panel.notice("Select a road first.", true)
		return
	draft = panel.layer.editable_copy()
	created = extend(draft,Geo.road_by_id(draft,panel.layer.selected_id),endpoint.selected == 0,kind.selected,deg_to_rad(angle.value),distance.value)
	if not created:
		panel.notice("Choose an open end or a smaller angle.", true)
		cancel()
		return
	var display := Profile.Display.new()
	display.pavement.albedo_color = Color("198f93")
	panel.layer.add_child(display)
	display.regenerate(draft,PackedInt64Array([created]))
	preview = display

func confirm() -> void:
	if not draft:
		show_preview()
		return
	var id := created
	var model := draft
	cancel()
	if panel.commit_model("Extend road",model):
		panel.choose(id)
