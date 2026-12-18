extends SceneTree

const Partition = preload("res://addons/plateau/plateau_partition.gd")

func _init() -> void:
	var sample := OS.get_cmdline_user_args()[0].path_join("udx/bldg/53392642_bldg_6697_op2.gml")
	var model := PLATEAUCityModel.new()
	var options := PLATEAUMeshExtractOptions.new()
	options.mesh_granularity = 1
	options.min_lod = 1
	options.max_lod = 2
	options.export_appearance = false
	if not model.load(sample):
		quit(1)
		return
	var geo := PLATEAUGeoReference.new()
	geo.zone_id = 9
	options.reference_point = geo.project(model.get_center_point(9))
	var original := _counts(model.extract_meshes(options))
	var records := model.index_meshes(options)
	var batches := Partition.partition(records, 4)
	var seen := {}
	var ok := batches.size() >= 2
	for tile in batches:
		var data := model.convert_mesh_batch(tile.indices)
		var mesh := _watch(data)
		var counts := _counts(data)
		for key in counts:
			ok = ok and not seen.has(key)
			seen[key] = counts[key]
		data.clear()
		ok = ok and mesh.get_ref() == null
	model.clear_mesh_index()
	print("records=", records.size(), " batches=", batches.size(), " counts_match=", original == seen)
	ok = ok and seen == original
	for n in [255, 256, 257]:
		var path := ProjectSettings.globalize_path("user://53392642_bldg_6697_op_%d.gml" % OS.get_process_id())
		_write_gml(path, n)
		var loaded := model.load(path)
		DirAccess.remove_absolute(path)
		if not loaded:
			quit(1)
			return
		options.mesh_granularity = 2
		options.grid_count_of_side = 1
		options.export_appearance = true
		var data := model.extract_meshes(options)
		var counts := _counts(data)
		print("input=", n, " triangles by mesh=", counts)
		var total := 0
		for count in counts.values():
			total += count
			ok = ok and count <= 256
		ok = ok and total == n and counts.size() == ceili(n/256.0)
	quit(0 if ok else 1)

func _watch(data: Array) -> WeakRef:
	return weakref(data[0].get_child(0).mesh)

func _counts(data: Array, prefix := "") -> Dictionary:
	var result := {}
	for item in data:
		var key: String = prefix + "/" + item.name
		if item.mesh:
			result[key] = item.mesh.get_faces().size() / 3
		result.merge(_counts(item.get_children(), key))
	return result

func _write_gml(path: String, count: int) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_line('<core:CityModel xmlns:core="http://www.opengis.net/citygml/2.0" xmlns:bldg="http://www.opengis.net/citygml/building/2.0" xmlns:gml="http://www.opengis.net/gml" xmlns:app="http://www.opengis.net/citygml/appearance/2.0">')
	file.store_line('<core:cityObjectMember><bldg:Building gml:id="tower"><bldg:lod1Solid><gml:Solid><gml:exterior><gml:CompositeSurface>')
	for i in count:
		var p := '35.54 139.775 %d 35.5401 139.775 %d 35.54 139.7751 %d 35.54 139.775 %d' % [i,i,i,i]
		file.store_line('<gml:surfaceMember><gml:Polygon gml:id="p%d"><gml:exterior><gml:LinearRing><gml:posList>%s</gml:posList></gml:LinearRing></gml:exterior></gml:Polygon></gml:surfaceMember>' % [i,p])
	file.store_line('</gml:CompositeSurface></gml:exterior></gml:Solid></bldg:lod1Solid></bldg:Building></core:cityObjectMember>')
	file.store_line('<app:appearanceMember><app:Appearance><app:theme>rgbTexture</app:theme>')
	for i in count:
		file.store_line('<app:surfaceDataMember><app:X3DMaterial gml:id="m%d"><app:diffuseColor>%.6f 0 1</app:diffuseColor><app:target>#p%d</app:target></app:X3DMaterial></app:surfaceDataMember>' % [i,i/300.0,i])
	file.store_line('</app:Appearance></app:appearanceMember></core:CityModel>')
	file.close()
