@tool
extends VBoxContainer

const Layer = preload("plateau_road_layer.gd")
const Source = preload("plateau_road_source.gd")
const Geometry = preload("plateau_road_geometry.gd")
const Operations = preload("plateau_road_operations.gd")

const Profile = preload("plateau_road_profile.gd")
var extension := preload("plateau_road_extend.gd").new()
var signal_tools := preload("plateau_signals.gd").new()
var path_tools := preload("plateau_road_paths.gd").new()
var start_crossing := CheckBox.new()
var end_crossing := CheckBox.new()
var section := HFlowContainer.new()
var shared_lane := CheckBox.new()
var section_values := []
var plugin: EditorPlugin
var layer: Layer
var zone := SpinBox.new()
var files := FileDialog.new()
var search := LineEdit.new()
var picking := CheckButton.new()
var results := ItemList.new()
var summary := Label.new()
var details := Label.new()
var ids := LineEdit.new()
var status := Label.new()
var inspector := VBoxContainer.new()
var handles := preload("plateau_road_handles.gd").new()
var shape_tools := VBoxContainer.new()
var lanes := OptionButton.new()
var sides := OptionButton.new()
var vertices := OptionButton.new()
var width := SpinBox.new()
var remove_point: Button
var tabs := TabContainer.new()
var count := SpinBox.new()
var target_width := SpinBox.new()
var walk_side := OptionButton.new()
var walk_segment := OptionButton.new()
var walk_width := SpinBox.new()
var walks := OptionButton.new()
var convert: Button
var merge_walk: Button

func setup(editor: EditorPlugin) -> void:
	plugin = editor
	name = "PlateauRoadEditor"
	add_to_group("plateau_road_editor")
	var toolbar := HBoxContainer.new()
	add_child(toolbar)
	_button(toolbar, "FromSelection", "From selection", _from_selection).tooltip_text = "Create a layer from selected LOD1–3 road meshes"
	_button(toolbar, "FromFiles", "Open CityGML…", _choose_files)
	_label(toolbar, "Zone")
	zone.min_value = 1
	zone.max_value = 19
	zone.value = 9
	zone.tooltip_text = "Japan Plane Rectangular CS zone for new files"
	toolbar.add_child(zone)
	toolbar.add_child(VSeparator.new())
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	toolbar.add_child(summary)
	picking.text = "Edit in 3D"
	picking.button_pressed = true
	picking.tooltip_text = "Click the road surface to select it. Turn off to use normal scene selection."
	toolbar.add_child(picking)

	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.custom_minimum_size.y = 176 * EditorInterface.get_editor_scale()
	add_child(body)
	var browser := VBoxContainer.new()
	browser.custom_minimum_size.x = 240 * EditorInterface.get_editor_scale()
	body.add_child(browser)
	search.placeholder_text = "Search by ID or GML ID"
	search.clear_button_enabled = true
	search.text_changed.connect(_refresh_list)
	browser.add_child(search)
	results.size_flags_vertical = Control.SIZE_EXPAND_FILL
	results.item_selected.connect(func(index): choose(results.get_item_metadata(index)))
	browser.add_child(results)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inspector)
	details.add_theme_font_size_override("font_size", roundi(15 * EditorInterface.get_editor_scale()))
	var selection_row := HBoxContainer.new()
	inspector.add_child(selection_row)
	selection_row.add_child(details)
	convert = _button(selection_row, "Convert", "To junction", _operate.bind("Convert"))
	ids.editable = false
	ids.placeholder_text = "No source ID"
	ids.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selection_row.add_child(ids)
	_setup_shape_tools()
	_setup_operations()
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(status)
	files.title = "Open LOD1–3 road files"
	files.access = FileDialog.ACCESS_FILESYSTEM
	files.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	files.filters = PackedStringArray(["*.gml ; CityGML"])
	files.files_selected.connect(_from_files)
	add_child(files)
	EditorInterface.get_selection().selection_changed.connect(_sync_selection)
	plugin.scene_changed.connect(_scene_changed)
	visibility_changed.connect(_visibility_changed)
	_sync_selection()

func _button(parent: Control, key: String, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = key
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _label(parent: Control, title: String) -> Label:
	var label := Label.new()
	label.text = title
	parent.add_child(label)
	return label

func _scene_changed(_scene: Node) -> void:
	_sync_selection()

func _sync_selection() -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var target: Layer
	if selected.size() == 1 and selected[0] is Layer:
		target = selected[0]
		if target.get_parent() != EditorInterface.get_edited_scene_root():
			target = null
	if is_instance_valid(layer) and layer != target:
		layer.select_item(0)
		layer.network_changed.disconnect(_refresh)
		layer.tree_exiting.disconnect(_detach)
	if target != layer:
		layer = target
		if layer:
			layer.network_changed.connect(_refresh)
			layer.tree_exiting.connect(_detach)
		search.clear()
	_refresh()

func _detach() -> void:
	if is_instance_valid(layer):
		layer.network_changed.disconnect(_refresh)
		layer.tree_exiting.disconnect(_detach)
		layer.select_item(0)
	layer = null
	_refresh()

func _visibility_changed() -> void:
	_cancel_drag()
	if layer:
		if is_visible_in_tree():
			_refresh()
		else:
			layer.select_item(0)

func _exit_tree() -> void:
	if is_instance_valid(layer):
		layer.select_item(0)

func _refresh() -> void:
	search.editable = layer != null
	picking.disabled = layer == null
	if not layer or not layer.model:
		summary.text = "No active road layer"
		notice("Select an existing road layer or create one in a 3D scene.")
	else:
		summary.text = "%s   ·   Roads %d   ·   Junctions %d" % [layer.name, layer.model.get_road_count(), layer.model.get_intersection_count()]
		notice("Select a road or junction. Save the scene to keep your edits.")
	summary.tooltip_text = summary.text
	_refresh_list(search.text)
	choose(layer.selected_id if layer else 0)

func _refresh_list(query: String) -> void:
	results.clear()
	if not layer:
		return
	var term := query.strip_edges()
	for id in layer.items:
		var item: PLATEAURnRoadBase = layer.items[id]
		var sources := ", ".join(item.get_gml_ids())
		var title := "%s %d  %s" % ["Road" if item.is_road() else "Junction", id, sources]
		if not term.is_empty() and not title.containsn(term):
			continue
		var index := results.add_item(title)
		results.set_item_metadata(index, id)
		results.set_item_tooltip(index, title)
		if layer.selected_id == id:
			results.select(index)

func choose(id: int) -> void:
	extension.cancel()
	_cancel_drag()
	if layer:
		layer.select_item(id)
	var item: PLATEAURnRoadBase = layer.items.get(id) if layer else null
	var road := item as PLATEAURnRoad
	convert.visible = item != null
	convert.text = "To junction" if road else "To road"
	tabs.visible = layer != null
	var was_disabled := tabs.is_tab_disabled(0)
	tabs.set_tab_disabled(0, road == null)
	tabs.set_tab_disabled(1, road == null)
	if not road:
		if tabs.get_current_tab_control() not in [signal_tools,path_tools]:
			tabs.current_tab = 2
	elif was_disabled:
		tabs.current_tab = 0
	_refresh_walks()
	_select_road(item as PLATEAURnRoad)
	_sync_section(road)
	path_tools.sync(item)
	signal_tools.sync(item)
	start_crossing.button_pressed = road != null and layer.crossings.has(Vector2i(id,0))
	end_crossing.button_pressed = road != null and layer.crossings.has(Vector2i(id,1))
	ids.visible = item != null
	ids.text = ", ".join(item.get_gml_ids()) if item else ""
	ids.tooltip_text = ids.text
	results.deselect_all()
	if not item:
		details.text = "Select a road or junction"
		return
	for i in results.item_count:
		if results.get_item_metadata(i) == id:
			results.select(i)
			results.ensure_current_is_visible()
			break
	if item is PLATEAURnRoad:
		notice("Drag a boundary point in the 3D view. Press Esc to cancel.")
		details.text = "Road %d   ·   Lanes %d   ·   Walks %d" % [id, item.get_main_lane_count(), item.get_sidewalks().size()]
	else:
		notice("Junctions with branches cannot be converted to a road.")
		details.text = "Junction %d   ·   Tracks %d" % [id, item.get_tracks().size()]

func notice(message: String, warning := false) -> void:
	status.text = message
	status.tooltip_text = message
	status.modulate = Color(1.0, 0.75, 0.38) if warning else Color.WHITE

func _root() -> Node3D:
	var root := EditorInterface.get_edited_scene_root() as Node3D
	if not root or root is Layer:
		notice("Open a scene with a Node3D root first.", true)
		return null
	return root

func _choose_files() -> void:
	if _root():
		files.popup_centered_ratio(0.65)

func _from_files(paths: PackedStringArray) -> void:
	var root := _root()
	if root:
		var geo := {}
		create_layer(root, Source.from_files(paths, int(zone.value), geo), geo)

func _from_selection() -> void:
	var root := _root()
	if root:
		var geo := {}
		create_layer(root, Source.from_selection(EditorInterface.get_selection().get_selected_nodes(), root, geo), geo)

func create_layer(root: Node3D, network: PLATEAURnModel, geo := {}) -> void:
	if not network or not network.get_road_count():
		notice("No LOD1–3 roads found. Select an imported road subtree or open a tran GML file.", true)
		return
	var target := Layer.new()
	target.name = "RoadNetwork"
	target.zone_id = geo.get("zone", 0)
	target.reference_point = geo.get("origin", Vector3.ZERO)
	target.unit_scale = geo.get("scale", 1.0)
	target.coordinate_system = geo.get("system", 3)
	target.source_transform = geo.get("transform", Transform3D.IDENTITY)
	target.network_data = var_to_bytes(network.serialize())
	var history := plugin.get_undo_redo()
	history.create_action("Create PLATEAU road layer", UndoRedo.MERGE_DISABLE, root)
	history.add_do_method(root, "add_child", target, true)
	history.add_do_property(target, "owner", root)
	history.add_do_reference(target)
	history.add_undo_method(root, "remove_child", target)
	history.commit_action()
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(target)
	_sync_selection()

func viewport_input(camera: Camera3D, event: InputEvent) -> bool:
	if not is_visible_in_tree() or not picking.button_pressed or not layer or not layer.is_visible_in_tree():
		return false
	if layer.get_parent() != EditorInterface.get_edited_scene_root():
		return false
	if extension.draft and event is InputEventKey and event.keycode == KEY_ESCAPE:
		extension.cancel()
		return true
	if handles.index >= 0:
		if event is InputEventMouseMotion:
			handles.move(camera, event.position, layer)
			plugin.update_overlays()
			return true
		if (event is InputEventKey and event.keycode == KEY_ESCAPE) or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT):
			_cancel_drag()
			return true
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			if tabs.get_current_tab_control() == path_tools:
				path_tools.edit("Move")
			else:
				_edit_shape("Move point")
			_cancel_drag()
			return true
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return false
	if event.alt_pressed or event.ctrl_pressed or event.meta_pressed or event.shift_pressed:
		return false
	if event.pressed:
		if tabs.get_current_tab_control() == path_tools and path_tools.way() and handles.begin(camera, event.position, layer, path_tools.way()):
			path_tools.points.select(handles.index)
			return true
		var way := _way()
		if tabs.current_tab == 0 and way and handles.begin(camera, event.position, layer, way):
			vertices.select(handles.index)
			_sync_vertex()
			return true
		var id := layer.pick(camera.project_ray_origin(event.position), camera.project_ray_normal(event.position))
		if id and not search.text.is_empty():
			search.clear()
			_refresh_list("")
		choose(id)
		if not id:
			notice("Click a road surface or use the list.")
	return true

func _setup_shape_tools() -> void:
	handles.radius *= EditorInterface.get_editor_scale()
	picking.toggled.connect(func(_on): _cancel_drag())
	tabs.use_hidden_tabs_for_min_size = false
	inspector.add_child(tabs)
	shape_tools.name = "Lane"
	tabs.add_child(shape_tools)
	tabs.tab_changed.connect(func(_i): _cancel_drag())
	var tools := HFlowContainer.new()
	tools.name = "Tools"
	shape_tools.add_child(tools)
	var config := HBoxContainer.new()
	tools.add_child(config)
	config.add_child(lanes)
	lanes.item_selected.connect(func(_i): _sync_way())
	sides.add_item("Left edge")
	sides.add_item("Right edge")
	sides.item_selected.connect(func(_i): _sync_way())
	config.add_child(sides)
	width.min_value = 0.1
	width.max_value = 1000
	width.step = 0.05
	width.suffix = "m"
	width.tooltip_text = "Move the selected boundary to this lane width"
	config.add_child(width)
	_button(config, "SetWidth", "Set width", _edit_shape.bind("Set width"))
	var points := HBoxContainer.new()
	tools.add_child(points)
	points.add_child(VSeparator.new())
	points.add_child(vertices)
	vertices.item_selected.connect(func(_i): _sync_vertex())
	_button(points, "InsertPoint", "Insert midpoint", _edit_shape.bind("Insert midpoint"))
	remove_point = _button(points, "RemovePoint", "Remove point", _edit_shape.bind("Remove point"))

func _road() -> PLATEAURnRoad:
	return layer.items.get(layer.selected_id) as PLATEAURnRoad if layer else null

func _way() -> PLATEAURnWay:
	var road := _road()
	if not road or lanes.selected < 0 or lanes.selected >= road.get_main_lane_count():
		return null
	return Geometry.side(road.get_main_lanes()[lanes.selected], sides.selected == 1)

func _select_road(road: PLATEAURnRoad) -> void:
	var index := lanes.selected
	lanes.clear()
	if not road or road.get_main_lane_count() == 0:
		return
	for i in road.get_main_lane_count():
		lanes.add_item("Lane %d" % (i + 1))
	lanes.select(clampi(index, 0, lanes.item_count - 1))
	_sync_way()

func _sync_way() -> void:
	_cancel_drag()
	var way := _way()
	if not way:
		return
	width.value = _road().get_main_lanes()[lanes.selected].calc_width()
	var index := vertices.selected
	vertices.clear()
	for i in way.get_point_count():
		vertices.add_item("Point %d" % (i + 1))
	vertices.select(clampi(index, 0, vertices.item_count - 1))
	_sync_vertex()

func _sync_vertex() -> void:
	remove_point.disabled = vertices.selected <= 0 or vertices.selected == vertices.item_count - 1
	plugin.update_overlays()

func _cancel_drag() -> void:
	handles.index = -1
	plugin.update_overlays()

func draw_handles(overlay: Control) -> void:
	if not is_visible_in_tree() or not picking.button_pressed or not layer or not layer.is_visible_in_tree():
		return
	var way := _way()
	if way and tabs.current_tab == 0:
		handles.draw(overlay, layer, way, vertices.selected)
	elif tabs.get_current_tab_control() == path_tools:
		path_tools.draw(overlay)

func _edit_shape(action: String) -> void:
	if not _way():
		return
	var model := layer.editable_copy()
	var road := Geometry.road_by_id(model, layer.selected_id)
	var lane := road.get_main_lanes()[lanes.selected]
	var right := sides.selected == 1
	var way := Geometry.side(lane, right)
	var value := Geometry.points(way)
	var i := vertices.selected
	var valid := false
	if action == "Set width":
		valid = Geometry.resize_lane(road, lane, right, width.value)
	else:
		match action:
			"Insert midpoint":
				i = mini(i + 1, value.size() - 1)
				value.insert(i, value[i - 1].lerp(value[i], 0.5))
			"Remove point":
				if i <= 0 or i >= value.size() - 1:
					return
				value.remove_at(i)
			"Move point":
				if handles.index != i or value[i].is_equal_approx(handles.preview):
					return
				value[i] = handles.preview
		valid = Geometry.replace_side(road, way, value)
	if not valid:
		notice("Edit rejected. Check for folds, overlapping points or a sidewalk endpoint.", true)
		return
	if commit_model(action, model):
		vertices.select(mini(i, vertices.item_count - 1))
		_sync_vertex()

func commit_model(action: String, model: PLATEAURnModel) -> bool:
	var pair := layer.history_pair(model.serialize())
	if pair.is_empty():
		notice("No changes to apply.", true)
		return false
	var history := plugin.get_undo_redo()
	history.create_action("PLATEAU: " + action, UndoRedo.MERGE_DISABLE, layer)
	history.add_do_method(layer, "apply_history", pair[0])
	history.add_undo_method(layer, "apply_history", pair[1])
	history.commit_action()
	notice(action + " applied. Undo with the editor’s Undo command.")
	return true

func _measure(parent: Control, field: SpinBox, initial: float) -> void:
	field.min_value = 0.1
	field.max_value = 100
	field.step = 0.1
	field.value = initial
	field.suffix = "m"
	parent.add_child(field)

func _setup_operations() -> void:
	var split := HBoxContainer.new()
	shape_tools.get_node("Tools").add_child(split)
	split.add_child(VSeparator.new())
	count.min_value = 2
	count.max_value = 64
	count.value = 2
	split.add_child(count)
	_button(split, "SplitLane", "Split lane", _operate.bind("Split lane")).tooltip_text = "Continue the split to the next junction in both directions"
	_button(split, "Align", "Align borders", _operate.bind("Align borders"))

	var sidewalk := VBoxContainer.new()
	sidewalk.name = "Sidewalks"
	tabs.add_child(sidewalk)
	var strip := HFlowContainer.new()
	sidewalk.add_child(strip)
	walk_side.add_item("Road left")
	walk_side.add_item("Road right")
	walk_side.item_selected.connect(func(_i): _refresh_walks())
	strip.add_child(walk_side)
	strip.add_child(walk_segment)
	_measure(strip, walk_width, 1.5)
	_button(strip, "AddWalk", "Add segment", _operate.bind("Add sidewalk"))
	var merge := HBoxContainer.new()
	strip.add_child(merge)
	merge.add_child(VSeparator.new())
	merge.add_child(walks)
	merge_walk = _button(merge, "MergeWalk", "Join neighbor", _operate.bind("Join sidewalks"))

	var network := VBoxContainer.new()
	network.name = "Whole layer"
	tabs.add_child(network)
	_label(network, "Applies to every compatible road in this layer.")
	var batch := HFlowContainer.new()
	network.add_child(batch)
	_measure(batch, target_width, 3.0)
	_button(batch, "SplitWidth", "Split by width", _operate.bind("Split by width"))
	_button(batch, "MergeRoads", "Merge roads", _operate.bind("Merge roads"))
	var output := FileDialog.new()
	output.access = FileDialog.ACCESS_FILESYSTEM
	output.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	output.title = "Replace roadnetwork GeoJSON files in directory"
	output.dir_selected.connect(_export_network)
	add_child(output)
	_button(batch,"GeoJSON","GeoJSON…",func(): output.popup_centered_ratio(0.65))
	section.name = "Section"
	tabs.add_child(section)
	for title in ["Forward", "Reverse", "Median", "Left walk", "Right walk"]:
		var field := SpinBox.new()
		field.prefix = title
		field.min_value = 0
		field.max_value = 64
		if section_values.size() >= 2:
			field.step = 0.1
			field.suffix = "m"
			field.tooltip_text = "Set width to zero to remove"
		section_values.append(field)
		section.add_child(field)
	shared_lane.text = "Two-way single lane"
	section.add_child(shared_lane)
	_button(section, "ApplySection", "Replace section", _operate.bind("Replace section"))
	path_tools.setup(self)
	tabs.add_child(path_tools)
	extension.setup(self)
	tabs.add_child(extension)
	var markings := HFlowContainer.new()
	markings.name = "Paint"
	tabs.add_child(markings)
	signal_tools.setup(self)
	tabs.add_child(signal_tools)
	start_crossing.text = "Start"
	end_crossing.text = "End"
	markings.add_child(start_crossing)
	markings.add_child(end_crossing)
	_button(markings, "ApplyCrossings", "Apply crossings", _paint.bind("selected"))
	_button(markings, "LargeOnly", "Large roads only", _paint.bind("large"))
	_button(markings, "AllCrossings", "All roads", _paint.bind("all"))
	_button(markings, "ClearCrossings", "Clear all", _paint.bind("none"))

func _paint(mode: String) -> void:
	if mode == "selected" and not _road():
		return
	var plan := layer.crossing_plan(layer.selected_id if mode == "selected" else 0,
		start_crossing.button_pressed if mode == "selected" else mode == "all",
		end_crossing.button_pressed if mode == "selected" else mode == "all", mode == "large")
	if plan == layer.crossings:
		return
	var history := plugin.get_undo_redo()
	history.create_action("PLATEAU crossings", UndoRedo.MERGE_DISABLE, layer)
	history.add_do_property(layer, "crossings", plan)
	history.add_undo_property(layer, "crossings", layer.crossings)
	history.commit_action()


func _sync_section(road: PLATEAURnRoad) -> void:
	tabs.set_tab_disabled(section.get_index(), road == null)
	if not road:
		return
	shared_lane.button_pressed = road.get_main_lane_count() == 1 and not (road.get_main_lanes()[0].get_attributes() & PLATEAURnLane.LANE_ATTR_ONE_WAY)
	var values := [0, 0, 0.0, 0.0, 0.0]
	for lane in road.get_main_lanes():
		values[int(lane.get_is_reversed())] += 1
	if road.get_median_lane():
		values[2] = road.get_median_lane().calc_width()
	for walk in road.get_sidewalks():
		values[3 if walk.get_lane_type() == PLATEAURnSideWalk.SIDEWALK_LEFT_LANE else 4] = walk.get_start_edge_way().calc_length()
	for i in values.size():
		section_values[i].value = values[i]


func _refresh_walks() -> void:
	var index := walk_segment.selected
	walk_segment.clear()
	walks.clear()
	var road := _road()
	if not road:
		return
	var way := road.get_merged_side_way(walk_side.selected == 0)
	if way:
		for i in way.get_point_count() - 1:
			walk_segment.add_item("Segment %d" % (i + 1))
		walk_segment.select(clampi(index, 0, walk_segment.item_count - 1))
	var list := road.get_sidewalks()
	for i in list.size():
		var side := "Left" if list[i].get_lane_type() == PLATEAURnSideWalk.SIDEWALK_LEFT_LANE else "Right"
		walks.add_item("%s · %d" % [side, i + 1])
	merge_walk.disabled = list.size() < 2
	walks.visible = not list.is_empty()

func _operate(action: String) -> void:
	if not layer:
		return
	var model := layer.editable_copy()
	var road := Geometry.road_by_id(model, layer.selected_id)
	if not road and action not in ["Convert", "Split by width", "Merge roads"]:
		return
	var message := ""
	var changed := 0
	match action:
		"Replace section":
			var values := section_values.map(func(field): return field.value)
			if not Profile.configure(road, int(values[0]), int(values[1]), values[2], values[3], values[4], false, not shared_lane.button_pressed) or not Geometry._valid(road):
				message = "Check widths and lane counts. A median requires both directions."
		"Split by width":
			changed = model.split_lanes_by_width(target_width.value)
			if not changed:
				message = "No continuous roads are wide enough for this split."
		"Merge roads":
			changed = model.merge_road_groups()
			if not changed:
				message = "No consecutive roads with compatible endpoints and lanes."
		"Convert":
			var result: PLATEAURnRoadBase
			if road:
				result = model.convert_road_to_intersection(road)
				action = "Convert road to junction"
			else:
				for junction in model.get_intersections():
					if junction.id == layer.selected_id:
						result = model.convert_intersection_to_road(junction)
				action = "Convert junction to road"
			if not result:
				message = "Cannot convert these connections. Check for branches, adjacent junctions or lane mismatches."
		"Align borders":
			road.align_lane_borders()
		"Split lane":
			if not Operations.split(road, lanes.selected, int(count.value)):
				message = "The selected lane cannot be split across this road group."
		"Add sidewalk":
			if not Operations.add_walk(road, walk_side.selected == 0, walk_segment.selected, walk_width.value):
				message = "The segment is occupied or the sidewalk is too wide."
		"Join sidewalks":
			if not Operations.merge_walks(road, walks.selected):
				message = "No adjacent sidewalk with matching endpoints."
	if not message.is_empty():
		notice(message, true)
	elif commit_model(action, model) and changed:
		notice("%s · %d roads %s" % [action, changed, "split" if action == "Split by width" else "absorbed"])

func _export_network(folder: String) -> void:
	if layer:
		var result := preload("plateau_road_export.gd").new().save(layer,folder)
		notice("Exported to " + folder if result == OK else "Check layer projection and output folder. " + error_string(result),result != OK)
