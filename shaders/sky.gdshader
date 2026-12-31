shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never, shadows_disabled;
// The painted backdrop: sky, clouds and far hills in layers of mist. Always as far away as can be.
global uniform int detail;
uniform vec3 low : source_color = vec3(0.6);      // the same colour as the fog
uniform vec3 high : source_color = vec3(0.3, 0.45, 0.6);
uniform vec3 sun : source_color = vec3(1.0, 0.9, 0.7);
uniform vec3 hill : source_color = vec3(0.2, 0.3, 0.35);
uniform vec3 way = vec3(0.0, 1.0, 0.0);
uniform float tall = 0.2;
uniform float snow = 0.0;
uniform float woods = 0.0;
uniform float clouds = 0.6;
uniform float night = 0.0;     // stars and a moon, and dark clouds
varying vec3 dir;
#include "noise.gdshaderinc"
float cloud(vec3 q, int many) {
	float n = 0.0; float a = 0.5;
	for (int i = 0; i < many; i++) { n += noise(q) * a; q = q * 2.07 + 3.1; a *= 0.5; }
	return n;
}
float crag(vec3 q) {
	float n = 0.0; float a = 0.5;
	for (int i = 0; i < 3; i++) { n += (1.0 - abs(noise(q) * 2.0 - 1.0)) * a; q = q * 2.1 + 1.7; a *= 0.5; }
	return n;
}
void vertex() {
	dir = VERTEX;
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX, 1.0);
	POSITION.z = POSITION.w * 0.000001;
}
void fragment() {
	vec3 d = normalize(dir);
	float e = d.y / max(0.001, length(d.xz));
	vec2 r = normalize(d.xz);
	vec3 c = mix(low, high, smoothstep(0.02, 0.75, d.y));
	float s = max(0.0, dot(d, normalize(way)));
	c += sun * (pow(s, 6.0) * 0.22 + pow(s, 90.0) * 0.45);
	if (night > 0.0 && d.y > 0.0) {
		vec3 cell = floor(d * 90.0);
		float star = step(0.985, hash(cell)) * smoothstep(0.45, 0.05, length(fract(d * 90.0) - 0.5));
		c += night * star * (0.35 + 0.65 * hash(cell + 7.0)) * smoothstep(0.05, 0.4, d.y) * vec3(0.7, 0.8, 1.0);
		c += night * vec3(0.75, 0.82, 0.9) * smoothstep(0.9993, 0.9996, s) * (0.7 + 0.3 * noise(d * 60.0));
	}
	if (d.y > 0.01) {
		vec3 q = vec3(d.xz / (d.y + 0.22) * 1.5 + TIME * 0.006, 3.0);
		float n = cloud(q, detail == 0 ? 3 : 5);
		float body = smoothstep(0.5, 0.63, n);
		vec3 to = normalize(way); 
		float lit = clamp(0.5 + (cloud(q, 3) - cloud(q + vec3(to.xz * 0.16, 0.0), 3)) * 5.0, 0.0, 1.0);
		c = mix(c, mix(mix(low, high, 0.35) * 0.95, mix(vec3(1.0, 0.98, 0.94), vec3(0.035, 0.045, 0.065), night) + sun * 0.08, lit * 0.75 + 0.25 * smoothstep(0.75, 0.52, n)), body * clouds * smoothstep(0.02, 0.22, d.y));
	}
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		vec3 q = vec3(r * (2.2 + k * 1.3), k * 7.0 + 2.0);
		float n = 1.0 - abs(noise(q) * 2.0 - 1.0);
		float h = tall * (1.0 - k * 0.3) * (0.25 + 0.75 * n * n + 0.16 * (noise(q * 5.0) - 0.5) + 0.09 * noise(q * 17.0) + 0.05 * noise(q * 41.0));
		if (woods > 0.0) for (int j = 0; j < 2; j++) {      // single spruces along the top
			float x = (atan(r.x, r.y) + 3.2 + k) * (46.0 + 17.0 * k + 23.0 * float(j)); float id = floor(x);
			float own = hash(vec3(id, k + 1.0, float(j)));
			float f = abs(fract(x) - 0.5 - (own - 0.5) * 0.3) * 2.0;
			h = max(h, h + woods * (0.012 + 0.022 * own) * (1.0 - f * 1.5 - 0.25 * fract(f * 5.0)));
		}
		if (e < h) {
			vec3 p = vec3(r * 9.0, (e - h) * 13.0 + k * 3.0);
			float light_ = clamp(0.5 + (crag(p) - crag(p + vec3(0.12, 0.05, 0.16))) * 3.2, 0.0, 1.0);
			vec3 m = hill * (0.6 + 0.8 * light_) * (0.85 + 0.3 * noise(vec3(r * 60.0, e * 90.0)));
			float line = h - tall * (0.2 + 0.28 * noise(vec3(r * 26.0, e * 22.0)));
			m = mix(m, vec3(0.9, 0.94, 0.99) * (0.7 + 0.35 * light_), snow * smoothstep(-0.02, 0.02, e - line + (light_ - 0.45) * 0.05) * (1.0 - k * 0.45));
			c = mix(m, low, clamp(0.74 - k * 0.2 + 0.5 * smoothstep(h, -0.02, e), 0.0, 1.0));
		}
	}
	ALBEDO = mix(c, low, smoothstep(0.02, -0.06, d.y));
}
