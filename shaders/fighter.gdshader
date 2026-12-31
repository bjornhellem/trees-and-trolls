shader_type spatial;
render_mode cull_disabled;
// Paint for the fighters: colours come from the sculpt, brush strokes and bark from here.
global uniform int detail;
uniform int style = 0;        // 0 skin, 1 birch bark, 2 rough bark, 3 stone
uniform bool arm = false;     // first-person arms run along z instead of y, and are seen close up
uniform float flash = 0.0;
uniform float blink = 0.0;
uniform float cold = 0.0;      // rime on somebody who is freezing
uniform float eyes = 1.0;      // how much they glow; hardly at all when hiding in the dark
varying vec3 rest;
varying float pat;
varying vec3 vn;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
#include "noise.gdshaderinc"
// Shade and height of the fine texture, with its slope added to b. Lies still on the body however it moves.
vec2 fine(vec3 n, vec3 s, float deep, inout vec3 b) {
	vec3 w = pow(abs(n), vec3(4.0)); w /= w.x + w.y + w.z + 0.0001;
	vec3 p = rest * s;
	vec4 x = texture(grain, p.zy); vec4 y = texture(grain, p.xz); vec4 z = texture(grain, p.xy);
	b += (vec3(0.0, x.a - 0.5, x.b - 0.5) * w.x + vec3(y.b - 0.5, 0.0, y.a - 0.5) * w.y + vec3(z.b - 0.5, z.a - 0.5, 0.0) * w.z) * deep;
	return x.rg * w.x + y.rg * w.y + z.rg * w.z;
}
void vertex() {
	rest = arm ? CUSTOM0.xzy * 2.2 + 7.0 : CUSTOM0.xyz + 7.0;
	pat = CUSTOM0.w;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += vec3(sin(TIME * 2.3 + at.x * 3.0 + at.y * 4.0), 0.3 * sin(TIME * 3.1 + at.z * 5.0), cos(TIME * 1.9 + at.z * 3.0)) * UV.y * 0.016;
	vn = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 c = COLOR.rgb;
	c *= mix(0.78, 1.2, noise(rest * vec3(8.0, 3.5, 8.0))) * mix(0.9, 1.1, noise(rest * 27.0));
	if (style == 1) {
		float dash = smoothstep(0.66, 0.73, noise(vec3(rest.x * 5.0, rest.y * 34.0, rest.z * 5.0)));
		float scar = smoothstep(0.74, 0.8, noise(vec3(rest.x * 3.0, rest.y * 9.0, rest.z * 3.0) + 4.0));
		c = mix(c, vec3(0.022, 0.018, 0.016), max(dash * 0.85, scar) * pat);
	} else if (style == 2) {
		float r = abs(noise(rest * vec3(10.0, 2.0, 10.0)) - 0.5) * 2.0;
		float q = abs(noise(rest * vec3(23.0, 6.0, 23.0)) - 0.5) * 2.0;
		c *= mix(1.0, mix(0.32, 1.25, smoothstep(0.0, 0.42, r)) * mix(0.72, 1.08, smoothstep(0.0, 0.35, q)), pat);
	} else if (style == 3) {
		float crack = smoothstep(0.05, 0.0, abs(noise(rest * 4.2) - 0.5));
		c *= mix(1.0, mix(0.75, 1.2, noise(rest * 46.0)) * (1.0 - 0.5 * crack), pat);
	} else {
		float spot = smoothstep(0.7, 0.78, noise(rest * (arm ? 20.0 : 13.0)));
		c *= mix(1.0, 1.0 - (arm ? 0.16 : 0.3) * spot, pat);
	}
	vec3 rx = dFdx(rest); vec3 ry = dFdy(rest);
	vec3 rn = normalize(cross(rx, ry) + vec3(0.0, 0.0, 0.00001));
	vec3 b = vec3(0.0);
	vec3 stretch = style == 2 ? vec3(1.0, 0.3, 1.0) : style == 1 ? vec3(0.5, 1.6, 0.5) : vec3(1.0);
	vec2 rough_ = fine(rn, stretch * 0.75, style == 1 ? 0.3 : style == 0 ? 0.55 : 1.1, b);
	vec2 pore = vec2(0.5);
	if (detail > 0) pore = fine(rn, stretch * 2.6, style == 1 ? 0.25 : style == 0 ? 0.7 : 0.8, b);
	if (detail > 1) {       // creases, pores and fibres that only show from close by
		float close_ = smoothstep(9.0, 2.0, -VERTEX.z);
		vec2 tiny = fine(rn, stretch * 7.5, (style == 1 ? 0.3 : 0.65) * close_, b);
		c *= mix(1.0, 0.68 + 0.64 * tiny.r, close_ * pat);
	}
	c *= mix(1.0, (0.7 + 0.6 * rough_.g) * (0.72 + 0.56 * pore.r), pat * (style == 1 ? 0.45 : 0.9));
	float glow = smoothstep(0.4, 0.8, UV.x);
	c = mix(c, vec3(0.05, 0.04, 0.03), glow * blink);
	float rime = cold * smoothstep(0.75 - cold * 0.8, 0.95 - cold * 0.6, noise(rest * 9.0) * 0.6 + rough_.r * 0.4) * (1.0 - glow);
	c = mix(c, vec3(0.55, 0.78, 0.9), rime);
	ALBEDO = c * mix(vec3(0.42, 0.4, 0.55), vec3(1.0), COLOR.a);
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = mix(0.9, 0.35, rime);
	vec3 vnn = normalize(vn);
	vec3 px = dFdx(VERTEX); vec3 py = dFdy(VERTEX);
	vec3 r1 = cross(py, vnn); vec3 r2 = cross(vnn, px);
	float det = dot(px, r1);
	vec3 lean = sign(det) * (dot(b, rx) * r1 + dot(b, ry) * r2) / max(abs(det), 0.0000001) * (arm ? 0.45 : 1.0);
	NORMAL = normalize(vnn - lean * pat * 0.8);
	EMISSION = c * glow * (1.0 - blink) * 0.9 * eyes + vec3(0.55, 0.12, 0.06) * flash;
}
void light() {
	float d = dot(NORMAL, LIGHT);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * smoothstep(-0.2, 0.6, d) * 0.6;
	DIFFUSE_LIGHT += (smoothstep(-0.3, 0.85, d) + rim) * ATTENUATION * LIGHT_COLOR / PI;
}
