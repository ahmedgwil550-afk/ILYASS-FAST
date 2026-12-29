shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform vec4 deep_color : source_color = vec4(0.025, 0.16, 0.22, 0.88);
uniform vec4 shallow_color : source_color = vec4(0.12, 0.39, 0.46, 0.92);
uniform float wave_scale = 0.045;
uniform float wave_speed = 0.38;
uniform float roughness_value = 0.16;

void vertex() {
	float wave_a = sin(VERTEX.x * 0.035 + TIME * wave_speed) * cos(VERTEX.z * 0.026 - TIME * wave_speed * 0.7);
	float wave_b = sin((VERTEX.x + VERTEX.z) * 0.045 - TIME * wave_speed * 0.48);
	VERTEX.y += (wave_a + wave_b * 0.35) * 0.09;
}

void fragment() {
	vec2 uv = UV * 24.0;
	float wave_a = sin(uv.x * 1.7 + TIME * wave_speed) * cos(uv.y * 1.1 - TIME * wave_speed * 0.7);
	float wave_b = sin((uv.x + uv.y) * 2.3 - TIME * wave_speed * 0.48);
	float ripple = (wave_a + wave_b * 0.35) * 0.5;
	float fresnel = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 2.6);
	ALBEDO = mix(deep_color.rgb, shallow_color.rgb, clamp(0.42 + ripple * 0.23 + fresnel * 0.26, 0.0, 1.0));
	ROUGHNESS = roughness_value;
	METALLIC = 0.24;
	ALPHA = mix(deep_color.a, shallow_color.a, fresnel * 0.45);
	NORMAL = normalize(NORMAL + vec3(cos(uv.x * 1.7 + TIME) * wave_scale, 0.0, sin(uv.y * 1.4 - TIME) * wave_scale));
}
