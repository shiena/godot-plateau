## Run with a generated LOD1 entry. Travel through the station district ten times.
extends SceneTree

var city
var camera := Camera3D.new()
var features := {}
var ok := true
var peak_nodes := 0
var peak_tiles := 0
var video := 0
var max_frame_usec := 0

func _init() -> void:
	_run.call_deferred()

func _ids(block: Node) -> Dictionary:
	var result := {}
	for mi in block.find_children("*","MeshInstance3D",true,false):
		var ids: Dictionary = mi.get_meta("city_objects", {})
		for key in ids:
			if key.y == -1:
				var id: String = ids[key]
				if result.has(id):
					ok = false
				result[id] = true
	return result

func _move(target: Vector3) -> void:
	camera.position = target
	city.update_position(target)
	var previous := Time.get_ticks_usec()
	var deadline := Time.get_ticks_msec()+30000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var now := Time.get_ticks_usec()
		max_frame_usec = maxi(max_frame_usec, now - previous)
		previous = now
		var usage: Dictionary = city.usage()
		peak_tiles = maxi(usage.tiles, peak_tiles)
		peak_nodes = maxi(usage.nodes, peak_nodes)
		video = maxi(video, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		ok = ok and peak_tiles <= city.max_tiles and peak_nodes <= city.max_nodes and usage.failed == 0
		if usage.retiring == 0 and usage.tiles == city._wanted.size():
			break
	var ids := {}
	for block in city.get_children():
		if block.visible:
			var key := str(block.name)
			if not features.has(key):
				features[key] = _ids(block)
			for id in features[key]:
				ok = ok and not ids.has(id)
				ids[id] = true
	ok = ok and ids.size() == 106588 and city.usage().tiles == city._wanted.size()
	if not ok:
		print("at ", target, " count=",ids.size(), " usage=",city.usage())

func _run() -> void:
	var started := Time.get_ticks_msec()
	var args := OS.get_cmdline_user_args()
	var path := args[0]
	city = load(path).instantiate()
	if "--current-runtime" in args:
		var writer := preload("res://addons/plateau/plateau_tile_writer.gd")
		if writer.refresh_runtime(city) != OK:
			city.free()
			quit(1)
			return
		print("threaded_loading=",city.threaded_loading)
	city.auto_update = false
	city.max_tiles = 72
	city.max_nodes = 22000
	root.add_child(city)
	root.add_child(camera)
	camera.far = 20000
	camera.rotation_degrees.x = -85
	var geo := PLATEAUGeoReference.new()
	geo.zone_id = city.get_meta("plateau_zone_id")
	geo.reference_point = city.get_meta("plateau_reference_point")
	var station := geo.project(Vector3(35.6909,139.7003,55))
	var overview := station + Vector3.UP * 6500
	print("station=", station, " generation=",city.directory)
	await _move(overview)
	print("overview_ms_including_ID_check=", Time.get_ticks_msec()-started, " usage=",city.usage())
	max_frame_usec = 0
	var base: Dictionary = city.usage()
	for i in (maxi(1,int(args[1])) if args.size() > 1 else 10):
		for point in [station, station + Vector3.RIGHT*1300, station + Vector3(-1100,0,900), station, overview]:
			await _move(point)
			if not ok:
				break
		ok = ok and city.usage() == base
		print("lap=", i+1, " usage=", city.usage(), " static=",OS.get_static_memory_usage(),
			" resources=",Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)," cached_tiles=",features.size()," ok=",ok)
		if not ok:
			break
	print("peak_tiles=",peak_tiles," peak_nodes=",peak_nodes," static_peak=",OS.get_static_memory_peak_usage(),
		" video_peak=",video, " longest_frame_us=",max_frame_usec, " ok=",ok)
	if city.has_method("diagnostics"):
		print("read_retries=", city.diagnostics().retries)
	city.free()
	camera.free()
	await process_frame
	await process_frame
	quit(0 if ok else 1)
