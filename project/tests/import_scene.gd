extends SceneTree

const Converter = preload("res://addons/plateau/plateau_converter_dialog.gd")

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var source := OS.get_cmdline_user_args()[0]
	var dialog := AcceptDialog.new()
	var tile := CheckBox.new()
	tile.name = "TileOutput"
	dialog.add_child(tile)
	var bar := ProgressBar.new()
	var label := Label.new()
	var dest := "user://scene_%d" % OS.get_process_id()
	var name := source.get_file().get_basename()
	var entry := dest.path_join(name).path_join(name + ".tscn")
	var ok := true
	for attempt in 2:
		await Converter._do_import(dialog, false, source, 0, [], 9, 0, 0, 1, 1, 2, false,
				true, false, 2048, dest, false, 50.0, 100.0, bar, label)
		ok = ok and label.text == "Import completed!"
		if not ok:
			break
		var saved := ResourceLoader.load(entry, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
		var city := saved.instantiate()
		var meshes := city.find_children("*", "MeshInstance3D", true, false)
		ok = ok and meshes.size() == 16 and city.get_geo_reference().coordinate_system == 0
		var parts := 0
		for mi in meshes:
			ok = ok and mi.mesh != null and mi.has_meta("gml_id") and mi.has_meta("attributes") and mi.has_meta("city_objects")
			parts += mi.get_meta("plateau_features", {}).size()
		ok = ok and parts == 540
		city.free()
	if ok:
		var before := FileAccess.get_sha256(entry)
		var bad := dest.path_join(source.get_file())
		var file := FileAccess.open(bad, FileAccess.WRITE)
		file.store_string("<broken>")
		file.close()
		await Converter._do_import(dialog, false, bad, 0, [], 9, 0, 0, 1, 1, 2, false,
				false, false, 2048, dest, false, 50.0, 100.0, bar, label)
		ok = label.text.begins_with("Import failed") and FileAccess.get_sha256(entry) == before
	dialog.free()
	bar.free()
	label.free()
	print("CHECK import_scene ok=", ok)
	quit(0 if ok else 1)
