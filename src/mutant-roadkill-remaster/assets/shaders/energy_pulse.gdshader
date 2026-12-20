shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 glow_color : source_color = vec4(0.20, 0.92, 1.0, 1.0);
uniform float pulse_speed = 6.0;
uniform float emission_strength = 2.2;
uniform float alpha_base = 0.78;
uniform bool additive_look = true;

varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float wave = 0.65 + 0.35 * sin(TIME * pulse_speed + v_local.y * 4.0 + v_local.x * 2.5);
	ALBEDO = glow_color.rgb * emission_strength * wave;
	ALPHA = clamp(alpha_base * wave, 0.15, 1.0);
}
