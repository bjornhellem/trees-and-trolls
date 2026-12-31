shader_type spatial;
// Paint for the ground, rocks, gravel, planks and bark. The pattern lies still in the world. Every texture holds
// shade, height and slope, and the slopes make bumps that catch the light.
global uniform int detail;
uniform int kind = 0;          // 0 grass, 1 rock, 2 gravel, 3 planks, 4 bark, 5 sawn wood
uniform vec3 base : source_color = vec3(0.3);
uniform vec3 top : source_color = vec3(0.3, 0.4, 0.2);   // moss, or the light side of the grass
uniform float moss = 0.6;      // how much grows on upward faces
uniform float snow = 0.0;
uniform float lines = 0.0;     // a line every five metres
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D turf : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D litter : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 at;
varying vec3 up;
varying vec3 own;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize(mat3(MODEL_MATRIX) * NORMAL);
	own = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
}
// Shade and height from three sides; the slope is added to b.
vec2 g(sampler2D t, vec3 p, vec3 n, float s, float deep, inout vec3 b) {
	if (n.y > (detail == 0 ? 0.6 : 0.93)) {
		vec4 y = texture(t, p.xz * s);
		b += vec3(y.b - 0.5, 0.0, y.a - 0.5) * deep;
		return y.rg;
	}
	if (detail == 0) {      // from one side only
		bool east = abs(n.x) > abs(n.z);
		vec4 q = texture(t, (east ? p.zy : p.xy) * s);
		b += (east ? vec3(0.0, q.a - 0.5, q.b - 0.5) : vec3(q.b - 0.5, q.a - 0.5, 0.0)) * deep;
		return q.rg;
	}
	vec3 w = pow(abs(n), vec3(5.0)); w /= w.x + w.y + w.z;
	vec4 x = texture(t, p.zy * s); vec4 y = texture(t, p.xz * s); vec4 z = texture(t, p.xy * s);
	b += (vec3(0.0, x.a - 0.5, x.b - 0.5) * w.x + vec3(y.b - 0.5, 0.0, y.a - 0.5) * w.y + vec3(z.b - 0.5, z.a - 0.5, 0.0) * w.z) * deep;
	return x.rg * w.x + y.rg * w.y + z.rg * w.z;
}
void fragment() {
	vec3 n = normalize(up);
	vec3 b = vec3(0.0);
	vec3 none = vec3(0.0);
	vec3 c = base;
	vec2 big = g(grain, at, n, 0.035, 0.0, none);
	vec2 mid = g(grain, at + 3.7, n, 0.16, 0.0, none);
	float near = smoothstep(26.0, 6.0, -VERTEX.z);
	if (kind == 0) {
		vec3 bt = vec3(0.0); vec3 bl = vec3(0.0);
		vec2 grass = g(turf, at, n, 0.62, 1.5, bt);
		vec2 floor_ = g(litter, at + 1.3, n, 0.5, 1.9, bl);
		if (detail > 1 && near > 0.0) {      // single straws and needles near your feet
			vec2 straw = g(turf, at + 5.0, n, 1.7, 0.9 * near, bt);
			grass.r = mix(grass.r, grass.r * 0.55 + straw.r * 0.55, near * 0.8);
			vec2 crumb = g(litter, at + 8.0, n, 1.4, 0.9 * near, bl);
			floor_.r = mix(floor_.r, floor_.r * 0.55 + crumb.r * 0.5, near * 0.7);
		}
		float path = smoothstep(0.47, 0.6, big.r + (mid.g - 0.5) * 0.4 + (floor_.g - grass.g) * 0.12);
		vec3 green = mix(base, top, smoothstep(0.25, 0.75, mid.r * 0.55 + grass.r * 0.5)) * (0.42 + 1.05 * grass.r);
		vec3 soil = mix(vec3(0.12, 0.08, 0.05), vec3(0.32, 0.22, 0.135), floor_.r) * (0.62 + 0.75 * mid.r);
		c = mix(green, soil, max(path * 0.92, smoothstep(0.8, 0.5, n.y)));
		b = mix(bt, bl, path);
	} else if (kind == 1) {
		vec2 fine = g(grain, at, n, 0.55, 1.0, b);
		vec2 tiny = g(grain, at + 9.1, n, 2.1, 0.65 * near, b);
		float flat_ = smoothstep(0.8, 0.95, n.y);
		float crack = smoothstep(0.022, 0.0, abs(mid.r - 0.5)) * 0.55 + smoothstep(0.014, 0.0, abs(big.g - 0.5)) * 0.5;
		float layer = texture(grain, vec2(at.x * 0.02 + at.z * 0.02, at.y * 0.22 + big.r * 0.4)).g;
		c *= (0.42 + 0.4 * mid.g + 0.42 * fine.r + 0.3 * tiny.g) * (1.0 - mix(0.75, 0.4, flat_) * crack) * mix(0.75 + 0.55 * layer, 1.0, flat_);
		float lichen = smoothstep(0.6, 0.64, fine.g * 0.55 + mid.r * 0.5) * smoothstep(0.35, 0.6, tiny.r);
		c = mix(c, mix(vec3(0.5, 0.52, 0.42), vec3(0.55, 0.4, 0.16), step(0.56, big.g)) * (0.6 + 0.6 * tiny.r), lichen * 0.55);
		vec3 bm = vec3(0.0);
		vec2 soft = g(turf, at, n, 0.9, 1.4, bm);
		float grown = smoothstep(0.55, 0.66, n.y * 0.6 + big.r * 0.35 + mid.g * 0.25 + fine.r * 0.1 - (1.0 - moss) * 0.6);
		c = mix(c, top * (0.4 + 1.1 * soft.r), grown);
		b = mix(b, bm, grown);
	} else if (kind == 2) {
		vec2 stones = g(litter, at, n, 0.75, 2.2, b);
		vec2 fine = g(grain, at, n, 0.8, 0.5, b);
		c *= 0.35 + 0.35 * mid.r + 0.55 * stones.r + 0.3 * fine.r;
		c = mix(c, top * (0.45 + 1.0 * texture(turf, at.xz * 0.7).r), smoothstep(0.55, 0.64, big.r + mid.g * 0.2 + (stones.g - 0.5) * 0.08) * moss);
	} else if (kind == 3) {
		bool wide = abs(up.y) > 0.5;
		float across = (wide ? own.z : own.x + own.z) * 2.6;
		float id = floor(across);
		float gap = smoothstep(0.0, 0.05, fract(across)) * smoothstep(0.0, 0.05, 1.0 - fract(across));
		float len = wide ? own.x : own.y;
		vec4 streak = texture(grain, vec2(len * 0.12 + id * 0.37, across * 0.45));
		vec4 hair = texture(grain, vec2(len * 0.35 + id * 0.71, across * 2.2));
		float knot = smoothstep(0.75, 0.8, texture(grain, vec2(len * 0.35 + id * 0.13, across * 0.3 + 0.4)).g);
		c *= (0.4 + 0.55 * streak.r + 0.5 * hair.r) * (0.8 + 0.4 * fract(sin(id * 12.9) * 43758.5)) * mix(0.2, 1.0, gap) * (1.0 - 0.45 * knot);
		vec3 side = wide ? vec3(0.0, 0.0, 1.0) : normalize(cross(vec3(0.0, 1.0, 0.0), n));
		b += side * ((hair.a - 0.5) * 0.9 * near + (smoothstep(0.1, 0.0, fract(across)) - smoothstep(0.9, 1.0, fract(across))) * -0.6);
		c = mix(c, top * (0.4 + 1.1 * texture(turf, at.xz * 0.9).r), smoothstep(0.62, 0.7, mid.r + n.y * 0.08) * moss);
	} else if (kind == 5) {      // year rings, and cracks from the middle
		float r = length(own.xz);
		float a = atan(own.x, own.z);
		float wob = texture(grain, own.xz * 0.35 + at.y).r - 0.5;
		float ring = 0.5 + 0.5 * sin((r + wob * 0.09) * 150.0);
		float split = smoothstep(0.03, 0.0, abs(fract(a * 0.95 + wob * 0.25) - 0.5) * r) * smoothstep(0.02, 0.2, r) * step(0.45, texture(grain, vec2(floor(a * 0.95) * 0.37, 0.2)).r);
		c *= mix(0.62, 1.12, ring) * (0.8 + 0.4 * texture(grain, own.xz * 1.8).r) * mix(1.12, 0.72, smoothstep(0.1, 0.5, r));
		c = mix(c, vec3(0.07, 0.045, 0.03), max(split, smoothstep(0.02, 0.0, r)));
	} else {
		float a = atan(own.x, own.z) * 0.8;
		vec4 r = texture(grain, vec2(a * 0.75, own.y * 0.05));
		vec4 q = texture(grain, vec2(a * 2.0 + 0.3, own.y * 0.2));
		vec2 tiny = g(grain, at, n, 1.3, 0.45 * near, b);
		float ridge = abs(r.g - 0.5) * 2.0;
		float plate = smoothstep(0.0, 0.4, ridge) * mix(0.55, 1.0, smoothstep(0.38, 0.52, q.r));
		c *= mix(0.3, 1.25, plate) * (0.6 + 0.75 * tiny.r);
		vec3 round_ = normalize(cross(vec3(0.0, 1.0, 0.0), n) + vec3(0.0001));
		b += (round_ * ((r.b - 0.5) * sign(r.g - 0.5) * 1.6 + (q.b - 0.5) * 0.9) + vec3(0.0, 1.0, 0.0) * (q.a - 0.5) * 0.7);
		float grown = smoothstep(0.62, 0.74, mid.g + moss * smoothstep(2.4, 0.0, at.y) * 0.4 + n.y * 0.3 + (plate - 0.5) * 0.1);
		c = mix(c, top * (0.4 + 1.1 * g(turf, at, n, 0.9, 1.0 * grown, b).r), grown);
	}
	if (snow > 0.0) {
		float s = g(grain, at, n, 0.6, 0.0, none).r;
		float lies = smoothstep(0.625, 0.66, big.r * 0.55 + mid.r * 0.3 + s * 0.05 + snow * 0.27 * smoothstep(0.4, 0.9, n.y));
		vec3 bs = vec3(0.0);
		float glint = g(grain, at, n, 0.3, 0.5, bs).g;
		c = mix(c, vec3(0.78, 0.85, 0.95) * (0.85 + 0.25 * glint), lies);
		b = mix(b, bs, lies);
	}
	if (lines > 0.0) {
		vec2 q = abs(fract(at.xz / 5.0 + 0.5) - 0.5) * 5.0;
		c = mix(c, vec3(0.75, 0.72, 0.5), step(min(q.x, q.y), 0.035) * 0.55 * step(0.9, n.y));
	}
	b -= n * dot(b, n);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n - b * 1.3), 0.0)).xyz);
	ALBEDO = c;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
#include "toon.gdshaderinc"
