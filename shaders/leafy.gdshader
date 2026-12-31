shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Everything that grows: colours come from the model, UV.y says how much the wind moves it.
uniform float wind = 1.0;
varying float tone;
varying vec3 vn;
#include "noise.gdshaderinc"
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = 0.6 + 0.4 * sin(TIME * 0.7 + root.x * 0.13 + root.z * 0.09);
	vec3 move = vec3(sin(TIME * 1.6 + at.x * 0.6 + at.y * 0.8), 0.35 * sin(TIME * 2.3 + at.z), cos(TIME * 1.3 + at.z * 0.7)) * UV.y * wind * gust;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(move, 0.0)).xyz;
	tone = 0.82 + 0.36 * fract(sin(dot(root.xz, vec2(12.9, 78.2))) * 43758.5);
	vn = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	ALBEDO = COLOR.rgb * tone;
	NORMAL = normalize(vn);
	ROUGHNESS = 1.0;
	BACKLIGHT = COLOR.rgb * 0.2;
}
#include "toon.gdshaderinc"
