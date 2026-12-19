@tool
extends RefCounted

const Partition = preload("plateau_partition.gd")
const Runtime = preload("plateau_tile_runtime.gd")
const Portable = preload("plateau_portable.gd")

signal progress(completed: int, total: int, source: String)

var package_options := {}
var defaults := []

static func apply_options(options: PLATEAUMeshExtractOptions, path: String, rules: Dictionary, fallback: Array) -> void:
	var key := path.get_file().get_slice("_",1)
	var values: Array = rules.get(key,fallback)
	options.min_lod = values[0]
	options.max_lod = values[1]
	options.export_appearance = values[2]

var tile_budget := 2000
var collision := false
var compress_opaque := false
var levels := false
var near_distance := 500.0
var middle_distance := 1500.0
var local_origin := true
var cancelled := false
var _catalog: Dictionary
var _folder: String
var _geo: PLATEAUGeoReference
var _groups := {}

## Write a new generation, then publish its entry only after checking every tile.
func convert(paths: PackedStringArray, entry: String, options: PLATEAUMeshExtractOptions,
		tree: SceneTree = null) -> Error:
	if paths.is_empty() or entry.get_extension() != "tscn" or tile_budget < 1 or tile_budget > 60000:
		return ERR_INVALID_PARAMETER
	_groups.clear()
	if cancelled:
		return ERR_SKIP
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
	_catalog = {"version": 1, "levels": levels, "tiles": [], "zone_id": _geo.zone_id, "unit_scale": _geo.unit_scale,
		"coordinate_system": _geo.coordinate_system}
	paths = paths.duplicate()
	paths.sort()
	for i in paths.size():
		if cancelled:
			return ERR_SKIP
		progress.emit(i, paths.size(), paths[i])
		if tree:
			await tree.process_frame
		if cancelled:
			return ERR_SKIP
		err = _convert_file(paths[i], i, options)
		if err != OK:
			return err
	if _catalog.tiles.is_empty():
		return ERR_FILE_MISSING_DEPENDENCIES
	if levels:
		err = _combine_overviews()
		if err != OK:
			return err
	err = save_catalog(_catalog, _folder)
	if err != OK:
		return err
	if cancelled:
		return ERR_SKIP
	var root := Node3D.new()
	root.name = entry.get_file().get_basename().validate_node_name()
	var script := GDScript.new()
	script.source_code = (Runtime as GDScript).source_code
	err = script.reload()
	if err == OK:
		root.set_script(script)
		root.set("near_distance", near_distance)
		root.set("middle_distance", middle_distance)
		root.set("directory", generation)
		root.set("catalog", _catalog)
		root.set_meta("plateau_portable", true)
		root.set_meta("plateau_reference_point", _geo.reference_point)
		root.set_meta("plateau_zone_id", _geo.zone_id)
		var pending := _folder.path_join("entry.tscn")
		err = Portable.save_scene(root, pending)
		if err == OK and _check_entry(pending, _catalog):
			err = DirAccess.rename_absolute(pending, entry)
		elif err == OK:
			err = ERR_FILE_CORRUPT
	root.free()
	return err

## Plan the first reads once at conversion time. Leave the detail slots intact.
static func save_catalog(catalog: Dictionary, folder: String) -> Error:
	var tiles: Array = catalog.tiles
	var slots := []
	var order := []
	for i in tiles.size():
		if int(tiles[i].zoom_level) != 9:
			continue
		var file := FileAccess.open(folder.path_join(str(tiles[i].address) + ".scn"), FileAccess.READ)
		if not file:
			return FileAccess.get_open_error()
		slots.append(i)
		order.append([file.get_length(), tiles[i]])
		file.close()
	if order.size() > 1:
		# Start one small tile for first paint, then keep long reads off the tail.
		order.sort_custom(func(a, b): return a[0] > b[0])
		order.push_front(order.pop_back())
		for i in slots.size():
			tiles[slots[i]] = order[i][1]
	var file := FileAccess.open(folder.path_join("catalog.json"), FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	if not file.store_string(JSON.stringify(catalog, "\t", true, true)):
		return ERR_FILE_CANT_WRITE
	file.close()
	return OK

## Update only the embedded player. The editor decides when to save the entry.
static func refresh_runtime(root: Node3D) -> Error:
	if not root or not root.get_meta("plateau_portable", false) or not root.has_method("clear_tiles"):
		return ERR_INVALID_PARAMETER
	var catalog = root.get("catalog")
	if not catalog is Dictionary or catalog.get("version", 0) != 1 or not catalog.has("tiles"):
		return ERR_INVALID_DATA
	var settings := {}
	for key in ["catalog", "directory", "max_tiles", "max_nodes", "auto_update", "preview_in_editor",
			"near_distance", "middle_distance", "high_resolution_groups"]:
		settings[key] = root.get(key)
	var script := GDScript.new()
	script.source_code = (Runtime as GDScript).source_code
	var err := script.reload()
	if err != OK:
		return err
	root.call("clear_tiles")
	if root.has_method("finish_reads"):
		root.call("finish_reads")
		settings.threaded_loading = root.get("threaded_loading")
		settings.parallel_reads = root.get("parallel_reads")
		if "overview_reads" in root:
			settings.overview_reads = root.get("overview_reads")
		if "parallel_disposals" in root:
			settings.parallel_disposals = root.get("parallel_disposals")
		if "max_parallel_jobs" in root:
			settings.max_parallel_jobs = root.get("max_parallel_jobs")
		if root.get("unload_budget") != null:
			settings.unload_budget = root.get("unload_budget")
	if DisplayServer.get_name() == "headless":
		settings.threaded_loading = false
	root.set_script(script)
	for key in settings:
		root.set(key, settings[key])
	root.set_process(true)
	return OK

static func _check_entry(path: String, catalog: Dictionary) -> bool:
	var packed := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not packed:
		return false
	var root := packed.instantiate()
	if not root:
		return false
	var valid: bool = root.get_child_count() == 0 and root.get("catalog") != null and root.catalog.tiles.size() == catalog.tiles.size()
	root.free()
	return valid

func _convert_file(path: String, file_index: int, options: PLATEAUMeshExtractOptions) -> Error:
	if file_index == 0:
		defaults = [options.min_lod,options.max_lod,options.export_appearance]
	apply_options(options,path,package_options,defaults)
	var model := PLATEAUCityModel.new()
	model.log_level = PLATEAUCityModel.LOG_LEVEL_NONE
	if not model.load(ProjectSettings.globalize_path(path)):
		return ERR_FILE_CANT_READ
	if file_index == 0:
		if local_origin:
			options.reference_point = model.get_projected_center(_geo.zone_id, _geo.coordinate_system, _geo.unit_scale)
		_geo.reference_point = options.reference_point
		var p := _geo.reference_point
		_catalog.reference_point = {"x": p.x, "y": p.y, "z": p.z}
	var source := path.get_file()
	var code := source.get_slice("_", 0)
	var group := "g%d" % file_index
	if levels and code.length() == 8 and code.is_valid_int():
		var key := code.left(6) + str(code[6].to_int() >> 1) + str(code[7].to_int() >> 1) + source.substr(8)
		if not _groups.has(key):
			_groups[key] = group
		group = _groups[key]
	var rows := _index(model, options, levels or options.highest_lod_only)
	if rows.is_empty():
		return OK if model.has_mesh_index() else ERR_CANT_CREATE
	var err := _write_level(model, rows, options, source, group, file_index, 11 if levels else 10)
	if err != OK or not levels:
		return err
	for zoom in [10, 9]:
		var level := PLATEAUMeshExtractOptions.new()
		level.coordinate_zone_id = options.coordinate_zone_id
		level.reference_point = options.reference_point
		level.coordinate_system = options.coordinate_system
		level.unit_scale = options.unit_scale
		level.mesh_granularity = 2
		level.grid_count_of_side = 1
		level.highest_lod_only = true
		level.min_lod = options.min_lod
		level.max_lod = options.max_lod
		level.export_appearance = zoom == 10 and options.export_appearance
		if zoom == 9 and options.min_lod <= 1 and options.max_lod > 1:
			# Only prefer LOD1 when every feature has an LOD1 representation.
			var ids := {}
			for item in rows:
				if item.has("primary_ids"):
					for id in item.primary_ids:
						ids[id] = true
				else:
					ids[item.id] = true
			var low := PLATEAUMeshExtractOptions.new()
			low.min_lod = 1
			low.max_lod = 1
			low.export_appearance = false
			low.coordinate_zone_id = level.coordinate_zone_id
			var low_ids := {}
			for item in model.index_meshes(low):
				low_ids[item.id] = true
			if not ids.is_empty() and ids == low_ids:
				level.min_lod = 1
				level.max_lod = 1
		var merged := _index(model, level, true)
		if merged.is_empty():
			return ERR_CANT_CREATE
		err = _write_level(model, merged, level, source, group, file_index, zoom)
		if err != OK:
			return err
	return OK

## libplateau's area filter compares against LODs outside the requested range.
## Area group IDs already separate objects by their highest source LOD.
static func _index(model: PLATEAUCityModel, options: PLATEAUMeshExtractOptions, highest: bool) -> Array:
	var saved := options.highest_lod_only
	options.highest_lod_only = false
	var rows := model.index_meshes(options)
	options.highest_lod_only = saved
	if not highest or options.min_lod == options.max_lod:
		return rows
	var by_id := {}
	for row in rows:
		if not by_id.has(row.id) or row.lod > by_id[row.id].lod:
			by_id[row.id] = row
	return by_id.values()

func _write_level(model: PLATEAUCityModel, rows: Array, options: PLATEAUMeshExtractOptions,
		source: String, group: String, index: int, zoom: int) -> Error:
	var chunks := []
	if zoom == 11:
		var area: AABB = rows[0].bounds
		for row in rows:
			area = area.merge(row.bounds)
		var parts := [[],[],[],[]]
		var assigned := {}
		for row in rows:
			if not assigned.has(row.id):
				var p: Vector3 = row.bounds.get_center() - area.get_center()
				assigned[row.id] = int(p.x >= 0) + 2 * int(p.z >= 0)
			parts[assigned[row.id]].append(row)
		for part in parts:
			if part.is_empty():
				continue
			var split := Partition.partition(part, tile_budget)
			if split.is_empty():
				return ERR_OUT_OF_MEMORY
			chunks.append_array(split)
	else:
		chunks = Partition.partition(rows, tile_budget)
	if chunks.is_empty():
		return ERR_OUT_OF_MEMORY
	for i in chunks.size():
		if cancelled:
			return ERR_SKIP
		var address := "g%d_z%d_%d" % [index, zoom, i]
		var err := _save_batch(model, chunks[i], source, options, address, group, zoom)
		if err != OK:
			return err
	model.clear_mesh_index()
	return OK

func _combine_overviews() -> Error:
	var batches := {}
	for tile in _catalog.tiles:
		if tile.zoom_level == 9:
			if not batches.has(tile.group_name):
				batches[tile.group_name] = []
			batches[tile.group_name].append(tile)
	for key in batches:
		var batch: Array = batches[key]
		if batch.size() < 2 or batch.size() > 4:
			continue
		var root := Node3D.new()
		root.name = key + "_overview"
		root.set_meta("plateau_portable", true)
		root.set_meta("plateau_reference_point", _geo.reference_point)
		var box: AABB = Runtime.bounds(batch[0])
		for tile in batch:
			var scene := ResourceLoader.load(_folder.path_join(tile.address + ".scn"), "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
			if not scene:
				root.free()
				return ERR_FILE_CORRUPT
			var child := scene.instantiate()
			child.scene_file_path = ""
			root.add_child(child)
			box = box.merge(Runtime.bounds(tile))
		var combined: Dictionary = batch[0].duplicate(true)
		combined.address = str(root.name)
		combined.extent = _extent(box)
		combined.nodes = _signature(root).size()
		var err := _save_verified(root, _folder.path_join(combined.address + ".scn"))
		if err != OK:
			return err
		for tile in batch:
			_catalog.tiles.erase(tile)
			DirAccess.remove_absolute(_folder.path_join(tile.address + ".scn"))
		_catalog.tiles.append(combined)
	return OK

static func _extent(box: AABB) -> Dictionary:
	return {"x": box.position.x, "y": box.position.y, "z": box.position.z,
		"width": box.size.x, "height": box.size.y, "depth": box.size.z}

func _save_batch(model: PLATEAUCityModel, chunk: Dictionary, source: String, options: PLATEAUMeshExtractOptions,
		address: String, group: String, zoom: int) -> Error:
	var data := model.convert_mesh_batch(chunk.indices)
	if data.is_empty():
		return ERR_CANT_CREATE
	var importer := PLATEAUImporter.new()
	importer.generate_collision = collision
	importer.show_only_max_lod = not (levels or options.highest_lod_only)
	var root := importer.import_to_portable_scene(data, address, _geo, options, source)
	importer.free()
	if not root:
		return ERR_CANT_CREATE
	var path := _folder.path_join(address + ".scn")
	if zoom == 10 and levels and options.export_appearance:
		_reduce_images(root, 4)
	if compress_opaque and OS.has_feature("s3tc"):
		_compress_opaque(root)
	var cost := _signature(root).size()
	data.clear()
	var err := _save_verified(root, path)
	if err != OK:
		return err
	_catalog.tiles.append({"address": address, "group_name": group, "source": source,
		"zoom_level": zoom, "lod": options.max_lod, "nodes": cost, "extent": _extent(chunk.bounds)})
	return OK

## Opt in only for desktop targets that support S3TC. Preserve transparent textures exactly.
static func _compress_opaque(root: Node) -> void:
	var replacements := {}
	var visited := {}
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(s)
			if not mat is StandardMaterial3D or not mat.albedo_texture or visited.has(mat):
				continue
			visited[mat] = true
			var tex: Texture2D = mat.albedo_texture
			if not replacements.has(tex):
				replacements[tex] = compress_texture(tex)
			mat.albedo_texture = replacements[tex]

static func compress_texture(tex: Texture2D) -> Texture2D:
	var image := tex.get_image()
	if not image or image.is_compressed() or image.detect_alpha() != Image.ALPHA_NONE:
		return tex
	if image.get_width() % 4 != 0 or image.get_height() % 4 != 0:
		return tex
	image.convert(Image.FORMAT_RGB8)
	if image.compress(Image.COMPRESS_S3TC) != OK:
		return tex
	return ImageTexture.create_from_image(image)

static func _reduce_images(root: Node, divisor: int) -> void:
	var seen := {}
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(s)
			if mat is StandardMaterial3D and mat.albedo_texture and not seen.has(mat):
				seen[mat] = true
				var image: Image = mat.albedo_texture.get_image()
				if image:
					image.resize(maxi(1, image.get_width()/divisor), maxi(1, image.get_height()/divisor))
					image.generate_mipmaps()
					mat.albedo_texture = ImageTexture.create_from_image(image)

static func _save_verified(root: Node, path: String) -> Error:
	var expected := _signature(root, true)
	# Compressed binary scenes avoid the cost of many small reads for nested attributes.
	var err := Portable.save_scene(root, path, ResourceSaver.FLAG_COMPRESS)
	root.free()
	if err != OK:
		return err
	var saved := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not saved:
		return ERR_FILE_CORRUPT
	var restored := saved.instantiate()
	if not restored:
		return ERR_FILE_CORRUPT
	var matches := _signature(restored, true) == expected
	restored.free()
	if not matches:
		return ERR_FILE_CORRUPT
	return OK

static func _signature(root: Node, check_metadata := false) -> Array:
	var result := []
	for node in Portable._walk(root):
		var record := [node.name, node.get_child_count(), node.get_meta("gml_id", ""), node.get_class()]
		if check_metadata and node is MeshInstance3D:
			for key in [&"city_objects", &"plateau_features", &"attributes", &"city_object_type"]:
				record.append(node.get_meta(key) if node.has_meta(key) else null)
		result.append(record)
	return result
