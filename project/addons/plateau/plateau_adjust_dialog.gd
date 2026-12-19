@tool
extends AcceptDialog

const Adjust = preload("plateau_adjust.gd")
var plugin: EditorPlugin
var box := VBoxContainer.new()
var package := LineEdit.new()
var lod := SpinBox.new()
var mask := LineEdit.new()
var attribute := LineEdit.new()
var value := LineEdit.new()
var color := ColorPickerButton.new()
var material := EditorResourcePicker.new()
var granularity := OptionButton.new()
var surface: PLATEAUHeightMapData
var resolution := SpinBox.new()
var offset := SpinBox.new()
var status := Label.new()

func row(controls: Array) -> void:
	var line := HBoxContainer.new()
	box.add_child(line)
	for item in controls:
		if item is String:
			var label := Label.new()
			label.text = item
			line.add_child(label)
		else:
			item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(item)

func button(title_text: String, action: Callable) -> Button:
	var control := Button.new()
	control.text = title_text
	control.pressed.connect(action)
	return control

func setup(host: EditorPlugin) -> void:
	plugin = host
	title = "PLATEAU · Adjust selection"
	min_size = Vector2i(590,350)
	add_child(box)
	package.placeholder_text = "bldg, tran…"
	lod.min_value = -1
	lod.value = -1
	lod.max_value = 4
	mask.placeholder_text = "Type bit mask"
	row(["Package",package,"LOD (-1 all)",lod,mask])
	row([button("Show meshes",visibility.bind(true)),button("Hide meshes",visibility.bind(false))])
	attribute.placeholder_text = "Nested keys separated by /"
	row(["Attribute",attribute,"Equals",value])
	material.base_type = "Material"
	color.color = Color("397da6")
	row(["Material or color",material,color,button("Apply material",apply_material)])
	for title_text in ["Atomic feature","Primary feature","Area"]:
		granularity.add_item(title_text)
	row(["Granularity",granularity,button("Create regrouped copy",regroup)])
	resolution.min_value = 17
	resolution.max_value = 2049
	resolution.value = 257
	offset.min_value = -100
	offset.max_value = 100
	offset.step = 0.05
	offset.suffix = "m"
	row(["Resolution",resolution,button("Use as terrain",capture.bind(false)),button("Create terrain",capture.bind(true))])
	row(["Height offset",offset,button("Align selected meshes",align_selection)])
	row([button("Inspect tiles",inspect_tiles),button("Recolor all tiles",adjust_tiles)])
	var fbx := FileDialog.new()
	fbx.access = FileDialog.ACCESS_FILESYSTEM
	fbx.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	fbx.filters = PackedStringArray(["*.fbx ; FBX"])
	add_child(fbx)
	fbx.file_selected.connect(func(path):
		var err := preload("plateau_fbx.gd").new().save(selected(),path)
		status.text = "FBX saved" if err == OK else error_string(err))
	row([button("Export selected FBX…",func(): fbx.popup_centered_ratio(0.65))])
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.text = "Select imported meshes or their parent. Empty filters include all features."
	box.add_child(status)

func selected() -> Array[MeshInstance3D]:
	return Adjust.meshes(EditorInterface.get_selection().get_selected_nodes(),package.text.strip_edges(),int(lod.value))

func visibility(show_mesh: bool) -> void:
	var items := selected()
	var changed := []
	var bits := mask.text.to_int()
	for mi in items:
		var matches := not bits or (bits & Adjust.Portable.get_city_object_type(mi)) != 0
		for data in mi.get_meta("plateau_features",{}).values():
			matches = matches or (bits & int(data.get("city_object_type",0))) != 0
		if matches:
			changed.append(mi)
	status.text = "%d matching meshes" % changed.size()
	if changed.is_empty():
		return
	var history := plugin.get_undo_redo()
	history.create_action("PLATEAU visibility", UndoRedo.MERGE_DISABLE, changed[0])
	for mi in changed:
		history.add_do_property(mi,"visible",show_mesh)
		history.add_undo_property(mi,"visible",mi.visible)
	history.commit_action()

func chosen_material() -> Material:
	if material.edited_resource:
		return material.edited_resource
	var fallback := StandardMaterial3D.new()
	fallback.albedo_color = color.color
	return fallback

func apply_material() -> void:
	var updates := {}
	var mat := chosen_material()
	for mi in selected():
		var mesh := Adjust.material_mesh(mi,mat,mask.text.to_int(),attribute.text,value.text)
		if mesh:
			updates[mi] = mesh
	replace_meshes(updates)

func replace_meshes(updates: Dictionary) -> void:
	status.text = "%d meshes changed" % updates.size()
	if updates.is_empty():
		return
	var history := plugin.get_undo_redo()
	history.create_action("PLATEAU mesh adjustment", UndoRedo.MERGE_DISABLE, updates.keys()[0])
	for mi in updates:
		history.add_do_property(mi,"mesh",updates[mi])
		history.add_undo_property(mi,"mesh",mi.mesh)
		history.add_do_property(mi,"material_override",null)
		history.add_undo_property(mi,"material_override",mi.material_override)
		for s in mi.mesh.get_surface_count():
			if mi.get_surface_override_material(s):
				if s < updates[mi].get_surface_count():
					history.add_do_method(mi,"set_surface_override_material",s,null)
				history.add_undo_method(mi,"set_surface_override_material",s,mi.get_surface_override_material(s))
		for shape in mi.find_children("*","CollisionShape3D",true,false):
			if shape.get_parent().get_parent() == mi and shape.shape is ConcavePolygonShape3D:
				history.add_do_property(shape,"shape",updates[mi].create_trimesh_shape())
				history.add_undo_property(shape,"shape",shape.shape)
	history.commit_action()

func regroup() -> void:
	var root := EditorInterface.get_edited_scene_root() as Node3D
	var items := selected()
	if not root or items.is_empty():
		status.text = "Select imported meshes in a 3D scene."
		return
	var branch := Adjust.regroup(items,root.global_transform,granularity.selected)
	if not branch:
		status.text = "Missing feature IDs or too many materials. Select a smaller area."
		return
	publish(root,branch,items)

func publish(root: Node3D, branch: Node3D, items: Array) -> void:
	var history := plugin.get_undo_redo()
	history.create_action("PLATEAU derived model",UndoRedo.MERGE_DISABLE,root)
	history.add_do_method(root,"add_child",branch,true)
	history.add_do_reference(branch)
	history.add_do_property(branch,"owner",root)
	for child in branch.find_children("*","",true,false):
		history.add_do_property(child,"owner",root)
	history.add_undo_method(root,"remove_child",branch)
	for mi in items:
		history.add_do_property(mi,"visible",false)
		history.add_undo_property(mi,"visible",mi.visible)
	history.commit_action()
	status.text = "Created a copy and hid %d source meshes." % items.size()

func capture(create: bool) -> void:
	var items := selected()
	var root := EditorInterface.get_edited_scene_root() as Node3D
	if items.is_empty() or not root:
		status.text = "Select the relief meshes in a 3D scene."
		return
	surface = Adjust.heightmap(items,int(resolution.value))
	if not surface:
		status.text = "Could not sample terrain."
		return
	status.text = "Terrain sampled. Select target meshes, then align."
	if create:
		var mesh := surface.generate_mesh()
		if not mesh:
			status.text = "Terrain mesh generation failed."
			return
		var mi := MeshInstance3D.new()
		mi.name = "Terrain"
		mi.mesh = mesh
		mi.transform = root.global_transform.affine_inverse()
		publish(root,mi,items)

func align_selection() -> void:
	if not surface:
		status.text = "Choose terrain first."
		return
	replace_meshes(Adjust.align(selected(),surface,offset.value))

func inspect_tiles() -> void:
	var city := EditorInterface.get_edited_scene_root()
	if not city or not city.has_method("diagnostics"):
		status.text = "Open a tile entry with the current runtime."
		return
	var data: Dictionary = city.diagnostics()
	status.text = "%d/%d tiles · %d nodes · %d reading · %d waiting · %d retiring · %d failed" % [data.tiles,data.wanted,data.nodes,data.reading.size(),data.waiting.size(),data.retiring,data.failed]
	status.tooltip_text = JSON.stringify(data,"  ")

func adjust_tiles() -> void:
	var city := EditorInterface.get_edited_scene_root()
	if not city or not city.has_method("tile_path"):
		status.text = "Open a generated tile entry."
		return
	var generation := "adjusted_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var err := preload("plateau_tile_edit.gd").adjust_all(city,generation,chosen_material(),mask.text.to_int(),attribute.text,value.text,package.text,int(lod.value))
	if err != OK:
		status.text = error_string(err)
		return
	var history := plugin.get_undo_redo()
	history.create_action("PLATEAU tile materials",UndoRedo.MERGE_DISABLE,city)
	history.add_do_method(city,"clear_tiles")
	history.add_do_property(city,"directory",generation)
	history.add_undo_method(city,"clear_tiles")
	history.add_undo_property(city,"directory",city.directory)
	history.commit_action()
	status.text = "Verified %d tiles. Save the scene to keep the new generation." % city.catalog.tiles.size()
