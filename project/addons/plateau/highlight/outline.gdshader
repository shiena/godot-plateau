shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D silhouette : filter_linear, repeat_disable;
uniform vec4 line_color : source_color;
uniform float line_width;

void fragment() {
	// Draw on the selected geometry so the main depth buffer hides occluded edges.
	vec2 step_uv = line_width / vec2(textureSize(silhouette, 0));
	float interior = 1.0;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * PI * 0.25;
		interior = min(interior, texture(silhouette, SCREEN_UV + step_uv * vec2(cos(angle), sin(angle))).a);
	}
	ALBEDO = line_color.rgb;
	ALPHA = line_color.a * (1.0 - interior);
}
