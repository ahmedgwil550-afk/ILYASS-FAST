shader_type sky;

// HDR sky: the sun disc is far brighter than white so it shows in reflections.
uniform vec3 top_day : source_color = vec3(0.18, 0.4, 0.78);
uniform vec3 horizon_day : source_color = vec3(0.72, 0.83, 0.94);
uniform vec3 top_dusk : source_color = vec3(0.15, 0.16, 0.4);
uniform vec3 horizon_dusk : source_color = vec3(1.0, 0.46, 0.2);
uniform vec3 top_night : source_color = vec3(0.004, 0.008, 0.03);
uniform vec3 horizon_night : source_color = vec3(0.035, 0.055, 0.12);
uniform vec3 ground : source_color = vec3(0.22, 0.2, 0.18);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float night = 0.0;
uniform float cloudiness = 0.45;
uniform float drift = 0.0;
uniform float overcast = 0.0; // a low rain cloud lid that hides the sun

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 45.164))) * 43758.5453);
}

void sky() {
	vec3 dir = EYEDIR;
	float h = clamp(dir.y, 0.0, 1.0);
	float to_dusk = smoothstep(0.0, 0.55, night);
	float dark = smoothstep(0.45, 1.0, night);
	vec3 top = mix(mix(top_day, top_dusk, to_dusk), top_night, dark);
	vec3 hor = mix(mix(horizon_day, horizon_dusk, to_dusk), horizon_night, dark);
	vec3 col = mix(hor, top, pow(h, 0.55));

	float sun_amount = 0.0;
	if (LIGHT0_ENABLED) {
		sun_amount = max(dot(dir, LIGHT0_DIRECTION), 0.0);
		vec3 sun = LIGHT0_COLOR * LIGHT0_ENERGY;
		col += sun * pow(sun_amount, 9.0) * 0.22 * (1.0 - dark);
		col += sun * pow(sun_amount, 600.0) * 3.0 * (1.0 - dark * 0.8);
		// sun by day, moon at night
		col += sun * smoothstep(0.99985, 0.99993, sun_amount) * mix(34.0, 16.0, dark);
	}

	vec2 uv = dir.xz / (max(dir.y, 0.0) + 0.16) * 0.11 + vec2(drift, drift * 0.37);
	float n = texture(noise_tex, uv).r * 0.65 + texture(noise_tex, uv * 2.9).r * 0.35;
	float cover = smoothstep(1.0 - cloudiness, 1.0 - cloudiness + 0.28, n) * smoothstep(0.0, 0.14, dir.y);
	vec3 lit = mix(vec3(1.05), horizon_dusk * 1.25, to_dusk);
	vec3 cloud = mix(lit, hor * 0.9, smoothstep(0.55, 0.9, n) * 0.6);
	cloud = mix(cloud, horizon_night * 1.6, dark);
	cloud += LIGHT0_COLOR * pow(sun_amount, 14.0) * 0.55 * (1.0 - dark);
	col = mix(col, cloud, cover * 0.88);

	if (dark > 0.01 && dir.y > 0.0) {
		vec3 p = dir * 220.0;
		float s = hash(floor(p));
		float star = step(0.9965, s) * smoothstep(0.45, 0.05, length(fract(p) - 0.5));
		col += vec3(star) * dark * 3.0 * (1.0 - cover);
	}
	if (overcast > 0.0) {
		vec3 lid = mix(hor, top, pow(h, 0.8)) * (0.84 + 0.34 * n);
		col = mix(col, mix(hor, lid, smoothstep(0.02, 0.18, dir.y)), overcast);
	}
	if (dir.y < 0.0) {
		col = mix(hor, ground * (1.0 - dark * 0.95), smoothstep(0.0, 0.25, -dir.y));
	}
	COLOR = col;
}
