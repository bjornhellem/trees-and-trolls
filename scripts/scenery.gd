class_name Scenery
extends RefCounted
## How the maps look: trees, rocks, plants, water, sky and mist. Nothing here can be bumped into;
## arena.gd decides what is solid, and tells us where so that plants grow in the right places.
const CELL := 0.5
const HALF := 30.0
static var made := {}              # meshes and paints, made once
const CARDS := ["grass", "fern", "bilberry", "seedling"]      # drawn as painted cards
static var spots: Array = []       # what is solid: [turn and place, size, round, can plants grow on it, what it is]

static func grain() -> Texture2D:
	return preload("res://textures/grain.res")

static func paint(file: String, o := {}) -> ShaderMaterial:
	var key := file + str(o)
	if not made.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % file)
		if file == "foliage": m.set_shader_parameter("leaves", preload("res://textures/leaves.res"))
		elif file not in ["leafy", "sky", "critter"]: m.set_shader_parameter("grain", grain())
		if file == "land":
			m.set_shader_parameter("turf", preload("res://textures/turf.res"))
			m.set_shader_parameter("litter", preload("res://textures/litter.res"))
		for k in o: m.set_shader_parameter(k, o[k])
		made[key] = m
	return made[key]

## kind: grass, rock, gravel, wood, bark or sawn
static func land(kind: String, col: Color, o := {}) -> ShaderMaterial:
	var p := {kind = ["grass", "rock", "gravel", "wood", "bark", "sawn"].find(kind), base = col}
	p.merge(o)
	return paint("land", p)

static func put(to: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = at
	if not shadow: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(m)
	return m

# --- shapes ------------------------------------------------------------------
## A worn block that fills its box, or a round one. Tops stay flat, since they are walked on.
static func stone(size: Vector3, round_: bool, seed_: int, rough := 0.06, fine := 14, square := 7.0) -> ArrayMesh:
	var name_ := str(size, round_, seed_, rough, fine, square)
	if made.has(name_): return made[name_]
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = 0.45
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var half := size / 2
	var a := 2.0 if round_ else 7.0
	var points := {}
	var idx := PackedInt32Array()
	var count := 0
	for f in 6:
		var up: Vector3 = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD][f]
		var u := Vector3(up.y, up.z, up.x)
		var v := up.cross(u)
		var grid := []
		for y in fine + 1:
			for x in fine + 1:
				var c := up + u * (x * 2.0 / fine - 1) + v * (y * 2.0 / fine - 1)
				var key := Vector3i((c * 1000).round())
				if not points.has(key):
					var flat := pow(pow(absf(c.x), a) + pow(absf(c.z), a), 1 / a)
					var p := c / pow(pow(flat, square) + pow(absf(c.y), square), 1 / square)
					var q := p * half
					var side := 1.0 - smoothstep(0.75, 0.97, p.y)
					q += Vector3(p.x, 0, p.z) * n.get_noise_3dv(q * 1.6 + Vector3.ONE * seed_) * minf(1.0, minf(size.x, size.z) * 0.25) * rough * 6 * side
					var chip := n.get_noise_3dv(q * 6.0 + Vector3.ONE * seed_)      # chipped, most of all along the edges
					q -= Vector3(p.x, 0, p.z) * maxf(0, chip) * minf(0.22, minf(size.x, size.z) * 0.07) * side
					points[key] = count
					st.add_vertex(q)
					count += 1
				grid.append(points[key])
		for y in fine:
			for x in fine:
				var i := y * (fine + 1) + x
				idx.append_array([grid[i], grid[i + fine + 1], grid[i + 1], grid[i + 1], grid[i + fine + 1], grid[i + fine + 2]])
	for i in idx: st.add_index(i)
	st.generate_normals()
	made[name_] = st.commit()
	return made[name_]

## A triangle whose corners carry colour and how much the wind moves them.
static func leaf(st: SurfaceTool, p: Array, c: Array, flex: Array, n: Vector3) -> void:
	for i in 3:
		st.set_color(c[i])
		st.set_uv(Vector2(0, flex[i]))
		st.set_normal(n)
		st.add_vertex(p[i])

## A drooping branch with needles to both sides.
static func frond(st: SurfaceTool, at: Vector3, out: Vector3, reach: float, wide: float, droop: float, lift: float, a: Color, b: Color, flex: float, parts := 5) -> void:
	var side := out.cross(Vector3.UP).normalized()
	var spine := func(t: float) -> Vector3: return at + out * reach * t + Vector3.UP * reach * (lift * t - droop * t * t)
	var n := (out * 0.55 + Vector3.UP * 0.85).normalized()
	for j in parts:
		var t0 := float(j) / parts
		var t1 := float(j + 1) / parts
		var p0: Vector3 = spine.call(t0)
		var p1: Vector3 = spine.call(t1)
		var w := reach * wide * sin(PI * (0.18 + 0.72 * t1)) * (1.0 if j % 2 else 0.85)
		for s in [-1.0, 1.0]:
			var tip: Vector3 = spine.call(minf(1.08, t1 + 0.14)) + side * s * w - Vector3.UP * w * 0.35
			var light := a.lerp(b, 0.35 + 0.65 * t1)
			leaf(st, [p0, p1, tip], [a.lerp(b, t0 * 0.6), a.lerp(b, t1 * 0.7), light], [flex * t0, flex * t1, flex * t1], (n + side * s * 0.35).normalized())

## A painted card folded along the middle, that starts at `at`, reaches outwards and droops.
## cell: which quarter of leaves.res. a is the colour at the root, b at the tip.
static func bough(st: SurfaceTool, at: Vector3, out: Vector3, reach: float, wide: float, droop: float, lift: float, a: Color, b: Color, flex: float, cell: Vector2, fold := 0.3, parts := 3) -> void:
	var side := out.cross(Vector3.UP).normalized() if absf(out.y) < 0.95 else Vector3.RIGHT
	var n := (out * 0.5 + Vector3.UP * 0.85).normalized()
	var rows := []
	for j in parts + 1:
		var t := float(j) / parts
		var mid := at + out * reach * t + Vector3.UP * reach * (lift * t - droop * t * t)
		var hang := Vector3.DOWN * reach * wide * fold * (0.4 + t)
		rows.append([mid - side * reach * wide + hang, mid, mid + side * reach * wide + hang, t])
	for j in parts:
		for k in 2:
			for c in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var row: Array = rows[j + c[1]]
				var t: float = row[3]
				st.set_color(a.lerp(b, t))
				st.set_uv((cell + Vector2(0.004 + 0.992 * (k + c[0]) / 2.0, 0.996 - 0.992 * t)) * 0.5)
				st.set_uv2(Vector2(flex * t, 0))
				st.set_normal((n + side * (k + c[0] - 1) * 0.45).normalized())
				st.add_vertex(row[k + c[0]])

static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

## The green of a spruce, one unit tall.
static func needles(i: int, fine := true) -> ArrayMesh:
	var key := "needles%d%s" % [i, "" if fine else "far"]
	if not made.has(key):
		var r := RandomNumberGenerator.new()
		r.seed = i + 3
		var st := begin()
		var rows := 38 if fine else 20
		for k in rows:
			var t := k / (rows - 1.0)
			var y := lerpf(0.31, 0.975, pow(t, 0.92))
			var reach: float = lerpf(0.225, 0.022, pow(t, 0.8)) * [1.08, 0.8, 0.97, 0.7][k % 4]
			var many := int(lerpf(10, 4, t)) if fine else int(lerpf(8, 4, t))
			var turn := r.randf() * TAU
			for b in many:
				var a := turn + b * TAU / many + r.randf_range(-0.25, 0.25)
				var long := reach * r.randf_range(0.7, 1.18)
				var green := Color(0.13, 0.27, 0.13).lerp(Color(0.26, 0.4, 0.17), r.randf() * 0.6 + t * 0.3)
				bough(st, Vector3(0, y + r.randf_range(-0.012, 0.012), 0), Vector3(cos(a), 0, sin(a)), long, 0.36 if fine else 0.46, r.randf_range(0.62, 0.86), 0.16 + 0.42 * t, green * 0.24, green * 1.08, 0.09, Vector2.ZERO, 0.3, 3 if fine else 2)
		for k in 3:
			var a := k * TAU / 3
			bough(st, Vector3(0, 0.95, 0), Vector3(cos(a) * 0.12, 1, sin(a) * 0.12).normalized(), 0.075, 0.13, 0.0, 0.0, Color(0.1, 0.2, 0.1), Color(0.28, 0.42, 0.18), 0.1, Vector2.ZERO, 0.0, 2)
		made[key] = st.commit()
	return made[key]

## A plain shape for the shadow of a spruce, since shadows of every needle would be slow.
static func shadow_of(i: int) -> ArrayMesh:
	var key := "shadow%d" % i
	if not made.has(key):
		var r := RandomNumberGenerator.new()
		r.seed = i + 3
		var st := begin()
		for k in 15:
			var t := k / 14.0
			var many := int(lerpf(9, 5, t))
			var turn := r.randf() * TAU
			for b in many:
				var a := turn + b * TAU / many + r.randf_range(-0.2, 0.2)
				frond(st, Vector3(0, lerpf(0.34, 0.985, pow(t, 0.92)), 0), Vector3(cos(a), 0, sin(a)), lerpf(0.225, 0.035, pow(t, 0.85)) * r.randf_range(0.85, 1.1), 0.36, 0.62, 0.16 + 0.35 * t, Color.BLACK, Color.BLACK, 0.09, 4)
		made[key] = st.commit()
	return made[key]

## The crown of a birch, one unit tall.
static func crown(i: int) -> ArrayMesh:
	var key := "crown%d" % i
	if not made.has(key):
		var r := RandomNumberGenerator.new()
		r.seed = i + 20
		var st := begin()
		var lumps := []
		for k in 11: lumps.append([Vector3(r.randf_range(-0.14, 0.14), r.randf_range(0.42, 0.92), r.randf_range(-0.14, 0.14)), r.randf_range(0.07, 0.13)])
		for k in 330:
			var l: Array = lumps[k % 11]
			var d := Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
			var p: Vector3 = l[0] + d * l[1] * r.randf_range(0.5, 1.1)
			var x := d.cross(Vector3(r.randf(), 1, r.randf())).normalized() * 0.055
			var y := (d.cross(x).normalized() * 0.055 + Vector3.DOWN * 0.02 + d * r.randf_range(-0.03, 0.03))
			var c := Color(0.16, 0.25, 0.06).lerp(Color(0.55, 0.57, 0.16), clampf(0.5 + d.y * 0.42 + r.randf_range(-0.25, 0.25), 0, 1))
			for q in [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]:
				st.set_color(c)
				st.set_uv(Vector2(0.75 + q[0] * 0.248, 0.25 + q[1] * 0.248))
				st.set_uv2(Vector2(0.14, 0))
				st.set_normal((d + Vector3.UP * 0.4).normalized())
				st.add_vertex(p + x * q[0] + y * q[1])
		made[key] = st.commit()
	return made[key]

## A trunk one unit tall and one unit thick, with roots at the foot.
static func trunk(i: int) -> ArrayMesh:
	var key := "trunk%d" % i
	if not made.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(0)
		var ys := [-0.02, 0.0, 0.008, 0.018, 0.03, 0.045, 0.07, 0.1, 0.14, 0.19, 0.25, 0.32, 0.4, 0.55, 0.75, 1.0]
		var rs := [2.0, 1.75, 1.45, 1.25, 1.12, 1.05, 1.02, 1.0, 0.97, 0.93, 0.89, 0.84, 0.78, 0.64, 0.45, 0.06]
		var n := FastNoiseLite.new()
		n.seed = i
		n.frequency = 0.9
		var many := 40
		for k in ys.size():
			for s in many + 1:
				var a := s % many * TAU / many
				var foot := maxf(0, rs[k] - 1.0) * (0.55 + 0.75 * sin(a * (3 + i % 2) + i) + 0.35 * sin(a * 7 + i * 2))
				var w: float = minf(1.0, rs[k]) + foot
				w *= 1.0 + 0.09 * n.get_noise_3d(cos(a) * 2.6, ys[k] * 9, sin(a) * 2.6) - 0.05 * absf(n.get_noise_3d(cos(a) * 9, ys[k] * 14, sin(a) * 9)) * float(s % 2)
				st.add_vertex(Vector3(cos(a) * w, ys[k], sin(a) * w))
		for k in ys.size() - 1:
			for s in many:
				var q := k * (many + 1) + s
				for v in [q, q + 1, q + many + 1, q + 1, q + many + 2, q + many + 1]: st.add_index(v)
		st.generate_normals()
		made[key] = st.commit()
	return made[key]

static func tree(to: Node3D, at: Vector3, r: float, h: float, birch := false, shadow := true) -> Node3D:
	var i := absi(int(at.x * 7 + at.z * 13)) % 3
	var t := Node3D.new()
	t.position = at
	t.rotation.y = at.x * 3 + at.z
	to.add_child(t)
	var bark := land("bark", Color(0.72, 0.7, 0.64) if birch else Color(0.27, 0.19, 0.13), {top = Color(0.14, 0.13, 0.11) if birch else Color(0.2, 0.28, 0.11), moss = 0.1 if birch else 0.55})
	put(t, trunk(i), bark, Vector3.ZERO, shadow).scale = Vector3(r * (0.55 if birch else 1.0), h * 0.95, r * (0.55 if birch else 1.0))
	var green := put(t, crown(i) if birch else needles(i, shadow), paint("foliage"), Vector3.ZERO, shadow and birch)
	green.scale = Vector3.ONE * h
	if shadow and not birch:
		green.set_meta("kind", i)
		Gfx.mark(green, "tree")
	if shadow and not birch:
		var dark := put(t, shadow_of(i), paint("leafy"))
		dark.scale = Vector3.ONE * h
		dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	if shadow and not birch:            # dead twigs low on the trunk, with beard moss
		var st: ArrayMesh = snags(i)
		put(t, st, paint("leafy"), Vector3.ZERO, false).scale = Vector3(r / 0.6, h / 14, r / 0.6)
	return t

static func snags(i: int) -> ArrayMesh:
	var key := "snags%d" % i
	if not made.has(key):
		var r := RandomNumberGenerator.new()
		r.seed = i + 60
		var st := begin()
		for k in 13:
			var a := r.randf() * TAU
			var out := Vector3(cos(a), r.randf_range(-0.35, 0.1), sin(a))
			var p := Vector3(cos(a) * 0.45, r.randf_range(2.6, 5.4), sin(a) * 0.45)
			var long := r.randf_range(0.4, 1.0)
			var tip := p + out * long
			var c := Color(0.17, 0.13, 0.1)
			for e in 3:
				var u := Vector3(0, cos(e * TAU / 3), 0) * 0.03 + out.cross(Vector3.UP) * sin(e * TAU / 3) * 0.03
				var v := Vector3(0, cos((e + 1) * TAU / 3), 0) * 0.03 + out.cross(Vector3.UP) * sin((e + 1) * TAU / 3) * 0.03
				leaf(st, [p + u, p + v, tip], [c, c, c * 1.4], [0, 0, 0.02], (u + v).normalized())
			for m in 9:
				var q := p.lerp(tip, r.randf_range(0.2, 0.95))
				var w := out.normalized() * r.randf_range(0.008, 0.02)
				var g := Color(0.34, 0.4, 0.27).lerp(Color(0.5, 0.54, 0.4), r.randf())
				leaf(st, [q - w, q + w, q + Vector3.DOWN * r.randf_range(0.15, 0.45)], [g, g, g * 0.8], [0.02, 0.02, 0.07], (out + Vector3.UP * 0.3).normalized())
		made[key] = st.commit()
	return made[key]

# --- small plants -------------------------------------------------------------
static func plant(what: String) -> ArrayMesh:
	if made.has(what): return made[what]
	var r := RandomNumberGenerator.new()
	r.seed = what.hash()
	var st := begin()
	match what:
		"reed":
			var tall := 1.5
			for k in 14:
				var a := r.randf() * TAU
				var out := Vector3(cos(a), 0, sin(a))
				var side := out.cross(Vector3.UP) * 0.02
				var p := out * r.randf_range(0.0, 0.22)
				var h := tall * r.randf_range(0.6, 1.2)
				var mid := p + out * h * 0.14 + Vector3.UP * h * 0.6
				var tip := p + out * h * 0.45 + Vector3.UP * h
				var d := Color(0.09, 0.15, 0.05)
				var l := Color(0.34, 0.44, 0.15).lerp(Color(0.5, 0.5, 0.2), r.randf() * 0.6)
				var n := (Vector3.UP + out * 0.25).normalized()
				leaf(st, [p - side, p + side, mid - side * 0.8], [d, d, l * 0.75], [0, 0, 0.03], n)
				leaf(st, [p + side, mid + side * 0.8, mid - side * 0.8], [d, l * 0.75, l * 0.75], [0, 0.03, 0.03], n)
				leaf(st, [mid - side * 0.8, mid + side * 0.8, tip], [l * 0.75, l * 0.75, l], [0.03, 0.03, 0.07], n)
				if k < 3:       # bulrushes
					for q in 3:
						var o := Vector3(cos(q * TAU / 3), 0, sin(q * TAU / 3)) * 0.007
						leaf(st, [p + o, p + Vector3(-o.z, 0, o.x), tip + o * 0.7], [l * 0.5, l * 0.5, l * 0.8], [0, 0, 0.07], o.normalized())
						leaf(st, [p + o, tip + o * 0.7, tip - o * 0.7], [l * 0.5, l * 0.8, l * 0.8], [0, 0.07, 0.07], o.normalized())
					var fat := [0.004, 0.017, 0.021, 0.021, 0.016, 0.004, 0.002]
					var up := [0.0, 0.012, 0.03, 0.16, 0.185, 0.195, 0.29]
					for q in 8:
						for m in 6:
							var brown := Color(0.24, 0.13, 0.06) * (0.8 + 0.4 * float(q % 2)) if m < 5 else Color(0.4, 0.36, 0.2)
							var e := Vector3(cos(q * TAU / 8), 0, sin(q * TAU / 8))
							var g := Vector3(cos((q + 1) * TAU / 8), 0, sin((q + 1) * TAU / 8))
							var a0: Vector3 = tip + e * fat[m] + Vector3.UP * up[m]
							var b0: Vector3 = tip + g * fat[m] + Vector3.UP * up[m]
							var a1: Vector3 = tip + e * fat[m + 1] + Vector3.UP * up[m + 1]
							var b1: Vector3 = tip + g * fat[m + 1] + Vector3.UP * up[m + 1]
							leaf(st, [a0, b0, b1], [brown, brown, brown], [0.07, 0.07, 0.07], e)
							leaf(st, [a0, b1, a1], [brown, brown, brown], [0.07, 0.07, 0.07], e)
		"grass":
			for k in 3:
				var a := k * TAU / 6 + 0.2
				var side := Vector3(cos(a), 0, sin(a)) * 0.27
				var lean := Vector3(-sin(a), 0, cos(a)) * r.randf_range(-0.08, 0.08)
				var up := Vector3.UP * 0.36 + lean
				for q in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
					st.set_color(Color(0.13, 0.2, 0.06) if q[1] == 0 else Color(0.42, 0.5, 0.19))
					st.set_uv(Vector2(0.75 + q[0] * 0.248, 0.998 - q[1] * 0.49))
					st.set_uv2(Vector2(0.05 * q[1], 0))
					st.set_normal((Vector3.UP + side * q[0]).normalized())
					st.add_vertex(side * q[0] + up * q[1])
		"fern":
			for k in 9:
				var a := k * TAU / 9 + r.randf_range(-0.2, 0.2)
				bough(st, Vector3.ZERO, Vector3(cos(a), 0, sin(a)), r.randf_range(0.5, 0.72), 0.27, 0.95, 1.05, Color(0.1, 0.18, 0.05), Color(0.32, 0.5, 0.15), 0.04, Vector2(0, 1), 0.12, 5)
		"bilberry":
			for k in 7:
				var a := r.randf() * TAU
				bough(st, Vector3(r.randf_range(-0.12, 0.12), 0, r.randf_range(-0.12, 0.12)), Vector3(cos(a), 0, sin(a)), 0.3, 0.5, 0.5, 1.1, Color(0.1, 0.17, 0.05), Color(0.3, 0.42, 0.13), 0.02, Vector2(1, 0), 0.0, 2)
		"fireweed":
			for k in 4:
				var p := Vector3(r.randf_range(-0.2, 0.2), 0, r.randf_range(-0.2, 0.2))
				var h := r.randf_range(0.7, 1.05)
				for q in 34:
					var t := q / 34.0
					var a := q * 2.4
					var out := Vector3(cos(a), 0.15 if t < 0.55 else 0.4, sin(a))
					var c := Color(0.17, 0.32, 0.1) if t < 0.55 else Color(0.72, 0.2, 0.5).lerp(Color(0.85, 0.4, 0.68), r.randf())
					var long := 0.14 * (1.1 - t) if t < 0.55 else 0.075 * (1.35 - t)
					var side := Vector3(-sin(a), 0, cos(a)) * (0.013 if t < 0.55 else 0.026)
					var root := p + Vector3.UP * h * t
					leaf(st, [root - side * 0.5, root + side, root + out * long], [c * 0.7, c, c], [0.09 * t, 0.09 * t, 0.09 * t], (out + Vector3.UP * 0.6).normalized())
				leaf(st, [p - Vector3(0.012, 0, 0), p + Vector3(0.012, 0, 0), p + Vector3.UP * h], [Color(0.3, 0.12, 0.1), Color(0.3, 0.12, 0.1), Color(0.4, 0.2, 0.2)], [0, 0, 0.09], Vector3.BACK)
		"twig", "cone", "fallen":
			for k in (3 if what == "twig" else 2 if what == "cone" else 7):
				var p := Vector3(r.randf_range(-0.3, 0.3), 0.02, r.randf_range(-0.3, 0.3))
				var a := r.randf() * TAU
				var way := Vector3(cos(a), 0, sin(a))
				var side := Vector3(-sin(a), 0, cos(a))
				if what == "fallen":
					var c := Color(0.62, 0.5, 0.12).lerp(Color(0.4, 0.24, 0.1), r.randf())
					leaf(st, [p, p + way * 0.035 + side * 0.022 + Vector3.UP * 0.012, p + way * 0.075], [c * 0.8, c, c], [0, 0, 0], Vector3.UP)
					leaf(st, [p, p + way * 0.075, p + way * 0.035 - side * 0.022 + Vector3.UP * 0.012], [c * 0.8, c, c * 0.85], [0, 0, 0], Vector3.UP)
				else:
					var long := r.randf_range(0.25, 0.6) if what == "twig" else 0.12
					var w := 0.014 if what == "twig" else 0.026
					var c := Color(0.2, 0.14, 0.1) if what == "twig" else Color(0.36, 0.22, 0.12)
					for part in (1 if what == "twig" else 6):
						var from := p + way * long * part / 6.0
						var to_ := p + way * (long if what == "twig" else long * (part + 1.7) / 6.0)
						var fat := w * (1.0 if what == "twig" else 0.6 + sin(PI * (part + 1) / 7.0) * 0.6)
						for e in 5:
							var u := (side * cos(e * TAU / 5) + Vector3.UP * sin(e * TAU / 5)) * fat
							var v := (side * cos((e + 1) * TAU / 5) + Vector3.UP * sin((e + 1) * TAU / 5)) * fat
							leaf(st, [from + u * 0.8, from + v * 0.8, to_ + (u + v) * (0.2 if what == "twig" else 0.75)], [c * 0.6, c * 0.6, c * 1.2], [0, 0, 0], (u + v).normalized())
		"heather", "berry":
			for k in 46:
				var d := Vector3(r.randfn(), absf(r.randfn()) + 0.2, r.randfn()).normalized()
				var p := d * r.randf_range(0.1, 0.24) * Vector3(1.2, 0.8, 1.2)
				var x := d.cross(Vector3(r.randf(), r.randf(), 1)).normalized() * 0.034
				var y := d.cross(x).normalized() * 0.048
				var c := Color(0.12, 0.24, 0.08).lerp(Color(0.3, 0.42, 0.14), r.randf())
				if k % (2 if what == "heather" else 6) == 0: c = Color(0.55, 0.25, 0.48).lerp(Color(0.72, 0.42, 0.6), r.randf()) if what == "heather" else Color(0.16, 0.2, 0.42)
				leaf(st, [p - x, p + x, p + y], [c * 0.75, c * 0.75, c], [0.01, 0.01, 0.02], d)
		"flower":
			for k in 3:
				var p := Vector3(r.randf_range(-0.14, 0.14), 0, r.randf_range(-0.14, 0.14))
				var tip := p + Vector3(0, r.randf_range(0.16, 0.26), 0)
				var g := Color(0.2, 0.32, 0.1)
				leaf(st, [p - Vector3(0.008, 0, 0), p + Vector3(0.008, 0, 0), tip], [g, g, g], [0, 0, 0.03], Vector3.UP)
				for q in 5:
					var a := q * TAU / 5
					var o := Vector3(cos(a), 0.35, sin(a)) * 0.048
					var side := Vector3(-sin(a), 0, cos(a)) * 0.022
					leaf(st, [tip, tip + o + side, tip + o - side], [Color(0.95, 0.75, 0.2), Color(0.93, 0.93, 0.95), Color(0.93, 0.93, 0.95)], [0.03, 0.03, 0.03], Vector3.UP)
		"moss":            # soft cushions
			for k in 4:
				var p := Vector3(r.randf_range(-0.16, 0.16), 0, r.randf_range(-0.16, 0.16))
				var w := r.randf_range(0.06, 0.13)
				for q in 70:
					var d := Vector3(r.randfn(), absf(r.randfn()) * 0.8 + 0.1, r.randfn()).normalized()
					var at := p + d * w * Vector3(1, 0.65, 1)
					var side := d.cross(Vector3(r.randf(), 1, r.randf())).normalized() * 0.011
					var c := Color(0.15, 0.24, 0.05).lerp(Color(0.42, 0.52, 0.14), r.randf() * 0.6 + d.y * 0.4)
					leaf(st, [at - side, at + side, at + d * 0.045], [c * 0.5, c * 0.5, c], [0, 0, 0.004], d)
		"sorrel":          # three round leaves on a thin stem
			for k in 9:
				var p := Vector3(r.randf_range(-0.2, 0.2), 0, r.randf_range(-0.2, 0.2))
				var top := p + Vector3(r.randf_range(-0.03, 0.03), r.randf_range(0.06, 0.13), 0)
				var c := Color(0.2, 0.36, 0.1).lerp(Color(0.36, 0.52, 0.18), r.randf())
				leaf(st, [p - Vector3(0.003, 0, 0), p + Vector3(0.003, 0, 0), top], [c * 0.5, c * 0.5, c * 0.7], [0, 0, 0.01], Vector3.UP)
				var turn := r.randf() * TAU
				for q in 3:
					var a := turn + q * TAU / 3
					var o := Vector3(cos(a), -0.12, sin(a)) * 0.042
					var side := Vector3(-sin(a), 0, cos(a)) * 0.027
					leaf(st, [top, top + o + side, top + o * 0.75], [c * 0.75, c, c * 0.8], [0.01, 0.01, 0.01], Vector3(0.1, 1, 0).normalized())
					leaf(st, [top, top + o * 0.75, top + o - side], [c * 0.75, c * 0.8, c], [0.01, 0.01, 0.01], Vector3(-0.1, 1, 0).normalized())
		"seedling":        # a spruce as high as a knee
			for k in 9:
				var t := k / 8.0
				for b in 5:
					var a := k * 1.3 + b * TAU / 5
					bough(st, Vector3(0, 0.05 + 0.42 * t, 0), Vector3(cos(a), 0, sin(a)), lerpf(0.26, 0.05, t), 0.4, 0.4, 0.3 + 0.4 * t, Color(0.07, 0.13, 0.05), Color(0.27, 0.42, 0.17), 0.02, Vector2.ZERO, 0.2, 2)
		"mushroom":
			for k in 3:
				var p := Vector3(r.randf_range(-0.12, 0.12), 0, r.randf_range(-0.12, 0.12))
				var h := r.randf_range(0.07, 0.13)
				for q in 8:
					var e := Vector3(cos(q * TAU / 8), 0, sin(q * TAU / 8))
					var g := Vector3(cos((q + 1) * TAU / 8), 0, sin((q + 1) * TAU / 8))
					var c := Color(0.85, 0.56, 0.12)
					leaf(st, [p + e * 0.014, p + g * 0.014, p + g * h * 0.7 + Vector3.UP * h], [c * 0.55, c * 0.55, c], [0, 0, 0], e)
					leaf(st, [p + e * 0.014, p + g * h * 0.7 + Vector3.UP * h, p + e * h * 0.7 + Vector3.UP * h], [c * 0.55, c, c], [0, 0, 0], e)
					leaf(st, [p + e * h * 0.7 + Vector3.UP * h, p + g * h * 0.7 + Vector3.UP * h, p + Vector3.UP * h * 0.85], [c, c, c * 0.8], [0, 0, 0], Vector3.UP)
		"lily":
			for k in 11:
				var a := 0.3 + k * (TAU - 0.6) / 11
				var b := 0.3 + (k + 1) * (TAU - 0.6) / 11
				var c := Color(0.16, 0.34, 0.12)
				leaf(st, [Vector3.ZERO, Vector3(cos(a), 0.03, sin(a)) * 0.34, Vector3(cos(b), 0.03, sin(b)) * 0.34], [c * 0.7, c, c * 1.15], [0, 0, 0], Vector3.UP)
			for k in 9:
				var a := k * TAU / 9
				var o := Vector3(cos(a), 0.9, sin(a)) * 0.1
				var side := Vector3(-sin(a), 0, cos(a)) * 0.035
				var w := Color(0.95, 0.9, 0.93)
				leaf(st, [Vector3(0.16, 0.03, 0.1), Vector3(0.16, 0.03, 0.1) + o + side, Vector3(0.16, 0.03, 0.1) + o - side], [Color(0.95, 0.7, 0.3), w, w], [0, 0, 0], Vector3.UP)
	made[what] = st.commit()
	return made[what]

## Which places are free, on a grid seen from above: height, or -99 where nothing should grow.
static func free_ground() -> PackedFloat32Array:
	var n := int(HALF * 2 / CELL)
	var out := PackedFloat32Array()
	out.resize(n * n)
	out.fill(-99)
	for turn in 2:                        # first what plants grow on, then what is in the way
		for s in spots:
			if s[3] != (turn == 0): continue
			var t: Transform3D = s[0]
			var half: Vector3 = s[1] / 2 + Vector3.ONE * (-0.3 if s[3] else 0.3)
			var far := Vector2(half.x, half.z).length()
			var inv := t.affine_inverse()
			for x in range(maxi(0, floori((t.origin.x - far + HALF) / CELL)), mini(n, ceili((t.origin.x + far + HALF) / CELL))):
				for z in range(maxi(0, floori((t.origin.z - far + HALF) / CELL)), mini(n, ceili((t.origin.z + far + HALF) / CELL))):
					var q := inv * Vector3((x + 0.5) * CELL - HALF, t.origin.y, (z + 0.5) * CELL - HALF)
					if Vector2(q.x, q.z).length() < half.x if s[2] else (absf(q.x) < half.x and absf(q.z) < half.z):
						var y: float = t.origin.y + s[1].y / 2
						if s[3]: out[z * n + x] = y
						elif y > out[z * n + x]: out[z * n + x] = -99.0      # not what lies beneath, like the bottom of the lake
	return out

## True when nothing solid stands within m metres of p.
static func free_ground_far(p: Vector3, m: float) -> bool:
	for s in spots:
		if s[1].x > 40: continue              # the bottom of the lake
		var q: Vector3 = s[0].affine_inverse() * Vector3(p.x, s[0].origin.y, p.z)
		if absf(q.x) < s[1].x / 2 + m and absf(q.z) < s[1].z / 2 + m: return false
	return true

static func plant_bank() -> ArrayMesh:
	if not made.has("bank"): made.bank = stone(Vector3(9, 1.6, 7), true, 2, 0.08, 7)
	return made.bank

## Scatters plants in clumps. wants: [what, how many, how clumped 0-1, smallest, largest]
static func scatter(g: Node3D, wants: Array, seed_: int, reach := 27.0) -> void:
	var free := free_ground()
	var n := int(HALF * 2 / CELL)
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var patch := FastNoiseLite.new()
	patch.frequency = 0.09
	for want in wants:
		patch.seed = str(want[0]).hash() % 1000
		var parts := {}
		for i in int(want[1] * 1.25):
			var p := Vector3(r.randf_range(-reach, reach), 0, r.randf_range(-reach, reach))
			if patch.get_noise_2d(p.x, p.z) < want[2] * 0.4 - 0.2 + r.randf_range(-0.12, 0.12): continue
			var y := free[int((p.z + HALF) / CELL) * n + int((p.x + HALF) / CELL)]
			if y < -90: continue
			p.y = y - 0.01
			var part := Vector2i(floori(p.x / 14), floori(p.z / 14))
			if not parts.has(part): parts[part] = []
			parts[part].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(want[3], want[4])), p))
		for part in parts:
			grow(g, str(want[0]), parts[part])

## Growth at the foot of trees, rocks and logs, and in the cracks on top of the rocks. wants: [what, how close together]
static func skirt(g: Node3D, wants: Array, on_top: Array, seed_: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var found := {}
	var put_ := func(what: String, p: Vector3, size: float):
		if not found.has(what): found[what] = []
		found[what].append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * size), p))
	for s in spots:
		if s.size() < 5: continue
		var t: Transform3D = s[0]
		var half: Vector3 = s[1] / 2
		var tree_: bool = s[4] == "tree"
		var low: float = t.origin.y - (0.0 if tree_ else half.y) - 0.02
		var round_ := TAU * maxf(half.x, half.z)
		for want in wants:
			for i in int(round_ * want[1] * (2.2 if tree_ else 1.0)):
				var a := r.randf() * TAU
				var out := Vector3(cos(a), 0, sin(a))
				var edge := half.x if s[2] else minf(half.x / maxf(0.001, absf(out.x)), half.z / maxf(0.001, absf(out.z)))
				var p: Vector3 = t * (out * (edge + r.randf_range(0.1, 0.45) + (0.25 if tree_ else 0.0)))
				put_.call(want[0], Vector3(p.x, low, p.z), r.randf_range(0.55, 1.05))
		if s[4] == "rock":
			for want in on_top:
				for i in int(half.x * half.z * 4 * want[1]):
					var p: Vector3 = t * Vector3(r.randf_range(-0.8, 0.8) * half.x, half.y - 0.03, r.randf_range(-0.8, 0.8) * half.z)
					put_.call(want[0], p, r.randf_range(0.4, 0.8))
	for what in found: grow(g, what, found[what])

static func grow(g: Node3D, what: String, where: Array) -> void:
	if what == "pebble": crowd(g, stone(Vector3(0.24, 0.15, 0.18), true, 3, 0.12, 5, 2.3), where, land("rock", Color(0.42, 0.42, 0.41), {moss = 0.0}))
	elif what == "cobble": crowd(g, stone(Vector3(0.62, 0.36, 0.5), true, 8, 0.14, 9, 2.4), where, land("rock", Color(0.4, 0.41, 0.4), {top = Color(0.22, 0.32, 0.1), moss = 0.55}))
	else: crowd(g, plant(what), where, paint("foliage") if what in CARDS else null)

static func crowd(g: Node3D, mesh: Mesh, where: Array, mat: Material = null) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = where.size()
	for i in where.size(): mm.set_instance_transform(i, where[i])
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	m.material_override = mat if mat else paint("leafy")
	m.set_meta("far", 60.0 if mat else 26.0)      # small things are not seen from afar
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.layers = 2                          # blood and sap stay on the ground
	g.add_child(m)
	Gfx.mark(m, "plants")

# --- water, air and light -------------------------------------------------------
static func water(g: Node3D, at: Vector3, size: Vector2, o: Dictionary) -> void:
	var p := PlaneMesh.new()
	p.size = size
	put(g, p, paint("water", o), at, false)

## A sheet of water along a line of points, w wide to both sides of z = 0.
static func falls(g: Node3D, line: Array, w: float, tall: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size():
		for k in 9:
			var z := k / 4.0 - 1.0
			st.set_uv(Vector2(k / 8.0, float(i) / (line.size() - 1)))
			st.add_vertex(line[i] + Vector3((1 - z * z) * 0.5, 0, z * w))
	for i in line.size() - 1:
		for k in 8:
			var q := i * 9 + k
			for v in [q, q + 9, q + 1, q + 1, q + 9, q + 10]: st.add_index(v)
	st.generate_normals()
	put(g, st.commit(), paint("falls", {tall = tall}), Vector3.ZERO, false)

static func sky(g: Node3D, o: Dictionary) -> void:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	var m := put(g, s, paint("sky", o), Vector3.ZERO, false)
	m.custom_aabb = AABB(Vector3.ONE * -500, Vector3.ONE * 1000)
	(m.material_override as ShaderMaterial).render_priority = -100

static func mist(g: Node3D, at: Vector3, size: Vector2, col: Color, speed := 0.02) -> void:
	var p := PlaneMesh.new()
	p.size = size
	put(g, p, paint("mist", {color = col, speed = speed}), at, false)

## Sunlight between the trees, leaning the way the sun shines.
static func shafts(g: Node3D, where: Array, way: Vector3, col: Color) -> void:
	for p in where:
		var n := Node3D.new()
		n.position = p
		n.basis = Basis(Quaternion(Vector3.UP, way))
		n.set_meta("beams", true)
		g.add_child(n)
		Gfx.mark(n, "shaft")
		for k in 2:
			var q := QuadMesh.new()
			q.size = Vector2(3.4, 17)
			put(n, q, paint("mist", {color = col, shaft = true, speed = 0.012}), Vector3.UP * 6.5, false).rotation.y = k * PI / 2

## Small things in the air: spores, snow, needles, spray.
static func motes(g: Node3D, what: String, n: int, at: Vector3, box: Vector3, size: float, col: Color, way: Vector3, time: float, bright := false, fan := 25.0) -> void:
	var p := CPUParticles3D.new()
	p.set_meta("many", n)
	p.position = at
	p.lifetime = time
	p.preprocess = time
	p.randomness = 0.5
	var q := QuadMesh.new()
	q.material = Fx.card(what, bright)
	p.mesh = q
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.direction = way.normalized()
	p.spread = fan
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = way.length() * 0.5
	p.initial_velocity_max = way.length() * 1.2
	p.angle_min = -180
	p.angle_max = 180
	p.angular_velocity_min = -40
	p.angular_velocity_max = 40
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.3
	p.color = col
	var fade := Gradient.new()
	fade.offsets = [0.0, 0.2, 0.75, 1.0]
	fade.colors = [Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)]
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = 2
	g.add_child(p)
	Gfx.mark(p, "air")

static func birds(g: Node3D, at: Vector3, n: int, ring: float) -> void:
	var st := begin()
	for s in [-1.0, 1.0]:
		leaf(st, [Vector3(0, 0, -0.35), Vector3(0, 0, 0.3), Vector3(0.75 * s, 0, 0.0)], [Color.BLACK, Color.BLACK, Color.BLACK], [0, 0, 0], Vector3.UP)
		leaf(st, [Vector3(0.7 * s, 0, -0.12), Vector3(0.7 * s, 0, 0.14), Vector3(1.4 * s, 0, 0.22)], [Color.BLACK, Color.BLACK, Color.BLACK], [0, 0, 0], Vector3.UP)
	leaf(st, [Vector3(0, 0, 0.1), Vector3(-0.16, 0, 0.75), Vector3(0.16, 0, 0.75)], [Color.BLACK, Color.BLACK, Color.BLACK], [0, 0, 0], Vector3.UP)
	var mesh := st.commit()
	for i in n:
		var m := put(g, mesh, paint("critter", {bird = true, color = Color(0.09, 0.09, 0.1), seed = i * 2.4, ring = ring + i * 5.0}), at + Vector3.UP * i * 2.5, false)
		m.custom_aabb = AABB(Vector3.ONE * -60, Vector3.ONE * 120)

## Nokken, who lives in the lake: now and then the top of a head and two pale eyes.
static func nokken(g: Node3D, at: Vector3, seed_: float) -> void:
	var n := Node3D.new()
	n.position = at
	g.add_child(n)
	n.basis = Basis.looking_at(Vector3(-at.x, 0, -at.z))
	var skin := paint("critter", {color = Color(0.05, 0.08, 0.07), seed = seed_})
	var eye := paint("critter", {color = Color(0.9, 0.95, 0.7), shine = Color(0.75, 0.85, 0.45), seed = seed_})
	put(n, Body.ball(0.85, 0.75), skin, Vector3.UP * 0.05, false)
	for s in [-1, 1]:
		put(n, Body.ball(0.13), eye, Vector3(0.32 * s, 0.38, -0.66), false)
		for k in 3: put(n, Body.rod(0.02, 0.07, 0.9), skin, Vector3((0.2 + k * 0.22) * s, 0.55 - k * 0.12, 0.2), false).rotation.z = -s * (0.5 + k * 0.45)
