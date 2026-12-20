shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform vec4 sand_light : source_color = vec4(0.78, 0.60, 0.38, 1.0);
uniform vec4 sand_dark : source_color = vec4(0.56, 0.36, 0.22, 1.0);
uniform float ripple_scale = 0.55;

varying vec3 v_local;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 19.19);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float n = noise2d(v_local.xz * 0.14);
	float ripple = 0.5 + 0.5 * sin(v_local.z * ripple_scale + n * 4.2 + v_local.y * 1.4);
	float strata = smoothstep(0.25, 0.85, fract(v_local.y * 0.45 + n * 0.4));
	vec3 col = mix(sand_dark.rgb, sand_light.rgb, clamp(n * 0.6 + ripple * 0.25 + strata * 0.2, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
}
