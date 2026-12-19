extends SceneTree

const Source = preload("res://addons/plateau/plateau_road_source.gd")
const Layer = preload("res://addons/plateau/plateau_road_layer.gd")
const Roads = preload("res://tests/roads.gd")

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	parent.position = Vector3(100, 30, 22)
	var paths := PackedStringArray()
	var folder := OS.get_cmdline_user_args()[0].path_join("tile_test/tran")
	for file in DirAccess.get_files_at(folder):
		paths.append(folder.path_join(file))
	var network := Source.from_files(paths, 9)
	var ok := network.get_road_count() == 658 and network.get_intersection_count() == 102
	var layer := Layer.new()
	layer.network_data = var_to_bytes(network.serialize())
	parent.add_child(layer)
	layer.owner = parent
	var scene := PackedScene.new()
	ok = ok and layer.items.size() == 760 and scene.pack(parent) == OK
	ok = ok and scene.get_state().get_node_count() == 2
	var path := "user://road_layer.tscn"
	ok = ok and ResourceSaver.save(scene, path) == OK
	var instance := (load(path) as PackedScene).instantiate()
	root.add_child(instance)
	var saved: Layer = instance.get_child(0)
	ok = ok and saved.model.serialize() == network.serialize() and saved.get_child_count() == 760
	instance.free()
	parent.free()

	var bridge := Layer.new()
	bridge.network_data = var_to_bytes(Roads.sample(4).serialize())
	root.add_child(bridge)
	var front := bridge.pick(Vector3(5, 20, 0), Vector3.DOWN)
	var back := bridge.pick(Vector3(5, 5, 0), Vector3.DOWN)
	ok = ok and bridge.items[front].gml_id == "bridge" and bridge.items[back].gml_id == "east"
	ok = ok and bridge.pick(Vector3(90, 5, 0), Vector3.DOWN) == 0
	bridge.free()

	# Rebuild from a saved area mesh in the scene's coordinate frame.
	var city := PLATEAUCityModel.new()
	city.load(paths[0])
	var options := PLATEAUMeshExtractOptions.new()
	options.min_lod = 1
	options.max_lod = 1
	options.mesh_granularity = 2
	options.grid_count_of_side = 1
	options.reference_point = city.get_projected_center(9)
	var meshes := city.extract_meshes(options)
	var direct := PLATEAURnModel.create_from_mesh_data(meshes)
	var importer := PLATEAUImporter.new()
	var base := importer.import_to_portable_scene(meshes, "City", PLATEAUGeoReference.new(), options, paths[0])
	root.add_child(base)
	base.position = Vector3(50, 7, 150)
	var from_scene := Source.from_selection([base, base.get_child(0)], base)
	print("selected roads=", from_scene.get_road_count(), "/", direct.get_road_count())
	ok = ok and direct.get_road_count() > 0 and from_scene.get_road_count() == direct.get_road_count()
	if from_scene.get_road_count():
		var point := direct.get_roads()[0].get_merged_side_way(true).get_point(0)
		var ids := {}
		for road in from_scene.get_roads():
			ids[road.gml_id] = road
		var first: PLATEAURnRoad = ids.get(direct.get_roads()[0].gml_id)
		ok = ok and first != null and first.get_merged_side_way(true).get_point(0).is_equal_approx(point)
	base.free()
	importer.free()
	print("road layer ok=", ok)
	quit(0 if ok else 1)
