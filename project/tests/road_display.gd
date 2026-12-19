extends SceneTree

const Roads = preload("res://tests/roads.gd")
const Display = preload("res://addons/plateau/plateau_road_display.gd")

func _init() -> void:
	var model := Roads.sample(4)
	var viewer := Display.new()
	viewer.regenerate(model, PackedInt64Array(), Display.Crosswalk.ALL)
	var roads := model.get_roads()
	var first := viewer.get_surface(roads[0].id)
	var isolated := viewer.get_surface(roads[3].id).mesh
	var junction := viewer.get_surface(model.get_intersections()[0].id)
	var previous := junction.mesh
	var ok := viewer.get_child_count() == 5 and previous.get_faces().size() > 0
	var way := roads[0].get_main_lanes()[0].get_left_way()
	var points := way.line_string.points
	points[1] += Vector3.FORWARD
	way.line_string.points = points
	var ids := PackedInt64Array([roads[0].id])
	viewer.regenerate(model, ids, Display.Crosswalk.EXISTING)
	var count := first.mesh.get_faces().size()
	viewer.regenerate(model, ids, Display.Crosswalk.EXISTING)
	ok = ok and count == first.mesh.get_faces().size() and first.get_meta("gml_id") == "west"
	ok = ok and viewer.get_child_count() == 5 and junction.mesh != previous
	ok = ok and junction.mesh.surface_get_material(0) == first.mesh.surface_get_material(0)
	ok = ok and viewer.get_surface(roads[3].id).mesh == isolated
	viewer.regenerate(model, ids, Display.Crosswalk.NONE)
	ok = ok and first.mesh.get_faces().size() < count
	viewer.regenerate(model, ids, Display.Crosswalk.ALL)
	ok = ok and first.mesh.get_faces().size() == count
	print("road display ok=",ok)
	viewer.free()
	quit(0 if ok else 1)
