shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "noise.gdshaderinc"
// Turning wind on a round shape. up = 1 makes it stream upwards, as for a pillar of light.
uniform vec4 color : source_color = vec4(1.0);
uniform float spin = 5.0;
uniform float up = 0.0;
uniform float fade = 1.0;
void fragment() {
	float a = UV.x * 6.28318 + TIME * spin + UV.y * 5.0 * (1.0 - up);
	float n = noise(vec3(cos(a) * 1.6, sin(a) * 1.6, UV.y * mix(6.0, 1.5, up) + TIME * up * 5.0));
	float m = noise(vec3(cos(a) * 4.0, sin(a) * 4.0, UV.y * mix(14.0, 3.0, up) + TIME * up * 7.0));
	float rim = abs(dot(NORMAL, VIEW));
	ALBEDO = color.rgb * (0.8 + 0.5 * m);
	ALPHA = clamp(smoothstep(0.42, 0.8, n * 0.7 + m * 0.45), 0.0, 1.0) * color.a * fade * smoothstep(0.0, mix(0.35, 0.9, up), rim)
		* smoothstep(0.0, mix(0.15, 0.6, up), UV.y) * (1.0 - smoothstep(0.88, 1.0, UV.y));
}
