@tool
extends RefCounted

## Project the source model onto a matching LOD1 block in the same local coordinate system.
## Five directions cover the roof and both sides of the two horizontal axes.
const SHADER := """
shader_type spatial;
uniform sampler2D roof : source_color, filter_linear_mipmap;
uniform sampler2D east : source_color, filter_linear_mipmap;
uniform sampler2D west : source_color, filter_linear_mipmap;
uniform sampler2D north : source_color, filter_linear_mipmap;
uniform sampler2D south : source_color, filter_linear_mipmap;
uniform vec3 center;
uniform float size_m;
uniform mat4 to_block;
uniform vec4 original : source_color;
varying vec3 p;
varying vec3 n;
void vertex() {
	p = ((to_block * vec4(VERTEX,1.0)).xyz - center) / size_m;
	n = transpose(inverse(mat3(to_block))) * NORMAL;
}
void fragment() {
	vec3 a = abs(n);
	vec4 tex;
	if (a.y >= max(a.x,a.z)) {
		tex = texture(roof, vec2(p.x,p.z) + 0.5);
	} else if (a.x > a.z) {
		tex = n.x > 0.0 ? texture(east, vec2(-p.z,-p.y) + 0.5) : texture(west, vec2(p.z,-p.y) + 0.5);
	} else {
		tex = n.z > 0.0 ? texture(north, vec2(p.x,-p.y) + 0.5) : texture(south, vec2(-p.x,-p.y) + 0.5);
	}
	ALBEDO = mix(original.rgb, tex.rgb, tex.a);
}
"""

static func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	while node != root:
		t = node.transform * t
		node = node.get_parent() as Node3D
	return t

static func bake(host: Node, source: Node3D, target: Node3D, resolution := 1024) -> Error:
	if not host.is_inside_tree() or resolution < 16 or resolution > 8192:
		return ERR_INVALID_PARAMETER
	if DisplayServer.get_name() == "headless":
		return ERR_UNAVAILABLE
	var view := SubViewport.new()
	view.world_3d = World3D.new()
	view.transparent_bg = true
	view.size = Vector2i(resolution, resolution)
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.add_child(view)
	var area := AABB()
	var started := false
	for mi in source.find_children("*","MeshInstance3D",true,false):
		if not mi.mesh:
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		copy.transform = _relative(mi, source)
		var textured := false
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.get_active_material(s)
			var capture := StandardMaterial3D.new()
			if mat is StandardMaterial3D and mat.albedo_texture:
				capture = mat.duplicate()
				textured = true
			else:
				capture.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				capture.albedo_color = Color.TRANSPARENT
			capture.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			copy.set_surface_override_material(s,capture)
		if not textured:
			copy.free()
			continue
		view.add_child(copy)
		var box := copy.transform * copy.get_aabb()
		area = area.merge(box) if started else box
		started = true
	if not started:
		view.free()
		return ERR_SKIP
	var camera := Camera3D.new()
	view.add_child(camera)
	var length_m := maxf(1,area.size[area.get_longest_axis_index()] * 1.02)
	camera.set_orthogonal(length_m,0.01,length_m * 4)
	var center := area.get_center()
	var pictures := {}
	var directions := {"roof":Vector3.UP, "east":Vector3.RIGHT,"west":Vector3.LEFT,
		"north":Vector3.BACK, "south":Vector3.FORWARD}
	for key in directions:
		var direction: Vector3 = directions[key]
		camera.look_at_from_position(center + direction*length_m*2, center,
			Vector3.FORWARD if key == "roof" else Vector3.UP)
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		if not image or image.is_empty():
			view.free()
			return ERR_CANT_CREATE
		image.generate_mipmaps()
		pictures[key] = ImageTexture.create_from_image(image)
	view.free()
	var shader := Shader.new()
	shader.code = SHADER
	for mi in target.find_children("*","MeshInstance3D",true,false):
		if not mi.mesh:
			continue
		for s in mi.mesh.get_surface_count():
			var old: Material = mi.get_active_material(s)
			if old is StandardMaterial3D and old.albedo_texture:
				continue
			var mat := ShaderMaterial.new()
			mat.shader = shader
			for key in pictures:
				mat.set_shader_parameter(key,pictures[key])
			mat.set_shader_parameter("center",center)
			mat.set_shader_parameter("size_m",length_m)
			mat.set_shader_parameter("to_block",_relative(mi,target))
			mat.set_shader_parameter("original",old.albedo_color if old is StandardMaterial3D else Color.WHITE)
			mi.set_surface_override_material(s,mat)
	return OK
