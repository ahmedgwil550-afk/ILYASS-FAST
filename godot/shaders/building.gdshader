shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// City facades. Each instance says which style it is, how many windows are
// lit, its accent colour and a random seed.

uniform float night = 0.0;

varying vec3 wpos;
varying vec3 wnormal;
varying flat vec4 facade; // style / 4, lit share, accent hue, seed

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	facade = INSTANCE_CUSTOM;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec3 accent(float h) {
	return clamp(abs(fract(h + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

void fragment() {
	int style = int(facade.r * 4.0 + 0.5);
	float seed = facade.a;
	// window cell and glass share of it, per style
	vec2 cell = vec2(2.6, 3.6);
	vec4 pane = vec4(0.04, 0.96, 0.1, 0.9);
	vec3 wall = mix(vec3(0.07, 0.09, 0.13), vec3(0.12, 0.13, 0.17), seed);
	float rough = 0.35;
	float metal = 0.45;
	if (style == 1) {
		cell = vec2(2.4, 3.3);
		pane = vec4(0.12, 0.88, 0.2, 0.82);
		wall = mix(vec3(0.06, 0.055, 0.075), vec3(0.2, 0.16, 0.19), seed);
		rough = 0.65;
		metal = 0.05;
	} else if (style == 2) {
		cell = vec2(3.2, 3.1);
		pane = vec4(0.24, 0.76, 0.3, 0.8);
		wall = mix(vec3(0.3, 0.2, 0.15), vec3(0.42, 0.38, 0.33), seed);
		rough = 0.85;
		metal = 0.0;
	} else if (style == 3) {
		cell = vec2(5.0, 4.0);
		pane = vec4(0.15, 0.85, 0.55, 0.8);
		wall = mix(vec3(0.18, 0.2, 0.22), vec3(0.3, 0.24, 0.18), seed);
		rough = 0.6;
		metal = 0.3;
	}
	vec3 col = wall;
	vec3 glow = vec3(0.0);
	if (abs(wnormal.y) < 0.5) {
		float u = wpos.x * abs(wnormal.z) + wpos.z * abs(wnormal.x);
		vec2 grid = vec2(u / cell.x, wpos.y / cell.y);
		vec2 f = fract(grid);
		float window = step(pane.x, f.x) * step(f.x, pane.y) * step(pane.z, f.y) * step(f.y, pane.w);
		// ledges and corrugation catch the light differently
		if (style == 2) {
			col *= 1.0 - 0.45 * step(f.y, 0.1);
		} else if (style == 3) {
			col *= 0.85 + 0.15 * step(0.5, fract(u / 0.6));
		}
		float r = hash(floor(grid) + seed * 91.0);
		float lit = step(1.0 - facade.g, r);
		vec3 lamp = fract(r * 7.0) > 0.7 ? vec3(0.5, 0.75, 1.0) : vec3(1.0, 0.72, 0.4);
		col = mix(col, vec3(0.018, 0.03, 0.055), window);
		rough = mix(rough, 0.05, window);
		metal = mix(metal, 0.7, window);
		// far windows melt into an even glow instead of shimmering
		float far_away = smoothstep(130.0, 420.0, length(VERTEX));
		glow = lamp * mix(window * lit, facade.g * 0.4, far_away) * (0.05 + night * 1.7) * (0.45 + r * 0.55);
		if (wpos.y < 4.2) {
			// ground floor: shop windows, lobby glass or loading doors
			float bay = fract(u / 4.5);
			float glass = step(0.08, bay) * step(bay, 0.92) * step(0.45, wpos.y) * step(wpos.y, 3.2);
			float shop = hash(vec2(floor(u / 4.5), seed * 53.0));
			col = mix(wall * 0.7, style == 3 ? vec3(0.12, 0.13, 0.14) : vec3(0.02, 0.03, 0.04), glass);
			rough = mix(0.6, style == 3 ? 0.7 : 0.08, glass);
			vec3 shine = shop > 0.55 ? accent(fract(facade.b + shop)) : vec3(1.0, 0.82, 0.55);
			glow = style == 3 ? vec3(0.0) : shine * glass * step(0.25, shop) * (0.08 + night * 1.1);
		}
		if (style == 1) {
			float edge = step(0.97, hash(vec2(floor(u / 6.0), seed * 37.0))) * step(fract(u / 6.0), 0.045);
			glow += accent(facade.b) * edge * (0.3 + night * 3.5);
		} else if (style == 0) {
			float band = step(0.95, fract(wpos.y / 21.6 + seed));
			glow += accent(facade.b) * band * (0.1 + night * 1.4);
		}
	} else {
		col = wall * 0.55;
		rough = 0.8;
		metal = 0.1;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = glow;
	// darker near the street, where the surroundings block the sky
	AO = clamp(0.4 + wpos.y / 16.0, 0.4, 1.0);
}
