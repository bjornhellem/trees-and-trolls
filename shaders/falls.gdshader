shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;
// Falling water. UV.y runs down the fall.
uniform float speed = 0.55;
uniform float tall = 13.0;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
void fragment() {
	float y = UV.y * tall;
	float a = texture(grain, vec2(UV.x * 1.3, y * 0.035 - TIME * speed * 0.5)).r;
	float b = texture(grain, vec2(UV.x * 2.9 + 0.3, y * 0.06 - TIME * speed)).g;
	float s = smoothstep(0.35, 0.65, a * 0.55 + b * 0.45);
	float edge = smoothstep(0.0, 0.1, UV.x + (b - 0.5) * 0.12) * smoothstep(0.0, 0.1, 1.0 - UV.x + (a - 0.5) * 0.12);
	ALBEDO = mix(vec3(0.4, 0.6, 0.66), vec3(0.93, 0.98, 1.0), clamp(s + smoothstep(0.75, 1.0, UV.y) * 0.5, 0.0, 1.0));
	ALPHA = edge * mix(0.75, 0.97, s);
	EMISSION = ALBEDO * 0.12;
	ROUGHNESS = 1.0;
}
