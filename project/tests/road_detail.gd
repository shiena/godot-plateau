extends SceneTree
const Source = preload("res://addons/plateau/plateau_road_source.gd")
const Layer = preload("res://addons/plateau/plateau_road_layer.gd")

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var geo := {}
	var rows := {}
	for path in OS.get_cmdline_user_args():
		var city := PLATEAUCityModel.new()
		if not city.load(path):
			quit(1)
			return
		var options := PLATEAUMeshExtractOptions.new()
		options.reference_point = city.get_projected_center(9)
		options.min_lod = 2
		options.max_lod = 3
		options.export_appearance = false
		for item in city.extract_meshes(options):
			Source._collect(item, Transform3D.IDENTITY, 0, rows)
	var types := {}
	for id in rows:
		for level in rows[id]:
			for area in rows[id][level].areas.values():
				types[area.kind] = types.get(area.kind,0) + 1
	print("traffic areas=",types)
	var model := Source.from_files(OS.get_cmdline_user_args(),9,geo)
	var lanes := 0
	var walks := 0
	var medians := 0
	var multi := 0
	for road in model.get_roads():
		walks += road.get_sidewalks().size()
		lanes += road.get_main_lane_count()
		multi += int(road.get_main_lane_count() > 1)
		medians += int(road.get_median_lane() != null)
	var layer := Layer.new()
	layer.zone_id = geo.zone
	layer.reference_point = geo.origin
	layer.network_data = var_to_bytes(model.serialize())
	root.add_child(layer)
	var exporter := preload("res://addons/plateau/plateau_road_export.gd").new()
	var ok := exporter.save(layer,"user://") == OK and model.get_road_count() > 0 and not types.is_empty()
	if types.has("歩道部") or types.has("歩道"):
		ok = ok and walks > 0
	var tracks := 0
	for junction in model.get_intersections():
		tracks += junction.get_tracks().size()
	ok = ok and exporter.tables.track.size() == tracks
	print("roads=",model.get_road_count()," junctions=",model.get_intersection_count()," lanes=",lanes," multi=",multi," walks=",walks," medians=",medians," tracks=",tracks," ok=",ok)
	layer.free()
	quit(0 if ok else 1)
