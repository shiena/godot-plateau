@tool
extends "plateau_road_display.gd"

## Only the editable graph belongs to the scene. Surface nodes are transient.
signal network_changed

@export_range(0, 19) var zone_id := 0
@export var reference_point := Vector3.ZERO
@export var unit_scale := 1.0
@export_enum("ENU","WUN","ESU","EUN") var coordinate_system := 3
@export var source_transform := Transform3D.IDENTITY
var _dirty := PackedInt64Array()
@export_storage var signal_plans := {}:
	set(value):
		signal_plans = value
		if is_node_ready():
			network_changed.emit()
var model: PLATEAURnModel
var items := {}
var selected_id := 0
var _highlight := StandardMaterial3D.new()

@export_storage var network_data := PackedByteArray():
	set(value):
		if network_data == value:
			return
		network_data = value
		if is_node_ready():
			_restore()

func _ready() -> void:
	_highlight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight.albedo_color = Color(0.05, 0.76, 1.0, 0.55)
	_restore()

func _restore() -> void:
	items.clear()
	model = editable_copy()
	for item in model.get_roads() + model.get_intersections():
		items[item.id] = item
	regenerate(model, _dirty)
	_dirty = PackedInt64Array()
	select_item(selected_id)
	network_changed.emit()

func editable_copy() -> PLATEAURnModel:
	if not network_data.is_empty():
		var data = bytes_to_var(network_data)
		if data is Dictionary:
			return PLATEAURnModel.deserialize(data)
	return PLATEAURnModel.new()

func select_item(id: int) -> void:
	var old := get_surface(selected_id)
	if old:
		old.material_overlay = null
		old.position.y = 0
	selected_id = id if items.has(id) else 0
	if selected_id:
		# Keep the selection visible over coincident pavement at junctions.
		get_surface(selected_id).position.y = 0.01
		get_surface(selected_id).material_overlay = _highlight

## Test pavement faces, ignoring paint and editor overlays. Work in local
## coordinates so rotated and scaled scene instances are picked correctly.
func pick(origin: Vector3, direction: Vector3) -> int:
	var local_origin := to_local(origin)
	var ray := (global_transform.basis.inverse() * direction).normalized()
	var nearest := INF
	var found := 0
	for id in items:
		var surface := get_surface(id)
		if not surface.is_visible_in_tree() or surface.mesh.get_surface_count() == 0:
			continue
		if surface.mesh.get_aabb().grow(0.001).intersects_ray(local_origin, ray) == null:
			continue
		var faces: PackedVector3Array = surface.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, faces.size(), 3):
			var hit = Geometry3D.ray_intersects_triangle(local_origin, ray, faces[i], faces[i + 1], faces[i + 2])
			if hit == null:
				continue
			var distance := local_origin.distance_squared_to(hit)
			if distance < nearest or (is_equal_approx(distance, nearest) and items[id].is_intersection()):
				found = id
				nearest = distance
	return found

# Keep only changed rows for geometry edits. A topology change can renumber
# the entire graph, so store a compressed snapshot in that case.
func history_pair(next: Dictionary) -> Array:
	var old: Dictionary = bytes_to_var(network_data)
	var changes := {}
	var undo := {}
	for table in next:
		if old.get(table) == next[table]:
			continue
		if not next[table] is Dictionary or not old.has(table) or old[table].keys() != next[table].keys():
			return [_snapshot(next), _snapshot(old)]
		changes[table] = {}
		undo[table] = {}
		for id in next[table]:
			if old[table][id] != next[table][id]:
				changes[table][id] = next[table][id]
				undo[table][id] = old[table][id]
	if changes.is_empty():
		return []
	var dirty := _affected(next, changes)
	return [{"rows": changes, "ids": dirty}, {"rows": undo, "ids": dirty}]

func _snapshot(data: Dictionary) -> Dictionary:
	var raw := var_to_bytes(data)
	return {"size": raw.size(), "bytes": raw.compress(FileAccess.COMPRESSION_ZSTD)}

func _affected(data: Dictionary, changes: Dictionary) -> PackedInt64Array:
	var ways: Dictionary = changes.get("ways", {}).duplicate()
	var walks: Dictionary = changes.get("walks", {}).duplicate()
	for id in data.ways:
		if changes.get("lines", {}).has(data.ways[id].line):
			ways[id] = true
	for id in data.walks:
		for key in ["inside", "outside", "start", "end"]:
			if ways.has(data.walks[id][key]):
				walks[id] = true
	var ids := {}
	for table in ["roads", "junctions"]:
		for id in data[table]:
			var item: Dictionary = data[table][id]
			if changes.get(table, {}).has(id):
				ids[id] = true
			for walk in item.get("sidewalks", []):
				if walks.has(walk):
					ids[id] = true
			for row in item.get("lanes", item.get("edges", [])):
				for key in ["left", "right", "start", "end", "border"]:
					if ways.has(row.get(key, 0)):
						ids[id] = true
	return PackedInt64Array(ids.keys())

func apply_history(delta: Dictionary) -> void:
	if delta.has("bytes"):
		network_data = delta.bytes.decompress(delta.size, FileAccess.COMPRESSION_ZSTD)
		return
	var data: Dictionary = bytes_to_var(network_data)
	for table in delta.rows:
		data[table].merge(delta.rows[table], true)
	_dirty = delta.ids
	network_data = var_to_bytes(data)

func refresh_paint() -> void:
	if model:
		regenerate(model)
		network_changed.emit()

func crossing_plan(id: int, start: bool, end: bool, large_only: bool) -> Dictionary:
	var plan := crossings.duplicate()
	for road in model.get_roads():
		if id and id != road.id:
			continue
		var large := road.get_main_lane_count() >= 2 and road.get_merged_side_way(true).calc_length() >= 30.0
		for next in [false, true]:
			var key := Vector2i(road.id,int(next))
			var neighbor := road.get_next() if next else road.get_prev()
			if neighbor is PLATEAURnIntersection and (large if large_only else (end if next else start)):
				plan[key] = true
			else:
				plan.erase(key)
	return plan
