@tool
extends EditorPlugin

## PLATEAU SDK Editor Plugin
## Provides GUI for importing CityGML data from PLATEAU into Godot.

const PLUGIN_NAME := "PLATEAU SDK"
const RoadPanel = preload("plateau_road_panel.gd")
var road_panel: RoadPanel
const CONVERTER_DIALOG_SCRIPT := preload("res://addons/plateau/plateau_converter_dialog.gd")

var adjust_dialog: AcceptDialog
var dock_panel: Control
var converter_dialog: AcceptDialog
var file_dialog: FileDialog

func _enter_tree() -> void:
	# Create the dock panel
	dock_panel = _create_dock_panel()
	add_control_to_dock(EditorPlugin.DOCK_SLOT_RIGHT_UL, dock_panel)
	road_panel = RoadPanel.new()
	road_panel.setup(self)
	set_input_event_forwarding_always_enabled()
	set_force_draw_over_forwarding_enabled()
	add_control_to_bottom_panel(road_panel, "PLATEAU Roads")
	add_tool_menu_item("PLATEAU: Edit Roads", _open_roads)

	# Create file dialog for GML selection
	file_dialog = FileDialog.new()
	file_dialog.title = "Select CityGML File"
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.filters = PackedStringArray(["*.gml ; CityGML Files"])
	file_dialog.file_selected.connect(_on_file_selected)
	add_child(file_dialog)

	# Add tool menu item
	adjust_dialog = preload("plateau_adjust_dialog.gd").new()
	adjust_dialog.setup(self)
	add_child(adjust_dialog)
	add_tool_menu_item("PLATEAU: Adjust Selection", func(): adjust_dialog.popup_centered())
	add_tool_menu_item("PLATEAU Converter...", _on_converter_menu_pressed)
	add_tool_menu_item("PLATEAU: Update Open Tile Runtime", _update_runtime)
	add_tool_menu_item("PLATEAU: Rebuild Open Tile", _rebuild_tile)
	add_tool_menu_item("PLATEAU: Project LOD2 onto Open Overview", _project_overview)

	print("[PLATEAU] Plugin enabled")

func _exit_tree() -> void:
	# Clean up
	remove_tool_menu_item("PLATEAU: Adjust Selection")
	adjust_dialog.queue_free()
	remove_tool_menu_item("PLATEAU Converter...")
	remove_tool_menu_item("PLATEAU: Edit Roads")
	remove_control_from_bottom_panel(road_panel)
	road_panel.queue_free()
	remove_tool_menu_item("PLATEAU: Update Open Tile Runtime")
	remove_tool_menu_item("PLATEAU: Rebuild Open Tile")
	remove_tool_menu_item("PLATEAU: Project LOD2 onto Open Overview")

	if dock_panel:
		remove_control_from_docks(dock_panel)
		dock_panel.queue_free()

	if file_dialog:
		file_dialog.queue_free()

	if converter_dialog:
		converter_dialog.queue_free()

	print("[PLATEAU] Plugin disabled")

func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if is_instance_valid(road_panel) and road_panel.viewport_input(camera, event):
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	return EditorPlugin.AFTER_GUI_INPUT_PASS

func _forward_3d_force_draw_over_viewport(overlay: Control) -> void:
	if is_instance_valid(road_panel):
		road_panel.draw_handles(overlay)

func _open_roads() -> void:
	make_bottom_panel_item_visible(road_panel)

func _project_overview() -> void:
	var root := EditorInterface.get_edited_scene_root()
	if not root is Node3D or not root.has_meta("plateau_portable"):
		return
	var folder := root.scene_file_path.get_base_dir()
	var catalog_path := folder.path_join("catalog.json")
	if not FileAccess.file_exists(catalog_path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(catalog_path))
	if not data is Dictionary or not data.has("tiles"):
		return
	var group := ""
	for row in data.tiles:
		if row.zoom_level == 9 and row.address == root.scene_file_path.get_file().get_basename():
			group = row.group_name
	if group.is_empty():
		push_warning("Open a level 9 overview tile first.")
		return
	var source := Node3D.new()
	for row in data.tiles:
		if row.zoom_level == 11 and row.group_name == group and "_bldg_" in row.source:
			var packed := load(folder.path_join(row.address + ".scn")) as PackedScene
			if not packed:
				source.free()
				return
			var block := packed.instantiate()
			for lod in block.get_children():
				if lod.name != "LOD2":
					lod.free()
			source.add_child(block)
	var err := await preload("plateau_tile_projection.gd").bake(self, source, root)
	source.free()
	if err == OK and is_instance_valid(root) and root == EditorInterface.get_edited_scene_root():
		EditorInterface.mark_scene_as_unsaved()
	elif err != OK:
		push_warning("No LOD2 projection applied (%s)" % error_string(err))

func _update_runtime() -> void:
	var root := EditorInterface.get_edited_scene_root() as Node3D
	if preload("plateau_tile_writer.gd").refresh_runtime(root) != OK:
		push_warning("Open a generated PLATEAU entry scene first.")
		return
	EditorInterface.mark_scene_as_unsaved()

func _rebuild_tile() -> void:
	var root := EditorInterface.get_edited_scene_root()
	if not root is Node3D or not root.scene_file_path.get_base_dir().get_file().begins_with("tiles_"):
		push_warning("Open a generated PLATEAU tile scene first.")
		return
	var path := root.scene_file_path
	var err := preload("plateau_tile_edit.gd").save(root, path)
	if err != OK:
		push_error("Failed to rebuild %s (%s)" % [path, error_string(err)])
		return
	EditorInterface.reload_scene_from_path(path)

func _create_dock_panel() -> Control:
	var panel = MarginContainer.new()
	panel.name = "PLATEAU"
	panel.custom_minimum_size = Vector2(200, 100)

	# Main container
	var vbox = VBoxContainer.new()
	panel.add_child(vbox)

	# Title
	var title_label = Label.new()
	title_label.text = "PLATEAU SDK"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var title_settings = LabelSettings.new()
	title_settings.font_size = 18
	title_label.label_settings = title_settings
	vbox.add_child(title_label)

	# Separator
	var sep1 = HSeparator.new()
	vbox.add_child(sep1)

	# Description
	var desc_label = Label.new()
	desc_label.text = "Import 3D city models from\nPLATEAU CityGML data."
	desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	vbox.add_child(desc_label)

	# Spacer
	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	vbox.add_child(spacer)

	# Import button
	var import_btn = Button.new()
	import_btn.text = "Import CityGML..."
	import_btn.pressed.connect(_on_import_pressed)
	vbox.add_child(import_btn)

	# Spacer
	var spacer2 = Control.new()
	spacer2.custom_minimum_size = Vector2(0, 10)
	vbox.add_child(spacer2)

	# Quick actions section
	var actions_label = Label.new()
	actions_label.text = "Quick Actions"
	var actions_settings = LabelSettings.new()
	actions_settings.font_size = 14
	actions_label.label_settings = actions_settings
	vbox.add_child(actions_label)

	var sep2 = HSeparator.new()
	vbox.add_child(sep2)

	# Edit GeoReference button
	var georef_btn = Button.new()
	georef_btn.text = "Edit GeoReference"
	georef_btn.pressed.connect(_on_edit_georef_pressed)
	vbox.add_child(georef_btn)

	var roads := Button.new()
	roads.text = "Edit Roads"
	roads.pressed.connect(_open_roads)
	vbox.add_child(roads)

	return panel

func _on_import_pressed() -> void:
	file_dialog.popup_centered(Vector2i(800, 600))

func _on_file_selected(path: String) -> void:
	_on_converter_menu_pressed()
	converter_dialog.find_child("SourceRadioGml", true, false).button_pressed = true
	converter_dialog.find_child("InputFileDialog", true, false).file_selected.emit(path)

func _on_edit_georef_pressed() -> void:
	var scene := EditorInterface.get_edited_scene_root()
	if not scene:
		push_warning("Open an imported city scene first.")
		return
	var selected := EditorInterface.get_selection().get_selected_nodes()
	var node: Node = selected[0] if not selected.is_empty() else scene
	while node and not node is PLATEAUInstancedCityModel:
		node = node.get_parent()
	if not node:
		push_warning("Select an imported city or one of its children.")
		return
	EditorInterface.edit_node(node)

func _on_converter_menu_pressed() -> void:
	if converter_dialog:
		converter_dialog.queue_free()
	converter_dialog = CONVERTER_DIALOG_SCRIPT.create_dialog()
	add_child(converter_dialog)
	converter_dialog.popup_centered(Vector2i(550, 700))
