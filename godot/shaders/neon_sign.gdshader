shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Shop signs: each instance carries its own colour.

uniform float night = 0.0;

varying flat vec3 tone;
varying vec3 wpos;

void vertex() {
	tone = INSTANCE_CUSTOM.rgb;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// stacked tubes with dark gaps between the letters
	float cell = fract(wpos.y / 1.25);
	float lit = step(0.16, cell) * step(cell, 0.86);
	ALBEDO = tone * 0.12;
	ROUGHNESS = 0.35;
	EMISSION = tone * lit * (0.5 + night * 3.0);
}
