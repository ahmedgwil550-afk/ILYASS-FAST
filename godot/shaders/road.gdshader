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

	ALBEDO = col;
	NORMAL_MAP = nmap;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	AO = 1.0 - 0.45 * smoothstep(half_width + 0.3, half_width + 1.2, abs(d));
	AO_LIGHT_AFFECT = 0.35;
}
