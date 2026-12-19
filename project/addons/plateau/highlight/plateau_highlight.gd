## Highlights one static CityGML feature, including parts of a merged mesh.
## Add this node under the same viewport as the source and call select_feature().
class_name PLATEAUHighlight
extends Node3D

const OUTLINE = preload("res://addons/plateau/highlight/outline.gdshader")

@export var color := Color("50e2ff")
@export_range(1, 8, 0.5) var width := 2.5
@export_range(0, 1) var opacity := 1.0
var selected_id := ""
var _source: MeshInstance3D
var _original: Mesh
var _mask: SubViewport
var _camera: Camera3D
var _shape: MeshInstance3D
var _overlay: MeshInstance3D
var _material := ShaderMaterial.new()

## Match either the exact UV2 pair or its primary ID, without touching the source.
static func feature_mesh(source: MeshInstance3D, id: String) -> ArrayMesh:
	if not is_instance_valid(source) or not source.mesh or id.is_empty():
		return null
	var lookup: Dictionary = source.get_meta("city_objects", {})
	var single: bool = lookup.is_empty() and source.get_meta("gml_id", "") == id
	var matches := {}
	for key in lookup:
		if lookup[key] == id:
			matches[key] = true
	if not single and matches.is_empty():
		return null
	var vertices := PackedVector3Array()
	var mesh := source.mesh
	for s in mesh.get_surface_count():
		if mesh is ArrayMesh and mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := mesh.surface_get_arrays(s)
		if arrays.is_empty() or not arrays[Mesh.ARRAY_VERTEX]:
			continue
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indexed := arrays[Mesh.ARRAY_INDEX] != null
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if indexed else PackedInt32Array()
		var count := indices.size() if indexed else points.size()
		var uv = arrays[Mesh.ARRAY_TEX_UV2]
		if not single and (uv == null or uv.size() != points.size()):
			continue
		for i in range(0, count - 2, 3):
			var first := indices[i] if indexed else i
			if not single:
				var key := Vector2i((uv[first] as Vector2).round())
				if not matches.has(key) and not matches.has(Vector2i(key.x, -1)):
					continue
			for j in 3:
				vertices.append(points[indices[i + j] if indexed else i + j])
	if vertices.is_empty():
		return null
	var result := ArrayMesh.new()
	var geometry := []
	geometry.resize(Mesh.ARRAY_MAX)
	geometry[Mesh.ARRAY_VERTEX] = vertices
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, geometry)
	return result

func _ready() -> void:
	process_priority = 100
	_mask = SubViewport.new()
	_mask.world_3d = World3D.new()
	_mask.transparent_bg = true
	_mask.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_mask)
	_camera = Camera3D.new()
	_mask.add_child(_camera)
	_shape = MeshInstance3D.new()
	_mask.add_child(_shape)
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shape.material_override = white
	_material.shader = OUTLINE
	_material.set_shader_parameter("silhouette", _mask.get_texture())
	_overlay = MeshInstance3D.new()
	_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overlay.material_override = _material
	_overlay.top_level = true
	add_child(_overlay)
	clear()

func select_feature(source: MeshInstance3D, id: String) -> bool:
	if not is_node_ready():
		return false
	if is_instance_valid(source) and _source == source and selected_id == id and source.mesh == _original:
		return true
	var part := feature_mesh(source, id)
	if not part:
		clear()
		return false
	selected_id = id
	_source = source
	_original = source.mesh
	_overlay.mesh = part
	_shape.mesh = part
	set_process(true)
	_process(0.0)
	return true

func clear() -> void:
	selected_id = ""
	_source = null
	_original = null
	set_process(false)
	if _mask:
		_mask.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_overlay.mesh = null
		_shape.mesh = null

func _process(_delta: float) -> void:
	if not is_instance_valid(_source) or _source.mesh != _original:
		clear()
		return
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d()
	_overlay.visible = camera != null and _source.is_visible_in_tree() and opacity > 0.0 and is_visible_in_tree()
	if not _overlay.visible:
		_mask.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var size := Vector2i(viewport.get_visible_rect().size)
	if _mask.size != size:
		_mask.size = size
	_mask.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_camera.keep_aspect = camera.keep_aspect
	_camera.projection = camera.projection
	_camera.fov = camera.fov
	_camera.size = camera.size
	_camera.frustum_offset = camera.frustum_offset
	_camera.near = camera.near
	_camera.far = camera.far
	_camera.global_transform = camera.get_camera_transform()
	_overlay.layers = _source.layers
	_overlay.global_transform = _source.global_transform
	_shape.global_transform = _source.global_transform
	_material.set_shader_parameter("line_color", Color(color, color.a * opacity))
	_material.set_shader_parameter("line_width", width)
