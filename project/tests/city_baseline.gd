## Run with --script res://tests/city_baseline.gd -- <udx/bldg> [max_files] [max_lod] [granularity] [collision]
extends SceneTree

const Portable = preload("res://addons/plateau/plateau_portable.gd")

var names := {}
var resources := {}
var meshes := 0
var shapes := 0
var nodes := 0

func _init() -> void:
	_run.call_deferred()

func _measure(node: Node) -> void:
	nodes += 1
	names[node.name] = true
	if node is MeshInstance3D:
		meshes += 1
		resources[node.mesh.get_instance_id()] = "mesh"
		for s in node.mesh.get_surface_count():
			var mat: Material = node.mesh.surface_get_material(s)
			if mat:
				resources[mat.get_instance_id()] = "material"
	if node is CollisionShape3D:
		shapes += 1
	for child in node.get_children():
		_measure(child)

func _report(stage: String) -> void:
	print(stage, " nodes=", nodes, " names=", names.size(), " instances=", meshes,
		" meshes=", resources.values().count("mesh"), " materials=", resources.values().count("material"),
		" shapes=", shapes, " static_peak=", OS.get_static_memory_peak_usage(),
		" video_bytes=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	var limit := int(args[1]) if args.size() > 1 else 0
	var options := PLATEAUMeshExtractOptions.new()
	options.mesh_granularity = int(args[3]) if args.size() > 3 else 1
	options.min_lod = 1
	options.max_lod = int(args[2]) if args.size() > 2 else 1
	options.export_appearance = false
	var importer := PLATEAUImporter.new()
	importer.generate_collision = args.size() > 4 and args[4] == "1"
	var city := Node3D.new()
	city.name = "City"
	var geo := PLATEAUGeoReference.new()
	geo.zone_id = 9
	var files := DirAccess.get_files_at(args[0])
	files.sort()
	var failed := false
	for file in files:
		if file.get_extension() != "gml":
			continue
		var model := PLATEAUCityModel.new()
		model.log_level = PLATEAUCityModel.LOG_LEVEL_NONE
		var path := args[0].path_join(file)
		if not model.load(path):
			failed = true
			break
		if city.get_child_count() == 0:
			options.reference_point = geo.project(model.get_center_point(9))
			geo.reference_point = options.reference_point
		print("extract ", file)
		var data := model.extract_meshes(options)
		if data.is_empty():
			continue
		var block := importer.import_to_portable_scene(data, file.get_basename(), geo, options, path)
		city.add_child(block)
		_measure(block)
		_report(file)
		if limit > 0 and city.get_child_count() >= limit:
			break
	importer.free()
	if failed or city.get_child_count() == 0:
		city.free()
		quit(1)
		return
	root.add_child(city)
	await process_frame
	await process_frame
	_report("in_tree")
	var output := "user://plateau-baseline-%s.scn" % OS.get_process_id()
	var status := Portable.save_scene(city, output)
	var expected := PackedStringArray()
	for node in Portable._walk(city):
		expected.append(str(node.get_path()))
	city.free()
	if status != OK:
		quit(1)
		return
	var saved := ResourceLoader.load(output, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	DirAccess.remove_absolute(ProjectSettings.globalize_path(output))
	if not saved:
		quit(1)
		return
	city = saved.instantiate()
	root.add_child(city)
	var actual := Portable._walk(city)
	var mismatches := absi(actual.size() - expected.size())
	for i in mini(actual.size(), expected.size()):
		if str(actual[i].get_path()) != expected[i]:
			mismatches += 1
	print("round_trip=",actual.size(), " path_mismatches=",mismatches)
	city.free()
	quit(1 if mismatches else 0)
