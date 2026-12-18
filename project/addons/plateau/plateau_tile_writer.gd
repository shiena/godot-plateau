@tool
extends RefCounted

const Partition = preload("plateau_partition.gd")
const Runtime = preload("plateau_tile_runtime.gd")
const Portable = preload("plateau_portable.gd")

signal progress(completed: int, total: int, source: String)

var tile_budget := 2000
var collision := false
var local_origin := true
var cancelled := false
var _catalog: Dictionary
var _folder: String
var _geo: PLATEAUGeoReference

## Write a new generation, then publish its entry only after checking every tile.
func convert(paths: PackedStringArray, entry: String, options: PLATEAUMeshExtractOptions) -> Error:
	if paths.is_empty() or entry.get_extension() != "tscn" or tile_budget < 1 or tile_budget > 60000:
		return ERR_INVALID_PARAMETER
	var generation := "tiles_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	_folder = entry.get_base_dir().path_join(generation)
	if DirAccess.dir_exists_absolute(_folder):
		return ERR_ALREADY_EXISTS
	var err := DirAccess.make_dir_recursive_absolute(_folder)
	if err != OK:
		return err
	_geo = PLATEAUGeoReference.new()
	_geo.zone_id = options.coordinate_zone_id
	_geo.coordinate_system = options.coordinate_system
	_geo.unit_scale = options.unit_scale
	_catalog = {"version": 1, "tiles": [], "zone_id": _geo.zone_id, "unit_scale": _geo.unit_scale,
		"coordinate_system": _geo.coordinate_system}
	paths = paths.duplicate()
	paths.sort()
	for i in paths.size():
		progress.emit(i, paths.size(), paths[i])
		if cancelled:
			return ERR_SKIP
		err = _convert_file(paths[i], i, options)
		if err != OK:
			return err
	if _catalog.tiles.is_empty():
		return ERR_FILE_MISSING_DEPENDENCIES
	var json := FileAccess.open(_folder.path_join("catalog.json"), FileAccess.WRITE)
	if not json:
		return FileAccess.get_open_error()
	if not json.store_string(JSON.stringify(_catalog, "\t", true, true)):
		return ERR_FILE_CANT_WRITE
	json.close()
	if cancelled:
		return ERR_SKIP
	var root := Node3D.new()
	root.name = entry.get_file().get_basename().validate_node_name()
	var script := GDScript.new()
	script.source_code = (Runtime as GDScript).source_code
	err = script.reload()
	if err == OK:
		root.set_script(script)
		root.set("directory", generation)
		root.set("catalog", _catalog)
		root.set_meta("plateau_portable", true)
		root.set_meta("plateau_reference_point", _geo.reference_point)
		root.set_meta("plateau_zone_id", _geo.zone_id)
		var pending := _folder.path_join("entry.tscn")
		err = Portable.save_scene(root, pending)
		if err == OK and _check_entry(pending):
			err = DirAccess.rename_absolute(pending, entry)
		elif err == OK:
			err = ERR_FILE_CORRUPT
	root.free()
	return err

func _check_entry(path: String) -> bool:
	var packed := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not packed:
		return false
	var root := packed.instantiate()
	var valid: bool = root.get_child_count() == 0 and root.get("catalog") != null and root.catalog.tiles.size() == _catalog.tiles.size()
	root.free()
	return valid

func _convert_file(path: String, file_index: int, options: PLATEAUMeshExtractOptions) -> Error:
	var model := PLATEAUCityModel.new()
	model.log_level = PLATEAUCityModel.LOG_LEVEL_NONE
	if not model.load(ProjectSettings.globalize_path(path)):
		return ERR_FILE_CANT_READ
	if file_index == 0:
		if local_origin:
			options.reference_point = _geo.project(model.get_center_point(_geo.zone_id))
		_geo.reference_point = options.reference_point
		var p := _geo.reference_point
		_catalog.reference_point = {"x": p.x, "y": p.y, "z": p.z}
	var rows := model.index_meshes(options)
	if rows.is_empty():
		return OK
	var chunks := Partition.partition(rows, tile_budget)
	if chunks.is_empty():
		return ERR_OUT_OF_MEMORY
	for i in chunks.size():
		if cancelled:
			return ERR_SKIP
		var address := "g%d_z11_%d" % [file_index, i]
		var err := _save_batch(model, chunks[i], path.get_file(), options, address, file_index, 11)
		if err != OK:
			return err
	model.clear_mesh_index()
	return OK

func _save_batch(model: PLATEAUCityModel, chunk: Dictionary, source: String, options: PLATEAUMeshExtractOptions,
		address: String, group: int, zoom: int) -> Error:
	var data := model.convert_mesh_batch(chunk.indices)
	if data.is_empty():
		return ERR_CANT_CREATE
	var importer := PLATEAUImporter.new()
	importer.generate_collision = collision
	importer.show_only_max_lod = not options.highest_lod_only
	var root := importer.import_to_portable_scene(data, address, _geo, options, source)
	importer.free()
	if not root:
		return ERR_CANT_CREATE
	var path := _folder.path_join(address + ".scn")
	var expected := _signature(root)
	var err := Portable.save_scene(root, path)
	root.free()
	data.clear()
	if err != OK:
		return err
	var saved := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not saved:
		return ERR_FILE_CORRUPT
	var restored := saved.instantiate()
	var matches := _signature(restored) == expected
	restored.free()
	if not matches:
		return ERR_FILE_CORRUPT
	var box: AABB = chunk.bounds
	_catalog.tiles.append({"address": address, "group_name": "g%d" % group, "source": source,
		"zoom_level": zoom, "lod": options.max_lod, "nodes": expected.size(),
		"extent": {"x": box.position.x, "y": box.position.y, "z": box.position.z,
		"width": box.size.x, "height": box.size.y, "depth": box.size.z}})
	return OK

static func _signature(root: Node) -> Array:
	var result := []
	for node in Portable._walk(root):
		result.append([node.name, node.get_child_count(), node.get_meta("gml_id", ""), node.get_class()])
	return result
