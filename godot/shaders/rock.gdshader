shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float strata = 0.0;
uniform float snow = 0.0;
uniform float scale = 0.13;

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w = pow(abs(normalize(wnormal)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 p = wpos * scale;
	vec4 ax = texture(albedo_tex, p.zy);
	vec4 ay = texture(albedo_tex, p.xz);
	vec4 az = texture(albedo_tex, p.xy);
	vec4 nx = texture(normal_tex, p.zy);
	vec4 ny = texture(normal_tex, p.xz);
	vec4 nz = texture(normal_tex, p.xy);
	vec3 col = (ax.rgb * w.x + ay.rgb * w.y + az.rgb * w.z) * tint;
	float rough = nx.a * w.x + ny.a * w.y + nz.a * w.z;
	float height = ax.a * w.x + ay.a * w.y + az.a * w.z;

	// whiteout blend of the three projected normal maps, in world space
	vec3 tx = nx.rgb * 2.0 - 1.0;
	vec3 ty = ny.rgb * 2.0 - 1.0;
	vec3 tz = nz.rgb * 2.0 - 1.0;
	vec3 n = normalize(wnormal
		+ vec3(0.0, tx.y, tx.x) * w.x * 1.4
		+ vec3(ty.x, 0.0, ty.y) * w.y * 1.4
		+ vec3(tz.x, tz.y, 0.0) * w.z * 1.4);

	float band = sin(wpos.y * 1.5 + height * 2.0) * 0.2 + sin(wpos.y * 4.3) * 0.09;
	col *= 1.0 + band * strata;
	float cap = snow * smoothstep(0.45, 0.8, n.y + (height - 0.5) * 0.5);
	col = mix(col, vec3(0.86, 0.9, 0.97), cap);
	rough = mix(rough, 0.6, cap);

	ALBEDO = col;
	ROUGHNESS = rough;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	AO = clamp(0.5 + height * 0.45 + n.y * 0.25, 0.35, 1.0);
	AO_LIGHT_AFFECT = 0.4;
}
