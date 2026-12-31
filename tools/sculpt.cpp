// Sculpts the fighters: soft shapes melted together, turned into a mesh with joints, colours, and
// leaves, needles, moss and hair. Run through tools/bake_models.sh, which hands the result to Godot.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <functional>
#include <map>
#include <random>
#include <string>
#include <thread>
#include <vector>
using namespace std;
struct V { float x = 0, y = 0, z = 0; };
V operator+(V a, V b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
V operator-(V a, V b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
V operator*(V a, float s) { return {a.x * s, a.y * s, a.z * s}; }
float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
V cross(V a, V b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
float len(V a) { return sqrtf(dot(a, a)); }
V norm(V a) { float l = len(a); return l > 1e-9f ? a * (1 / l) : V{0, 1, 0}; }
V mix(V a, V b, float t) { return a + (b - a) * t; }
float clampf(float x, float a, float b) { return x < a ? a : x > b ? b : x; }

// --- noise
uint32_t hash3(int x, int y, int z) { uint32_t h = x * 374761393u + y * 668265263u + z * 2147483647u * 3u; h = (h ^ (h >> 13)) * 1274126177u; return h ^ (h >> 16); }
float rnd3(int x, int y, int z) { return (hash3(x, y, z) & 0xffffff) / float(0xffffff); }
float noise(V p) {
	int x = floorf(p.x), y = floorf(p.y), z = floorf(p.z);
	float u = p.x - x, v = p.y - y, w = p.z - z;
	u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v); w = w * w * (3 - 2 * w);
	auto L = [](float a, float b, float t) { return a + (b - a) * t; };
	return L(L(L(rnd3(x, y, z), rnd3(x + 1, y, z), u), L(rnd3(x, y + 1, z), rnd3(x + 1, y + 1, z), u), v),
		L(L(rnd3(x, y, z + 1), rnd3(x + 1, y, z + 1), u), L(rnd3(x, y + 1, z + 1), rnd3(x + 1, y + 1, z + 1), u), v), w);
}

// --- shapes
enum Mat { SKIN, DARK, NOSE, MOSS, EYE, PUPIL, TOOTH, NAIL, CLOTH, LEATHER, METAL, BARK, WOOD, LEAF, STONE, MOUTH, RED, CREAM, ROPE, MATS };
enum Bone { ROOT, TORSO, HEAD, JAW, ARML, ARMR, FOREL, FORER, LEGL, LEGR, SHINL, SHINR, TAIL, BONES };
struct Shape { int type; V a, b; float r1, r2, k; int mat, bone; bool cut; float rx, ry, rz; };
struct Model {
	string name;
	vector<Shape> s;
	V bones[BONES];
	V colour[MATS];
	float rough = 0.012, freq = 6, tallness = 1;   // surface noise: how deep, how fine, how stretched
	float cell = 0.028f;
	int style = 0;
	// ellipsoid, limb, cut-outs. The angle turns it about z then x.
	void E(int bone, int mat, V c, V r, float k = 0.08f, float rz = 0, float rx = 0, float ry = 0) { s.push_back({0, c, r, 0, 0, k, mat, bone, false, rx, ry, rz}); }
	void C(int bone, int mat, V a, V b, float r1, float r2, float k = 0.06f) { s.push_back({1, a, b, r1, r2, k, mat, bone, false, 0, 0, 0}); }
	void B(int bone, int mat, V c, V h, float round, float k = 0.02f, float rz = 0, float rx = 0, float ry = 0) { s.push_back({2, c, h, round, 0, k, mat, bone, false, rx, ry, rz}); }
	void T(int bone, int mat, V c, float R, float r, float k = 0.01f, float rz = 0, float rx = 0) { s.push_back({3, c, {}, R, r, k, mat, bone, false, rx, 0, rz}); }
	void cut(int bone, V c, V r, float k = 0.03f, float rz = 0, float rx = 0) { s.push_back({0, c, r, 0, 0, k, MOUTH, bone, true, rx, 0, rz}); }
};
V turned(V p, const Shape &s) {        // into the shape's own axes
	if (s.rx) { float c = cosf(-s.rx), t = sinf(-s.rx); p = {p.x, p.y * c - p.z * t, p.y * t + p.z * c}; }
	if (s.ry) { float c = cosf(-s.ry), t = sinf(-s.ry); p = {p.x * c + p.z * t, p.y, -p.x * t + p.z * c}; }
	if (s.rz) { float c = cosf(-s.rz), t = sinf(-s.rz); p = {p.x * c - p.y * t, p.x * t + p.y * c, p.z}; }
	return p;
}
float dist(const Shape &s, V p) {
	if (s.type == 1) {
		V pa = p - s.a, ba = s.b - s.a;
		float h = clampf(dot(pa, ba) / max(1e-6f, dot(ba, ba)), 0, 1);
		return len(pa - ba * h) - (s.r1 + (s.r2 - s.r1) * h);
	}
	V q = turned(p - s.a, s);
	if (s.type == 0) {
		V u{q.x / s.b.x, q.y / s.b.y, q.z / s.b.z}, w{u.x / s.b.x, u.y / s.b.y, u.z / s.b.z};
		float k0 = len(u), k1 = len(w);
		return k1 < 1e-6f ? -min({s.b.x, s.b.y, s.b.z}) : k0 * (k0 - 1) / k1;
	}
	if (s.type == 2) {
		V d{fabsf(q.x) - s.b.x + s.r1, fabsf(q.y) - s.b.y + s.r1, fabsf(q.z) - s.b.z + s.r1};
		return len({max(d.x, 0.f), max(d.y, 0.f), max(d.z, 0.f)}) + min(max({d.x, d.y, d.z}), 0.f) - s.r1;
	}
	float ring = sqrtf(q.x * q.x + q.z * q.z) - s.r1;
	return sqrtf(ring * ring + q.y * q.y) - s.r2;
}
bool smoothMat(int m) { return m == EYE || m == PUPIL || m == TOOTH || m == METAL || m == NAIL || m == RED || m == CREAM; }
float field(const Model &m, V p, int *mat = nullptr) {
	float d = 1e9, near = 1e9; int best = SKIN;
	for (auto &s : m.s) {
		float x = dist(s, p);
		if (!s.cut) {
			if (x < near) { near = x; best = s.mat; }
			float h = max(s.k - fabsf(d - x), 0.f) / s.k;
			d = min(d, x) - h * h * s.k * 0.25f;
		} else {
			float h = max(s.k - fabsf(d + x), 0.f) / s.k;
			if (-x > d) { near = -1e9; best = MOUTH; }
			d = max(d, -x) + h * h * s.k * 0.25f;
		}
	}
	if (mat) *mat = best;
	if (fabsf(d) < 0.12f && !smoothMat(best) && best != MOUTH) {
		float t = best == CLOTH || best == LEATHER ? 0.5f : 1.f;
		V q{p.x * m.freq, p.y * m.freq / m.tallness, p.z * m.freq};
		float n = m.style == 0 ? noise(q) + 0.5f * noise(q * 2.1f) - 0.75f : fabsf(noise(q) - 0.5f) * 2 + 0.4f * noise(q * 2.3f) - 0.7f;
		d -= n * m.rough * t;
	}
	return d;
}
V slope(const Model &m, V p, float e = 0.006f) {
	return norm({field(m, {p.x + e, p.y, p.z}) - field(m, {p.x - e, p.y, p.z}), field(m, {p.x, p.y + e, p.z}) - field(m, {p.x, p.y - e, p.z}), field(m, {p.x, p.y, p.z + e}) - field(m, {p.x, p.y, p.z - e})});
}

// --- mesh
struct Vert { V p, n, c; float shade = 1, glow = 0, flex = 0, pattern = 1; int b[4] = {0, 0, 0, 0}; float w[4] = {1, 0, 0, 0}; int mat = 0; };
struct Mesh { vector<Vert> v; vector<uint32_t> i; };

void dress(const Model &m, Vert &o) {     // colour, joints and soft shadow for one point
	float wb[BONES] = {}, ws = 0; V col; float glow = 0, pat = 0, d0 = 1e9;
	vector<float> ds(m.s.size());
	for (size_t i = 0; i < m.s.size(); i++) if (!m.s[i].cut) { ds[i] = dist(m.s[i], o.p); d0 = min(d0, ds[i]); }
	bool inside = false;
	for (auto &s : m.s) if (s.cut && dist(s, o.p) < 0.012f) inside = true;
	float best = 1e9;
	for (size_t i = 0; i < m.s.size(); i++) {
		auto &s = m.s[i];
		if (s.cut) continue;
		float e = ds[i] - d0, w = expf(-e / (smoothMat(s.mat) ? 0.004f : 0.014f));
		col = col + m.colour[s.mat] * w; ws += w;
		glow += s.mat == EYE ? w : 0;
		pat += smoothMat(s.mat) ? 0 : (s.mat == CLOTH || s.mat == LEATHER || s.mat == MOSS ? 0.25f * w : w);
		wb[s.bone] += expf(-max(0.f, e) / 0.055f);
		if (ds[i] < best) { best = ds[i]; o.mat = s.mat; }
	}
	o.c = col * (1 / ws); o.glow = glow / ws; o.pattern = pat / ws;
	if (inside && !smoothMat(o.mat)) { o.c = m.colour[MOUTH]; o.mat = MOUTH; }
	int id[BONES]; for (int i = 0; i < BONES; i++) id[i] = i;
	sort(id, id + BONES, [&](int a, int b) { return wb[a] > wb[b]; });
	float t = 0; for (int i = 0; i < 4; i++) t += wb[id[i]];
	for (int i = 0; i < 4; i++) { o.b[i] = id[i]; o.w[i] = wb[id[i]] / t; }
	float occ = 0, sc = 1;
	for (int i = 1; i <= 5; i++) { float h = 0.05f * i; occ += max(0.f, h - field(m, o.p + o.n * h)) * sc; sc *= 0.75f; }
	o.shade = clampf(1 - occ * 2.6f, 0.25f, 1);
}
template <class F> void parallel(int n, F f) {
	int T = 4; vector<thread> t;
	for (int k = 0; k < T; k++) t.emplace_back([=] { for (int i = k; i < n; i += T) f(i); });
	for (auto &x : t) x.join();
}
Mesh build(const Model &m) {
	V lo{1e9, 1e9, 1e9}, hi{-1e9, -1e9, -1e9};
	for (auto &s : m.s) if (!s.cut) {
		vector<pair<V, float>> pts;
		if (s.type == 1) pts = {{s.a, s.r1}, {s.b, s.r2}}; else if (s.type == 3) pts = {{s.a, s.r1 + s.r2}}; else pts = {{s.a, s.type == 2 ? len(s.b) : max({s.b.x, s.b.y, s.b.z})}};
		for (auto &q : pts) { lo = {min(lo.x, q.first.x - q.second), min(lo.y, q.first.y - q.second), min(lo.z, q.first.z - q.second)}; hi = {max(hi.x, q.first.x + q.second), max(hi.y, q.first.y + q.second), max(hi.z, q.first.z + q.second)}; }
	}
	float c = m.cell; lo = lo - V{3 * c, 3 * c, 3 * c};
	int X = (hi.x - lo.x) / c + 5, Y = (hi.y - lo.y) / c + 5, Z = (hi.z - lo.z) / c + 5;
	vector<float> g(size_t(X) * Y * Z);
	auto at = [&](int x, int y, int z) -> size_t { return (size_t(z) * Y + y) * X + x; };
	auto pos = [&](int x, int y, int z) { return lo + V{x * c, y * c, z * c}; };
	parallel(Z, [&](int z) { for (int y = 0; y < Y; y++) for (int x = 0; x < X; x++) g[at(x, y, z)] = field(m, pos(x, y, z)); });
	vector<int> id(g.size(), -1); Mesh out;
	for (int z = 0; z < Z - 1; z++) for (int y = 0; y < Y - 1; y++) for (int x = 0; x < X - 1; x++) {
		V sum; int n = 0; float q[8];
		for (int i = 0; i < 8; i++) q[i] = g[at(x + (i & 1), y + (i >> 1 & 1), z + (i >> 2 & 1))];
		for (int i = 0; i < 8; i++) for (int b = 1; b < 8; b <<= 1) if (!(i & b) && (q[i] < 0) != (q[i | b] < 0)) {
			float t = q[i] / (q[i] - q[i | b]);
			V a = pos(x + (i & 1), y + (i >> 1 & 1), z + (i >> 2 & 1)); int j = i | b;
			sum = sum + mix(a, pos(x + (j & 1), y + (j >> 1 & 1), z + (j >> 2 & 1)), t); n++;
		}
		if (n) { id[at(x, y, z)] = out.v.size(); Vert v; v.p = sum * (1.f / n); out.v.push_back(v); }
	}
	auto quad = [&](int a, int b, int c2, int d, bool flip) {
		if (a < 0 || b < 0 || c2 < 0 || d < 0) return;
		uint32_t q[6] = {(uint32_t)a, (uint32_t)b, (uint32_t)c2, (uint32_t)a, (uint32_t)c2, (uint32_t)d};
		if (flip) { swap(q[1], q[2]); swap(q[4], q[5]); }
		out.i.insert(out.i.end(), q, q + 6);
	};
	for (int z = 1; z < Z - 1; z++) for (int y = 1; y < Y - 1; y++) for (int x = 1; x < X - 1; x++) {
		bool a = g[at(x, y, z)] < 0;
		if (a != (g[at(x + 1, y, z)] < 0)) quad(id[at(x, y - 1, z - 1)], id[at(x, y, z - 1)], id[at(x, y, z)], id[at(x, y - 1, z)], a);
		if (a != (g[at(x, y + 1, z)] < 0)) quad(id[at(x - 1, y, z - 1)], id[at(x - 1, y, z)], id[at(x, y, z)], id[at(x, y, z - 1)], a);
		if (a != (g[at(x, y, z + 1)] < 0)) quad(id[at(x - 1, y - 1, z)], id[at(x, y - 1, z)], id[at(x, y, z)], id[at(x - 1, y, z)], a);
	}
	parallel(out.v.size(), [&](int i) {
		Vert &v = out.v[i];
		for (int k = 0; k < 2; k++) v.p = v.p - slope(m, v.p) * clampf(field(m, v.p), -c * 0.5f, c * 0.5f);
		v.n = slope(m, v.p); dress(m, v);
	});
	return out;
}

// --- leaves, needles, moss and hair: small blades growing out of the surface
struct Blade { int count; float length, width; V a, b; float down, flex, spread; function<bool(const Vert &)> where; float droop = 0; };
mt19937 dice(7);
float R(float a, float b) { return uniform_real_distribution<float>(a, b)(dice); }
void grow(Mesh &m, const Blade &b, size_t tris) {
	vector<float> sum; vector<size_t> tri; float total = 0;
	for (size_t i = 0; i < tris; i += 3) {
		const Vert &p = m.v[m.i[i]];
		if (!b.where(p)) continue;
		V x = m.v[m.i[i + 1]].p - p.p, y = m.v[m.i[i + 2]].p - p.p;
		total += len(cross(x, y)); sum.push_back(total); tri.push_back(i);
	}
	if (tri.empty()) { fprintf(stderr, "a blade found nowhere to grow\n"); return; }
	for (int k = 0; k < b.count * 9 / 5; k++) {      // many and thin
		size_t t = tri[min(sum.size() - 1, size_t(lower_bound(sum.begin(), sum.end(), R(0, total)) - sum.begin()))];
		float u = R(0, 1), v = R(0, 1 - u);
		const Vert A = m.v[m.i[t]], B = m.v[m.i[t + 1]], C = m.v[m.i[t + 2]];
		Vert o = A; o.p = A.p * (1 - u - v) + B.p * u + C.p * v; o.n = norm(A.n * (1 - u - v) + B.n * u + C.n * v);
		V way = norm(o.n * (1 - fabsf(b.down)) + V{0, -b.down, 0} + V{R(-1, 1), R(-1, 1), R(-1, 1)} * b.spread);
		float L = b.length * R(0.65f, 1.3f), W = b.width * R(0.5f, 0.8f);
		V side = norm(cross(way, o.n + V{R(-.6f, .6f), R(-.6f, .6f), R(-.6f, .6f)}));
		V face = norm(cross(side, way)); if (dot(face, o.n) < 0) face = face * -1;
		V n = norm(mix(face, o.n, 0.6f));
		o.c = mix(b.a, b.b, R(0, 1)); o.pattern = 0; o.glow = 0; o.n = n; o.mat = LEAF;
		uint32_t s = m.v.size();
		V root = o.p - way * 0.01f, mid = root + way * L * 0.5f + face * L * 0.06f, tip = root + way * L + V{0, -b.droop * L, 0};
		auto put = [&](V p, float flex, float shade) { Vert q = o; q.p = p; q.flex = flex * b.flex; q.shade = o.shade * shade; m.v.push_back(q); };
		put(root - side * W * 0.25f, 0, 0.62f); put(root + side * W * 0.25f, 0, 0.62f);
		put(mid - side * W * 0.5f, 0.5f, 0.9f); put(mid + side * W * 0.5f, 0.5f, 0.9f); put(tip, 1, 1.1f);
		for (uint32_t q : {0u, 1u, 3u, 0u, 3u, 2u, 2u, 3u, 4u}) m.i.push_back(s + q);
	}
}

void save(const Mesh &m, const Model &d, const string &file) {
	FILE *f = fopen(file.c_str(), "wb");
	int32_t head[3] = {(int32_t)m.v.size(), (int32_t)m.i.size(), BONES}; fwrite(head, 4, 3, f);
	fwrite(d.bones, sizeof(V), BONES, f);
	for (auto &v : m.v) {
		float a[16] = {v.p.x, v.p.y, v.p.z, v.n.x, v.n.y, v.n.z, v.c.x, v.c.y, v.c.z, v.shade, v.glow, v.flex, v.pattern, 0, 0, 0}; fwrite(a, 4, 16, f);
		int32_t b[4] = {v.b[0], v.b[1], v.b[2], v.b[3]}; fwrite(b, 4, 4, f); fwrite(v.w, 4, 4, f);
	}
	for (size_t i = 0; i < m.i.size(); i += 3) { uint32_t t[3] = {m.i[i], m.i[i + 2], m.i[i + 1]}; fwrite(t, 4, 3, f); }   // Godot winds the other way
	fclose(f);
	printf("%-28s %6zu points %6zu triangles\n", file.substr(file.rfind('/') + 1).c_str(), m.v.size(), m.i.size() / 3);
}
V hex(int h) { return {powf((h >> 16 & 255) / 255.f, 2.2f), powf((h >> 8 & 255) / 255.f, 2.2f), powf((h & 255) / 255.f, 2.2f)}; }
const float PI = 3.14159265f;

void paint(Model &m) {
	m.colour[EYE] = hex(0xffc93a); m.colour[PUPIL] = hex(0x140d08); m.colour[TOOTH] = hex(0xd9caa0); m.colour[NAIL] = hex(0x4a4032);
	m.colour[MOUTH] = hex(0x35120f); m.colour[LEATHER] = hex(0x5a3a22); m.colour[METAL] = hex(0x8a7a52); m.colour[MOSS] = hex(0x4c5f2a);
	m.colour[RED] = hex(0xa62f1c); m.colour[CREAM] = hex(0xe6dcc0); m.colour[ROPE] = hex(0xa38a5a); m.colour[WOOD] = hex(0x7a5c3c); m.colour[LEAF] = hex(0x2c4a24); m.colour[STONE] = hex(0x7d8288);
}
/// Both hands or feet at once: s is -1 left, 1 right.
template <class F> void both(F f) { f(-1.f, 0); f(1.f, 1); }
void joints(Model &m, V hip, V head, V shoulder, V elbow, V leg, V knee, V tail = {0, 1, 0.4f}) {
	m.bones[ROOT] = {0, 0, 0}; m.bones[TORSO] = hip; m.bones[HEAD] = head; m.bones[JAW] = head;
	both([&](float s, int i) { m.bones[ARML + i] = {shoulder.x * s, shoulder.y, shoulder.z}; m.bones[FOREL + i] = {elbow.x * s, elbow.y, elbow.z}; m.bones[LEGL + i] = {leg.x * s, leg.y, leg.z}; m.bones[SHINL + i] = {knee.x * s, knee.y, knee.z}; });
	m.bones[TAIL] = tail;
}
void trollHand(Model &m, V w, float s, int b, float z) {     // a loose fist
	m.E(b, SKIN, w, V{.15f, .17f, .16f} * z, .08f);
	for (int i = 0; i < 4; i++) {
		V k = w + V{(-.02f + .02f * s), -.10f, -.12f + .075f * i} * z;
		m.C(b, SKIN, k, k + V{-.03f * s, -.13f, -.01f} * z, .062f * z, .052f * z, .025f);
		m.C(b, SKIN, k + V{-.03f * s, -.13f, -.01f} * z, k + V{-.12f * s, -.14f, 0} * z, .05f * z, .04f * z, .02f);
		m.E(b, NAIL, k + V{-.15f * s, -.125f, 0} * z, V{.03f, .025f, .028f} * z, .01f);
	}
	m.C(b, SKIN, w + V{-.08f * s, -.02f, -.12f} * z, w + V{-.13f * s, -.15f, -.16f} * z, .055f * z, .045f * z, .03f);
}
void trollFoot(Model &m, V a, float s, int b, float z) {
	m.E(b, SKIN, a + V{0, .07f, -.09f} * z, V{.17f, .10f, .27f} * z, .10f);
	for (int i = 0; i < 4; i++) {
		m.E(b, SKIN, a + V{(-.12f + .08f * i) * s, .06f, -.33f + .02f * i} * z, V{.052f, .06f, .075f} * z, .03f);
		m.E(b, NAIL, a + V{(-.12f + .08f * i) * s, .085f, -.395f + .02f * i} * z, V{.03f, .025f, .03f} * z, .008f);
	}
}
void eyes(Model &m, V at, float r, float glowR = .62f) {
	both([&](float s, int) {
		V p{at.x * s, at.y, at.z};
		m.E(HEAD, DARK, p + V{0, 0, .02f}, V{r * 1.45f, r * 1.25f, r}, .03f);
		m.E(HEAD, EYE, p, V{r, r, r}, .004f);
		m.E(HEAD, PUPIL, p + V{0, 0, -r * .72f}, V{r, r, r} * (.5f * glowR + .1f), .003f);
	});
}

Mesh mountain_troll(Model &m) {
	m.name = "mountain_troll"; paint(m); m.rough = .032f; m.freq = 5; m.cell = .032f;
	m.colour[SKIN] = hex(0x807a68); m.colour[DARK] = hex(0x57523f); m.colour[NOSE] = hex(0xa27862);
	joints(m, {0, 1.1f, 0}, {0, 2.3f, -.28f}, {.74f, 2.08f, 0}, {.98f, 1.42f, .02f}, {.36f, 1.05f, 0}, {.42f, .56f, -.05f}, {0, 1.0f, .55f});
	m.E(TORSO, SKIN, {0, 1.36f, -.08f}, {.74f, .66f, .66f}, .1f);
	m.E(TORSO, SKIN, {0, 1.92f, .03f}, {.8f, .52f, .55f}, .25f);
	m.E(TORSO, SKIN, {0, 2.2f, .26f}, {.62f, .38f, .42f}, .2f);
	m.E(TORSO, DARK, {0, 1.27f, -.725f}, {.045f, .05f, .03f}, .05f);
	m.E(TORSO, MOSS, {-.1f, 2.42f, .32f}, {.6f, .2f, .42f}, .06f, .1f);
	both([&](float s, int) { m.E(TORSO, MOSS, {.66f * s, 2.24f, .1f}, {.27f, .15f, .27f}, .05f, -.4f * s); });
	m.C(TORSO, SKIN, {0, 2.12f, -.1f}, {0, 2.36f, -.42f}, .32f, .27f, .15f);
	// head: heavy brow, hanging nose, underbite
	m.E(HEAD, SKIN, {0, 2.56f, -.5f}, {.37f, .33f, .36f}, .1f);
	m.C(HEAD, SKIN, {-.25f, 2.68f, -.78f}, {.25f, 2.68f, -.78f}, .095f, .095f, .08f);
	both([&](float s, int) {
		m.E(HEAD, SKIN, {.2f * s, 2.45f, -.74f}, {.13f, .1f, .11f}, .08f);
		m.C(HEAD, SKIN, {.33f * s, 2.56f, -.42f}, {.68f * s, 2.72f, -.26f}, .13f, .025f, .06f);
		m.E(HEAD, NOSE, {.5f * s, 2.64f, -.36f}, {.12f, .05f, .03f}, .03f, .4f * s);
	});
	eyes(m, {.155f, 2.575f, -.835f}, .056f);
	m.C(HEAD, NOSE, {0, 2.62f, -.84f}, {0, 2.42f, -1.08f}, .085f, .14f, .07f);
	m.E(HEAD, NOSE, {0, 2.33f, -1.1f}, {.155f, .15f, .15f}, .08f);
	m.E(HEAD, NOSE, {.07f, 2.42f, -1.21f}, {.035f, .035f, .03f}, .03f);
	m.E(JAW, SKIN, {0, 2.29f, -.66f}, {.31f, .15f, .27f}, .05f);
	m.cut(JAW, {0, 2.385f, -.86f}, {.25f, .028f, .2f}, .02f);
	both([&](float s, int) { m.C(JAW, TOOTH, {.19f * s, 2.33f, -.85f}, {.23f * s, 2.52f, -.92f}, .045f, .012f, .01f); });
	m.C(JAW, TOOTH, {.06f, 2.35f, -.9f}, {.06f, 2.42f, -.92f}, .025f, .018f, .01f);
	both([&](float s, int i) {
		m.C(ARML + i, SKIN, {.72f * s, 2.06f, 0}, {.98f * s, 1.42f, .02f}, .27f, .2f, .14f);
		m.E(ARML + i, SKIN, {.88f * s, 1.78f, .02f}, {.24f, .3f, .24f}, .1f, .35f * s);
		m.C(FOREL + i, SKIN, {.98f * s, 1.42f, .02f}, {1.03f * s, .92f, -.06f}, .19f, .22f, .08f);
		trollHand(m, {1.04f * s, .76f, -.08f}, s, FOREL + i, 1.55f);
		m.C(LEGL + i, SKIN, {.36f * s, 1.02f, 0}, {.42f * s, .56f, -.05f}, .34f, .25f, .12f);
		m.C(SHINL + i, SKIN, {.42f * s, .56f, -.05f}, {.42f * s, .16f, 0}, .24f, .2f, .06f);
		trollFoot(m, {.42f * s, 0, -.02f}, s, SHINL + i, 1.5f);
	});
	m.C(TAIL, SKIN, {0, .98f, .5f}, {0, .62f, .82f}, .1f, .06f, .1f);
	m.C(TAIL, SKIN, {0, .62f, .82f}, {.05f, .5f, 1.1f}, .06f, .04f, .04f);
	m.E(TAIL, MOSS, {.06f, .5f, 1.16f}, {.07f, .07f, .11f}, .04f);
	// a little spruce that has taken root on his back
	m.C(TORSO, BARK, {-.22f, 2.5f, .34f}, {-.25f, 3.0f, .36f}, .045f, .02f, .02f); m.colour[BARK] = hex(0x4a3626);
	for (int i = 0; i < 3; i++) m.C(TORSO, LEAF, {-.24f, 2.7f + i * .13f, .35f}, {-.24f, 2.82f + i * .13f, .35f}, .15f - i * .04f, .02f, .01f);
	Mesh o = build(m); size_t t = o.i.size();
	auto moss = [](const Vert &v) { return v.mat == MOSS; };
	grow(o, {1500, .10f, .022f, hex(0x5f7a2e), hex(0x9aa648), .15f, .5f, .45f, moss, .25f}, t);
	grow(o, {500, .2f, .03f, hex(0x4d6328), hex(0x7f8c3c), .75f, .8f, .3f, [](const Vert &v) { return v.mat == MOSS && v.n.y < .4f; }}, t);
	grow(o, {420, .13f, .03f, hex(0x1f3d22), hex(0x3f6a35), .35f, .5f, .3f, [](const Vert &v) { return v.mat == LEAF; }}, t);
	grow(o, {260, .16f, .018f, hex(0x4a4330), hex(0x7a7050), .55f, .7f, .35f, [](const Vert &v) { return v.mat == SKIN && v.p.y > 2.7f && v.p.z > -.72f; }}, t);
	grow(o, {200, .2f, .02f, hex(0x4a4330), hex(0x6a6040), .3f, .9f, .3f, [](const Vert &v) { return v.mat == MOSS && v.p.z > 1.05f; }}, t);
	grow(o, {320, .09f, .014f, hex(0x6a6450), hex(0x8f8668), .7f, .5f, .3f, [](const Vert &v) { return v.mat == SKIN && fabsf(v.p.x) > .8f && v.p.y > .95f && v.n.z > -.2f; }}, t);
	return o;
}

Mesh forest_troll(Model &m) {
	m.name = "forest_troll"; paint(m); m.rough = .018f; m.freq = 8; m.cell = .025f;
	m.colour[SKIN] = hex(0x727a48); m.colour[DARK] = hex(0x434824); m.colour[NOSE] = hex(0xa0764e); m.colour[CLOTH] = hex(0x5c4327);
	joints(m, {0, .95f, 0}, {0, 1.76f, -.12f}, {.36f, 1.62f, 0}, {.47f, 1.18f, .04f}, {.17f, .92f, 0}, {.2f, .5f, -.06f}, {0, .92f, .2f});
	m.E(TORSO, SKIN, {0, 1.08f, -.04f}, {.3f, .28f, .27f}, .1f);
	m.E(TORSO, SKIN, {0, 1.42f, .02f}, {.32f, .3f, .24f}, .15f);
	m.C(TORSO, SKIN, {0, 1.6f, 0}, {0, 1.8f, -.14f}, .12f, .1f, .08f);
	// leather vest, belt and stone pouch
	m.E(TORSO, CLOTH, {0, 1.3f, .02f}, {.355f, .32f, .29f}, .03f);
	m.E(TORSO, CLOTH, {0, .95f, 0}, {.34f, .2f, .3f}, .04f);
	m.T(TORSO, LEATHER, {0, 1.05f, -.01f}, .33f, .035f, .01f);
	m.E(TORSO, LEATHER, {.32f, .92f, -.12f}, {.1f, .13f, .11f}, .02f);
	for (int i = 0; i < 3; i++) m.E(TORSO, STONE, {.3f + .045f * (i - 1), 1.03f + .02f * (i % 2), -.12f - .03f * i}, {.045f, .04f, .045f}, .006f);
	m.C(TORSO, ROPE, {-.32f, 1.62f, -.1f}, {.3f, 1.08f, -.26f}, .02f, .02f, .008f);
	// head: long and crooked, with a pointed red cap
	m.E(HEAD, SKIN, {0, 1.96f, -.18f}, {.21f, .23f, .23f}, .05f);
	m.C(HEAD, SKIN, {-.13f, 2.03f, -.36f}, {.13f, 2.05f, -.36f}, .045f, .045f, .05f);
	eyes(m, {.088f, 1.985f, -.385f}, .038f);
	m.C(HEAD, NOSE, {0, 1.99f, -.4f}, {.02f, 1.98f, -.62f}, .05f, .055f, .05f);
	m.C(HEAD, NOSE, {.02f, 1.98f, -.62f}, {.0f, 1.86f, -.78f}, .055f, .035f, .04f);
	m.E(HEAD, NOSE, {.025f, 2.03f, -.6f}, {.028f, .025f, .028f}, .02f);
	m.E(JAW, SKIN, {0, 1.79f, -.27f}, {.15f, .09f, .17f}, .04f);
	m.C(JAW, SKIN, {0, 1.76f, -.38f}, {0, 1.72f, -.47f}, .05f, .03f, .04f);
	m.cut(JAW, {0, 1.85f, -.39f}, {.13f, .018f, .12f}, .012f);
	m.C(JAW, TOOTH, {-.05f, 1.83f, -.4f}, {-.055f, 1.9f, -.43f}, .02f, .007f, .006f);
	both([&](float s, int) { m.C(HEAD, SKIN, {.18f * s, 1.97f, -.14f}, {.5f * s, 2.13f, -.02f}, .075f, .01f, .03f); m.E(HEAD, NOSE, {.31f * s, 2.03f, -.12f}, {.1f, .03f, .02f}, .02f, .45f * s); });
	m.E(HEAD, RED, {0, 2.12f, -.13f}, {.235f, .1f, .245f}, .02f);
	m.C(HEAD, RED, {0, 2.14f, -.12f}, {.02f, 2.36f, .04f}, .2f, .11f, .05f);
	m.C(HEAD, RED, {.02f, 2.36f, .04f}, {.1f, 2.4f, .3f}, .11f, .025f, .04f);
	both([&](float s, int i) {
		m.C(ARML + i, SKIN, {.34f * s, 1.6f, 0}, {.47f * s, 1.18f, .04f}, .1f, .07f, .07f);
		m.C(ARML + i, CLOTH, {.33f * s, 1.61f, 0}, {.4f * s, 1.42f, .02f}, .125f, .12f, .03f);
		m.C(FOREL + i, SKIN, {.47f * s, 1.18f, .04f}, {.5f * s, .82f, -.03f}, .065f, .08f, .04f);
		m.C(FOREL + i, LEATHER, {.485f * s, .98f, .0f}, {.497f * s, .87f, -.02f}, .09f, .092f, .01f);
		trollHand(m, {.505f * s, .73f, -.05f}, s, FOREL + i, .85f);
		m.C(LEGL + i, SKIN, {.17f * s, .92f, 0}, {.2f * s, .5f, -.06f}, .13f, .085f, .06f);
		m.C(LEGL + i, CLOTH, {.165f * s, .92f, 0}, {.19f * s, .62f, -.04f}, .155f, .14f, .03f);
		m.C(SHINL + i, SKIN, {.2f * s, .5f, -.06f}, {.2f * s, .1f, .02f}, .085f, .07f, .04f);
		trollFoot(m, {.2f * s, 0, -.0f}, s, SHINL + i, .95f);
	});
	m.C(TAIL, SKIN, {0, .92f, .24f}, {0, .7f, .45f}, .045f, .03f, .04f); m.C(TAIL, SKIN, {0, .7f, .45f}, {.04f, .74f, .68f}, .03f, .018f, .02f);
	m.E(TAIL, DARK, {.05f, .77f, .72f}, {.035f, .04f, .06f}, .02f);
	Mesh o = build(m); size_t t = o.i.size();
	grow(o, {900, .22f, .02f, hex(0x7a3d16), hex(0xc06a26), .5f, .8f, .3f, [](const Vert &v) { return v.mat == SKIN && v.p.y > 1.92f && v.p.z > -.24f && fabsf(v.p.x) < .24f; }, .2f}, t);
	grow(o, {220, .13f, .016f, hex(0x7a3d16), hex(0xb86222), .7f, .6f, .25f, [](const Vert &v) { return v.mat == SKIN && v.p.y < 1.78f && v.p.y > 1.68f && v.p.z < -.24f; }}, t);
	grow(o, {90, .12f, .014f, hex(0x7a3d16), hex(0xb86222), .0f, .8f, .5f, [](const Vert &v) { return v.mat == DARK && v.p.z > .6f; }}, t);
	grow(o, {260, .11f, .035f, hex(0x4d6328), hex(0x8a9440), .8f, .4f, .2f, [](const Vert &v) { return v.mat == CLOTH && v.p.y < .86f && v.p.y > .72f; }}, t);
	grow(o, {300, .07f, .03f, hex(0x55692c), hex(0x8f9a45), .5f, .4f, .3f, [](const Vert &v) { return v.mat == CLOTH && v.p.y > 1.5f; }}, t);
	return o;
}

Mesh bridge_troll(Model &m) {
	m.name = "bridge_troll"; paint(m); m.rough = .03f; m.freq = 7; m.style = 3; m.cell = .032f;
	m.colour[SKIN] = hex(0x647480); m.colour[DARK] = hex(0x36424c); m.colour[NOSE] = hex(0x7f8a90); m.colour[STONE] = hex(0x979a94); m.colour[EYE] = hex(0x7fe0d0);
	joints(m, {0, .95f, 0}, {0, 1.98f, -.3f}, {.8f, 1.82f, 0}, {1.0f, 1.24f, .02f}, {.4f, .9f, 0}, {.46f, .5f, -.04f}, {0, .9f, .5f});
	m.E(TORSO, SKIN, {0, 1.2f, -.04f}, {.78f, .55f, .6f}, .1f);
	m.E(TORSO, SKIN, {0, 1.68f, .04f}, {.88f, .46f, .56f}, .2f);
	// the arch of a stone bridge across his shoulders
	for (int i = 0; i < 9; i++) {
		float a = (i - 4) * .3f; V c{sinf(a) * 1.02f, 1.2f + cosf(a) * 1.05f, .3f};
		m.B(TORSO, STONE, c, {.155f, .17f + (i == 4) * .05f, .3f + (i % 2) * .03f}, .035f, .012f, -a);
	}
	for (int i = 0; i < 5; i++) m.B(TORSO, STONE, {(i - 2) * .3f, 2.42f - fabsf(i - 2.f) * .07f, .36f + .02f * (i % 2)}, {.13f, .07f, .2f}, .03f, .01f, -(i - 2) * .16f);
	// one eye, wide mouth full of stones
	m.E(HEAD, SKIN, {0, 2.06f, -.46f}, {.4f, .32f, .34f}, .1f);
	m.C(HEAD, SKIN, {-.24f, 2.26f, -.68f}, {.24f, 2.26f, -.68f}, .085f, .085f, .07f);
	m.E(HEAD, DARK, {0, 2.12f, -.74f}, {.17f, .13f, .08f}, .04f);
	m.E(HEAD, EYE, {0, 2.12f, -.755f}, {.115f, .105f, .09f}, .004f);
	m.E(HEAD, PUPIL, {0, 2.12f, -.815f}, {.045f, .06f, .04f}, .003f);
	m.E(HEAD, NOSE, {0, 1.95f, -.86f}, {.14f, .1f, .12f}, .06f);
	m.E(JAW, SKIN, {0, 1.76f, -.56f}, {.4f, .17f, .3f}, .05f);
	m.cut(JAW, {0, 1.855f, -.74f}, {.33f, .035f, .22f}, .02f);
	for (int i = 0; i < 5; i++) m.B(JAW, TOOTH, {(i - 2) * .115f, 1.85f + .012f * (i % 2), -.79f + fabsf(i - 2.f) * .035f}, {.036f, .04f + .015f * (i % 3 == 0), .03f}, .012f, .006f);
	both([&](float s, int i) {
		m.E(HEAD, SKIN, {.44f * s, 2.1f, -.36f}, {.12f, .09f, .06f}, .05f, .5f * s);
		m.C(ARML + i, SKIN, {.8f * s, 1.8f, 0}, {1.0f * s, 1.24f, .02f}, .26f, .21f, .12f);
		m.B(ARML + i, STONE, {.94f * s, 1.9f, .0f}, {.2f, .13f, .22f}, .05f, .02f, -.45f * s);
		m.C(FOREL + i, SKIN, {1.0f * s, 1.24f, .02f}, {1.06f * s, .82f, -.05f}, .2f, .24f, .06f);
		for (int k = 0; k < 3; k++) m.B(FOREL + i, STONE, {1.22f * s - k * .015f * s, 1.12f - k * .17f, -.02f}, {.075f, .075f, .15f}, .03f, .015f, .06f * s);
		m.T(FOREL + i, METAL, {1.055f * s, .86f, -.05f}, .235f, .04f, .008f);
		trollHand(m, {1.06f * s, .66f, -.07f}, s, FOREL + i, 1.6f);
		m.C(LEGL + i, SKIN, {.4f * s, .9f, 0}, {.46f * s, .5f, -.04f}, .33f, .26f, .1f);
		m.C(SHINL + i, SKIN, {.46f * s, .5f, -.04f}, {.46f * s, .16f, 0}, .25f, .23f, .05f);
		m.B(SHINL + i, STONE, {.46f * s, .48f, -.27f}, {.15f, .12f, .06f}, .04f, .02f);
		trollFoot(m, {.46f * s, 0, -.02f}, s, SHINL + i, 1.55f);
	});
	// the toll: a belt of coins and a rusty ring
	m.T(TORSO, LEATHER, {0, .98f, -.02f}, .64f, .05f, .02f);
	for (int i = 0; i < 7; i++) { float a = (i - 3) * .24f; m.E(TORSO, METAL, {sinf(a) * .69f, .9f - .02f * (i % 2), -.02f - cosf(a) * .69f}, {.07f, .075f, .022f}, .004f, 0, 0, -a); }
	m.E(TORSO, MOSS, {.35f, 2.3f, .42f}, {.4f, .09f, .22f}, .03f, -.35f); m.E(TORSO, MOSS, {-.62f, 2.05f, .36f}, {.25f, .08f, .22f}, .03f, .65f);
	m.colour[MOSS] = hex(0x3f5a34);
	Mesh o = build(m); size_t t = o.i.size();
	grow(o, {1000, .09f, .022f, hex(0x4a6a34), hex(0x86a04c), .2f, .5f, .4f, [](const Vert &v) { return v.mat == MOSS; }, .2f}, t);
	// river weed: a beard, and hanging from the arch
	grow(o, {480, .36f, .03f, hex(0x27402c), hex(0x4f7044), .9f, .9f, .12f, [](const Vert &v) { return v.mat == SKIN && v.p.y > 1.58f && v.p.y < 1.76f && v.p.z < -.55f; }}, t);
	grow(o, {520, .34f, .032f, hex(0x27402c), hex(0x4f7044), .92f, .9f, .1f, [](const Vert &v) { return v.mat == STONE && v.p.y > 1.6f && v.p.y < 2.3f && v.n.y < .1f && v.p.z > .1f; }}, t);
	return o;
}

void twigHand(Model &m, V w, float s, int b, float z, int mat) {
	for (int i = 0; i < 4; i++) {
		V k = w + V{(-.06f + .045f * i) * s, -.12f - .02f * (i % 2), -.03f - .04f * i} * z, e = k + V{(-.05f + .04f * i) * s, -.16f, -.06f} * z;
		m.C(b, mat, w, k, .05f * z, .032f * z, .03f); m.C(b, mat, k, e, .032f * z, .009f * z, .012f);
	}
	m.C(b, mat, w, w + V{-.11f * s, -.09f, -.1f} * z, .042f * z, .012f * z, .02f);
}
void rootFoot(Model &m, V a, float s, int b, float z, int mat) {
	m.E(b, mat, a + V{0, .07f, -.02f} * z, V{.12f, .09f, .14f} * z, .08f);
	for (int i = 0; i < 5; i++) { float t = (i - 2) * .75f; V d{sinf(t), 0, -cosf(t)}; m.C(b, mat, a + V{0, .06f, 0} * z, a + (d * (.3f - .03f * abs(i - 2)) + V{0, .012f, 0}) * z, .06f * z, .012f * z, .04f); }
}

Mesh birch(Model &m) {
	m.name = "birch"; paint(m); m.rough = .010f; m.freq = 7; m.tallness = .5f; m.style = 1; m.cell = .024f;
	m.colour[BARK] = hex(0xe6e0d0); m.colour[SKIN] = m.colour[BARK]; m.colour[DARK] = hex(0x2a2420); m.colour[WOOD] = hex(0x4a3a30); m.colour[NOSE] = hex(0xcabfa8); m.colour[LEAF] = hex(0x55691f); m.colour[EYE] = hex(0xffd86a);
	joints(m, {0, .72f, 0}, {0, 1.5f, 0}, {.23f, 1.42f, 0}, {.42f, 1.08f, .03f}, {.12f, .68f, 0}, {.15f, .36f, -.03f}, {0, .7f, .15f});
	m.C(TORSO, BARK, {0, .66f, 0}, {.03f, 1.12f, .02f}, .215f, .185f, .1f);
	m.C(TORSO, BARK, {.03f, 1.12f, .02f}, {0, 1.5f, 0}, .185f, .18f, .08f);
	m.C(HEAD, BARK, {0, 1.5f, 0}, {-.02f, 1.9f, .02f}, .18f, .15f, .08f);
	// peeling bark
	m.B(TORSO, NOSE, {.17f, 1.2f, -.1f}, {.05f, .1f, .012f}, .008f, .01f, .25f, .25f, .9f);
	m.B(TORSO, NOSE, {-.18f, .92f, -.08f}, {.05f, .07f, .012f}, .008f, .01f, -.3f, .2f, -1.0f);
	// face
	m.C(HEAD, DARK, {-.1f, 1.79f, -.155f}, {-.035f, 1.75f, -.185f}, .02f, .014f, .02f);
	m.C(HEAD, DARK, {.1f, 1.81f, -.15f}, {.035f, 1.75f, -.185f}, .02f, .014f, .02f);
	eyes(m, {.068f, 1.71f, -.158f}, .031f);
	m.C(HEAD, NOSE, {0, 1.71f, -.17f}, {.015f, 1.62f, -.3f}, .03f, .022f, .03f); m.C(HEAD, WOOD, {.015f, 1.62f, -.3f}, {.03f, 1.61f, -.35f}, .02f, .01f, .01f);
	m.cut(JAW, {0, 1.545f, -.18f}, {.085f, .018f, .06f}, .012f, .1f);
	m.E(JAW, BARK, {0, 1.49f, -.13f}, {.1f, .05f, .07f}, .03f);
	both([&](float s, int i) {
		m.C(ARML + i, BARK, {.13f * s, 1.42f, 0}, {.42f * s, 1.08f, .03f}, .085f, .055f, .06f);
		m.C(FOREL + i, BARK, {.42f * s, 1.08f, .03f}, {.45f * s, .74f, -.04f}, .055f, .042f, .03f);
		m.C(ARML + i, WOOD, {.3f * s, 1.24f, .01f}, {.44f * s, 1.38f, .06f}, .025f, .008f, .02f);
		twigHand(m, {.45f * s, .72f, -.04f}, s, FOREL + i, .95f, WOOD);
		m.C(LEGL + i, BARK, {.12f * s, .68f, 0}, {.15f * s, .36f, -.03f}, .12f, .08f, .08f);
		m.C(SHINL + i, BARK, {.15f * s, .36f, -.03f}, {.15f * s, .07f, 0}, .08f, .085f, .04f);
		rootFoot(m, {.15f * s, 0, 0}, s, SHINL + i, .8f, WOOD);
	});
	// crown: a few branches, and leaves gathered around them
	V tip[7] = {{-.34f, 2.02f, 0}, {.36f, 2.06f, .02f}, {0, 2.26f, .05f}, {-.16f, 2.14f, -.2f}, {.2f, 2.16f, -.17f}, {-.12f, 2.12f, .28f}, {.2f, 2.08f, .26f}};
	for (auto &p : tip) { m.C(HEAD, WOOD, {0, 1.86f, .02f}, p, .045f, .015f, .04f); m.E(HEAD, LEAF, p, {.17f, .13f, .17f}, .05f); }
	Mesh o = build(m); size_t t = o.i.size();
	auto leaf = [](const Vert &v) { return v.mat == LEAF; };
	grow(o, {2300, .10f, .062f, hex(0x7d9a26), hex(0xd3cf4a), .3f, .8f, .6f, leaf, .1f}, t);
	grow(o, {500, .11f, .06f, hex(0xb8b838), hex(0xeec23e), .6f, 1, .4f, leaf, .2f}, t);
	grow(o, {70, .09f, .055f, hex(0x8da82c), hex(0xd8d04a), .3f, .8f, .6f, [](const Vert &v) { return v.mat == WOOD && v.p.y > 1.27f && v.p.y < 1.5f; }}, t);
	return o;
}

Mesh old_spruce(Model &m) {
	m.name = "old_spruce"; paint(m); m.rough = .045f; m.freq = 7; m.tallness = 4; m.style = 2; m.cell = .034f;
	m.colour[BARK] = hex(0x5f4836); m.colour[SKIN] = m.colour[BARK]; m.colour[DARK] = hex(0x2b1f16); m.colour[NOSE] = hex(0x7d6046); m.colour[LEAF] = hex(0x1c3320); m.colour[EYE] = hex(0xffb347); m.colour[WOOD] = hex(0x4b3829);
	joints(m, {0, .95f, 0}, {0, 2.06f, -.08f}, {.52f, 1.92f, 0}, {.84f, 1.4f, .03f}, {.3f, .9f, 0}, {.36f, .48f, -.03f}, {0, .9f, .4f});
	m.C(TORSO, BARK, {0, .86f, 0}, {0, 1.5f, .02f}, .54f, .46f, .2f);
	m.C(TORSO, BARK, {0, 1.5f, .02f}, {0, 2.05f, -.02f}, .46f, .4f, .15f);
	both([&](float s, int) { m.C(TORSO, BARK, {.34f * s, .8f, -.28f}, {.2f * s, 1.7f, -.38f}, .12f, .07f, .1f); m.C(TORSO, BARK, {.4f * s, .8f, .25f}, {.28f * s, 1.8f, .3f}, .13f, .08f, .1f); });
	m.C(HEAD, BARK, {0, 2.05f, -.02f}, {0, 2.5f, .02f}, .39f, .3f, .1f);
	// an old man's face
	m.C(HEAD, BARK, {-.29f, 2.36f, -.29f}, {-.05f, 2.29f, -.42f}, .07f, .06f, .06f); m.C(HEAD, BARK, {.29f, 2.36f, -.29f}, {.05f, 2.29f, -.42f}, .07f, .06f, .06f);
	eyes(m, {.145f, 2.2f, -.365f}, .05f);
	m.C(HEAD, NOSE, {0, 2.26f, -.38f}, {.02f, 2.06f, -.62f}, .065f, .08f, .05f); m.E(HEAD, NOSE, {.02f, 2.03f, -.63f}, {.1f, .085f, .09f}, .05f);
	both([&](float s, int) { m.E(HEAD, BARK, {.2f * s, 2.08f, -.34f}, {.1f, .08f, .08f}, .05f); });
	m.cut(JAW, {0, 1.93f, -.4f}, {.17f, .03f, .1f}, .02f); m.E(JAW, BARK, {0, 1.84f, -.34f}, {.2f, .08f, .12f}, .05f);
	both([&](float s, int i) {
		m.C(ARML + i, BARK, {.4f * s, 1.92f, 0}, {.84f * s, 1.4f, .03f}, .2f, .13f, .12f);
		m.C(FOREL + i, BARK, {.84f * s, 1.4f, .03f}, {.92f * s, .8f, -.06f}, .13f, .12f, .05f);
		m.C(FOREL + i, WOOD, {.88f * s, 1.15f, .02f}, {1.08f * s, 1.3f, .08f}, .045f, .012f, .03f);
		twigHand(m, {.92f * s, .76f, -.06f}, s, FOREL + i, 2.0f, BARK);
		m.C(LEGL + i, BARK, {.3f * s, .9f, 0}, {.36f * s, .48f, -.03f}, .27f, .2f, .12f);
		m.C(SHINL + i, BARK, {.36f * s, .48f, -.03f}, {.36f * s, .1f, 0}, .2f, .2f, .06f);
		rootFoot(m, {.36f * s, 0, 0}, s, SHINL + i, 1.9f, BARK);
	});
	// boughs in layers, like a cloak and a tall hat
	auto skirt = [&](int bone, float y, float r, float drop, int n, float turn, float back) {
		for (int i = 0; i < n; i++) {
			float a = turn + i * 2 * PI / n; if (back > 0 && cosf(a) > back) continue;      // leave the front open
			V d{sinf(a), 0, -cosf(a)};
			m.C(bone, LEAF, d * (r * .35f) + V{0, y, 0}, d * r + V{0, y - drop, 0}, .085f, .03f, .06f);
		}
	};
	skirt(TORSO, 1.98f, .82f, .3f, 13, .1f, .55f); skirt(TORSO, 1.7f, .74f, .32f, 13, .35f, .4f);
	skirt(HEAD, 2.58f, .62f, .2f, 12, 0, 0); skirt(HEAD, 2.8f, .47f, .17f, 10, .3f, 0); skirt(HEAD, 3.0f, .33f, .14f, 8, .1f, 0); skirt(HEAD, 3.18f, .2f, .1f, 6, .4f, 0);
	m.C(HEAD, LEAF, {0, 2.5f, .02f}, {.03f, 3.36f, .03f}, .2f, .02f, .05f);
	// bracket mushrooms
	for (int i = 0; i < 3; i++) { m.E(TORSO, RED, {.44f - .03f * i, 1.12f + i * .15f, -.2f - .03f * i}, {.12f, .035f, .11f}, .01f, -.1f); m.E(TORSO, CREAM, {.44f - .03f * i, 1.09f + i * .15f, -.2f - .03f * i}, {.105f, .03f, .095f}, .01f, -.1f); }
	m.colour[RED] = hex(0xa8642c);
	Mesh o = build(m); size_t t = o.i.size();
	auto leaf = [](const Vert &v) { return v.mat == LEAF; };
	grow(o, {4200, .17f, .03f, hex(0x24452a), hex(0x4f7a44), .55f, .6f, .3f, leaf, .15f}, t);
	grow(o, {700, .13f, .03f, hex(0x5d8a48), hex(0x86a85a), .3f, .7f, .4f, leaf, .1f}, t);
	grow(o, {620, .46f, .028f, hex(0x8d9a80), hex(0xc2c9ac), .93f, .9f, .1f, [](const Vert &v) { return (v.mat == BARK || v.mat == MOUTH) && v.p.y > 1.74f && v.p.y < 1.94f && v.p.z < -.28f && fabsf(v.p.x) < .3f; }}, t);
	grow(o, {110, .12f, .022f, hex(0x9aa58c), hex(0xccd2b8), .6f, .6f, .2f, [](const Vert &v) { return v.mat == BARK && v.p.y > 2.3f && v.p.y < 2.44f && v.p.z < -.3f; }}, t);
	grow(o, {300, .3f, .024f, hex(0x7f8c74), hex(0xb3bb9e), .95f, .9f, .08f, [](const Vert &v) { return v.mat == BARK && fabsf(v.p.x) > .55f && v.p.y > 1.0f && v.n.y < -.05f; }}, t);
	return o;
}

Mesh twisted_pine(Model &m) {
	m.name = "twisted_pine"; paint(m); m.rough = .03f; m.freq = 8; m.tallness = 2.2f; m.style = 2; m.cell = .026f;
	m.colour[BARK] = hex(0xa8623a); m.colour[SKIN] = m.colour[BARK]; m.colour[DARK] = hex(0x3a2016); m.colour[NOSE] = hex(0xc27e4e); m.colour[LEAF] = hex(0x27482a); m.colour[EYE] = hex(0x9dff5a); m.colour[WOOD] = hex(0x74492f);
	joints(m, {0, .82f, 0}, {.06f, 1.72f, -.05f}, {.28f, 1.55f, 0}, {.5f, 1.16f, .04f}, {.17f, .78f, 0}, {.21f, .42f, -.05f}, {0, .8f, .2f});
	// two trunks wound around each other
	for (int k = 0; k < 2; k++) for (int i = 0; i < 9; i++) {
		auto P = [&](float t) { float a = t * 5.2f + k * PI; float r = .13f - .05f * t; return V{sinf(a) * r + .06f * t, .74f + t * .98f, cosf(a) * r - .04f * t}; };
		m.C(TORSO, k ? BARK : WOOD, P(i / 9.f), P((i + 1) / 9.f), .175f - .005f * i, .17f - .005f * i, .05f);
	}
	m.C(HEAD, BARK, {.06f, 1.7f, -.04f}, {.02f, 2.06f, -.02f}, .175f, .14f, .08f);
	m.C(HEAD, DARK, {-.1f, 1.96f, -.16f}, {-.02f, 1.9f, -.215f}, .032f, .02f, .03f); m.C(HEAD, DARK, {.17f, 1.99f, -.15f}, {.07f, 1.9f, -.215f}, .032f, .02f, .03f);
	V eL{-.045f, 1.85f, -.195f}, eR{.115f, 1.86f, -.19f};       // one eye larger than the other
	m.E(HEAD, DARK, eL + V{0, 0, .02f}, {.065f, .055f, .04f}, .02f); m.E(HEAD, EYE, eL, {.045f, .04f, .035f}, .004f); m.E(HEAD, PUPIL, eL + V{0, 0, -.028f}, {.012f, .025f, .014f}, .003f);
	m.E(HEAD, DARK, eR + V{0, 0, .02f}, {.05f, .045f, .04f}, .02f); m.E(HEAD, EYE, eR, {.032f, .03f, .028f}, .004f); m.E(HEAD, PUPIL, eR + V{0, 0, -.022f}, {.01f, .019f, .012f}, .003f);
	m.C(HEAD, NOSE, {.04f, 1.84f, -.2f}, {.02f, 1.74f, -.4f}, .04f, .035f, .03f); m.C(HEAD, NOSE, {.02f, 1.74f, -.4f}, {.07f, 1.66f, -.46f}, .035f, .012f, .02f);
	m.E(JAW, BARK, {.05f, 1.62f, -.15f}, {.13f, .06f, .1f}, .04f);
	m.cut(JAW, {.05f, 1.685f, -.2f}, {.12f, .025f, .08f}, .012f, .22f);
	for (int i = 0; i < 3; i++) m.C(JAW, TOOTH, {-.01f + .06f * i, 1.65f + .013f * i, -.225f}, {-.01f + .06f * i, 1.7f + .013f * i, -.235f}, .014f, .004f, .004f);
	both([&](float s, int i) {
		V sh{.2f * s + .03f, 1.55f, 0}, mid{.42f * s, 1.42f, .08f}, el{.5f * s, 1.16f, .04f}, wr{.54f * s, .8f, -.06f};
		m.C(ARML + i, BARK, sh, mid, .11f, .085f, .07f); m.C(ARML + i, BARK, mid, el, .085f, .075f, .05f);
		m.C(FOREL + i, BARK, el, {.58f * s, .98f, .0f}, .075f, .07f, .03f); m.C(FOREL + i, WOOD, {.58f * s, .98f, 0}, wr, .07f, .06f, .03f);
		twigHand(m, wr + V{0, -.02f, 0}, s, FOREL + i, 1.45f, WOOD);
		m.C(LEGL + i, BARK, {.15f * s, .78f, 0}, {.21f * s, .42f, -.05f}, .15f, .1f, .08f);
		m.C(SHINL + i, WOOD, {.21f * s, .42f, -.05f}, {.2f * s, .08f, .02f}, .1f, .095f, .05f);
		rootFoot(m, {.2f * s, 0, .01f}, s, SHINL + i, 1.15f, WOOD);
	});
	// windswept branches with flat tufts, leaning one way
	V b[6] = {{-.4f, 2.2f, .1f}, {.0f, 2.42f, .06f}, {.46f, 2.34f, .12f}, {.62f, 2.12f, -.06f}, {.18f, 2.26f, .34f}, {-.12f, 2.28f, -.2f}};
	for (int i = 0; i < 6; i++) { V a{.02f, 2.0f, -.02f}, c = mix(a, b[i], .5f) + V{.05f, -.06f, .02f}; m.C(HEAD, WOOD, a, c, .065f, .04f, .05f); m.C(HEAD, WOOD, c, b[i], .04f, .02f, .02f); m.E(HEAD, LEAF, b[i] + V{0, .03f, 0}, {.2f - .012f * i, .055f, .17f}, .02f, -.08f); }
	m.C(HEAD, WOOD, {-.05f, 2.02f, .06f}, {-.3f, 2.02f, .3f}, .04f, .01f, .03f);
	Mesh o = build(m); size_t t = o.i.size();
	auto leaf = [](const Vert &v) { return v.mat == LEAF; };
	grow(o, {3000, .13f, .016f, hex(0x2a5230), hex(0x6d9148), -.35f, .5f, .5f, leaf}, t);
	grow(o, {500, .11f, .018f, hex(0x6f8f3e), hex(0xa7b558), -.4f, .6f, .5f, leaf}, t);
	grow(o, {240, .16f, .02f, hex(0x6f7d42), hex(0x9aa35c), .9f, .8f, .15f, [](const Vert &v) { return (v.mat == BARK || v.mat == WOOD) && v.p.y > 1.0f && v.p.y < 1.6f && v.n.y < -.1f && fabsf(v.p.x) > .25f; }}, t);
	return o;
}

/// A long, sharp piece of ice from a to b.
void ice(Model &m, int bone, V a, V b, float r) { m.C(bone, METAL, a, mix(a, b, .45f), r, r * .8f, .012f); m.C(bone, METAL, mix(a, b, .42f), b, r * .78f, r * .06f, .01f); }

Mesh frost_troll(Model &m) {
	m.name = "frost_troll"; paint(m); m.rough = .022f; m.freq = 7; m.cell = .028f;
	m.colour[SKIN] = hex(0x6f93a8); m.colour[DARK] = hex(0x2d4658); m.colour[NOSE] = hex(0x8fa9c4); m.colour[METAL] = hex(0xb9e6f5); m.colour[MOSS] = hex(0xc9d3d8); m.colour[EYE] = hex(0xbdf6ff); m.colour[LEATHER] = hex(0x4a3a30);
	joints(m, {0, 1.12f, 0}, {0, 2.02f, -.24f}, {.52f, 1.86f, 0}, {.74f, 1.3f, .04f}, {.25f, 1.06f, 0}, {.3f, .57f, -.06f}, {0, 1.05f, .3f});
	// lean and stooping, with a mantle of white fur
	m.E(TORSO, SKIN, {0, 1.24f, -.02f}, {.36f, .34f, .3f}, .1f);
	m.E(TORSO, SKIN, {0, 1.64f, .04f}, {.48f, .36f, .33f}, .16f);
	m.C(TORSO, SKIN, {0, 1.82f, 0}, {0, 2.04f, -.28f}, .19f, .16f, .1f);
	m.E(TORSO, MOSS, {0, 1.9f, .14f}, {.56f, .2f, .34f}, .05f, 0, -.15f);
	m.E(TORSO, MOSS, {0, 1.04f, 0}, {.4f, .17f, .34f}, .04f);
	m.T(TORSO, LEATHER, {0, 1.17f, -.01f}, .37f, .04f, .01f);
	both([&](float s, int) { m.E(TORSO, MOSS, {.5f * s, 1.93f, .03f}, {.23f, .17f, .24f}, .05f, -.35f * s); });
	// ice that has frozen to his back
	V top[6] = {{0, 2.62f, .62f}, {-.26f, 2.5f, .5f}, {.27f, 2.44f, .52f}, {-.1f, 2.18f, .74f}, {.14f, 2.06f, .7f}, {-.46f, 2.36f, .3f}};
	for (int i = 0; i < 6; i++) ice(m, TORSO, V{top[i].x * .6f, 1.86f - (i > 2) * .12f, .22f}, top[i], .085f - .006f * i);
	// long face, icicle nose, a crown of ice
	m.E(HEAD, SKIN, {0, 2.2f, -.38f}, {.235f, .29f, .27f}, .06f);
	m.C(HEAD, SKIN, {-.17f, 2.31f, -.6f}, {.17f, 2.31f, -.6f}, .058f, .058f, .06f);
	eyes(m, {.108f, 2.235f, -.622f}, .043f);
	m.C(HEAD, NOSE, {0, 2.27f, -.62f}, {0, 2.09f, -.9f}, .055f, .06f, .05f); m.E(HEAD, NOSE, {0, 2.07f, -.91f}, {.068f, .06f, .06f}, .03f);
	ice(m, HEAD, {0, 2.04f, -.92f}, {.01f, 1.84f, -.94f}, .026f);
	m.E(JAW, SKIN, {0, 1.97f, -.48f}, {.19f, .11f, .2f}, .05f);
	m.cut(JAW, {0, 2.045f, -.62f}, {.16f, .02f, .13f}, .014f);
	both([&](float s, int) {
		m.C(JAW, TOOTH, {.11f * s, 2.01f, -.62f}, {.12f * s, 2.12f, -.65f}, .022f, .006f, .006f);
		m.E(HEAD, SKIN, {.13f * s, 2.13f, -.56f}, {.07f, .06f, .07f}, .05f);
		m.C(HEAD, SKIN, {.2f * s, 2.24f, -.33f}, {.56f * s, 2.1f, -.16f}, .08f, .014f, .04f); m.E(HEAD, NOSE, {.36f * s, 2.18f, -.265f}, {.12f, .032f, .02f}, .02f, -.36f * s);
	});
	for (int i = 0; i < 9; i++) { float a = (i - 4) * .52f, h = .34f - .035f * abs(i - 4) + .07f * (i % 2); V d{sinf(a), 0, -cosf(a)}; ice(m, HEAD, V{d.x * .19f, 2.4f, -.36f + d.z * .19f}, V{d.x * .32f, 2.42f + h, -.34f + d.z * .3f}, .042f); }
	for (int i = 0; i < 9; i++) { float a = (i - 4) * .3f, l = .36f - .05f * abs(i - 4) + .05f * (i % 2); ice(m, JAW, V{sinf(a) * .17f, 1.94f, -.47f - cosf(a) * .17f}, V{sinf(a) * .2f, 1.94f - l, -.5f - cosf(a) * .2f}, .034f); }
	both([&](float s, int i) {
		m.C(ARML + i, SKIN, {.48f * s, 1.84f, 0}, {.74f * s, 1.3f, .04f}, .15f, .11f, .1f);
		m.E(ARML + i, SKIN, {.6f * s, 1.62f, .02f}, {.13f, .2f, .13f}, .07f, .4f * s);
		m.C(FOREL + i, SKIN, {.74f * s, 1.3f, .04f}, {.79f * s, .82f, -.05f}, .11f, .13f, .06f);
		m.E(FOREL + i, MOSS, {.76f * s, 1.06f, .0f}, {.17f, .15f, .17f}, .04f);
		trollHand(m, {.8f * s, .7f, -.07f}, s, FOREL + i, 1.15f);
		// claws of ice as long as his hand
		for (int k = 0; k < 3; k++) ice(m, FOREL + i, {(.84f + .02f * k) * s, .66f, -.2f + .13f * k}, {(.86f + .03f * k) * s, .16f + .04f * k, -.3f + .15f * k}, .046f);
		ice(m, FOREL + i, {.86f * s, 1.0f, .06f}, {1.12f * s, 1.2f, .2f}, .055f); ice(m, FOREL + i, {.87f * s, .9f, .05f}, {1.06f * s, .98f, .22f}, .045f);
		m.C(LEGL + i, SKIN, {.25f * s, 1.04f, 0}, {.3f * s, .57f, -.06f}, .19f, .13f, .1f);
		m.C(SHINL + i, SKIN, {.3f * s, .57f, -.06f}, {.3f * s, .13f, .02f}, .125f, .11f, .06f);
		m.E(SHINL + i, MOSS, {.3f * s, .27f, .0f}, {.17f, .17f, .17f}, .04f);
		trollFoot(m, {.3f * s, 0, 0}, s, SHINL + i, 1.2f);
	});
	m.C(TAIL, SKIN, {0, 1.02f, .3f}, {0, .72f, .56f}, .06f, .04f, .06f); m.C(TAIL, SKIN, {0, .72f, .56f}, {.03f, .7f, .84f}, .04f, .028f, .03f); m.E(TAIL, MOSS, {.03f, .72f, .9f}, {.06f, .06f, .1f}, .03f);
	Mesh o = build(m); size_t t = o.i.size();
	auto fur = [](const Vert &v) { return v.mat == MOSS; };
	grow(o, {3400, .16f, .02f, hex(0x9fb0ba), hex(0xf2f7f8), .55f, .7f, .28f, fur, .15f}, t);
	grow(o, {700, .24f, .022f, hex(0x8397a4), hex(0xdfe9ec), .85f, .9f, .15f, [](const Vert &v) { return v.mat == MOSS && v.n.y < .2f && v.p.y > .8f; }}, t);
	grow(o, {420, .17f, .014f, hex(0xaebcc4), hex(0xf4f8f9), .3f, .8f, .3f, [](const Vert &v) { return v.mat == SKIN && v.p.y > 2.3f && v.p.z > -.5f; }, .2f}, t);
	return o;
}

Mesh rowan(Model &m) {
	m.name = "rowan"; paint(m); m.rough = .012f; m.freq = 9; m.tallness = 3; m.style = 2; m.cell = .025f;
	m.colour[BARK] = hex(0x8d8479); m.colour[SKIN] = m.colour[BARK]; m.colour[DARK] = hex(0x33281f); m.colour[NOSE] = hex(0xa59a8b); m.colour[WOOD] = hex(0x6b5a4c); m.colour[LEAF] = hex(0x8c2f16); m.colour[RED] = hex(0xe0370f); m.colour[EYE] = hex(0xffe27a); m.colour[CREAM] = hex(0xb09078); m.colour[STONE] = hex(0x6d6662);
	joints(m, {0, .92f, 0}, {0, 1.76f, -.02f}, {.2f, 1.6f, 0}, {.4f, 1.22f, .05f}, {.12f, .86f, 0}, {.15f, .46f, -.04f}, {0, .9f, .2f});
	// a slender trunk with a waist, and a gown of autumn leaves
	m.C(TORSO, BARK, {0, .88f, 0}, {.015f, 1.2f, .01f}, .2f, .135f, .1f);
	m.C(TORSO, BARK, {.015f, 1.2f, .01f}, {0, 1.56f, 0}, .135f, .17f, .1f);
	m.C(TORSO, BARK, {0, 1.56f, 0}, {0, 1.78f, -.02f}, .1f, .08f, .08f);
	for (int j = 0; j < 3; j++) for (int i = 0; i < 15 - j; i++) {
		float a = i * 2 * PI / (15 - j) + j * .3f, r = .56f - .1f * j, y = 1.06f + .05f * j, d = .72f - .2f * j; V w{sinf(a), 0, -cosf(a)};
		m.C(TORSO, LEAF, w * .16f + V{0, y, 0}, w * (r * .66f) + V{0, y - d * .45f, 0}, .06f, .06f, .05f); m.C(TORSO, LEAF, w * (r * .66f) + V{0, y - d * .45f, 0}, w * r + V{0, y - d, 0}, .06f, .025f, .03f);
	}
	// a calm old face
	m.C(HEAD, BARK, {0, 1.76f, -.02f}, {0, 2.08f, 0}, .145f, .15f, .06f);
	eyes(m, {.062f, 1.95f, -.135f}, .029f);
	both([&](float s, int) { m.C(HEAD, WOOD, {.025f * s, 1.995f, -.16f}, {.12f * s, 2.02f, -.125f}, .017f, .01f, .02f); m.E(HEAD, NOSE, {.075f * s, 1.88f, -.125f}, {.045f, .035f, .03f}, .03f); });
	m.C(HEAD, NOSE, {0, 1.97f, -.15f}, {.0f, 1.875f, -.215f}, .02f, .026f, .025f);
	m.cut(JAW, {0, 1.81f, -.15f}, {.05f, .012f, .05f}, .01f); m.E(JAW, BARK, {0, 1.76f, -.1f}, {.075f, .045f, .06f}, .03f);
	// two great branches like antlers, leaves in tufts and berries hanging in bunches
	vector<V> tufts, bunches;
	both([&](float s, int) {
		V p[5] = {{.07f * s, 2.1f, .02f}, {.24f * s, 2.32f, .06f}, {.5f * s, 2.42f, .02f}, {.72f * s, 2.62f, -.04f}, {.78f * s, 2.82f, -.02f}};
		for (int i = 0; i < 4; i++) m.C(HEAD, WOOD, p[i], p[i + 1], .062f - .011f * i, .051f - .011f * i, .04f);
		V q[4] = {{.3f * s, 2.62f, .1f}, {.52f * s, 2.72f, .16f}, {.62f * s, 2.34f, -.16f}, {.16f * s, 2.56f, -.1f}}; V f[4] = {p[1], p[2], p[2], p[1]};
		for (int i = 0; i < 4; i++) { m.C(HEAD, WOOD, f[i], q[i], .03f, .012f, .03f); tufts.push_back(q[i]); }
		tufts.push_back(p[4]); tufts.push_back(p[3] + V{.08f * s, -.04f, .06f});
		bunches.push_back(V{.44f * s, 2.24f, -.05f}); bunches.push_back(V{.7f * s, 2.38f, .02f}); bunches.push_back(V{.24f * s, 2.42f, -.16f});
	});
	for (auto &p : tufts) m.E(HEAD, LEAF, p, {.11f, .055f, .11f}, .03f);
	auto bunch = [&](int bone, V p, float r, int n) { for (int i = 0; i < n; i++) { float a = i * 2.4f, q = r * sqrtf((i + .5f) / n) * 1.5f; m.E(bone, RED, p + V{sinf(a) * q, -.03f - r * 1.1f * (1 - q / (r * 1.6f)) + .012f * (i % 3), cosf(a) * q}, {.03f, .03f, .03f}, .004f); } m.C(bone, WOOD, p + V{0, .12f, 0}, p, .012f, .008f, .01f); };
	for (auto &p : bunches) bunch(HEAD, p, .075f, 12);
	bunch(TORSO, {.16f, 1.1f, -.2f}, .07f, 10); bunch(TORSO, {-.2f, 1.08f, -.12f}, .06f, 8);
	// hair of hanging leaves down the back
	for (int i = 0; i < 9; i++) { float a = (i - 4) * .42f; V d{sinf(a), 0, cosf(a)}; m.C(HEAD, LEAF, d * .1f + V{0, 2.12f, .02f}, d * .2f + V{0, 1.86f, .04f}, .05f, .045f, .04f); m.C(HEAD, LEAF, d * .2f + V{0, 1.86f, .04f}, d * .27f + V{0, 1.42f + .05f * (i % 2), .06f}, .045f, .015f, .03f); }
	// a waxwing on the shoulder
	m.E(TORSO, CREAM, {-.27f, 1.79f, .0f}, {.055f, .06f, .09f}, .02f, 0, .5f); m.E(TORSO, CREAM, {-.27f, 1.87f, -.05f}, {.042f, .04f, .045f}, .02f); m.C(TORSO, CREAM, {-.27f, 1.89f, -.03f}, {-.27f, 1.95f, .03f}, .02f, .006f, .02f); m.C(TORSO, DARK, {-.27f, 1.875f, -.08f}, {-.27f, 1.87f, -.12f}, .013f, .004f, .006f); m.C(TORSO, STONE, {-.27f, 1.76f, .06f}, {-.27f, 1.68f, .16f}, .03f, .014f, .02f);
	both([&](float s, int i) {
		m.C(ARML + i, BARK, {.15f * s, 1.6f, 0}, {.4f * s, 1.22f, .05f}, .075f, .05f, .06f);
		m.C(FOREL + i, BARK, {.4f * s, 1.22f, .05f}, {.45f * s, .86f, -.05f}, .05f, .042f, .03f);
		for (int k = 0; k < 4; k++) m.E(FOREL + i, RED, {(.44f + .05f * sinf(k * 1.6f)) * s, .94f, -.03f + .055f * cosf(k * 1.6f)}, {.024f, .024f, .024f}, .004f);
		twigHand(m, {.455f * s, .83f, -.05f}, s, FOREL + i, 1.05f, WOOD);
		for (int k = 0; k < 3; k++) m.C(k < 2 ? ARML + i : FOREL + i, LEAF, {(.24f + .09f * k) * s, 1.45f - .14f * k, .03f}, {(.28f + .11f * k) * s, 1.22f - .16f * k, .1f}, .035f, .012f, .02f);
		m.C(LEGL + i, BARK, {.12f * s, .86f, 0}, {.15f * s, .46f, -.04f}, .115f, .08f, .08f);
		m.C(SHINL + i, BARK, {.15f * s, .46f, -.04f}, {.15f * s, .08f, 0}, .08f, .08f, .04f);
		rootFoot(m, {.15f * s, 0, 0}, s, SHINL + i, .95f, WOOD);
	});
	Mesh o = build(m); size_t t = o.i.size();
	auto leaf = [](const Vert &v) { return v.mat == LEAF; };
	grow(o, {3600, .1f, .036f, hex(0xa3230c), hex(0xf08a1e), .45f, .7f, .4f, leaf, .15f}, t);
	grow(o, {1100, .12f, .034f, hex(0xe0581a), hex(0xffc53a), .3f, .9f, .5f, [](const Vert &v) { return v.mat == LEAF && v.p.y > 2.2f; }, .2f}, t);
	grow(o, {500, .1f, .032f, hex(0x6d7a24), hex(0xb8a032), .5f, .7f, .4f, leaf, .15f}, t);
	return o;
}

bool isMoss(const Vert &v) { return v.mat == MOSS; }
/// First-person arm: the hand at the middle, the arm running back (+z) and down. Right arm; the left is mirrored.
Mesh arm(const Model &body) {
	Model m; for (int i = 0; i < MATS; i++) m.colour[i] = body.colour[i];
	m.name = body.name; m.style = body.style; m.cell = body.name.find("troll") != string::npos ? .012f : .0095f; m.freq = body.freq * 2.2f; m.tallness = 1; m.rough = body.rough * .28f;
	string n = body.name; V back{.02f, -.30f, .80f}, wrist{.0f, -.03f, .13f}; Mesh o;
	if (n.find("troll") != string::npos) {
		bool slim = n == "forest_troll"; float w = slim ? .8f : 1;
		m.C(0, SKIN, wrist, {.01f, -.13f, .40f}, .085f * w, .125f * w, .05f); m.C(0, SKIN, {.01f, -.13f, .40f}, {.03f, -.5f, 1.35f}, .125f * w, .17f * w, .05f);
		m.E(0, SKIN, {0, 0, 0}, {.125f * w, .095f, .125f}, .05f);
		for (int i = 0; i < 4; i++) {
			float x = (-.085f + .057f * i) * w, z = -.095f - (i == 1 || i == 2) * .014f;
			m.E(0, SKIN, {x, .055f, z}, {.036f * w, .036f, .042f}, .018f);
			m.C(0, SKIN, {x, .045f, z - .02f}, {x, -.035f, z - .055f}, .034f * w, .031f * w, .012f);
			m.C(0, SKIN, {x, -.035f, z - .055f}, {x, -.075f, z + .02f}, .031f * w, .026f * w, .01f);
		}
		m.C(0, SKIN, {-.105f * w, -.02f, .02f}, {-.13f * w, -.045f, -.08f}, .042f * w, .036f * w, .03f); m.C(0, SKIN, {-.13f * w, -.045f, -.08f}, {-.06f * w, -.062f, -.145f}, .034f * w, .026f * w, .02f);
		m.E(0, NAIL, {-.045f * w, -.05f, -.168f}, {.02f, .016f, .014f}, .004f);
		if (slim) { m.C(0, LEATHER, {0, -.055f, .2f}, {.005f, -.11f, .36f}, .095f, .112f, .006f); for (int i = 0; i < 3; i++) m.T(0, ROPE, {0, -.063f - .022f * i, .22f + .055f * i}, .1f + .006f * i, .009f, .003f, 0, PI / 2 - .3f); }
		if (n == "bridge_troll") {
			for (int i = 0; i < 4; i++) m.B(0, STONE, {.008f * (i % 2), .035f - i * .034f, .235f + .085f * i}, {.062f + .005f * i, .022f, .036f}, .012f, .006f, .06f * (i % 2 ? 1 : -1), .32f);
			m.T(0, METAL, {0, -.045f, .165f}, .1f, .02f, .004f, 0, PI / 2 - .3f);
			for (int i = 0; i < 4; i++) m.B(0, STONE, {-.085f + .057f * i, .082f, -.085f}, {.026f, .016f, .03f}, .009f, .004f);
		}
		if (n == "frost_troll") {
			for (int i = 0; i < 3; i++) ice(m, 0, {-.062f + .062f * i, .05f, -.08f}, {-.075f + .08f * i, .035f - .01f * i, -.42f - .04f * (i == 1)}, .026f);
			m.E(0, MOSS, {.0f, -.06f, .3f}, {.13f, .11f, .12f}, .03f, 0, .33f); ice(m, 0, {.08f, .0f, .3f}, {.2f, .12f, .4f}, .028f); ice(m, 0, {.09f, -.06f, .42f}, {.2f, .02f, .55f}, .026f);
		}
		if (n == "mountain_troll") m.E(0, MOSS, {.0f, -.005f, .36f}, {.085f, .05f, .13f}, .03f, 0, .33f);
		o = build(m); size_t t = o.i.size();
		if (n == "mountain_troll") {
			grow(o, {1100, .024f, .006f, hex(0x5f7a2e), hex(0x9aa648), .1f, .4f, .5f, [](const Vert &v) { return v.mat == MOSS; }, .2f}, t);
			grow(o, {420, .06f, .006f, hex(0x5a543f), hex(0x8f8668), -.1f, .4f, .4f, [](const Vert &v) { return v.mat == SKIN && v.p.z > .22f && v.n.y > .1f; }, .4f}, t);
		}
		if (n == "frost_troll") grow(o, {1500, .07f, .007f, hex(0x9fb0ba), hex(0xf2f7f8), .1f, .6f, .35f, isMoss, .3f}, t);
		if (slim) grow(o, {260, .05f, .005f, hex(0x7a3d16), hex(0xb86222), 0, .4f, .4f, [](const Vert &v) { return v.mat == SKIN && v.p.z > .42f && v.n.y > .1f; }, .4f}, t);
		if (n == "bridge_troll") grow(o, {130, .1f, .012f, hex(0x27402c), hex(0x4f7044), .8f, .7f, .2f, [](const Vert &v) { return v.mat == STONE && v.p.z > .2f && fabsf(v.n.x) > .5f; }}, t);
	} else {
		float w = n == "birch" ? .62f : n == "old_spruce" ? 1.25f : n == "rowan" ? .68f : .8f; int bark = BARK, twig = n == "old_spruce" ? BARK : WOOD;
		m.C(0, bark, {0, -.02f, .1f}, {.015f, -.11f, .42f}, .062f * w, .085f * w, .04f); m.C(0, bark, {.015f, -.11f, .42f}, {.03f, -.48f, 1.35f}, .085f * w, .13f * w, .04f);
		if (n == "twisted_pine") for (int i = 0; i < 12; i++) { auto P = [&](float t) { float a = t * 9; return V{.02f + sinf(a) * .062f, -.02f - t * .38f + cosf(a) * .05f, .1f + t * 1.0f}; }; m.C(0, WOOD, P(i / 12.f), P((i + 1) / 12.f), .034f, .036f, .015f); }
		m.E(0, bark, {0, 0, .03f}, {.075f * w, .05f * w, .085f}, .04f);
		for (int i = 0; i < 4; i++) {
			float x = (-.06f + .042f * i) * w, b = (i - 1.5f) * .035f;
			V k{x + b * .6f, .028f, -.10f - .012f * (i == 1 || i == 2)}, e{x + b * 1.5f, -.012f, -.215f - .02f * (i == 1 || i == 2)};
			m.C(0, twig, {x * .8f, .005f, -.01f}, k, .03f * w, .022f * w, .015f); m.E(0, twig, k, {.027f * w, .025f * w, .025f * w}, .01f); m.C(0, twig, k, e, .02f * w, .005f, .008f);
		}
		m.C(0, twig, {-.05f * w, -.01f, .02f}, {-.12f * w, .0f, -.07f}, .028f * w, .019f * w, .02f); m.C(0, twig, {-.12f * w, 0, -.07f}, {-.115f * w, -.035f, -.155f}, .019f * w, .005f, .008f);
		m.C(0, twig, {.045f * w, -.02f, .2f}, {.11f * w, .035f, .15f}, .015f, .005f, .012f);
		if (n == "old_spruce") for (int i = 0; i < 4; i++) m.C(0, LEAF, {.03f, .0f - i * .07f, .5f + i * .13f}, {(i % 2 ? -.15f : .17f), .05f - i * .07f, .46f + i * .13f}, .025f, .01f, .01f);
		if (n == "rowan") {
			for (int i = 0; i < 9; i++) { float a = i * .7f; m.E(0, RED, {sinf(a) * .056f, -.035f + cosf(a) * .056f, .16f + .012f * (i % 2)}, {.0165f, .0165f, .0165f}, .003f); }
			for (int i = 0; i < 4; i++) m.C(0, LEAF, {.02f, -.06f - i * .055f, .28f + i * .12f}, {(i % 2 ? -.12f : .14f), -.02f - i * .06f, .32f + i * .13f}, .012f, .006f, .008f);
		}
		if (n == "twisted_pine") m.E(0, LEAF, {.115f * w, .04f, .145f}, {.018f, .009f, .018f}, .008f);
		o = build(m); size_t t = o.i.size();
		auto leaf = [](const Vert &v) { return v.mat == LEAF; };
		if (n == "birch") grow(o, {6, .034f, .022f, hex(0x7d9a26), hex(0xd3cf4a), .2f, .7f, .6f, [](const Vert &v) { return v.mat == WOOD && v.p.x > .045f && v.p.z > .13f; }}, t);
		if (n == "old_spruce") { grow(o, {420, .07f, .011f, hex(0x24452a), hex(0x5f8a4c), .2f, .5f, .5f, leaf}, t); grow(o, {110, .11f, .009f, hex(0x7f8c74), hex(0xb3bb9e), .9f, .8f, .12f, [](const Vert &v) { return v.mat == BARK && v.p.z > .25f && v.n.y < -.1f; }}, t); }
		if (n == "rowan") grow(o, {150, .05f, .02f, hex(0xa3230c), hex(0xf08a1e), .1f, .7f, .4f, leaf}, t);
		if (n == "twisted_pine") grow(o, {110, .034f, .004f, hex(0x2a5230), hex(0x8fa850), -.2f, .5f, .6f, leaf}, t);
	}
	return o;
}


// --- things that are thrown, planted and summoned. Shots are one unit in radius and fly towards -z.
Model prop(float cell, float rough, float freq, int style) { Model m; paint(m); m.cell = cell; m.rough = rough; m.freq = freq; m.style = style; return m; }
auto isMat(int a) { return [a](const Vert &v) { return v.mat == a; }; }
V bend(vector<V> p, float t) {     // a smooth path through points
	float f = t * (p.size() - 1); int i = min(int(f), (int)p.size() - 2); f -= i;
	V a = p[max(0, i - 1)], b = p[i], c = p[i + 1], d = p[min((int)p.size() - 1, i + 2)];
	return (b * 2 + (c - a) * f + (a * 2 - b * 5 + c * 4 - d) * (f * f) + (b * 3 - a - c * 3 + d) * (f * f * f)) * .5f;
}
void rope(Model &m, int mat, vector<V> p, float r1, float r2, float k, int n) {
	for (int i = 0; i < n; i++) { float a = float(i) / n, b = float(i + 1) / n; m.C(0, mat, bend(p, a), bend(p, b), r1 + (r2 - r1) * a, r1 + (r2 - r1) * b, k); }
}
Mesh p_boulder(Model &m) {
	m = prop(.075f, .10f, 2.4f, 3); m.colour[STONE] = hex(0x85827a); m.colour[MOSS] = hex(0x55692c);
	m.E(0, STONE, {0, 0, 0}, {.9f, .86f, .92f}, .1f);
	V k[7] = {{.55f, .4f, .3f}, {-.6f, .1f, .4f}, {.1f, -.6f, -.45f}, {-.3f, .55f, -.5f}, {.5f, -.35f, .5f}, {.62f, .1f, -.5f}, {-.45f, -.5f, .3f}};
	for (int i = 0; i < 7; i++) m.B(0, STONE, k[i], {.34f, .3f, .32f}, .08f, .07f, i * .7f, i * 1.1f, i * .5f);
	m.E(0, MOSS, {-.25f, .72f, .1f}, {.5f, .22f, .45f}, .05f, .3f); m.E(0, MOSS, {.45f, -.55f, -.35f}, {.35f, .3f, .35f}, .05f);
	Mesh o = build(m); grow(o, {420, .13f, .035f, hex(0x5f7a2e), hex(0x9aa648), .05f, .2f, .5f, isMat(MOSS)}, o.i.size()); return o;
}
Mesh p_stone(Model &m) { m = prop(.16f, .13f, 1.7f, 0); m.colour[STONE] = hex(0x8c8a82); m.E(0, STONE, {0, 0, 0}, {1, .8f, .9f}, .1f); m.B(0, STONE, {.2f, .15f, -.1f}, {.7f, .55f, .7f}, .2f, .1f, .4f, .5f, .3f); return build(m); }
Mesh p_skip(Model &m) {        // a river stone with veins of quartz
	m = prop(.08f, .025f, 2, 0); m.colour[STONE] = hex(0x6f8796); m.colour[CREAM] = hex(0xe8f2f4); m.E(0, STONE, {0, 0, 0}, {1.15f, .42f, 1.05f}, .05f);
	both([&](float s, int) { rope(m, CREAM, {{-1.0f, .16f * s, .25f}, {-.4f, .37f * s, .05f}, {.25f, .38f * s, .2f}, {.95f, .18f * s, -.2f}}, .075f, .05f, .02f, 10); rope(m, CREAM, {{-.1f, .38f * s, .1f}, {.1f, .36f * s, -.4f}, {.05f, .16f * s, -.92f}}, .06f, .03f, .02f, 7); }); return build(m);
}
Mesh p_pinecone(Model &m) {
	m = prop(.075f, .015f, 5, 0); m.colour[WOOD] = hex(0x8a5a34); m.colour[BARK] = hex(0x5a3820); m.colour[LEAF] = hex(0x3f6a35); m.E(0, BARK, {0, 0, 0}, {.72f, .72f, 1.25f}, .05f);
	for (int i = 0; i < 46; i++) { float z = 1.15f - i * .051f, a = i * 2.4f, q = .8f * sqrtf(max(.03f, 1 - z * z / 1.7f)); V d{sinf(a), cosf(a), 0}; m.C(0, WOOD, d * (q * .6f) + V{0, 0, z + .08f}, d * (q * 1.12f) + V{0, 0, z - .1f}, .13f, .09f, .02f); }
	Mesh o = build(m); grow(o, {16, .9f, .07f, hex(0x3f6a35), hex(0x7fae56), 0, .4f, .5f, [](const Vert &v) { return v.p.z > 1.0f; }}, o.i.size()); return o;
}
Mesh p_shard(Model &m) {
	m = prop(.13f, .02f, 2, 1); m.colour[BARK] = hex(0xf0ead8); m.colour[WOOD] = hex(0xb98a55);
	for (int i = 0; i < 5; i++) { float a = (i - 2) * .42f; m.C(0, BARK, {sinf(a) * .8f, .45f - cosf(a) * .55f, 1.7f - fabsf(a) * .5f}, {sinf(a) * .35f, .2f - cosf(a) * .25f, -2.3f + fabsf(a) * .6f}, .2f, .1f, .12f); }
	m.C(0, WOOD, {0, .12f, 1.4f}, {0, .05f, -1.6f}, .2f, .1f, .06f); return build(m);
}
Mesh p_thorn(Model &m) {
	m = prop(.13f, .05f, 2.5f, 2); m.colour[BARK] = hex(0x6b4226); m.colour[EYE] = hex(0x9dff5a);
	rope(m, BARK, {{0, -.2f, 2.0f}, {0, .15f, .8f}, {0, .15f, -.8f}, {0, -.25f, -2.6f}}, .55f, .04f, .1f, 8);
	for (int i = 0; i < 5; i++) { float a = i * 2.3f, z = 1.3f - i * .55f, q = .45f - i * .06f; m.C(0, BARK, {0, .1f, z}, {sinf(a) * (q + .55f), .1f + cosf(a) * (q + .55f), z + .5f}, .16f, .02f, .08f); }
	Mesh o = build(m); grow(o, {12, .95f, .4f, hex(0x4d7030), hex(0x9ab050), 0, .4f, .5f, [](const Vert &v) { return v.p.z > 1.1f; }}, o.i.size()); return o;
}
Mesh p_needle(Model &m) { m = prop(.15f, 0, 2, 0); m.colour[LEAF] = hex(0x5d9a4a); m.colour[WOOD] = hex(0x8a5c34); m.C(0, LEAF, {0, 0, 1.6f}, {0, 0, -3.4f}, .42f, .05f, .05f); m.C(0, WOOD, {0, 0, 2.1f}, {0, 0, 1.4f}, .36f, .46f, .05f); return build(m); }
Mesh p_sap(Model &m) {
	m = prop(.1f, 0, 2, 0); m.colour[EYE] = hex(0xffa51e); m.colour[CREAM] = hex(0xffe9a8);
	m.E(0, EYE, {0, 0, 0}, {.85f, .85f, .9f}, .3f); V k[6] = {{.6f, -.4f, .2f}, {-.55f, -.5f, 0}, {0, -.7f, .5f}, {.2f, .55f, .35f}, {-.4f, .3f, .6f}, {.1f, -.1f, 1.0f}};
	for (int i = 0; i < 6; i++) m.E(0, EYE, k[i], {.38f, .38f, .38f}, .3f); m.C(0, EYE, {-.5f, -.6f, 0}, {-.55f, -1.2f, .05f}, .16f, .1f, .2f); m.C(0, EYE, {.55f, -.5f, .2f}, {.58f, -1.0f, .25f}, .14f, .09f, .2f);
	m.E(0, CREAM, {-.38f, .42f, -.6f}, {.2f, .16f, .14f}, .05f); return build(m);
}
Mesh p_claw(Model &m) {        // the end of a bramble: three thorny tendrils that catch hold
	m = prop(.022f, .008f, 14, 2); m.colour[BARK] = hex(0x5c6b2c); m.colour[WOOD] = hex(0x7a3f2a); m.C(0, BARK, {0, 0, .4f}, {0, 0, -.18f}, .036f, .055f, .02f);
	for (int i = 0; i < 3; i++) {
		float a = i * 2 * PI / 3; V d{sinf(a), cosf(a), 0}; vector<V> p = {{0, 0, -.12f}, d * .17f + V{0, 0, -.28f}, d * .32f + V{0, 0, -.16f}, d * .3f + V{0, 0, .04f}, d * .2f + V{0, 0, .06f}};
		rope(m, BARK, p, .042f, .01f, .015f, 10); for (int k = 1; k < 5; k++) { V q = bend(p, k * .19f); m.C(0, WOOD, q, q + d * .075f + V{0, 0, k % 2 ? .05f : -.05f}, .016f, .002f, .01f); }
	}
	Mesh o = build(m); grow(o, {16, .13f, .075f, hex(0x4d7030), hex(0x9ab050), 0, .6f, .6f, [](const Vert &v) { return v.mat == BARK && v.p.z > -.1f; }}, o.i.size()); return o;
}
Mesh p_coin(Model &m) {
	m = prop(.022f, .004f, 12, 0); m.colour[EYE] = hex(0xffc23a); m.colour[METAL] = hex(0xb98322);
	m.E(0, EYE, {0, 0, 0}, {.23f, .23f, .035f}, .01f); m.T(0, METAL, {0, 0, 0}, .225f, .03f, .01f, 0, PI / 2);
	both([&](float s, int) { float z = .035f * s; m.C(0, METAL, {-.09f, -.05f, z}, {0, .08f, z}, .02f, .02f, .01f); m.C(0, METAL, {0, .08f, z}, {.09f, -.05f, z}, .02f, .02f, .01f); m.C(0, METAL, {-.11f, -.08f, z}, {.11f, -.08f, z}, .018f, .018f, .01f); });
	return build(m);
}
Mesh p_spike(Model &m) {
	m = prop(.08f, .05f, 4, 3); m.colour[STONE] = hex(0x8b9096); m.colour[DARK] = hex(0x3d3226);
	V t[6] = {{.05f, 2.7f, -.1f}, {.75f, 1.75f, .1f}, {-.7f, 1.9f, .15f}, {.3f, 1.2f, .75f}, {-.35f, 1.1f, -.75f}, {.45f, 1.4f, -.6f}};
	for (int i = 0; i < 6; i++) { V b{t[i].x * .35f, -.1f, t[i].z * .35f}; m.C(0, STONE, b, mix(b, t[i], .55f), .36f - i * .025f, .24f - i * .02f, .03f); m.C(0, STONE, mix(b, t[i], .5f), t[i], .25f - i * .02f, .015f, .03f); }
	for (int i = 0; i < 7; i++) m.E(0, i % 2 ? DARK : STONE, {sinf(i * .9f) * .72f, .02f, cosf(i * .9f) * .72f}, {.24f, .16f, .22f}, .06f, i, i); return build(m);
}
Mesh p_mound(Model &m) {
	m = prop(.065f, .09f, 4, 0); m.colour[DARK] = hex(0x4d3a28); m.colour[STONE] = hex(0x7d8288); m.E(0, DARK, {0, -.05f, 0}, {1.05f, .5f, 1.15f}, .1f);
	for (int i = 0; i < 9; i++) m.E(0, i % 3 ? DARK : STONE, {sinf(i * 2.4f) * .65f, .28f - .1f * (i % 3), cosf(i * 2.4f) * .7f}, {.2f, .15f, .18f}, .05f, i, i);
	Mesh o = build(m); grow(o, {130, .2f, .035f, hex(0x4d6328), hex(0x8a9440), 0, .5f, .6f, [](const Vert &v) { return v.mat == DARK && v.p.y < .3f && v.p.y > .02f; }}, o.i.size()); return o;
}
Mesh p_plate(Model &m) {
	m = prop(.035f, .012f, 6, 3); m.colour[STONE] = hex(0xb4bcc4); m.colour[EYE] = hex(0x9fe8ff); m.B(0, STONE, {0, 0, 0}, {.3f, .44f, .06f}, .04f, .02f, .08f);
	both([&](float s, int) { m.C(0, EYE, {0, -.26f, .06f * s}, {0, .26f, .06f * s}, .022f, .022f, .01f); m.C(0, EYE, {0, .08f, .06f * s}, {.14f, .22f, .06f * s}, .02f, .02f, .01f); m.C(0, EYE, {0, .08f, .06f * s}, {-.14f, .22f, .06f * s}, .02f, .02f, .01f); });
	return build(m);
}
Mesh p_shroom(Model &m) {
	m = prop(.05f, .02f, 5, 0); m.colour[NOSE] = hex(0xe4d8ba); m.colour[RED] = hex(0xb52a18); m.colour[MOUTH] = hex(0x6b4a34);
	m.C(0, NOSE, {0, -.1f, 0}, {0, .6f, 0}, .4f, .27f, .1f); m.T(0, CREAM, {0, .46f, 0}, .27f, .06f, .05f);
	m.E(0, RED, {0, .66f, 0}, {1.08f, .56f, 1.08f}, .03f); m.cut(0, {0, .42f, 0}, {.98f, .3f, .98f}, .05f); m.C(0, NOSE, {0, .3f, 0}, {0, .8f, 0}, .26f, .24f, .05f);
	for (int i = 0; i < 26; i++) { float a = i * 2 * PI / 26; m.C(0, CREAM, {sinf(a) * .28f, .74f, cosf(a) * .28f}, {sinf(a) * .92f, .66f, cosf(a) * .92f}, .025f, .02f, .02f); }
	for (int i = 0; i < 15; i++) { float a = i * 2.4f, q = .22f + .75f * sqrtf(i / 15.f); m.E(0, CREAM, {sinf(a) * q, .66f + .56f * sqrtf(max(0.f, 1 - q * q / 1.17f)), cosf(a) * q}, {.13f - .004f * i, .05f, .13f - .004f * i}, .015f, -sinf(a) * q * .6f, cosf(a) * q * .6f); }
	both([&](float s, int) { m.E(0, PUPIL, {.1f * s, .3f, -.335f}, {.03f, .045f, .03f}, .01f); m.E(0, RED, {.17f * s, .2f, -.32f}, {.045f, .025f, .02f}, .02f); }); m.E(0, PUPIL, {0, .19f, -.35f}, {.05f, .016f, .02f}, .01f);
	Mesh o = build(m); size_t t = o.i.size(); grow(o, {90, .22f, .03f, hex(0x4d6328), hex(0x8a9440), -.4f, .7f, .5f, [](const Vert &v) { return v.mat == NOSE && v.p.y < .08f; }}, t); return o;
}
Mesh p_sapling(Model &m) {
	m = prop(.036f, .015f, 9, 2); m.tallness = 3; m.colour[BARK] = hex(0x6e5139); m.colour[LEAF] = hex(0x24452a); m.colour[EYE] = hex(0xffd35a);
	m.C(0, BARK, {0, 0, 0}, {0, .72f, 0}, .17f, .13f, .05f); for (int i = 0; i < 6; i++) { float a = i * 1.05f; m.C(0, BARK, {0, .08f, 0}, {sinf(a) * .36f, .01f, cosf(a) * .36f}, .07f, .015f, .05f); }
	both([&](float s, int) { m.E(0, DARK, {.062f * s, .5f, -.13f}, {.045f, .045f, .03f}, .015f); m.E(0, EYE, {.062f * s, .5f, -.142f}, {.034f, .034f, .026f}, .003f); m.E(0, PUPIL, {.06f * s, .5f, -.163f}, {.014f, .018f, .01f}, .003f); m.C(0, BARK, {.03f * s, .555f, -.15f}, {.11f * s, .6f, -.13f}, .018f, .012f, .01f); m.C(0, BARK, {.12f * s, .38f, 0}, {.36f * s, .5f, -.1f}, .035f, .012f, .03f); });
	m.C(0, NOSE, {0, .46f, -.14f}, {0, .42f, -.25f}, .03f, .022f, .02f);
	for (int j = 0; j < 4; j++) for (int i = 0; i < 9 - j; i++) { float a = i * 2 * PI / (9 - j) + j * .4f, q = .46f - j * .1f, y = .74f + j * .2f; m.C(0, LEAF, {sinf(a) * .08f, y, cosf(a) * .08f}, {sinf(a) * q, y - .13f, cosf(a) * q}, .05f, .02f, .04f); }
	m.C(0, LEAF, {0, .7f, 0}, {.02f, 1.55f, 0}, .11f, .012f, .04f);
	Mesh o = build(m); grow(o, {1100, .1f, .018f, hex(0x2f5a34), hex(0x7fae56), .35f, .6f, .35f, isMat(LEAF), .1f}, o.i.size()); return o;
}
Mesh p_giant(Model &m) {
	m = prop(.14f, .10f, 2.4f, 2); m.tallness = 4; m.colour[BARK] = hex(0x57432f); m.colour[LEAF] = hex(0x1c3320); m.colour[EYE] = hex(0xffb03a);
	m.C(0, BARK, {0, -.6f, 0}, {0, 4, .1f}, .82f, .62f, .2f); m.C(0, BARK, {0, 4, .1f}, {.1f, 10.4f, 0}, .62f, .2f, .2f);
	for (int i = 0; i < 6; i++) { float a = i * 1.05f + .3f; m.C(0, BARK, {sinf(a) * .4f, .7f, cosf(a) * .4f}, {sinf(a) * 1.35f, -.1f, cosf(a) * 1.35f}, .36f, .1f, .25f); }
	both([&](float s, int) { m.C(0, BARK, {.52f * s, 3.75f, -.42f}, {.1f * s, 3.45f, -.72f}, .15f, .12f, .12f); m.E(0, DARK, {.27f * s, 3.25f, -.56f}, {.2f, .15f, .12f}, .06f); m.E(0, EYE, {.27f * s, 3.25f, -.63f}, {.13f, .1f, .09f}, .01f); m.C(0, BARK, {.5f * s, 4.6f, 0}, {1.7f * s, 5.3f, -.5f}, .2f, .05f, .15f); });
	m.C(0, BARK, {0, 3.3f, -.62f}, {.05f, 2.6f, -1.05f}, .16f, .17f, .12f); m.cut(0, {0, 2.12f, -.72f}, {.42f, .13f, .3f}, .06f); m.E(0, BARK, {0, 1.8f, -.6f}, {.44f, .2f, .28f}, .12f);
	for (int j = 0; j < 4; j++) for (int i = 0; i < 9; i++) { float a = i * .698f + j * .35f, q = 2.1f - j * .42f, y = 6.4f + j * 1.15f; m.C(0, LEAF, {sinf(a) * .3f, y, cosf(a) * .3f}, {sinf(a) * q, y - .95f, cosf(a) * q}, .24f, .09f, .16f); }
	Mesh o = build(m); size_t t = o.i.size(); grow(o, {1500, .62f, .14f, hex(0x24452a), hex(0x4f7a44), .5f, .8f, .3f, isMat(LEAF), .1f}, t);
	grow(o, {260, .8f, .042f, hex(0x8d9a80), hex(0xc2c9ac), .95f, 1.2f, .08f, [](const Vert &v) { return v.mat == BARK && v.p.y > 1.5f && v.p.y < 2.0f && v.p.z < -.6f; }}, t); return o;
}
Mesh p_wall(Model &m) {
	m = prop(.08f, .045f, 4, 2); m.tallness = 2.5f; m.colour[BARK] = hex(0x8a5a38); m.colour[WOOD] = hex(0x5f3f28); m.colour[LEAF] = hex(0x33552c);
	for (int i = 0; i < 12; i++) { float x = -2.75f + i * .5f, h = 2.7f + .5f * sinf(i * 2.3f), z = .16f * (i % 3 - 1), q = i % 2 ? .3f : -.3f; rope(m, i % 3 ? BARK : WOOD, {{x, -.3f, z}, {x + q, h * .3f, -z * 1.4f}, {x - q * .8f, h * .65f, z}, {x + q * 1.2f, h, -z}, {x + q * 2.2f, h + .25f, -.25f}}, .27f, .05f, .05f, 11); }
	for (int j = 0; j < 3; j++) rope(m, WOOD, {{-2.9f, .5f + j * .8f, .1f}, {-1.4f, .9f + j * .75f, -.24f}, {0, .5f + j * .85f, .22f}, {1.4f, 1.0f + j * .7f, -.24f}, {2.9f, .6f + j * .8f, .1f}}, .12f, .1f, .04f, 14);
	for (int i = 0; i < 9; i++) m.C(0, BARK, {-2.5f + i * .62f, 1.0f + .35f * (i * 5 % 4), 0}, {-2.45f + i * .62f, 1.2f + .35f * (i * 5 % 4), i % 2 ? .62f : -.62f}, .1f, .012f, .05f);
	Mesh o = build(m); size_t t = o.i.size(); grow(o, {420, .16f, .07f, hex(0x4d7030), hex(0x9ab050), .2f, .6f, .6f, [](const Vert &v) { return v.mat == WOOD || v.p.y > 2.2f; }}, t); return o;
}
Mesh p_root(Model &m) {
	m = prop(.042f, .02f, 7, 2); m.tallness = 2; m.colour[BARK] = hex(0x8a5a38); m.colour[LEAF] = hex(0x33552c);
	rope(m, BARK, {{0, -.25f, .1f}, {0, .35f, .2f}, {0, .85f, .05f}, {.04f, 1.1f, -.3f}, {.02f, .92f, -.55f}, {0, .74f, -.42f}}, .15f, .02f, .04f, 14);
	for (int i = 0; i < 4; i++) { V p = bend({{0, -.25f, .1f}, {0, .35f, .2f}, {0, .85f, .05f}, {.04f, 1.1f, -.3f}, {.02f, .92f, -.55f}}, .3f + i * .16f); m.C(0, BARK, p, p + V{i % 2 ? .2f : -.2f, .1f, .08f}, .045f, .008f, .03f); }
	Mesh o = build(m); grow(o, {22, .13f, .055f, hex(0x4d7030), hex(0x9ab050), 0, .7f, .6f, [](const Vert &v) { return v.p.y > .3f; }}, o.i.size()); return o;
}
Mesh p_wolf(Model &m) {
	m = prop(.034f, .014f, 8, 0); m.colour[SKIN] = hex(0x5f636b); m.colour[DARK] = hex(0x33363d); m.colour[CREAM] = hex(0xa9a69c); m.colour[EYE] = hex(0xffc93a);
	joints(m, {0, .8f, .1f}, {0, .98f, -.5f}, {.15f, .72f, -.38f}, {.15f, .38f, -.36f}, {.15f, .72f, .42f}, {.16f, .4f, .52f}, {0, .85f, .6f});
	m.E(TORSO, SKIN, {0, .8f, -.25f}, {.24f, .29f, .38f}, .1f); m.E(TORSO, SKIN, {0, .82f, .28f}, {.18f, .21f, .4f}, .15f); m.E(TORSO, CREAM, {0, .64f, -.28f}, {.15f, .16f, .3f}, .06f);
	m.C(HEAD, SKIN, {0, .92f, -.42f}, {0, 1.08f, -.68f}, .2f, .16f, .1f); m.E(HEAD, SKIN, {0, 1.1f, -.75f}, {.165f, .15f, .18f}, .05f); m.C(HEAD, SKIN, {0, 1.07f, -.85f}, {0, 1.02f, -1.12f}, .09f, .06f, .05f); m.E(HEAD, PUPIL, {0, 1.045f, -1.17f}, {.035f, .03f, .03f}, .01f);
	m.C(JAW, DARK, {0, .98f, -.8f}, {0, .93f, -1.06f}, .06f, .035f, .02f); m.bones[JAW] = {0, 1.0f, -.74f};
	both([&](float s, int i) {
		m.C(HEAD, SKIN, {.1f * s, 1.2f, -.7f}, {.135f * s, 1.38f, -.67f}, .06f, .012f, .03f); m.E(HEAD, EYE, {.075f * s, 1.13f, -.895f}, {.026f, .02f, .02f}, .003f); m.C(HEAD, TOOTH, {.04f * s, 1.0f, -1.08f}, {.04f * s, .93f, -1.09f}, .013f, .003f, .004f);
		m.C(ARML + i, SKIN, {.15f * s, .74f, -.38f}, {.15f * s, .38f, -.36f}, .1f, .055f, .06f); m.C(FOREL + i, DARK, {.15f * s, .38f, -.36f}, {.15f * s, .06f, -.38f}, .05f, .042f, .03f); m.E(FOREL + i, DARK, {.15f * s, .04f, -.42f}, {.055f, .04f, .08f}, .02f);
		m.C(LEGL + i, SKIN, {.14f * s, .76f, .42f}, {.16f * s, .4f, .52f}, .14f, .06f, .07f); m.C(SHINL + i, DARK, {.16f * s, .4f, .52f}, {.16f * s, .06f, .44f}, .05f, .042f, .03f); m.E(SHINL + i, DARK, {.16f * s, .04f, .4f}, {.055f, .04f, .08f}, .02f);
	});
	m.C(TAIL, SKIN, {0, .85f, .58f}, {0, .7f, .85f}, .07f, .1f, .06f); m.C(TAIL, DARK, {0, .7f, .85f}, {0, .55f, 1.08f}, .1f, .025f, .04f);
	Mesh o = build(m); size_t t = o.i.size(); grow(o, {1300, .13f, .02f, hex(0x4a4d55), hex(0x8b8f96), .45f, .5f, .2f, [](const Vert &v) { return v.mat == SKIN && v.p.y > .5f && v.p.z > -.72f; }}, t);
	grow(o, {300, .12f, .02f, hex(0x2c2e34), hex(0x5a5d64), .4f, .7f, .25f, [](const Vert &v) { return v.mat == DARK && v.p.z > .6f; }}, t); return o;
}

void berries(Model &m, V at, float r, int n, float size) { for (int i = 0; i < n; i++) { float a = i * 2.4f, y = 1 - 2 * (i + .5f) / n, q = sqrtf(1 - y * y); m.E(0, RED, at + V{sinf(a) * q, y, cosf(a) * q} * r, {size, size, size}, .01f); m.E(0, DARK, at + V{sinf(a) * q, y, cosf(a) * q} * (r + size * .9f), V{.2f, .2f, .2f} * size, .01f); } }
Mesh p_berry(Model &m) {        // a bunch that flies, one unit in radius
	m = prop(.07f, 0, 2, 0); m.colour[RED] = hex(0xe8410f); m.colour[DARK] = hex(0x5a1a08); m.colour[WOOD] = hex(0x6b5a34);
	berries(m, {0, 0, 0}, .58f, 13, .42f); for (int i = 0; i < 4; i++) { float a = i * 1.57f; m.C(0, WOOD, {sinf(a) * .3f, cosf(a) * .3f, .5f}, {sinf(a) * .1f, cosf(a) * .1f, 1.7f}, .06f, .05f, .05f); }
	Mesh o = build(m); grow(o, {14, .9f, .3f, hex(0x8c2f16), hex(0xf08a1e), 0, .5f, .5f, [](const Vert &v) { return v.mat == WOOD && v.p.z > .9f; }}, o.i.size()); return o;
}
Mesh p_bunch(Model &m) {        // lies on the ground, to be picked up
	m = prop(.028f, 0, 6, 0); m.colour[RED] = hex(0xe8410f); m.colour[DARK] = hex(0x5a1a08); m.colour[WOOD] = hex(0x6b5a34); m.colour[LEAF] = hex(0x8c2f16);
	for (int i = 0; i < 22; i++) { float a = i * 2.4f, q = .09f * sqrtf(float(i)); V p{sinf(a) * q, .12f + .2f * (1 - q * 1.6f), cosf(a) * q}; m.E(0, RED, p, {.088f, .088f, .088f}, .01f); m.E(0, DARK, p + norm(V{p.x, .12f, p.z}) * .082f, {.02f, .02f, .02f}, .006f); }
	m.C(0, WOOD, {0, .2f, 0}, {.1f, .55f, .1f}, .035f, .02f, .03f); for (int i = 0; i < 5; i++) { float a = i * 1.26f; m.C(0, LEAF, {sinf(a) * .2f, .07f, cosf(a) * .2f}, {sinf(a) * .62f, .05f, cosf(a) * .62f}, .03f, .012f, .02f); }
	Mesh o = build(m); grow(o, {130, .19f, .075f, hex(0xa3230c), hex(0xf08a1e), -.1f, .5f, .3f, isMat(LEAF)}, o.i.size()); return o;
}
Mesh p_bird(Model &m) {         // a waxwing without its wings, flying towards -z
	m = prop(.016f, .003f, 14, 0); m.colour[SKIN] = hex(0xb8937a); m.colour[DARK] = hex(0x1d1613); m.colour[STONE] = hex(0x7d7876); m.colour[EYE] = hex(0xffd23a); m.colour[CREAM] = hex(0xd8bfa6);
	m.E(0, SKIN, {0, 0, 0}, {.095f, .09f, .19f}, .03f); m.E(0, CREAM, {0, -.04f, -.02f}, {.07f, .06f, .14f}, .03f); m.E(0, SKIN, {0, .055f, -.19f}, {.072f, .068f, .08f}, .04f);
	m.C(0, SKIN, {0, .1f, -.18f}, {0, .19f, -.08f}, .035f, .008f, .03f); m.C(0, DARK, {-.06f, .062f, -.215f}, {.06f, .062f, -.215f}, .017f, .017f, .008f); m.C(0, DARK, {0, .045f, -.26f}, {0, .035f, -.32f}, .02f, .004f, .008f);
	m.C(0, STONE, {0, 0, .16f}, {0, -.01f, .34f}, .05f, .045f, .03f); m.C(0, EYE, {-.03f, -.01f, .385f}, {.03f, -.01f, .385f}, .026f, .026f, .01f); return build(m);
}
Mesh p_wing(Model &m) {         // to the right; the left is mirrored
	m = prop(.016f, .002f, 12, 0); m.colour[SKIN] = hex(0x8d7a70); m.colour[DARK] = hex(0x1d1613); m.colour[RED] = hex(0xd8301a); m.colour[EYE] = hex(0xffd23a);
	m.E(0, SKIN, {.13f, 0, 0}, {.15f, .016f, .085f}, .01f, 0, 0, -.1f); for (int i = 0; i < 6; i++) m.C(0, DARK, {.12f + .035f * i, 0, .04f - .012f * i}, {.2f + .06f * i, -.004f, .19f - .024f * i}, .02f, .01f, .012f);
	for (int i = 0; i < 3; i++) m.E(0, RED, {.12f + .035f * i, .012f, .085f}, {.013f, .01f, .013f}, .003f); m.C(0, EYE, {.2f, .012f, .05f}, {.32f, .01f, .03f}, .01f, .008f, .005f); return build(m);
}
Mesh p_ice(Model &m) {          // a cluster of ice crystals growing up, about one unit tall
	m = prop(.034f, .012f, 5, 3); m.colour[METAL] = hex(0xa9def2); m.colour[CREAM] = hex(0xf2fbff);
	V t[8] = {{.04f, 1.0f, .02f}, {.36f, .72f, .1f}, {-.36f, .78f, .06f}, {.1f, .6f, .38f}, {-.1f, .66f, -.36f}, {.38f, .4f, -.3f}, {-.42f, .38f, -.28f}, {-.32f, .42f, .4f}};
	for (int i = 0; i < 8; i++) { V b{t[i].x * .35f, -.06f, t[i].z * .35f}; ice(m, 0, b, t[i], .14f - .009f * i); } m.E(0, CREAM, {0, 0, 0}, {.42f, .08f, .4f}, .04f); return build(m);
}
Mesh p_snow(Model &m) {         // a tumbling lump of snow with pieces of ice in it
	m = prop(.075f, .06f, 3, 0); m.colour[CREAM] = hex(0xeef5f8); m.colour[METAL] = hex(0xa9def2);
	m.E(0, CREAM, {0, 0, 0}, {.78f, .72f, .76f}, .1f); for (int i = 0; i < 11; i++) { float a = i * 2.4f, y = 1 - 2 * (i + .5f) / 11, q = sqrtf(1 - y * y); m.E(0, CREAM, V{sinf(a) * q, y, cosf(a) * q} * .55f, {.38f, .34f, .36f}, .14f, i); }
	for (int i = 0; i < 5; i++) { float a = i * 1.3f; V d = norm({sinf(a), cosf(a * 2.1f), cosf(a)}); ice(m, 0, d * .5f, d * 1.12f, .13f); } return build(m);
}

int main(int argc, char **argv) {
	string out = argc > 1 ? argv[1] : "."; string only = argc > 2 ? argv[2] : "";
	pair<const char *, Mesh (*)(Model &)> all[] = {{"mountain_troll", mountain_troll}, {"birch", birch}, {"forest_troll", forest_troll}, {"bridge_troll", bridge_troll}, {"old_spruce", old_spruce}, {"twisted_pine", twisted_pine}, {"frost_troll", frost_troll}, {"rowan", rowan}};
	for (auto &a : all) {
		if (only != "" && only != a.first) continue;
		Model m; dice.seed(7); Mesh b = a.second(m); save(b, m, out + "/" + a.first + ".bin");
		save(arm(m), m, out + "/" + a.first + "_arm.bin");
	}
	pair<const char *, Mesh (*)(Model &)> props[] = {{"boulder", p_boulder}, {"stone", p_stone}, {"skip", p_skip}, {"shard", p_shard}, {"thorn", p_thorn}, {"needle", p_needle}, {"sap", p_sap}, {"pinecone", p_pinecone}, {"claw", p_claw}, {"coin", p_coin}, {"spike", p_spike},
		{"mound", p_mound}, {"plate", p_plate}, {"shroom", p_shroom}, {"sapling", p_sapling}, {"giant", p_giant}, {"rootwall", p_wall}, {"root", p_root}, {"berry", p_berry}, {"bunch", p_bunch}, {"bird", p_bird}, {"wing", p_wing}, {"ice", p_ice}, {"snow", p_snow}, {"wolf", p_wolf}};
	for (auto &a : props) if (only == "" || only == "props" || only == a.first) { Model m; dice.seed(7); Mesh b = a.second(m); save(b, m, out + "/" + (string(a.first) == "wolf" ? "" : "prop_") + a.first + ".bin"); }
}
