shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "noise.gdshaderinc"
// Clear in the middle and bright at the edge, so you still see who is inside.
uniform vec4 color : source_color = vec4(0.6, 0.85, 1.0, 1.0);
uniform float hit = 0.0;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.6);
	float n = noise(at * 3.5 + vec3(0.0, TIME * 0.7, 0.0));
	float vein = smoothstep(0.06, 0.0, abs(n - 0.5));
	ALBEDO = color.rgb * (1.0 + 0.4 * vein);
	ALPHA = clamp((rim * 0.75 + vein * 0.16 + 0.05 + hit * 0.4) * color.a, 0.0, 1.0);
}
