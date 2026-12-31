shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// COLOR.r baked ambient occlusion
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 moss_color : source_color = vec3(0.12, 0.26, 0.05);
uniform float moss = 0.5;
uniform float snow = 0.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	// stretching the cell noise along the trunk gives long cracks
	vec2 uv = UV * vec2(1.0, 0.45);
	vec4 a = texture(albedo_tex, uv);
	vec4 n = texture(normal_tex, uv);
	vec3 world_normal = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float patchy = texture(albedo_tex, UV * vec2(0.37, 0.21) + vec2(0.31, 0.7)).a;
	float amount = patchy + world_normal.y * 0.3 + world_normal.z * 0.12 - smoothstep(0.5, 4.0, local_pos.y) * 0.22;
	float m = smoothstep(0.66, 0.84, amount) * moss;
	vec3 col = mix(a.rgb * tint * 1.25, moss_color * (0.55 + a.a * 0.9), m);
	col = mix(col, vec3(0.85, 0.89, 0.95), snow * smoothstep(0.35, 0.75, world_normal.y));
	ALBEDO = col;
	NORMAL_MAP = n.rgb;
	NORMAL_MAP_DEPTH = 1.6;
	ROUGHNESS = mix(n.a, 0.98, m);
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.5;
}
