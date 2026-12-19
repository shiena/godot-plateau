## Pass a GML directory, an optional destination and an optional tile budget.
extends SceneTree

const Writer = preload("res://addons/plateau/plateau_tile_writer.gd")
const Portable = preload("res://addons/plateau/plateau_portable.gd")

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var paths := PackedStringArray()
	for name in DirAccess.get_files_at(args[0]):
		if name.get_extension() == "gml":
			paths.append(args[0].path_join(name))
	var options := PLATEAUMeshExtractOptions.new()
	options.min_lod = 1
	options.max_lod = 1
	options.highest_lod_only = true
	options.export_appearance = false
	var writer := Writer.new()
	writer.levels = args.size() > 3 and args[3] == "levels"
	writer.progress.connect(func(i, n, p): print("converting ", i+1,"/",n," ",p.get_file()))
	var entry: String = args[1] if args.size() > 1 else "res://out/city.tscn"
	writer.tile_budget = int(args[2]) if args.size() > 2 else 2000
	var err := await writer.convert(paths, entry, options, self)
	if err != OK:
		print(error_string(err))
		quit(1)
		return
	var saved := ResourceLoader.load(entry, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var city := saved.instantiate()
	var ok: bool = city.get_child_count() == 0
	var sources := {}
	var features := {}
	var by_level := {9: {}, 10: {}, 11: {}}
	var catalog: Dictionary = city.catalog
	var json_path := entry.get_base_dir().path_join(city.directory).path_join("catalog.json")
	var store := PLATEAUDynamicTileMetaStore.from_json(JSON.parse_string(FileAccess.get_file_as_string(json_path)))
	ok = ok and store.get_tile_count() == catalog.tiles.size()
	for tile in catalog.tiles:
		var file := FileAccess.open(city.tile_path(tile), FileAccess.READ)
		if not file or file.get_buffer(4).get_string_from_ascii() != "RSCC":
			ok = false
			continue
		file.close()
		var block: Node3D = city.instantiate_tile(tile)
		if not block:
			ok = false
			continue
		ok = ok and block.get_meta("plateau_reference_point") == city.get_meta("plateau_reference_point")
		for mi in block.find_children("*","MeshInstance3D",true,false):
			var ids: Dictionary = mi.get_meta("city_objects", {})
			for key in ids:
				if key.y == -1:
					by_level[int(tile.zoom_level)][ids[key]] = true
			if writer.levels and tile.zoom_level != 11:
				continue
			var id := Portable.get_gml_id_from_face(mi,0,true)
			if id.is_empty() or features.has(id):
				ok = false
			features[id] = true
		sources[tile.source] = true
		block.free()
	ok = ok and sources.size() == paths.size() and not features.is_empty()
	if writer.levels:
		print("unique primary IDs by level=", [by_level[9].size(), by_level[10].size(), by_level[11].size()])
		ok = ok and by_level[9] == by_level[11] and by_level[10] == by_level[11]
	var before := FileAccess.get_sha256(entry)
	writer.cancelled = true
	ok = ok and (await writer.convert(paths, entry, options)) == ERR_SKIP and FileAccess.get_sha256(entry) == before
	print("entry=", entry, " sources=", sources.size(), " tiles=", catalog.tiles.size(),
		" features=", features.size(), " peak=", OS.get_static_memory_peak_usage(), " ok=", ok)
	city.free()
	quit(0 if ok else 1)
