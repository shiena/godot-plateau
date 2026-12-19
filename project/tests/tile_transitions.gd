## Exercise the embedded runtime through its public API, including cancellation.
extends SceneTree

func _init() -> void:
	_run.call_deferred()

func _consistent(city: Node) -> bool:
	var d: Dictionary = city.diagnostics()
	if d.active_jobs != d.reading.size() + d.disposal_tasks or d.active_jobs > d.peak_jobs or d.peak_jobs > city.max_parallel_jobs:
		return false
	if d.nodes > city.max_nodes or d.tiles > city.max_tiles or d.failed:
		return false
	if d.tiles != d.resident.size() + d.retiring:
		return false
	var seen := {}
	for keys in [d.resident, d.waiting, d.reading]:
		for key in keys:
			if seen.has(key):
				return false
			seen[key] = true
	return true

func _settle(city: Node, empty: bool) -> bool:
	for frame in 240:
		await process_frame
		if not _consistent(city):
			return false
		if not city.is_streaming():
			var d: Dictionary = city.diagnostics()
			return (d.wanted == d.resident.size() and (d.tiles == 0) == empty
				and city.get_child_count() == d.tiles and d.retiring == 0
				and d.disposal_tasks == 0 and d.discard_batches == 0)
	return false

func _run() -> void:
	var entry := load("res://district/city.tscn") as PackedScene
	var ok := true
	for iteration in 3:
		var city = entry.instantiate()
		city.auto_update = false
		city.max_parallel_jobs = iteration + 1
		city.max_tiles = 10
		city.max_nodes = 2000
		root.add_child(city)
		var pos: Vector3 = city.bounds(city.catalog.tiles[0]).get_center()
		for offset in [0, 4000, 900, 0, 4000, 0]:
			city.update_position(pos + Vector3.UP * offset)
			await process_frame
			ok = ok and _consistent(city)
		ok = await _settle(city, false) and ok
		city.clear_tiles()
		ok = await _settle(city, true) and ok
		city.update_position(pos)
		city.step()
		# Leave the tree before the next poll, with new work in flight.
		city.free()
		await process_frame
	print("tile transitions ok=",ok)
	quit(0 if ok else 1)
