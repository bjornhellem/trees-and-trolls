shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "noise.gdshaderinc"
// A ring that runs outwards over a flat square. t goes from 0 to 1; stay keeps it as a marked circle.
uniform vec4 color : source_color = vec4(1.0);
uniform float t = 0.0;
uniform float stay = 0.0;
uniform float seed = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	vec2 dir = p / max(d, 0.001);
	float edge = mix(sqrt(t), 1.0, stay);
	float n = noise(vec3(dir * 5.0, seed + TIME * 0.4 * stay)) * 0.7 + noise(vec3(p * 9.0, seed)) * 0.5;
	float wide = mix(0.24, 0.10, stay);
	float band = smoothstep(edge - wide, edge - 0.02, d) * (1.0 - smoothstep(edge - 0.02, edge, d));
	float inside = stay * (1.0 - smoothstep(0.9, 1.0, d)) * (0.07 + 0.12 * noise(vec3(p * 5.0, TIME * 0.5)));
	ALBEDO = color.rgb * (0.85 + 0.4 * n);
	ALPHA = clamp((band * (0.35 + n) + inside) * color.a * mix(1.0 - t, 1.0, stay), 0.0, 1.0);
}
