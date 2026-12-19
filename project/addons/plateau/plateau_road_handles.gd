@tool
extends RefCounted

var index := -1
var preview := Vector3.ZERO
var radius := 7.0

func draw(overlay: Control, layer: Node3D, way: PLATEAURnWay, current: int) -> void:
	# Each split view has its own overlay and camera.
	for view in 4:
		var viewport := EditorInterface.get_editor_viewport_3d(view)
		if not viewport or not overlay.get_parent().is_ancestor_of(viewport):
			continue
		var camera := viewport.get_camera_3d()
		if not camera:
			return
		var previous := Vector2.ZERO
		var connected := false
		for i in way.get_point_count():
			var world := layer.to_global(preview if i == index else way.get_point(i))
			if camera.is_position_behind(world):
				connected = false
				continue
			var point := camera.unproject_position(world)
			if connected:
				overlay.draw_line(previous, point, Color("40e0ef"), 2.5, true)
			overlay.draw_circle(point, radius + 1.5, Color("102332"))
			overlay.draw_circle(point, radius, Color("ffc45a") if current == i else Color("40e0ef"))
			previous = point
			connected = true
		return

func begin(camera: Camera3D, mouse: Vector2, layer: Node3D, way: PLATEAURnWay) -> bool:
	var best := radius + 4.0
	index = -1
	for i in way.get_point_count():
		var world := layer.to_global(way.get_point(i))
		if camera.is_position_behind(world):
			continue
		var distance := camera.unproject_position(world).distance_to(mouse)
		if distance <= best:
			best = distance
			index = i
			preview = way.get_point(i)
	return index >= 0

func move(camera: Camera3D, mouse: Vector2, layer: Node3D) -> void:
	var origin := layer.to_local(camera.project_ray_origin(mouse))
	var direction := layer.global_transform.basis.inverse() * camera.project_ray_normal(mouse)
	var hit = Plane(Vector3.UP, preview.y).intersects_ray(origin, direction)
	if hit != null:
		preview = hit
