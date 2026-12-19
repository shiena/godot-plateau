@tool
extends EditorPlugin

## Enabled only in a disposable editor project by run_godot_tests.py.
const Roads = preload("res://tests/roads.gd")
const RoadPanel = preload("res://addons/plateau/plateau_road_panel.gd")

func _enter_tree() -> void:
	_run.call_deferred()

func _run() -> void:
	for i in 300:
		await get_tree().process_frame
		if EditorInterface.get_edited_scene_root():
			break
	var root := EditorInterface.get_edited_scene_root() as Node3D
	var panel := get_tree().get_first_node_in_group("plateau_road_editor") as RoadPanel
	if not root or not panel:
		push_error("Road panel or test scene missing")
		get_tree().quit(1)
		return
	panel.plugin._open_roads()
	await get_tree().process_frame
	var ok := panel.is_visible_in_tree() and not panel.layer
	panel.create_layer(root, Roads.sample(3))
	await get_tree().process_frame
	var target := panel.layer
	ok = ok and target.owner == root and panel.results.item_count == 4
	panel.search.text = "west"
	panel.search.text_changed.emit("west")
	ok = ok and panel.results.item_count == 1
	panel.results.item_selected.emit(0)
	ok = ok and panel.ids.text == "west" and target.get_surface(target.selected_id).material_overlay != null
	panel.search.clear()
	var manager := get_undo_redo()
	var history := manager.get_history_undo_redo(manager.get_object_history_id(root))
	ok = ok and history.undo() and not target.is_inside_tree()
	ok = ok and history.redo() and target.owner == root
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(target)
	await get_tree().process_frame
	ok = ok and panel.layer == target and panel.results.item_count == 4
	var viewport := SubViewport.new()
	viewport.size = Vector2i(600, 400)
	add_child(viewport)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	target.transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(3, 4, -8))
	camera.position = target.to_global(Vector3(5, 20, 0))
	camera.rotation.x = -PI * 0.5
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(300, 200)
	var handled := panel.plugin._forward_3d_gui_input(camera, click)
	ok = ok and handled == EditorPlugin.AFTER_GUI_INPUT_STOP and panel.ids.text == "east"
	click.alt_pressed = true
	ok = ok and panel.plugin._forward_3d_gui_input(camera, click) == EditorPlugin.AFTER_GUI_INPUT_PASS
	click.alt_pressed = false
	panel.picking.button_pressed = false
	ok = ok and panel.plugin._forward_3d_gui_input(camera, click) == EditorPlugin.AFTER_GUI_INPUT_PASS
	panel.picking.button_pressed = true
	ok = ok and target.pick(target.to_global(Vector3(0, 10, 0.2)), Vector3.DOWN) == target.model.get_intersections()[0].id
	panel.choose(target.model.get_roads()[1].id)
	var original := target.network_data
	panel.width.value = 5.0
	panel.find_child("SetWidth", true, false).pressed.emit()
	ok = ok and is_equal_approx(panel._road().get_main_lanes()[0].calc_width(), 5.0)
	ok = ok and history.undo() and target.network_data == original
	ok = ok and history.redo() and history.undo()
	panel.vertices.select(0)
	panel.find_child("InsertPoint", true, false).pressed.emit()
	ok = ok and panel._way().get_point_count() == 3 and panel.vertices.selected == 1
	var point := panel._way().get_point(1)
	click.position = camera.unproject_position(target.to_global(point))
	var motion := InputEventMouseMotion.new()
	motion.position = camera.unproject_position(target.to_global(point + Vector3.FORWARD))
	panel.plugin._forward_3d_gui_input(camera, click)
	panel.plugin._forward_3d_gui_input(camera, motion)
	ok = ok and panel.handles.index == 1 and panel._way().get_point(1) == point
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	panel.plugin._forward_3d_gui_input(camera, cancel)
	ok = ok and panel.handles.index == -1 and panel._way().get_point(1) == point
	panel.plugin._forward_3d_gui_input(camera, click)
	panel.plugin._forward_3d_gui_input(camera, motion)
	click.pressed = false
	click.position = motion.position
	panel.plugin._forward_3d_gui_input(camera, click)
	ok = ok and panel._way().get_point(1).distance_to(point + Vector3.FORWARD) < 0.001
	ok = ok and history.undo() and panel._way().get_point(1) == point and history.redo()
	panel.remove_point.pressed.emit()
	ok = ok and panel._way().get_point_count() == 2
	panel.vertices.select(0)
	panel.find_child("InsertPoint", true, false).pressed.emit()
	var moved := panel._way().get_point(1) + Vector3(2, 0, -1)
	panel.handles.index = 1
	panel.handles.preview = moved
	panel._edit_shape("Move point")
	var displayed := false
	for vertex in target.get_surface(target.selected_id).mesh.get_faces():
		if vertex.is_equal_approx(moved):
			displayed = true
	ok = ok and displayed
	var before := target.network_data
	panel.handles.index = 1
	panel.handles.preview = panel._way().get_point(0)
	panel._edit_shape("Move point")
	ok = ok and target.network_data == before
	viewport.free()
	panel.choose(target.model.get_intersections()[0].id)
	panel._paint("all")
	ok = ok and target.crossings.size() == 3 and history.undo() and target.crossings.is_empty()
	panel.signal_tools.change("reset")
	ok = ok and panel.signal_tools.step.item_count == 6
	panel.signal_tools.duration.value = 42
	panel.signal_tools.change("update")
	ok = ok and panel.signal_tools.program.steps[0].seconds == 42
	ok = ok and history.undo() and history.undo() and target.signal_plans.is_empty()
	var fork := target.network_data
	var tool_paths = panel.path_tools
	for i in tool_paths.entries.size():
		if tool_paths.entries[i].kind == "track":
			tool_paths.paths.select(i)
			tool_paths.sync_points()
			tool_paths.edit("Block")
			ok = ok and target.model.get_intersections()[0].get_tracks().size() == 5
			tool_paths.edit("Allow")
			ok = ok and target.model.get_intersections()[0].get_tracks().size() == 6
			ok = ok and history.undo() and history.undo() and target.network_data == fork
			break
	panel.convert.pressed.emit()
	ok = ok and target.network_data == fork and "Cannot convert" in panel.status.text
	panel.choose(target.model.get_roads()[0].id)
	panel.find_child("SplitLane", true, false).pressed.emit()
	ok = ok and panel._road().get_main_lane_count() == 2
	ok = ok and target.model.get_intersections()[0].get_borders().size() == 4
	ok = ok and history.undo() and target.network_data == fork

	var strips: Array[PLATEAUMeshData] = []
	for i in 3:
		strips.append(Roads.strip("road%d" % i, Vector3.RIGHT * 10 * i, Vector3.RIGHT * 10 * (i + 1)))
	panel.create_layer(root, PLATEAURnModel.create_from_mesh_data(strips))
	await get_tree().process_frame
	var chain := panel.layer
	panel.choose(chain.model.get_roads()[1].id)
	var mid := chain.selected_id
	panel.convert.pressed.emit()
	ok = ok and chain.items[mid] is PLATEAURnIntersection and chain.model.get_road_count() == 2
	panel.convert.pressed.emit()
	ok = ok and chain.items[mid] is PLATEAURnRoad and chain.model.get_road_count() == 3
	panel.find_child("SplitLane", true, false).pressed.emit()
	for piece in chain.model.get_roads():
		ok = ok and piece.get_main_lane_count() == 2
	ok = ok and history.undo()
	panel.target_width.value = 2.0
	panel.find_child("SplitWidth", true, false).pressed.emit()
	ok = ok and panel._road().get_right_lane_count() == 1
	panel.find_child("MergeRoads", true, false).pressed.emit()
	ok = ok and chain.model.get_road_count() == 1
	panel.choose(chain.model.get_roads()[0].id)
	ok = ok and "road1" in panel.ids.text and panel.walk_segment.item_count == 3
	var flipped := chain.editable_copy()
	var lane := flipped.get_roads()[0].get_main_lanes()[0]
	lane.set_prev_border(lane.get_prev_border().reversed_way())
	chain.network_data = var_to_bytes(flipped.serialize())
	panel.find_child("Align", true, false).pressed.emit()
	lane = panel._road().get_main_lanes()[0]
	ok = ok and lane.get_prev_border().get_point(0) == lane.get_left_way().get_point(0)
	panel.tabs.current_tab = 1
	var add_walk := panel.find_child("AddWalk", true, false)
	add_walk.pressed.emit()
	panel.walk_segment.select(1)
	add_walk.pressed.emit()
	ok = ok and panel.walks.item_count == 2
	panel.merge_walk.pressed.emit()
	ok = ok and panel.walks.item_count == 1 and chain.get_surface(chain.selected_id).mesh.get_surface_count() == 3
	ok = ok and history.undo() and panel.walks.item_count == 2 and history.redo()
	panel.tabs.current_tab = 0
	panel.vertices.select(0)
	panel.find_child("InsertPoint", true, false).pressed.emit()
	panel.handles.index = 1
	panel.handles.preview = panel._way().get_point(1) + Vector3.FORWARD * 0.25
	panel._edit_shape("Move point")
	var joined := panel._road().get_sidewalks()[0]
	ok = ok and joined.get_inside_way().get_point(1) == panel._way().get_point(1)
	ok = ok and is_equal_approx(joined.get_inside_way().get_point(1).distance_to(joined.get_outside_way().get_point(1)), 1.5)
	panel.remove_point.pressed.emit()
	ok = ok and panel._road().get_sidewalks()[0].get_inside_way().get_point_count() == 3
	var graph := chain.network_data
	# Saving via EditorInterface generates a viewport thumbnail which requires a renderer.
	if DisplayServer.get_name() == "headless":
		var packed := PackedScene.new()
		ok = ok and packed.pack(root) == OK and ResourceSaver.save(packed, root.scene_file_path) == OK
	else:
		ok = ok and EditorInterface.save_scene() == OK
	var scene := ResourceLoader.load(root.scene_file_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	ok = ok and scene.get_state().get_node_count() == 3
	var reopened := scene.instantiate()
	add_child(reopened)
	var copy = reopened.get_child(1)
	ok = ok and copy.network_data == graph and copy.model.get_roads()[0].get_gml_ids().size() == 3
	ok = ok and copy.model.get_roads()[0].get_sidewalks().size() == 1
	reopened.free()
	var paths := PackedStringArray()
	var folder := OS.get_cmdline_user_args()[0]
	for file in DirAccess.get_files_at(folder):
		paths.append(folder.path_join(file))
	panel.files.files_selected.emit(paths)
	await get_tree().process_frame
	ok = ok and panel.layer != chain and panel.layer.items.size() == 760
	ok = ok and history.undo() and root.get_child_count() == 2
	# Exercise the selection dialog in the editor's actual scene history.
	var mi := MeshInstance3D.new()
	mi.mesh = Roads.strip("tran", Vector3.ZERO, Vector3.RIGHT*8).mesh
	mi.set_meta("gml_id","sample")
	mi.set_meta("attributes",{"kind":"street"})
	root.add_child(mi)
	mi.owner = root
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(mi)
	await get_tree().process_frame
	var adjust = panel.plugin.adjust_dialog
	var original_mesh := mi.mesh
	adjust.attribute.text = "kind"
	adjust.value.text = "street"
	adjust.apply_material()
	ok = ok and mi.mesh != original_mesh and history.undo() and mi.mesh == original_mesh
	adjust.visibility(false)
	ok = ok and not mi.visible and history.undo() and mi.visible
	adjust.regroup()
	ok = ok and not mi.visible and root.get_child(-1).owner == root
	ok = ok and history.undo() and mi.visible and history.redo() and history.undo()
	adjust.resolution.value = 33
	adjust.capture(true)
	ok = ok and adjust.surface != null and root.get_child(-1).name == "Terrain"
	ok = ok and history.undo() and mi.visible
	selection.clear()
	print("road editor ok=", ok)
	get_tree().quit(0 if ok else 1)
