shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D reflection_tex : source_color, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float use_reflection = 0.0;
uniform vec3 shallow : source_color = vec3(0.1, 0.45, 0.45);
uniform vec3 deep : source_color = vec3(0.01, 0.08, 0.14);
uniform float swell = 0.0;
uniform float ripple = 0.35;
uniform float foam_amount = 1.0;
uniform float opacity = 1.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(world_pos.x * 0.11 + TIME * 1.3) + sin(world_pos.z * 0.083 - TIME * 1.05) * 0.8;
	VERTEX.y += wave * swell;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 a = texture(normal_tex, p * 0.075 + TIME * vec2(0.021, 0.013)).rgb * 2.0 - 1.0;
	vec3 b = texture(normal_tex, p * 0.21 - TIME * vec2(0.017, 0.033)).rgb * 2.0 - 1.0;
	vec2 slope = (a.xy + b.xy) * ripple;
	vec3 world_normal = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);

	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float thickness = max(VERTEX.z - behind.z / behind.w, 0.0);
	float fres = 0.03 + 0.97 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	float depth_mix = clamp(thickness / 2.5, 0.0, 1.0);

	vec3 refracted = texture(screen_tex, SCREEN_UV + slope * 0.035 * clamp(thickness, 0.0, 1.0)).rgb;
	vec3 body = mix(refracted * mix(vec3(1.0), shallow * 1.8, 0.65), deep, depth_mix);
	float foam = (1.0 - smoothstep(0.02, 0.22, thickness)) * smoothstep(0.1, 0.6, a.x + b.y + 0.4) * foam_amount;

	ALBEDO = vec3(foam * 0.75);
	ROUGHNESS = mix(0.025, 0.6, foam);
	SPECULAR = 0.5;
	vec3 light = body * (1.0 - fres);
	if (use_reflection > 0.5) {
		vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + slope * 0.06;
		light += texture(reflection_tex, clamp(uv, vec2(0.001), vec2(0.999))).rgb * clamp(fres * 1.6 + 0.05, 0.0, 0.95);
		SPECULAR = 0.3;
	}
	EMISSION = light;
	ALPHA = clamp(0.25 + thickness * 4.0, 0.0, 1.0) * opacity;
}
