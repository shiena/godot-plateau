extends SceneTree

const Partition = preload("res://addons/plateau/plateau_partition.gd")

func _init() -> void:
	var rows := []
	for i in 201:
		for lod in [1, 2]:
			var p := Vector3(i % 3, 0, 0)
			rows.append({"id": str(i), "bounds": AABB(p,Vector3.ONE), "cost": lod,
				"index": rows.size(), "lod": lod})
	var tiles := Partition.partition(rows, 11)
	rows.reverse()
	var ok := tiles == Partition.partition(rows, 11)
	var seen := {}
	for tile in tiles:
		ok = ok and tile.cost <= 11
		for i in tile.indices:
			ok = ok and not seen.has(i) and tile.indices.has(i ^ 1)
			seen[i] = true
	print("tiles=", tiles.size(), " records=", seen.size())
	quit(0 if ok and seen.size() == rows.size() else 1)
