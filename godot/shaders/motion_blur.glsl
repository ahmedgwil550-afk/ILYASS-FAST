#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rgba16f, set = 0, binding = 0) uniform restrict writeonly image2D out_image;
layout(set = 0, binding = 1) uniform sampler2D color_tex;
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(set = 0, binding = 3) uniform sampler2D velocity_tex;

layout(push_constant, std430) uniform Params {
	mat4 reproject;
	vec2 size;
	float strength;
	float samples;
	float mode;
	float pad0;
	float pad1;
	float pad2;
}
pc;

void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	if (pixel.x >= int(pc.size.x) || pixel.y >= int(pc.size.y)) {
		return;
	}
	vec2 uv = (vec2(pixel) + 0.5) / pc.size;
	vec4 base = textureLod(color_tex, uv, 0.0);
	if (pc.mode > 0.5) {
		imageStore(out_image, pixel, base);
		return;
	}
	vec2 velocity = textureLod(velocity_tex, uv, 0.0).xy;
	if (velocity.x <= -0.999) {
		// no motion vector here: only the camera moved
		float depth = textureLod(depth_tex, uv, 0.0).r;
		vec4 ndc = vec4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 1.0 - 2.0 * depth, 1.0);
		vec4 previous = pc.reproject * ndc;
		vec2 previous_uv = vec2(previous.x, -previous.y) / previous.w * 0.5 + 0.5;
		velocity = uv - previous_uv;
	}
	velocity *= pc.strength;
	float len = length(velocity);
	if (len > 0.035) {
		velocity *= 0.035 / len;
	}
	int count = int(pc.samples);
	if (len * pc.size.x < 1.5 || count < 2) {
		imageStore(out_image, pixel, base);
		return;
	}
	float jitter = fract(52.9829189 * fract(dot(vec2(pixel), vec2(0.06711056, 0.00583715)))) - 0.5;
	vec3 sum = vec3(0.0);
	for (int i = 0; i < count; i++) {
		float t = (float(i) + jitter) / float(count - 1) - 0.5;
		sum += textureLod(color_tex, uv + velocity * t, 0.0).rgb;
	}
	imageStore(out_image, pixel, vec4(sum / float(count), base.a));
}
