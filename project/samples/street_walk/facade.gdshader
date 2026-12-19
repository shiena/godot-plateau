shader_type spatial;
render_mode cull_disabled;

varying vec3 wall;
varying vec3 axis;

float random_cell(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898,78.233))) * 43758.54);
}

void vertex() {
	wall = VERTEX;
	axis = NORMAL;
}

void fragment() {
	float kind = COLOR.r;
	float u = dot(wall.xz, vec2(axis.z, -axis.x));
	float h = max(wall.y, 0.0);
	float lobby = 1.0 - step(4.4, h);
	vec2 cell = vec2(u / (1.35 + kind * 0.95), (h - 4.4) / (3.1 + 0.55 * kind));
	cell.y = mix(cell.y, h / 4.4, lobby);
	vec2 uv = fract(cell);
	vec2 edge = min(uv, 1.0 - uv);
	float curtain = step(0.55, kind);
	vec2 margin = mix(vec2(0.09, 0.19), vec2(0.018, 0.07), max(lobby, curtain));
	vec2 aa = clamp(fwidth(cell), vec2(0.001), vec2(0.25));
	vec2 pane = smoothstep(margin - aa, margin + aa, edge);
	float glass = pane.x * pane.y;
	float window = random_cell(floor(cell));
	float column = step(0.92, fract(cell.x * 0.2));
	float shadow = smoothstep(0.0, 0.8, uv.y);
	vec3 stone = mix(vec3(0.56,0.55,0.51), vec3(0.32,0.39,0.46), kind);
	stone *= (0.78 + 0.22 * shadow) * (1.0 - column * 0.16);
	stone *= mix(0.77, 1.0, step(0.025, uv.y));
	float skyline = random_cell(vec2(floor(u / 11.0), kind));
	vec3 reflection = mix(vec3(0.035,0.095,0.14), vec3(0.35,0.56,0.70),
			smoothstep(7.0 + 22.0 * skyline, 32.0 + 25.0 * skyline, h));
	reflection *= (0.65 + 0.46 * window) * (0.6 + shadow * 0.4);
	float warm = step(0.92 - lobby * 0.17, window);
	vec3 lit = vec3(1.0,0.65,0.32) * warm;
	float vertical = 1.0 - step(0.6, abs(axis.y));
	ALBEDO = mix(stone, reflection * 0.62, glass * vertical);
	ALBEDO *= smoothstep(0., 4., h) * 0.42 + 0.58;
	EMISSION = (reflection * 0.22 + lit * 0.72) * glass * vertical;
	ROUGHNESS = mix(0.88, 0.26, glass * vertical);
	METALLIC = 0.19 * glass;
}
