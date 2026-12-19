@tool
extends "plateau_road_display.gd"

## Only the editable graph belongs to the scene. Surface nodes are transient.
signal network_changed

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
	regenerate(model)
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
