shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "noise.gdshaderinc"
// Air pushed straight ahead by a fist: UV.x around, UV.y from the shoulder (0) to the fist (1).
uniform vec4 color : source_color = vec4(1.0);
uniform float t = 0.0;
uniform float seed = 0.0;
void fragment() {
	float a = UV.x * 6.28318;
	float n = noise(vec3(cos(a) * 3.2, sin(a) * 3.2, UV.y * 1.2 - t * 2.0 + seed));
	float head = min(1.0, t * 3.0);
	float tail = clamp(t * 1.5 - 0.5, 0.0, 1.0);
	float along = smoothstep(tail - 0.05, tail + 0.55, UV.y) * (1.0 - smoothstep(head - 0.04, head, UV.y - 0.02));
	ALBEDO = color.rgb;
	ALPHA = clamp(smoothstep(0.45, 0.72, n) * along * color.a * (1.0 - smoothstep(0.55, 1.0, t)), 0.0, 1.0);
}
