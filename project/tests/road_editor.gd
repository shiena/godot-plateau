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
	print("road editor ok=", ok)
	get_tree().quit(0 if ok else 1)
