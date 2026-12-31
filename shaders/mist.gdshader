shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Drifting banks of mist (lying flat), or shafts of sunlight (standing).
uniform vec4 color : source_color = vec4(1.0);
uniform bool shaft = false;
uniform float speed = 0.02;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 b = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r, 1.0);
	float soft = clamp((VERTEX.z - b.z / b.w) / 1.6, 0.0, 1.0) * smoothstep(1.0, 5.0, -VERTEX.z);
	float a;
	if (shaft) {
		float n = texture(grain, vec2(UV.x * 0.35 + at.x * 0.03, TIME * speed)).r;
		a = smoothstep(0.0, 0.4, UV.x) * smoothstep(0.0, 0.4, 1.0 - UV.x) * smoothstep(0.0, 0.25, UV.y) * smoothstep(0.0, 0.5, 1.0 - UV.y);
		a *= smoothstep(0.3, 0.65, n) * abs(dot(NORMAL, VIEW));
	} else {
		float n = texture(grain, at.xz * 0.018 + TIME * speed * vec2(1.0, 0.3)).r * 0.6 + texture(grain, at.xz * 0.043 - TIME * speed * vec2(0.4, 0.8)).g * 0.4;
		float d = length(UV - 0.5) * 2.0;
		a = smoothstep(0.4, 0.68, n) * smoothstep(1.0, 0.6, d);
	}
	ALBEDO = color.rgb;
	ALPHA = a * color.a * soft;
}
