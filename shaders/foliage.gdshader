shader_type spatial;
render_mode cull_disabled, specular_disabled, alpha_to_coverage;
// Boughs, birch twigs, ferns and grass: flat cards with painted leaves. Colour from the model, UV2.x is how much the wind moves it.
uniform sampler2D leaves : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
varying float tone;
varying vec3 vn;
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = 0.6 + 0.4 * sin(TIME * 0.7 + root.x * 0.13 + root.z * 0.09);
	vec3 move = vec3(sin(TIME * 1.6 + at.x * 0.6 + at.y * 0.8), 0.35 * sin(TIME * 2.3 + at.z), cos(TIME * 1.3 + at.z * 0.7)) * UV2.x * gust;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(move, 0.0)).xyz;
	tone = 0.85 + 0.3 * fract(sin(dot(root.xz, vec2(12.9, 78.2))) * 43758.5);
	vn = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec4 t = texture(leaves, UV);
	float lod = textureQueryLod(leaves, UV).x;
	ALPHA = t.a * (1.0 + max(0.0, lod) * 0.13);      // keeps its fullness far away
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALBEDO = COLOR.rgb * t.rgb * 1.3 * tone;
	BACKLIGHT = COLOR.rgb * 0.12;
	NORMAL = normalize(vn);
	ROUGHNESS = 1.0;
}
#include "toon.gdshaderinc"
