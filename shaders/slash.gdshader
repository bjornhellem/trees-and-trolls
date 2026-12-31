shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "noise.gdshaderinc"
// A swipe through the air: UV.x along the arc, UV.y across it.
uniform vec4 color : source_color = vec4(1.0);
uniform float t = 0.0;
uniform float claws = 0.0;
void fragment() {
	float head = t * 1.7;
	float a = smoothstep(head - 0.75, head, UV.x) * (1.0 - smoothstep(head, head + 0.03, UV.x));
	float across = sin(UV.y * 3.14159);
	float lines = mix(0.15 + 1.2 * smoothstep(0.3, 0.75, noise(vec3(UV.x * 2.0, UV.y * 15.0, 1.0))), pow(abs(sin(UV.y * 9.42)), 3.0) * 1.3, claws);
	ALBEDO = color.rgb;
	ALPHA = clamp(a * across * lines * color.a * smoothstep(0.0, 0.12, UV.x) * (1.0 - smoothstep(0.7, 1.0, t)), 0.0, 1.0);
}
