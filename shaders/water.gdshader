shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled;
// Painted water: soft bands of colour, foam lines that follow the stream, and foam where it meets something.
uniform vec3 shallow : source_color = vec3(0.35, 0.55, 0.58);
uniform vec3 deep : source_color = vec3(0.08, 0.2, 0.25);
uniform vec3 sky : source_color = vec3(0.6, 0.7, 0.75);
uniform vec2 flow = vec2(0.0);
uniform float foam = 0.5;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 b = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r, 1.0);
	float below = max(0.0, VERTEX.z - b.z / b.w);
	vec2 drift = flow * TIME * 0.09;
	vec2 s1 = texture(grain, at.xz * 0.21 - drift + TIME * 0.011).ba - 0.5;
	vec2 s2 = texture(grain, at.xz * 0.53 - drift * 1.5 - TIME * vec2(0.017, 0.009)).ba - 0.5;
	vec2 slope = (s1 + s2 * 0.7) * smoothstep(45.0, 8.0, -VERTEX.z);
	vec3 wn = normalize(vec3(-slope.x * 0.6, 1.0, -slope.y * 0.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	vec2 p = at.xz * vec2(flow.x != 0.0 ? 0.05 : 0.09, 0.11);
	vec2 go = flow * TIME * 0.05;
	float wob = texture(grain, at.xz * 0.05 + TIME * 0.012).g - 0.5;
	float a = texture(grain, p - go + wob * 0.12).r;
	float c = texture(grain, p * 2.3 - go * 1.6 - wob * 0.1 + 0.4).r;
	float lines = smoothstep(0.035, 0.0, abs(a - 0.5)) * smoothstep(0.45, 0.6, c);
	float rim = smoothstep(0.55, 0.0, below + (c - 0.5) * 0.5 + 0.06 * sin(TIME * 1.7 + at.x + at.z));
	float side = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 col = mix(shallow, deep, smoothstep(0.1, 2.6, below)) * (0.82 + 0.36 * smoothstep(0.4, 0.6, a));
	col = mix(col, sky, pow(side, 3.0) * 0.75);
	float white = clamp(lines * foam + rim * 0.8, 0.0, 1.0);
	vec2 uv = clamp(SCREEN_UV + slope * 0.035 * min(below, 1.0), 0.001, 0.999);
	if (textureLod(depth, uv, 0.0).r > FRAGCOORD.z) uv = SCREEN_UV;      // not what stands in front of the water
	vec3 under = textureLod(screen, uv, 0.0).rgb * mix(vec3(1.0), shallow * 1.7, smoothstep(0.0, 1.0, below));
	float thick = clamp(smoothstep(0.0, 2.2, below) * 0.75 + 0.18 + side * 0.2 + white, 0.0, 1.0);
	ALBEDO = mix(col, vec3(0.9, 0.96, 0.97), white) * thick;
	EMISSION = under * (1.0 - thick);
	ALPHA = smoothstep(0.0, 0.05, below);
	ROUGHNESS = 0.28;
	SPECULAR = 0.4;
}
