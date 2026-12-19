extends SceneTree

const Converter = preload("res://addons/plateau/plateau_converter_dialog.gd")

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var dialog := Converter.create_dialog()
	root.add_child(dialog)
	dialog.find_child("SourceRadioGml", true, false).button_pressed = true
	var dropdown: OptionButton = dialog.find_child("GranularityDropdown", true, false)
	var ok: bool = dropdown.get_selected_id() == 1 and dialog.find_child("AttachButton", true, false).visible
	var paths: Array[String] = [OS.get_cmdline_user_args()[0]]
	for i in [0, 1, 2]:
		dropdown.select(i)
		ok = ok and dropdown.get_item_id(i) == i and ["Atomic", "Primary", "Area"][i] in dropdown.get_item_text(i)
		var options := PLATEAUMeshExtractOptions.new()
		options.mesh_granularity = dropdown.get_selected_id()
		options.grid_count_of_side = 1
		options.min_lod = 2
		options.max_lod = 2
		options.export_appearance = false
		var city := PLATEAUInstancedCityModel.new()
		var err := Converter._build_import(city, paths, options, true, "",
				dialog.find_child("ProgressBar", true, false), dialog.find_child("ProgressLabel", true, false), i == 2)
		ok = ok and err == OK and city.find_children("*", "MeshInstance3D", true, false).size() == [540,8,1][i]
		if i == 2:
			ok = ok and not city.find_children("*", "CollisionShape3D", true, false).is_empty()
		city.free()
	dialog.free()
	print("CHECK import_dialog ok=", ok)
	quit(0 if ok else 1)
