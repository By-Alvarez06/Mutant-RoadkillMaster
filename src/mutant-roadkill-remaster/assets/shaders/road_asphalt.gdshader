shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform vec4 base_asphalt : source_color = vec4(0.16, 0.17, 0.20, 1.0);
uniform vec4 dust_color : source_color = vec4(0.56, 0.44, 0.30, 1.0);
uniform vec4 line_center_color : source_color = vec4(0.92, 0.72, 0.18, 1.0);
uniform vec4 line_edge_color : source_color = vec4(0.76, 0.78, 0.80, 1.0);
uniform float desert_dust_mix : hint_range(0.0, 1.0) = 0.0;
uniform float road_half_width = 12.0;
uniform bool flip_axis = false;
uniform bool show_markings = true;

varying vec3 v_local;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float lat = flip_axis ? v_local.z : v_local.x;
	float fwd = flip_axis ? v_local.x : v_local.z;

	float grain = noise2d(vec2(lat * 3.5, fwd * 3.5));
	float macro = noise2d(vec2(lat * 0.35, fwd * 0.25));
	float crack_band = abs(noise2d(vec2(lat * 1.1, fwd * 0.55)) - 0.5);
	float crack = 1.0 - smoothstep(0.015, 0.045, crack_band);

	vec3 col = base_asphalt.rgb * (0.86 + grain * 0.24) * (0.9 + macro * 0.16);
	col = mix(col, col * 0.45, crack * 0.65);

	// Subtle tire tracks along left/right lanes
	float track_l = exp(-pow((lat + 4.2) * 0.55, 2.0));
	float track_r = exp(-pow((lat - 4.2) * 0.55, 2.0));
	float tracks = clamp(track_l + track_r, 0.0, 1.0);
	col = mix(col, col * 0.72, tracks * 0.42);

	// Edge dust + desert sand drift
	float edge_t = smoothstep(road_half_width - 4.5, road_half_width, abs(lat));
	float sand_noise = mix(0.65, 1.0, macro);
	col = mix(col, dust_color.rgb * sand_noise, clamp(desert_dust_mix * 0.62 + edge_t * (0.28 + 0.52 * desert_dust_mix), 0.0, 0.88));

	if (show_markings) {
		// Center double/dashed yellow line
		float dash = step(0.42, fract(fwd * 0.10));
		float center_line = (1.0 - smoothstep(0.14, 0.26, abs(lat))) * dash;
		// Side lane dashes
		float side_dash_l = (1.0 - smoothstep(0.10, 0.18, abs(lat + 6.0))) * step(0.55, fract(fwd * 0.08));
		float side_dash_r = (1.0 - smoothstep(0.10, 0.18, abs(lat - 6.0))) * step(0.55, fract(fwd * 0.08));
		// Shoulder solid weathered lines
		float shoulder = 1.0 - smoothstep(0.14, 0.24, abs(abs(lat) - (road_half_width - 1.15)));

		float wear = 0.65 + 0.35 * grain;
		col = mix(col, line_center_color.rgb, center_line * wear * 0.90);
		col = mix(col, line_edge_color.rgb, clamp(side_dash_l + side_dash_r + shoulder, 0.0, 1.0) * wear * 0.82);
	}

	ALBEDO = col;
	ROUGHNESS = mix(0.84, 0.96, desert_dust_mix);
	METALLIC = 0.02;
}
