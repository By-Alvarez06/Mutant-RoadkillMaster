shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform vec4 wall_color : source_color = vec4(0.24, 0.26, 0.30, 1.0);
uniform vec4 grime_color : source_color = vec4(0.11, 0.11, 0.12, 1.0);
uniform vec4 window_dark : source_color = vec4(0.06, 0.08, 0.11, 1.0);
uniform vec4 window_lit : source_color = vec4(0.95, 0.68, 0.26, 1.0);
uniform float grime_height = 5.0;

varying vec3 v_local;
varying vec3 v_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(234.12, 789.34));
	p += dot(p, p + 33.41);
	return fract(p.x * p.y);
}

void vertex() {
	v_local = VERTEX;
	v_normal = NORMAL;
}

void fragment() {
	vec2 wall_uv = (abs(v_normal.x) > 0.5) ? vec2(v_local.z, v_local.y) : vec2(v_local.x, v_local.y);
	vec2 cell = floor(wall_uv * vec2(0.32, 0.28));
	vec2 f = fract(wall_uv * vec2(0.32, 0.28));

	float panel_var = hash21(cell * 0.5);
	vec3 col = wall_color.rgb * (0.85 + panel_var * 0.28);

	// Procedural windows above ground floor
	float in_win_x = step(0.22, f.x) * step(f.x, 0.78);
	float in_win_y = step(0.24, f.y) * step(f.y, 0.78);
	float top_mask = step(0.2, 1.0 - abs(v_normal.y));
	float above_ground = step(-2.0, wall_uv.y);
	float win_mask = in_win_x * in_win_y * top_mask * above_ground;

	float lit_seed = hash21(cell + vec2(17.0, 9.0));
	float is_lit = step(0.84, lit_seed);
	vec3 win_col = mix(window_dark.rgb, window_lit.rgb, is_lit);
	col = mix(col, win_col, win_mask * 0.92);

	// Bottom grime / scorch
	float grime_t = 1.0 - smoothstep(0.0, grime_height, v_local.y + 8.0);
	col = mix(col, grime_color.rgb, grime_t * 0.65);

	ALBEDO = col;
	EMISSION = window_lit.rgb * (win_mask * is_lit * 0.65);
	ROUGHNESS = mix(0.88, 0.25, win_mask * (1.0 - is_lit * 0.5));
	METALLIC = 0.05;
}
