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

func _replan() -> bool:
	var city := Runtime.new()
	city.auto_update = false
	root.add_child(city)
	city.set_process(false)
	city.threaded_loading = true
	city.unload_budget = 128
	var block := Node3D.new()
	block.name = "large"
	for i in 150:
		block.add_child(Node3D.new())
	city.add_child(block)
	block.set_meta("plateau_cost",151)
	city._loaded["large"] = block
	city._reserved_nodes = 151
	var next := Node3D.new()
	next.name = "next"
	var packed := PackedScene.new()
	packed.pack(next)
	next.free()
	city._ready_tiles["next"] = packed
	city._wanted["next"] = {"address":"next", "nodes":1}
	city.step()
	var ok := block.is_queued_for_deletion() and not city._loaded.has("next")
	ok = ok and city.usage().nodes == 151 and city._ready_tiles.has("next")
	# Change direction after scheduling deletion but before the next integration.
	var stale: WeakRef = weakref(packed)
	packed = null
	city._wanted.clear()
	for i in 60:
		await process_frame
		city.step()
		if not city.is_streaming():
			break
	ok = ok and not city.is_streaming() and not stale.get_ref() and city.usage().nodes == 0
	ok = ok and city.get_child_count() == 0 and city.usage().failed == 0
	city.free()
	return ok

func _parallel_release() -> bool:
	var city := Runtime.new()
	city.auto_update = false
	root.add_child(city)
	city.set_process(false)
	city.threaded_loading = true
	city.parallel_disposals = 3
	var retained := {"attributes":{"name":"Building B"}}
	var refs := []
	for i in 10:
		refs.append(_tile(city,"part%d"%i,retained))
	city.step()
	await process_frame
	city.step()
	var state: Dictionary = city.diagnostics()
	var ok: bool = state.disposing and state.disposal_tasks == 3
	ok = ok and state.retiring == 7 and state.nodes == 14 and city.is_streaming()
	for frame in 180:
		await process_frame
		city.step()
		state = city.diagnostics()
		ok = ok and state.disposal_tasks <= 3 and state.discard_batches <= 3
		if not city.is_streaming():
			break
	ok = ok and city.get_child_count() == 0 and state.nodes == 0 and not state.disposing
	for ref in refs:
		ok = ok and not ref.get_ref()
	city.free()
	return ok and retained.attributes.name == "Building B"

func _mixed_release() -> bool:
	var city := Runtime.new()
	city.auto_update = false
	root.add_child(city)
	city.set_process(false)
	city.threaded_loading = true
	city.parallel_disposals = 2
	city.unload_budget = 128
	var retained := {"attributes":{"name":"Building C"}}
	var refs := [_tile(city,"large",retained)]
	var large: Node = city._loaded["large"]
	for i in 150:
		large.add_child(Node3D.new())
	large.set_meta("plateau_cost",152)
	city._reserved_nodes += 150
	for key in ["small_a","small_b","small_c"]:
		refs.append(_tile(city,key,retained))
	city.step()
	city.step()
	var queued := 0
	for block in city.get_children():
		if block.is_queued_for_deletion():
			queued += 1
	var ok := queued == 2 and not large.is_queued_for_deletion()
	ok = ok and city.usage().nodes == 158 and city.usage().tiles == 4
	await process_frame
	city.step()
	ok = ok and city.diagnostics().disposal_tasks == 2 and city.usage().nodes == 154
	# Close while references are still in flight and more nodes await deletion.
	city.clear_tiles()
	await process_frame
	var snapshot := city.diagnostics()
	ok = ok and city.usage().nodes == 0 and city.is_streaming()
	ok = ok and snapshot == city.diagnostics() and snapshot.discard_batches == 0
	city.free()
	for ref in refs:
		ok = ok and not ref.get_ref()
	return ok and retained.attributes.name == "Building C"

func _read_limits() -> bool:
	var city := Runtime.new()
	city.parallel_reads = 2
	city.overview_reads = 4
	city.catalog = {"levels": true}
	# Missing files reserve a slot without touching a renderer in the headless test.
	for i in 8:
		var key := "missing_tile_%d" % i
		city._wanted[key] = {"address":key, "zoom_level":9 if i < 4 else 11}
	city._request()
	var ok := city._ready_tiles.size() == 4 and not city._ready_tiles.has("missing_tile_4")
	for i in 3:
		var key := "missing_tile_%d" % i
		city._ready_tiles.erase(key)
		city._wanted.erase(key)
	city._request()
	ok = ok and city._ready_tiles.size() == 2 and city._ready_tiles.has("missing_tile_4")
	city._wanted.erase("missing_tile_3")
	city._ready_tiles.clear()
	city._wanted["missing_tile_4"].nodes = 1906
	city._wanted["missing_tile_5"].nodes = 1110
	city._wanted["missing_tile_6"].nodes = 3
	city._wanted["missing_tile_7"].nodes = 3
	city._request()
	ok = ok and city._ready_tiles.keys() == ["missing_tile_4", "missing_tile_6"]
	city._ready_tiles.clear()
	city._request(150)
	ok = ok and city._ready_tiles.keys() == ["missing_tile_6", "missing_tile_7"]
	city.free()
	return ok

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
	var ok: bool = city.is_streaming()
	city.step()
	ok = ok and city.is_streaming() and city.usage().retiring == 6 and city.usage().nodes == 12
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
	ok = await _mixed_release() and ok
	ok = await _parallel_release() and ok
	ok = await _replan() and ok
	ok = ok and _read_limits()
	print("tile release ok=",ok)
	quit(0 if ok else 1)
