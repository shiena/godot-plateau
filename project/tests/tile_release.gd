## Run with a plain Godot 4.8 project. The runtime also ships inside exported scenes.
extends SceneTree

const Runtime = preload("res://addons/plateau/plateau_tile_runtime.gd")

func _init() -> void:
	_run.call_deferred()

# A few nodes can own many nested records. Keep an external reference
# to one record and watch an unreferenced object in another.
func _tile(city: Node, id: String, retained: Dictionary) -> WeakRef:
	var block := Node3D.new()
	block.name = id
	var mi := MeshInstance3D.new()
	var marker := RefCounted.new()
	var records := {"keep":retained, "release":{"marker":marker}}
	for i in 2048:
		records[str(i)] = {"attributes":{"height":i, "type":"building"}}
	mi.set_meta("plateau_features",records)
	mi.set_meta("city_objects",{Vector2i(0,-1):"keep"})
	mi.set_meta("attributes",retained)
	block.add_child(mi)
	city.add_child(block)
	block.set_meta("plateau_cost",2)
	city._loaded[id] = block
	city._reserved_nodes += 2
	return weakref(marker)

func _run() -> void:
	var city := Runtime.new()
	city.auto_update = false
	root.add_child(city)
	# These metadata-only nodes allocate no renderer resources.
	city.threaded_loading = true
	var retained := {"attributes":{"name":"Building A"}}
	var refs := []
	for i in 6:
		refs.append(_tile(city,"block%d"%i,retained))
	city.unload_budget = 2
	city.step()
	var ok: bool = city.is_streaming() and city.usage().retiring == 6 and city.usage().nodes == 12
	for i in 120:
		await process_frame
		if not city.is_streaming():
			break
	ok = ok and not city.is_streaming() and city.get_child_count() == 0 and city.usage().nodes == 0
	for ref in refs:
		ok = ok and ref.get_ref() == null
	ok = ok and retained.attributes.name == "Building A"
	_tile(city,"closing",retained)
	city.clear_tiles()
	await process_frame
	await process_frame
	city.free()
	ok = ok and retained.attributes.name == "Building A"
	print("tile release ok=",ok)
	quit(0 if ok else 1)
