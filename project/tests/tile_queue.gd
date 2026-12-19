extends SceneTree

var events := PackedStringArray()
var manager := PLATEAUDynamicTileManager.new()

func _init() -> void:
	_run.call_deferred()

func _catalog(names: Array) -> PLATEAUDynamicTileMetaStore:
	var tiles := []
	for i in names.size():
		tiles.append({"address": names[i], "group_name": "a", "zoom_level": 9+i,
			"extent": {"x":-1,"y":-1,"z":-1,"width":2,"height":2,"depth":2}})
	return PLATEAUDynamicTileMetaStore.from_json({"tiles":tiles})

func _watch() -> Array:
	var tiles := manager.get_tiles()
	return [weakref(tiles[0]), weakref(tiles[1]), weakref(manager.get_child(0))]

func _frames() -> void:
	for i in 5:
		await process_frame

func _run() -> void:
	manager.auto_update = false
	manager.tile_base_path = "user://queue_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(manager.tile_base_path)
	root.add_child(manager)
	manager.tiles_loaded.connect(func(count): events.append("done%d" % count))
	manager.tile_loaded.connect(func(tile): events.append(tile.address))
	var packed := PackedScene.new()
	var temp := Node3D.new()
	packed.pack(temp)
	temp.free()
	for name in ["a", "b", "c"]:
		ResourceSaver.save(packed, manager.tile_base_path.path_join(name + ".scn"))
	manager.initialize(_catalog(["a","b"]))
	manager.force_load_tiles(["a", "a", "b"])
	manager.cancel_load()
	await _frames()
	var ok := events.is_empty()
	manager.tile_loaded.connect(func(_tile): manager.cancel_load(), CONNECT_ONE_SHOT)
	manager.force_load_tiles(["a","a","b"])
	await _frames()
	ok = ok and events == PackedStringArray(["a"])
	var refs := _watch()
	manager.force_load_tiles(["b"])
	manager.initialize(_catalog(["c"]))
	manager.force_load_tiles(["c","c"])
	await _frames()
	for ref in refs:
		ok = ok and ref.get_ref() == null
	ok = ok and events == PackedStringArray(["a","c","done1"]) and manager.get_child_count() == 1
	events.clear()
	manager.initialize(_catalog(["a","b","missing"]))
	manager.force_load_tiles(["a","b"])
	await _frames()
	manager.force_load_tiles([])
	await _frames()
	ok = ok and events == PackedStringArray(["a","b","done2"])
	events.clear()
	manager.initialize(_catalog(["a","missing"]))
	manager.force_load_tiles(["a","missing"])
	await _frames()
	ok = ok and events == PackedStringArray(["a"])
	manager.cleanup()
	await _frames()
	ok = ok and manager.get_child_count() == 0
	print("queue events=", events, " ok=", ok)
	for name in ["a", "b", "c"]:
		DirAccess.remove_absolute(manager.tile_base_path.path_join(name + ".scn"))
	DirAccess.remove_absolute(manager.tile_base_path)
	manager.free()
	quit(0 if ok else 1)
