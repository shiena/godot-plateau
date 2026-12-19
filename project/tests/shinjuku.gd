## Run with a generated LOD1 entry. Travel through the station district ten times.
extends SceneTree

# SceneTree.process_frame fires just before node updates. Sample again after
# the city node and around rendering to include deferred deletion in the trace.
class UpdateClock extends Node:
	var finished := 0

	func _process(_delta: float) -> void:
		finished = Time.get_ticks_usec()

var clock := UpdateClock.new()
var pre_draw := 0
var post_draw := 0
var reference := {}
var moving_frames := PackedInt64Array()
var worst := {}
var total_move_usec := 0
var over_50ms := 0
var returns := PackedInt64Array()

var city
var camera := Camera3D.new()
var features := {}
var ok := true
var peak_nodes := 0
var peak_tiles := 0
var peak_jobs := 0
var job_limit := 0
var verify_attributes := false
var overview_tiles := 0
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
				if verify_attributes:
					var record: Dictionary = mi.get_meta("plateau_features", {}).get(id, {})
					if mi.get_meta("gml_id", "") == id:
						record = {"city_object_type":mi.get_meta("city_object_type", 0),
							"attributes":mi.get_meta("attributes", {})}
					if not record.has("city_object_type"):
						ok = false
					result[id] = hash([record.get("city_object_type"), record.get("attributes", {})])
				else:
					result[id] = true
	return result

func _overview_visible() -> bool:
	var visible := {}
	for block in city.get_children():
		if block.is_visible_in_tree():
			visible[str(block.name)] = true
	var count := 0
	for tile in city.catalog.tiles:
		if int(tile.zoom_level) == 9:
			if not visible.has(tile.address):
				return false
			count += 1
	return count > 0 and visible.size() == count

func _settled(usage: Dictionary) -> bool:
	if usage.retiring != 0 or (city.has_method("is_streaming") and city.is_streaming()):
		return false
	if city.has_method("diagnostics"):
		var d: Dictionary = city.diagnostics()
		if job_limit:
			peak_jobs = maxi(peak_jobs, d.get("peak_jobs", 0))
			ok = ok and peak_jobs <= job_limit
		return d.wanted == d.resident.size() and d.failed == 0
	# Legacy embedded entries predate the public diagnostics API.
	return city._loaded.size() == city._wanted.size() and city._loaded.has_all(city._wanted.keys())

func _move(target: Vector3, returning := false) -> void:
	var started := Time.get_ticks_usec()
	camera.position = target
	city.update_position(target)
	var previous := started
	var longest := 0
	var first_visible := -1
	var redrawn := -1
	var nodes_gone := -1
	var wait_frames := 0
	var frames := 0
	var deadline := Time.get_ticks_msec()+120000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var now := Time.get_ticks_usec()
		var elapsed := now - previous
		longest = maxi(longest, elapsed)
		if not reference.is_empty() and clock.finished >= previous:
			moving_frames.append(elapsed)
			if elapsed > 50000:
				over_50ms += 1
			if elapsed > max_frame_usec:
				max_frame_usec = elapsed
				var draw := clampi(pre_draw, clock.finished, now)
				var end := clampi(post_draw, draw, now)
				worst = {"target":target, "update_us":clock.finished-previous,
					"before_draw_us":draw-clock.finished,"draw_us":end-draw,"tail_us":now-end}
		previous = now
		var usage: Dictionary = city.usage()
		if returning:
			frames += 1
			if redrawn < 0 and post_draw >= started and _overview_visible():
				redrawn = post_draw - started
			if nodes_gone < 0 and usage.retiring == 0 and usage.tiles == overview_tiles:
				nodes_gone = now - started
			if elapsed > 50000:
				wait_frames += 1
		if reference.is_empty() and first_visible < 0 and post_draw >= started:
			for tile in city.get_children():
				if tile.is_visible_in_tree():
					first_visible = post_draw - started
					break
		peak_tiles = maxi(usage.tiles, peak_tiles)
		peak_nodes = maxi(usage.nodes, peak_nodes)
		video = maxi(video, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		ok = ok and peak_tiles <= city.max_tiles and peak_nodes <= city.max_nodes and usage.failed == 0
		if _settled(usage):
			break
	var duration := Time.get_ticks_usec()-started
	if returning:
		ok = ok and nodes_gone >= 0 and (redrawn >= 0 or DisplayServer.get_name() == "headless")
		returns.append(duration)
		print("return_ms=", duration/1000.0, " redraw_ms=", redrawn/1000.0,
			" nodes_gone_ms=", nodes_gone/1000.0, " frames=",frames,
			" over_50ms=",wait_frames," longest_us=",longest)
	if reference.is_empty():
		# The post-draw signal requires an active renderer.
		if DisplayServer.get_name() != "headless":
			ok = ok and first_visible >= 0
		print("first_visible_ms=",first_visible/1000.0," overview_ready_ms=",duration/1000.0)
	if not reference.is_empty():
		total_move_usec += duration
	print("target=",target," settle_ms=",duration/1000.0," longest_us=",longest)
	# Check ID sets outside the frame timings, including the first appearance of each tile.
	var ids := {}
	for block in city.get_children():
		if block.visible:
			var key := str(block.name)
			if verify_attributes or not features.has(key):
				features[key] = _ids(block)
			for id in features[key]:
				ok = ok and not ids.has(id)
				ids[id] = features[key][id]
	if reference.is_empty():
		reference = ids
	ok = ok and ids.size() == 106588 and ids == reference and city.usage().retiring == 0
	ok = ok and _settled(city.usage())
	if not ok:
		print("at ", target, " count=",ids.size(), " usage=",city.usage())

func _run() -> void:
	var started := Time.get_ticks_msec()
	var args := OS.get_cmdline_user_args()
	verify_attributes = "--verify-attributes" in args
	var path := args[0]
	city = load(path).instantiate()
	if "--current-runtime" in args:
		var writer = load("res://addons/plateau/plateau_tile_writer.gd")
		if writer.refresh_runtime(city) != OK:
			city.free()
			quit(1)
			return
		print("threaded_loading=",city.threaded_loading)
	for arg in args:
		if arg.begins_with("--reads=") and "parallel_reads" in city:
			city.parallel_reads = clampi(arg.trim_prefix("--reads=").to_int(), 1, 8)
		if arg.begins_with("--overview-reads=") and "overview_reads" in city:
			city.overview_reads = clampi(arg.trim_prefix("--overview-reads=").to_int(), 1, 8)
		if arg.begins_with("--disposals=") and "parallel_disposals" in city:
			city.parallel_disposals = clampi(arg.trim_prefix("--disposals=").to_int(), 1, 8)
		if arg.begins_with("--jobs=") and "max_parallel_jobs" in city:
			city.max_parallel_jobs = arg.trim_prefix("--jobs=").to_int()
	if "max_parallel_jobs" in city:
		job_limit = city.max_parallel_jobs
	if "parallel_reads" in city:
		print("parallel_reads=",city.parallel_reads, " overview_reads=",city.get("overview_reads"))
	if "parallel_disposals" in city:
		print("parallel_disposals=",city.parallel_disposals)
	city.auto_update = false
	city.max_tiles = 72
	city.max_nodes = 22000
	root.add_child(city)
	root.add_child(camera)
	clock.process_priority = 100
	root.add_child(clock)
	RenderingServer.frame_pre_draw.connect(func(): pre_draw = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func(): post_draw = Time.get_ticks_usec())
	camera.far = 20000
	camera.rotation_degrees.x = -85
	var station := Vector3.INF
	for arg in args:
		if arg.begins_with("--station-local="):
			var local := arg.trim_prefix("--station-local=").split_floats(",")
			if local.size() == 3:
				station = Vector3(local[0], local[1], local[2])
	var sdk := ClassDB.class_exists("PLATEAUGeoReference")
	print("sdk=", sdk)
	if not station.is_finite() and sdk:
		var geo = ClassDB.instantiate("PLATEAUGeoReference")
		geo.zone_id = city.get_meta("plateau_zone_id")
		geo.reference_point = city.get_meta("plateau_reference_point")
		station = geo.project(Vector3(35.6909,139.7003,55))
	if not station.is_finite():
		push_error("Without the SDK, pass --station-local=x,y,z in entry-local coordinates.")
		quit(1)
		return
	var overview := station + Vector3.UP * 6500
	print("station=", station, " generation=",city.directory)
	await _move(overview)
	print("overview_ms_including_ID_check=", Time.get_ticks_msec()-started, " usage=",city.usage())
	max_frame_usec = 0
	var base: Dictionary = city.usage()
	overview_tiles = base.tiles
	for i in (maxi(1,int(args[1])) if args.size() > 1 and args[1].is_valid_int() else 10):
		var lap_start := total_move_usec
		for point in [station, station + Vector3.RIGHT*1300, station + Vector3(-1100,0,900), station, overview]:
			await _move(point, point == overview)
			if not ok:
				break
		ok = ok and city.usage() == base
		print("lap=", i+1, " move_ms=", (total_move_usec-lap_start)/1000.0, " usage=", city.usage(), " static=",OS.get_static_memory_usage(),
			" resources=",Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)," cached_tiles=",features.size()," ok=",ok)
		if not ok:
			break
	if not returns.is_empty():
		var total := 0
		for duration in returns:
			total += duration
		print("returns=", returns.size(), " mean_ms=", total/(1000.0*returns.size()),
			" max_ms=", Array(returns).max()/1000.0)
	if not moving_frames.is_empty():
		moving_frames.sort()
		print("movement_ms=",total_move_usec/1000.0," frames=",moving_frames.size(),
			" p99_us=",moving_frames[ceili(moving_frames.size()*0.99)-1]," over_50ms=",over_50ms," worst=",worst)
	print("peak_tiles=",peak_tiles," peak_nodes=",peak_nodes," static_peak=",OS.get_static_memory_peak_usage(),
		" video_peak=",video, " longest_frame_us=",max_frame_usec, " ok=",ok)
	if city.has_method("diagnostics"):
		if job_limit:
			print("peak_jobs=", peak_jobs, " limit=", job_limit)
		print("read_retries=", city.diagnostics().retries)
	if verify_attributes:
		print("checked_attributes=", reference.size(), " hash=", hash(reference))
	city.free()
	clock.free()
	camera.free()
	await process_frame
	await process_frame
	quit(0 if ok else 1)
