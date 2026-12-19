shader_type spatial;
render_mode cull_disabled;

uniform sampler2D diffuse_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float meters = 4.0;
uniform vec3 tint : source_color = vec3(1.0);

void vertex() {
	UV = VERTEX.xz / meters;
	NORMAL = vec3(0, 1, 0);
	TANGENT = vec3(1, 0, 0);
	BINORMAL = vec3(0, 0, 1);
}

void fragment() {
	vec3 base = texture(diffuse_map, UV).rgb;
	ALBEDO = base * tint;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 0.75;
	ROUGHNESS = 0.83;
}
