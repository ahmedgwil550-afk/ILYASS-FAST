shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float night = 0.0;

varying vec3 wpos;
varying vec3 wnormal;
varying flat float seed;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	seed = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 col = mix(vec3(0.05, 0.055, 0.07), vec3(0.2, 0.19, 0.18), seed);
	float rough = 0.7;
	float metal = 0.0;
	vec3 glow = vec3(0.0);
	if (abs(wnormal.y) < 0.5) {
		float u = wpos.x * abs(wnormal.z) + wpos.z * abs(wnormal.x);
		vec2 g = vec2(u / 2.4, wpos.y / 3.3);
		vec2 f = fract(g);
		float window = step(0.12, f.x) * step(f.x, 0.88) * step(0.2, f.y) * step(f.y, 0.82);
		float r = hash(floor(g) + seed * 91.0);
		float lit = step(0.56, r);
		vec3 lamp = r > 0.86 ? vec3(0.45, 0.75, 1.0) : vec3(1.0, 0.72, 0.38);
		col = mix(col, vec3(0.02, 0.035, 0.06), window);
		rough = mix(rough, 0.06, window);
		metal = window * 0.7;
		// far windows fade into an even glow instead of shimmering
		float fade = smoothstep(120.0, 420.0, length(VERTEX));
		glow = lamp * mix(window * lit, 0.18, fade) * (0.06 + night * 2.4) * (0.5 + r * 0.5);
		float edge = step(0.985, hash(vec2(floor(u / 7.0), seed * 37.0)) ) * step(fract(u / 7.0), 0.05);
		vec3 neon = seed > 0.5 ? vec3(1.0, 0.1, 0.55) : vec3(0.05, 0.85, 1.0);
		glow += neon * edge * (0.4 + night * 4.0);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = glow;
	AO = clamp(0.35 + wpos.y / 14.0, 0.35, 1.0);
}
