shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// UV.x is metres from the centre line, UV.y metres along the lap.
// COLOR: r ice, g wet, b start line, a kerb.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ice_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ice_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float half_width = 8.0;
uniform float wetness = 0.0;
uniform float snow = 0.0;
uniform float dust = 0.0;
uniform vec3 dust_color : source_color = vec3(0.75, 0.55, 0.33);
// the planar reflection drawn by water.gd, and how hard it is raining
uniform sampler2D mirror_tex : source_color, filter_linear, repeat_disable;
uniform float mirror_on = 0.0;
uniform float rain = 0.0;

vec2 hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// rings from raindrops: one drop at a time in every cell
vec2 ripples(vec2 p, float t) {
	vec2 cell = floor(p);
	vec2 h = hash2(cell);
	float phase = fract(t * (1.1 + h.y * 0.5) + h.x);
	vec2 to = fract(p) - (0.3 + h * 0.4);
	float len = length(to);
	float ring = smoothstep(0.05, 0.0, abs(len - phase * 0.3)) * (1.0 - phase);
	return to / max(len, 0.001) * ring;
}

void fragment() {
	float d = UV.x;
	float s = UV.y;
	vec2 uv = UV * 0.23;
	vec4 a = texture(albedo_tex, uv);
	vec4 n = texture(normal_tex, uv);
	float macro = texture(noise_tex, UV * 0.011).r;
	float patches = texture(noise_tex, UV * 0.047 + vec2(0.37, 0.11)).r;
	vec3 col = a.rgb * mix(0.72, 1.25, macro);
	float rough = clamp(n.a + (patches - 0.5) * 0.35, 0.05, 1.0);
	vec3 nmap = n.rgb;

	// rubbered-in racing line and tyre tracks
	float centre = sin(s * 0.017) * 2.8;
	float line = exp(-pow((d - centre) / 2.0, 2.0));
	float tracks = exp(-pow((abs(d - centre) - 0.82) / 0.18, 2.0)) * smoothstep(0.45, 0.62, texture(noise_tex, vec2(0.13, s * 0.006)).r);
	col *= 1.0 - line * 0.22 - tracks * 0.35;
	rough = mix(rough, 0.42, clamp(line * 0.55 + tracks * 0.5, 0.0, 1.0));

	float wear = smoothstep(0.2, 0.55, texture(noise_tex, UV * 0.19).r);
	float edge = step(half_width - 0.55, abs(d)) * step(abs(d), half_width - 0.28);
	float dash = step(abs(d), 0.09) * step(fract(s / 9.0), 0.45);
	float mark = max(edge, dash) * mix(0.55, 1.0, wear) * (1.0 - COLOR.a);
	col = mix(col, vec3(0.78, 0.79, 0.76), mark);
	rough = mix(rough, 0.36, mark);

	if (COLOR.b > 0.5) {
		float check = mod(floor(d / 1.0) + floor(s / 1.0), 2.0);
		col = mix(vec3(0.02), vec3(0.85), check);
		rough = 0.35;
	}
	if (COLOR.a > 0.5) {
		float stripe = step(0.5, fract(s / 4.0));
		col = mix(vec3(0.62, 0.03, 0.02), vec3(0.85), stripe) * mix(0.75, 1.0, wear);
		rough = 0.45;
	}

	float wet = max(wetness, COLOR.g);
	float puddle = smoothstep(0.53, 0.6, texture(noise_tex, UV * 0.026).r) * wet;
	rough = mix(rough, rough * 0.4, wet * 0.8);
	col *= 1.0 - wet * 0.28;
	rough = mix(rough, 0.02, puddle);
	col *= 1.0 - puddle * 0.45;
	nmap = mix(nmap, vec3(0.5, 0.5, 1.0), puddle);

	vec2 drops = vec2(0.0);
	if (rain > 0.0) {
		float close_by = smoothstep(32.0, 9.0, length(VERTEX));
		if (close_by > 0.0) {
			drops = (ripples(UV * 2.2, TIME) + ripples(UV * 2.9 + 13.7, TIME * 0.93)) * rain * close_by;
			nmap.xy += drops * 0.22;
		}
	}

	if (COLOR.r > 0.001) {
		vec4 ia = texture(ice_albedo, UV * 0.09);
		vec4 in_ = texture(ice_normal, UV * 0.09);
		float cover = clamp(COLOR.r * (0.75 + (patches - 0.5) * 1.2), 0.0, 1.0);
		col = mix(col, ia.rgb, cover * 0.88);
		rough = mix(rough, in_.a, cover);
		nmap = mix(nmap, in_.rgb, cover);
	}

	float drift = smoothstep(half_width - 2.6, half_width + 0.5, abs(d) + (patches - 0.5) * 3.5);
	col = mix(col, vec3(0.86, 0.9, 0.97), snow * drift);
	rough = mix(rough, 0.55, snow * drift);
	col = mix(col, dust_color * (0.8 + a.r), dust * drift * 0.85);
	rough = mix(rough, 0.92, dust * drift);

	// the water film: a mirror in puddles, long smeared streaks on wet tarmac
	float film = wet * mix(0.62 + 0.38 * smoothstep(0.35, 0.65, patches), 1.0, puddle) * (1.0 - COLOR.r);
	float specular = 0.5;
	if (mirror_on > 0.5 && film > 0.01) {
		vec2 at = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y);
		at += drops * 0.012 + (n.rg - 0.5) * 0.018 * (1.0 - puddle);
		float spread = mix(0.017, 0.0022, puddle);
		// a little noise hides the steps between taps
		float jitter = fract(sin(dot(UV, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
		vec3 sum = vec3(0.0);
		float total = 0.0;
		for (int i = -3; i <= 3; i++) {
			float weight = 1.0 - abs(float(i)) * 0.22;
			vec2 tap = at + vec2(jitter * spread * 0.3, (float(i) + jitter * 0.8) * spread);
			sum += textureLod(mirror_tex, clamp(tap, vec2(0.002), vec2(0.998)), 0.0).rgb * weight;
			total += weight;
		}
		sum /= total;
		// the mirror image is not HDR: give lamps and neon their punch back
		float bright = max(max(sum.r, sum.g), sum.b);
		sum *= 1.0 + smoothstep(0.6, 1.0, bright) * 1.3;
		float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fresnel = pow(1.0 - facing, 4.0);
		float strength = clamp(0.16 + fresnel * 0.9 + puddle * 0.18, 0.0, 0.92) * film;
		EMISSION = sum * strength;
		col *= 1.0 - strength * 0.6;
		specular = mix(0.5, 0.06, film);
	}

	ALBEDO = col;
	NORMAL_MAP = nmap;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = rough;
	SPECULAR = specular;
	AO = 1.0 - 0.45 * smoothstep(half_width + 0.3, half_width + 1.2, abs(d));
	AO_LIGHT_AFFECT = 0.35;
}
