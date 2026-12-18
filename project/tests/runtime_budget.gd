## Run this script in a project with or without the PLATEAU extension.
extends SceneTree

func _init() -> void:
	_run.call_deferred()

func _watch(city: Node) -> Array:
	var refs := []
	for mi in city.find_children("*","MeshInstance3D",true,false):
		refs.append(weakref(mi.mesh))
		var material: Material = mi.mesh.surface_get_material(0)
		if material is StandardMaterial3D and material.albedo_texture:
			refs.append(weakref(material.albedo_texture))
	return refs

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var entry: String = args[0] if args.size() else "res://out/city.tscn"
	var city = load(entry).instantiate()
	city.auto_update = false
	city.max_tiles = 2
	city.max_nodes = 1000
	root.add_child(city)
	var ok: bool = city.get_child_count() == 0 and city.catalog.tiles.size() >= 3
	var peak := 0
	for i in [0, 2, -1, 2, 0]:
		var box: AABB = city.bounds(city.catalog.tiles[i])
		city.update_position(box.get_center())
		for frame in 6:
			await process_frame
			var usage: Dictionary = city.usage()
			peak = maxi(usage.tiles, peak)
			ok = ok and usage.tiles <= 2 and usage.nodes <= 1000 and usage.failed == 0
		ok = ok and city.get_child_count() == 2 and city.usage().retiring == 0
		for child in city.get_children():
			ok = ok and city._wanted.has(str(child.name))
	var refs := _watch(city)
	city.clear_tiles()
	ok = ok and city.usage().tiles == 2
	await process_frame
	await process_frame
	for ref in refs:
		ok = ok and ref.get_ref() == null
	ok = ok and city.usage().nodes == 0 and city.get_child_count() == 0
	print("peak=", peak, " released=", refs.size(), " ok=", ok)
	city.free()
	quit(0 if ok else 1)
