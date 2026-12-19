@tool
extends RefCounted

## Partition complete feature hierarchies. Each record is a single LOD of a primary feature.
static func partition(records: Array, limit: int) -> Array:
	if records.is_empty() or limit < 1:
		return []
	var groups := {}
	for record in records:
		var key: String = record.id
		if not groups.has(key):
			groups[key] = {"id": key, "bounds": record.bounds, "cost": 0, "records": []}
		var group: Dictionary = groups[key]
		group.bounds = group.bounds.merge(record.bounds)
		group.cost += record.cost
		group.records.append(record)
		if group.cost > limit:
			push_error("PLATEAU: %s requires a tile budget of at least %d" % [key, group.cost])
			return []
	var result := []
	_split(groups.values(), limit, result)
	return result

static func _split(groups: Array, limit: int, output: Array) -> void:
	var bounds: AABB = groups[0].bounds
	var cost := 0
	for group in groups:
		bounds = bounds.merge(group.bounds)
		cost += group.cost
	var axis := Vector3.AXIS_X if bounds.size.x >= bounds.size.z else Vector3.AXIS_Z
	groups.sort_custom(func(a, b):
		var x: float = a.bounds.get_center()[axis]
		var y: float = b.bounds.get_center()[axis]
		return a.id < b.id if x == y else x < y)
	if cost <= limit:
		var indices := PackedInt32Array()
		for group in groups:
			group.records.sort_custom(func(a, b): return a.lod < b.lod)
			for record in group.records:
				indices.append(record.index)
		output.append({"indices": indices, "bounds": bounds, "cost": cost})
		return
	# A median split makes progress even if all features have the same center.
	var middle := groups.size() >> 1
	_split(groups.slice(0, middle), limit, output)
	_split(groups.slice(middle), limit, output)
