shader_type spatial;
render_mode cull_disabled;
// Things that move by themselves far away: birds circling, and the one who looks up out of the lake.
uniform bool bird = false;
uniform vec3 color : source_color = vec3(0.1);
uniform vec3 shine : source_color = vec3(0.0);
uniform float seed = 0.0;
uniform float ring = 20.0;
void vertex() {
	if (bird) {
		float t = TIME * 0.22 + seed;
		float flap = max(0.0, sin(TIME * 0.5 + seed * 3.0)) * sin(TIME * 7.0 + seed);
		VERTEX.y += abs(VERTEX.x) * (0.18 + 0.5 * flap);
		float c = cos(t); float s = sin(t);
		VERTEX = vec3(c * VERTEX.x + s * VERTEX.z, VERTEX.y + 2.0 * sin(t * 1.7), -s * VERTEX.x + c * VERTEX.z) + vec3(c, 0.0, -s) * ring;
	} else {
		VERTEX.y -= 1.5 * (1.0 - smoothstep(0.25, 0.6, sin(TIME * 0.24 + seed)));
	}
}
void fragment() { ALBEDO = color; EMISSION = shine; ROUGHNESS = 1.0; }
