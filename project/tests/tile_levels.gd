extends SceneTree

var city
var ok := true

func _init() -> void:
	_run.call_deferred()

func _visible_ids() -> Dictionary:
	var ids := {}
	for block in city.get_children():
		if not block.visible:
			continue
		for mi in block.find_children("*","MeshInstance3D",true,false):
			var features: Dictionary = mi.get_meta("city_objects", {})
			for key in features:
				if key.y == -1:
					var id: String = features[key]
					ok = ok and not ids.has(id)
					ids[id] = true
	return ids

func _check(pos: Vector3, level: int, expected: Dictionary) -> void:
	city.update_position(pos)
	for step in 16:
		await process_frame
		var ids := _visible_ids()
		if not expected.is_empty() and ids != expected:
			ok = false
		ok = ok and city.usage().tiles <= city.max_tiles
	var visible_count := 0
	for block in city.get_children():
		if block.visible:
			visible_count += 1
			ok = ok and (str(block.name).contains("_z%d_" % level) if level > 9 else str(block.name).ends_with("_overview"))
	print("zoom=", level, " visible=", visible_count, " features=", _visible_ids().size(), " usage=", city.usage())
	ok = ok and visible_count > 0

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var entry: String = args[0] if args.size() else "res://district/city.tscn"
	city = load(entry).instantiate()
	city.auto_update = false
	city.max_tiles = 10
	root.add_child(city)
	var pos: Vector3 = city.bounds(city.catalog.tiles[0]).get_center()
	await _check(pos + Vector3.UP*4000, 9, {})
	var ids := _visible_ids()
	ok = ok and ids.size() == 760
	await _check(pos + Vector3.UP*900, 10, ids)
	await _check(pos, 11, ids)
	await _check(pos + Vector3.UP*4000, 9, ids)
	city.high_resolution_groups = PackedStringArray(["g0"])
	await _check(pos + Vector3.UP*4000, 11, ids)
	city.high_resolution_groups = PackedStringArray()
	await _check(pos + Vector3.UP*4000, 9, ids)
	city.catalog.tiles[0].address = "missing"
	await _check(pos, 9, ids)
	ok = ok and city.usage().failed == 1
	city.free()
	print("levels ok=", ok)
	quit(0 if ok else 1)
