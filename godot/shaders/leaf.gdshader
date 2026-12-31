shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_draw_opaque;

// COLOR.rgb tint variation, COLOR.a baked ambient occlusion, UV2.x wind weight
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float glow = 0.0;
uniform float snow = 0.0;
uniform float wind = 1.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = UV2.x * wind;
	VERTEX.x += (sin(TIME * 1.7 + world_pos.x * 0.21 + world_pos.z * 0.17) * 0.09 + sin(TIME * 5.1 + world_pos.y * 2.0) * 0.02) * w;
	VERTEX.z += cos(TIME * 1.3 + world_pos.z * 0.19) * 0.07 * w;
}

void fragment() {
	vec4 t = texture(leaf_tex, UV);
	// normals point out of the crown on both sides, for soft sky lighting
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	vec3 col = t.rgb * tint * COLOR.rgb;
	col = mix(col, vec3(0.86, 0.9, 0.96), snow * smoothstep(0.25, 0.8, up));
	ALBEDO = col;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.6;
	SPECULAR = 0.35;
	// light passing through thin leaves
	BACKLIGHT = col * vec3(0.95, 1.1, 0.45);
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.45;
	float seed = fract(sin(dot(floor(world_pos * 2.6), vec3(12.99, 78.23, 37.71))) * 43758.55);
	EMISSION = vec3(0.35, 1.0, 0.6) * glow * step(0.94, seed) * 2.2;
}
