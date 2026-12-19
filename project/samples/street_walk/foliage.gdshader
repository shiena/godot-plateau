shader_type spatial;
render_mode cull_disabled;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wind = sin(1.4 * TIME + world.x * 0.7) + sin(2.7 * TIME + world.z * 1.6);
	VERTEX.xz += vec2(0.014, 0.009) * wind;
}

void fragment() {
	vec3 leaf = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		leaf = pow(leaf,vec3(2.2));
	}
	ALBEDO = leaf;
	EMISSION = leaf * 0.085;
	ROUGHNESS = 0.92;
}
