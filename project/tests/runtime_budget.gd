## Run this script in a project with or without the PLATEAU extension.
extends SceneTree

var peak := 0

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

func _settled(city: Node, expected: int) -> bool:
	for frame in 120:
		await process_frame
		var usage: Dictionary = city.usage()
		peak = maxi(usage.tiles, peak)
		if usage.tiles > 2 or usage.nodes > 1000 or usage.failed != 0:
			return false
		if not city.is_streaming():
			return usage.tiles == expected and usage.retiring == 0 and city.get_child_count() == expected
	return false

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var entry: String = args[0] if args.size() else "res://out/city.tscn"
	var city = load(entry).instantiate()
	city.auto_update = false
	city.max_tiles = 2
	city.max_nodes = 1000
	root.add_child(city)
	var ok: bool = city.get_child_count() == 0 and city.catalog.tiles.size() >= 3
	for i in [0, 2, -1, 2, 0]:
		var box: AABB = city.bounds(city.catalog.tiles[i])
		city.update_position(box.get_center())
		ok = await _settled(city, 2) and ok
		for child in city.get_children():
			ok = ok and city.diagnostics().requested.has(str(child.name))
	var refs := _watch(city)
	city.clear_tiles()
	ok = ok and city.usage().tiles == 2
	ok = await _settled(city, 0) and ok
	for ref in refs:
		ok = ok and ref.get_ref() == null
	ok = ok and city.usage().nodes == 0 and city.get_child_count() == 0
	# Cancel requests after dispatch but before the main thread can poll them.
	if city.threaded_loading:
		for index in [0, 2, 0]:
			city.update_position(city.bounds(city.catalog.tiles[index]).get_center())
			city.step()
			ok = ok and city.diagnostics().reading.size() == 2
			city.clear_tiles()
			ok = await _settled(city, 0) and ok
	print("peak=", peak, " released=", refs.size(), " ok=", ok)
	city.free()
	quit(0 if ok else 1)
