shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform vec4 stripe_a : source_color = vec4(0.95, 0.48, 0.08, 1.0);
uniform vec4 stripe_b : source_color = vec4(0.12, 0.12, 0.14, 1.0);
uniform float stripe_freq = 1.6;
uniform float wear_amount = 0.25;

varying vec3 v_local;

float hash21(vec2 p) {
	p = fract(p * vec2(91.7, 213.3));
	p += dot(p, p + 17.7);
	return fract(p.x * p.y);
}

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float diag = fract((v_local.x + v_local.y + v_local.z) * stripe_freq);
	float band = step(0.5, diag);
	float grime = hash21(floor(v_local.xz * 6.0));
	vec3 col = mix(stripe_a.rgb, stripe_b.rgb, band);
	col = mix(col, col * 0.55, grime * wear_amount);
	ALBEDO = col;
	ROUGHNESS = 0.72;
	METALLIC = 0.18;
}
