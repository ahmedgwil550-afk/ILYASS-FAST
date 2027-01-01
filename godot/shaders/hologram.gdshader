shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// A see-through projection: bright at the edges, crossed by scan lines and a
// faint wire grid. The tail end sways as it swims.

uniform vec3 tint : source_color = vec3(0.25, 0.75, 1.0);

varying vec3 local;

void vertex() {
	local = VERTEX;
	VERTEX.y += sin(TIME * 1.6 - VERTEX.x * 0.42) * 0.65 * clamp((VERTEX.x + 2.0) / 10.0, 0.0, 1.0);
}

void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.0);
	float scan = 0.65 + 0.35 * step(0.5, fract(local.y * 2.6 - TIME * 1.2));
	float wire = max(step(0.93, fract(local.x * 0.9)), step(0.92, fract(atan(local.z, local.y) * 2.6)));
	ALBEDO = tint * (0.1 + rim * 0.85 + wire * 0.45) * scan;
	ALPHA = 0.75;
}
