class_name Arena
extends RefCounted
## The maps: what is solid, and where. scenery.gd decides how it looks. Each nature map has one hazard:
## falling trees, a cliff, a river that sweeps you over the falls, or ice-cold water.
const MAPS := ["Random", "Deep forest", "Mountain ridge", "Waterfall", "Misty lake", "Training ground", "Night forest"]
const PICK := [0, 1, 6, 2, 3, 4]       # the order in the menu. Random never picks the night
const HINTS := ["", "Watch out for falling trees", "Do not fall off the edge", "The river pulls you over the falls", "The water is freezing", "", "Put out your torch to hide in the dark"]
const BARK := Color(0.3, 0.23, 0.17)
const ROCK := Color(0.45, 0.46, 0.46)
const GRASS := Color(0.17, 0.27, 0.1)
static var shown := true
static var squares: ImageTexture

## Returns root, spawns, side (how far from the middle teams start), low (falling below it hurts), fall (how much).
static func build(w: Node3D, map: int) -> Dictionary:
	shown = not Cfg.headless()
	var g := Node3D.new()
	w.add_child(g)
	Scenery.spots.clear()
	var a := {root=g, spawns=ring(21), side=20.0, low=-15.0, fall=9999.0, pit=false}
	Fx.night(dark(map))
	match map:
		0: grey(g); light(g, Color(0.62, 0.7, 0.74), 0.0)
		1, 6: forest(g, a)
		2: ridge(g, a)
		3: waterfall(g, a)
		4: lake(g, a)
		5: practice(g)
	if shown and map > 0: decorate(g, map)
	return a

## Maps where you need a torch to see, and can hide without one.
static func dark(map: int) -> bool:
	return map == 6

static func ring(r: float, turn := 0.0) -> Array:
	return range(4).map(func(i): return Vector3(0, 0.1, r).rotated(Vector3.UP, turn + i * TAU / 4))

## How much water slows you, and where the river takes you. Used by movement on every computer.
static func wade(map: int, p: Vector3) -> float:
	if map == 4 and p.y < -0.35: return 0.65
	if map == 3 and p.y < -0.7: return 0.75
	return 1.0

static func current(map: int, p: Vector3) -> Vector3:
	return Vector3(4.6, 0, 0) if map == 3 and p.y < -0.7 and absf(p.z) < 6 else Vector3.ZERO

# --- maps ------------------------------------------------------------------
static func forest(g: Node3D, a: Dictionary) -> void:
	a.spawns = ring(19)
	a.side = 19.0
	box(g, Vector3(0, -0.5, 0), Vector3(60, 1, 60), GRASS)
	fence(g, 25, 25)
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 11
	var put: Array[Vector3] = []
	for tries in 400:
		if put.size() >= 20: break
		var p := Vector3(rnd.randf_range(-21, 21), 0, rnd.randf_range(-21, 21))
		if open(p, a, 4.0) and put.all(func(q): return q.distance_to(p) > 5.0):
			put.append(p)
			spruce(g, p, rnd.randf_range(0.4, 0.75), rnd.randf_range(11, 17), true)
	for i in 56:           # the wall of forest around the clearing
		var t := i * TAU / 56
		spruce(g, Vector3(cos(t), 0, sin(t)) * rnd.randf_range(27, 31) * (1.0 / maxf(absf(cos(t)), absf(sin(t)))) * 0.98, 0.7, rnd.randf_range(14, 20), false)
	for l in [[Vector3(-9, 0.5, 9), 0.6], [Vector3(10, 0.5, -8), -0.9], [Vector3(9, 0.5, 11), 1.9]]:
		log_(g, l[0], l[1], 7.0, 0.55)
	rock(g, Vector3(-11, 0.9, -9), Vector3(4.5, 1.8, 4), 0.4)
	rock(g, Vector3(-8.4, 0.45, -8), Vector3(2.5, 0.9, 2.5), 0.1)
	rock(g, Vector3(0, 0.6, 0), Vector3(3.5, 1.2, 3), 0.8)

static func ridge(g: Node3D, a: Dictionary) -> void:
	a.spawns = ring(13).map(func(p): return p + Vector3.UP * 2.2 if p.x < -6 else p)     # one start is on the ledge
	a.side = 13.0
	a.low = -9.0
	a.fall = 60.0
	a.pit = true
	box(g, Vector3(0, -4, 0), Vector3(42, 8, 34), Color(0.42, 0.42, 0.41), Basis.IDENTITY, "crag")
	box(g, Vector3(-11, 1.1, 0), Vector3(9, 2.2, 9), Color(0.46, 0.46, 0.44), Basis.IDENTITY, "crag")
	ramp(g, Vector3(-11, 0, 9.5), Vector3(-11, 2.2, 4.4), 4, Color(0.5, 0.48, 0.43))
	ramp(g, Vector3(-11, 0, -9.5), Vector3(-11, 2.2, -4.4), 4, Color(0.5, 0.48, 0.43))
	rock(g, Vector3(7, 0.9, 5), Vector3(3.5, 1.8, 3), 0.5, true)
	rock(g, Vector3(8, 0.7, -6), Vector3(3, 1.4, 4), 1.1, true)
	rock(g, Vector3(0, 0.6, 0), Vector3(2.6, 1.2, 2.6), 0.3, true)
	for r in [[-20, 14], [20, 14], [-20, -14], [20, -14], [20, 5], [20, -5], [8, 16.2], [-6, 16.2], [6, -16.2], [-8, -16.2]]:
		rock(g, Vector3(r[0], 0.5, r[1]), Vector3(2.4, 1.3, 1.6), r[0] * 0.3, true)

static func waterfall(g: Node3D, a: Dictionary) -> void:
	a.spawns = [Vector3(-13, 0.1, 14), Vector3(13, 0.1, -14), Vector3(13, 0.1, 14), Vector3(-13, 0.1, -14)]
	a.side = 15.0
	a.low = -5.0
	a.fall = 30.0
	fence(g, 24, 22)
	for s in [-1, 1]:
		box(g, Vector3(0, -2, 15.5 * s), Vector3(50, 4, 15), GRASS)
		ramp(g, Vector3(-2, -1.5, 5 * s), Vector3(-2, 0, 8.05 * s), 46, Color(0.42, 0.39, 0.33))
		rock(g, Vector3(-6, 0.8, 13 * s), Vector3(3.5, 1.6, 3), 0.5 * s)
		rock(g, Vector3(8, 1.1, 16 * s), Vector3(4, 2.2, 3.5), 1.0 * s)
		spruce(g, Vector3(-19, 0, 17 * s), 0.6, 13, true)
		spruce(g, Vector3(3, 0, 18.5 * s), 0.5, 11, true)
		spruce(g, Vector3(18, 0, 11 * s), 0.6, 12, true)
	box(g, Vector3(-2, -2.5, 0), Vector3(46, 2, 11), Color(0.35, 0.36, 0.34), Basis.IDENTITY, "gravel")
	for x in [-9.0, 1.0, 11.0]:      # stepping stones
		for z in [-3.2, 0.6, 4.0]:
			post(g, Vector3(x + z * 0.4, -0.75, z), 1.0, 1.5, ROCK)
	if shown:
		Scenery.water(g, Vector3(-2, -0.75, 0), Vector2(46, 13), {shallow = Color(0.36, 0.6, 0.6), deep = Color(0.1, 0.3, 0.36), sky = Color(0.68, 0.8, 0.82), flow = Vector2(1, 0), foam = 0.9})
		solid(g, Vector3(-28, 4, 0), Vector3(5, 18, 60))
		var wall := Scenery.land("rock", Color(0.4, 0.42, 0.4), {top = Color(0.2, 0.3, 0.12), moss = 0.85})
		for i in 34:            # the cliff: blocks beside and on top of each other
			var up := i % 2
			var z := (i / 2 - 8) * 3.6
			var deep := 5.0 + 0.55 * sin(i * 2.7) - up * 0.7 - (0.7 if absf(z) < 5 else 0.0)
			Scenery.put(g, Scenery.stone(Vector3(deep, 9.5 + 1.3 * sin(i * 1.9) * (1 - up), 4.4 + sin(i * 4.1) * 0.7), false, i, 0.13, 10), wall, Vector3(-30.6 + deep / 2, -0.2 + up * 8.4, z + up * 0.9))
		for i in 16: spruce(g, Vector3(-22 + i * 3, 0, 26 * (1 if i % 2 else -1)), 0.6, 14, false, i % 5 == 2)

static func lake(g: Node3D, a: Dictionary) -> void:
	a.spawns = ring(15.5)
	a.side = 15.5
	box(g, Vector3(0, -1.3, 0), Vector3(60, 1, 60), Color(0.2, 0.25, 0.22), Basis.IDENTITY, "gravel")
	fence(g, 23, 23)
	var green := GRASS
	post(g, Vector3(0, -0.5, 0), 7.5, 1.0, green)
	for i in 4:
		var p := Vector3(0, -0.5, 15.5).rotated(Vector3.UP, i * TAU / 4)
		post(g, p, 5.0, 1.0, green)
		var q := Vector3(0, -0.5, 16.5).rotated(Vector3.UP, (i + 0.5) * TAU / 4)
		post(g, q, 2.6, 1.0, green)
		rock(g, q + Vector3.UP * 1.0, Vector3(1.8, 1.4, 1.8), i)
		# a plank out to each island
		var b := Basis(Vector3.UP, i * TAU / 4)
		box(g, p * 0.58 + Vector3.UP * 0.19, Vector3(2.4, 0.2, 4.6), Color(0.42, 0.32, 0.21), b, "wood")
	rock(g, Vector3(2.5, 0.7, -2), Vector3(2.8, 1.4, 2.4), 0.4)
	rock(g, Vector3(-3, 1.0, 2), Vector3(2.4, 2.0, 2.6), 1.2)
	if shown:
		Scenery.water(g, Vector3(0, -0.3, 0), Vector2(150, 150), {shallow = Color(0.27, 0.44, 0.42), deep = Color(0.04, 0.13, 0.17), sky = Color(0.62, 0.64, 0.66), flow = Vector2.ZERO, foam = 0.25})
		for i in 30:
			var t := i * TAU / 30
			spruce(g, Vector3(cos(t), 0, sin(t)) * (33 + 3 * sin(i * 5.0)), 0.6, 13, false, i % 4 == 1)

static func grey(g: Node3D) -> void:
	box(g, Vector3(0, -0.5, 0), Vector3(56, 1, 56), Color(0.42, 0.44, 0.42), Basis.IDENTITY, "grid")
	for s in [-1, 1]:
		box(g, Vector3(28.5 * s, 4, 0), Vector3(1, 10, 58), Color(0.3, 0.32, 0.32), Basis.IDENTITY, "grid")
		box(g, Vector3(0, 4, 28.5 * s), Vector3(58, 10, 1), Color(0.3, 0.32, 0.32), Basis.IDENTITY, "grid")
		box(g, Vector3(0, 0.88, 8.4 * s), Vector3(4, 0.4, 7.2), Color(0.58, 0.58, 0.54), Basis.from_euler(Vector3(deg_to_rad(16.5) * s, 0, 0)), "grid")
		box(g, Vector3(15 * s, 1.5, 9), Vector3(3, 3, 3), Color(0.5, 0.5, 0.5), Basis.IDENTITY, "grid")
		box(g, Vector3(15 * s, 1.5, -9), Vector3(3, 3, 3), Color(0.5, 0.5, 0.5), Basis.IDENTITY, "grid")
		box(g, Vector3(12 * s, 0.6, 0), Vector3(1.5, 1.2, 6), Color(0.54, 0.52, 0.48), Basis.IDENTITY, "grid")
	box(g, Vector3(0, 1, 0), Vector3(10, 2, 10), Color(0.56, 0.56, 0.52), Basis.IDENTITY, "grid")

## Open ground with a line every five metres, and blocks to jump down from.
static func practice(g: Node3D) -> void:
	box(g, Vector3(0, -0.5, 0), Vector3(50, 1, 50), GRASS, Basis.IDENTITY, "field")
	for s in [-1, 1]:
		box(g, Vector3(25.5 * s, 4, 0), Vector3(1, 10, 52), Color(0.3, 0.21, 0.14), Basis.IDENTITY, "wood")
		box(g, Vector3(0, 4, 25.5 * s), Vector3(52, 10, 1), Color(0.3, 0.21, 0.14), Basis.IDENTITY, "wood")
	for i in 3:
		box(g, Vector3(-14, 0.5 * (i + 1), 4 - i * 4.0), Vector3(5, i + 1, 4), Color(0.46, 0.34 - i * 0.02, 0.2), Basis.IDENTITY, "wood")
	box(g, Vector3(14, 1.5, 0), Vector3(1, 3, 6), ROCK, Basis.IDENTITY, "crag")
	if not shown:
		return
	for r in [5, 10, 15, 20]:
		var t := TorusMesh.new()
		t.inner_radius = r - 0.05
		t.outer_radius = r + 0.05
		t.rings = 96
		Body.part(g, t, Vector3(0, 0.01, 0), Color(0.85, 0.8, 0.55)).scale.y = 0.1
		var l := Label3D.new()
		l.text = "%d m" % r
		l.position = Vector3(0.9, 0.04, r - 0.7)
		l.rotation_degrees.x = -90
		l.pixel_size = 0.012
		g.add_child(l)

# --- pieces ----------------------------------------------------------------
## True when p is clear of the places fighters start, and of the middle.
static func open(p: Vector3, a: Dictionary, r: float) -> bool:
	for s in a.spawns:
		if Vector2(p.x - s.x, p.z - s.z).length() < r: return false
	for z in [-14.0, 14.0, -a.side, a.side]:
		for x in [0.0, -2.5, 2.5, -7.5]:
			if Vector2(p.x - x, p.z - z).length() < 2.5: return false
	return p.length() > 5 and Vector2(p.x + 10, p.z + 9).length() > 5

static func solid(g: Node3D, at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> StaticBody3D:
	var s := BoxShape3D.new()
	s.size = size
	return shape(g, at, s, turn)

static func shape(g: Node3D, at: Vector3, s: Shape3D, turn := Basis.IDENTITY) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.transform = Transform3D(turn, at)
	var c := CollisionShape3D.new()
	c.shape = s
	b.add_child(c)
	g.add_child(b)
	return b

static func slab(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m

static func paint(m: MeshInstance3D) -> void:
	var mat: StandardMaterial3D = m.material_override
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.25
	mat.albedo_texture = texture()

## Paint for solid things. The ridge is high up: snow lies there, and little moss.
static func look(kind: String, col: Color) -> Material:
	match kind:
		"field": return Scenery.land("grass", col, {top = Color(0.33, 0.42, 0.16), lines = 1.0})
		"crag": return Scenery.land("rock", col, {top = Color(0.33, 0.32, 0.17), moss = 0.35, snow = 0.5})
		"gravel": return Scenery.land("gravel", col, {top = Color(0.22, 0.29, 0.13), moss = 0.7})
		"wood": return Scenery.land("wood", col, {top = Color(0.2, 0.3, 0.11), moss = 0.8})
	return Scenery.land("grass", col, {top = Color(0.33, 0.42, 0.16)})

static func box(g: Node3D, at: Vector3, size: Vector3, col: Color, turn := Basis.IDENTITY, kind := "grass") -> void:
	var b := solid(g, at, size, turn)
	Scenery.spots.append([Transform3D(turn, at), size, false, kind in ["grass", "field"] or (kind == "crag" and size.x > 20)])
	if not shown: return
	if kind == "grid": paint(Body.part(b, slab(size), Vector3.ZERO, col))
	else: Scenery.put(b, slab(size), look(kind, col))

static func post(g: Node3D, at: Vector3, r: float, h: float, col: Color) -> void:
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	var b := shape(g, at, s)
	var island := col == GRASS
	Scenery.spots.append([Transform3D(Basis.IDENTITY, at), Vector3(r * 2, h, r * 2), true, island])
	if shown: Scenery.put(b, Scenery.stone(Vector3(r * 2, h, r * 2), true, int(at.x * 3 + at.z * 5), 0.03, 12 if island else 7), look("grass", col) if island else rocky())

static func rocky() -> Material:
	return Scenery.land("rock", ROCK, {top = Color(0.24, 0.36, 0.11), moss = 0.8})

static func ramp(g: Node3D, low: Vector3, high: Vector3, width: float, col: Color) -> void:
	var d := high - low
	var turn := Basis.looking_at(d)
	box(g, (low + high) / 2 - turn.y * 0.25, Vector3(width, 0.5, d.length() + 0.3), col, turn, "gravel")

static func rock(g: Node3D, at: Vector3, size: Vector3, turn: float, high := false) -> void:
	var b := solid(g, at, size, Basis(Vector3.UP, turn))
	Scenery.spots.append([b.transform, size, false, false, "rock"])
	if shown: Scenery.put(b, Scenery.stone(size, false, int(at.x * 7 + at.z * 3), 0.05, 26), look("crag", ROCK) if high else rocky())

static func log_(g: Node3D, at: Vector3, turn: float, length: float, r: float) -> void:
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = length
	var t := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, PI / 2)
	var b := shape(g, at, s, t)
	Scenery.spots.append([Transform3D(Basis(Vector3.UP, turn), at), Vector3(r * 2, r * 2, length), false, false, "log"])
	if not shown: return
	var round_ := func(top: float, foot: float, h: float) -> CylinderMesh:
		var c := Body.rod(top, foot, h)
		c.radial_segments = 32
		return c
	Scenery.put(b, round_.call(r * 0.97, r, length), Scenery.land("bark", Color(0.3, 0.21, 0.14), {top = Color(0.19, 0.27, 0.09), moss = 0.7}))
	for e in [-1, 1]:      # pale rings where it was sawn or snapped
		Scenery.put(b, round_.call(r * 0.93, r * 0.93, 0.02), Scenery.land("sawn", Color(0.56, 0.4, 0.23), {moss = 0.0}), Vector3.UP * e * (length / 2 + 0.005), false)
	for k in 3:            # broken branches
		var q := Scenery.put(b, Body.rod(0.03, 0.09, 0.5), Scenery.land("bark", Color(0.3, 0.21, 0.14), {moss = 0.2}), Vector3(cos(k * 2.0 - 2.5) * r, (k - 1) * length * 0.27, sin(k * 2.0 - 2.5) * r))
		q.basis = Basis(Quaternion(Vector3.UP, Vector3(cos(k * 2.0 - 2.5), 0.4, sin(k * 2.0 - 2.5)).normalized()))

static func spruce(g: Node3D, at: Vector3, r: float, h: float, real: bool, birch := false) -> void:
	if real:
		var s := CylinderShape3D.new()
		s.radius = r
		s.height = h
		shape(g, at + Vector3.UP * h / 2, s)
		Scenery.spots.append([Transform3D(Basis.IDENTITY, at), Vector3(r * 2, 1, r * 2), true, false, "tree"])
	if shown: Scenery.tree(g, at, r, h, birch, real or at.length() < 45 and h >= 14 and not birch)      # far ones need no shadow

## A ring of trunks with no way through, for Old Spruce.
static func palisade(g: Node3D, at: Vector3, r: float) -> Array:
	var out := []
	for i in 22:
		var s := BoxShape3D.new()
		s.size = Vector3(TAU * r / 22 + 0.3, 9, 0.8)
		var t := i * TAU / 22
		out.append(shape(g, at + Vector3(sin(t) * r, 3.5, cos(t) * r), s, Basis(Vector3.UP, t)))
	return out

## Invisible walls.
static func fence(g: Node3D, x: float, z: float) -> void:
	for s in [-1, 1]:
		solid(g, Vector3((x + 1) * s, 8, 0), Vector3(2, 40, z * 2 + 4))
		solid(g, Vector3(0, 8, (z + 1) * s), Vector3(x * 2 + 4, 40, 2))

static func light(g: Node3D, sky: Color, fog: float, sun_way := Vector3(-50, 35, 0), sun_col := Color(1, 0.96, 0.88), power := 1.1, shade := Color(0.7, 0.78, 0.85), dim := 0.55, beams := false) -> Vector3:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = sun_way
	sun.light_energy = power
	sun.light_color = sun_col
	sun.shadow_enabled = shown
	sun.shadow_blur = 0.45
	if not shown:
		sun.free()
		return Vector3.UP
	g.add_child(sun)
	if dim < 0.1: sun.set_meta("night", true)
	Gfx.mark(sun, "sun")
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = shade
	e.ambient_light_energy = dim
	if fog > 0:
		e.fog_enabled = true
		e.fog_light_color = sky
		e.fog_density = fog
		e.fog_sky_affect = 0.0
	if dim > 0.1:                        # at night this would swallow the little light there is
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC      # softer highlights, deeper shade
		e.tonemap_white = 1.9
		e.tonemap_exposure = 0.92
		e.adjustment_enabled = true
		e.adjustment_contrast = 1.1
		e.adjustment_saturation = 1.06
	e.glow_intensity = 0.35
	e.glow_bloom = 0.04
	e.glow_hdr_threshold = 1.0
	e.ssao_radius = 0.9                  # soft shade where things meet
	e.ssao_intensity = 1.8
	e.ssao_light_affect = 0.25
	e.ssil_radius = 4.0                  # light that bounces off things nearby
	e.ssil_intensity = 0.8
	e.volumetric_fog_density = 0.005     # sunbeams between the trees
	e.volumetric_fog_anisotropy = 0.55
	e.volumetric_fog_length = 48
	e.volumetric_fog_ambient_inject = 0.0
	sun.light_volumetric_fog_energy = 1.1
	var we := WorldEnvironment.new()
	we.environment = e
	if beams: we.set_meta("beams", true)
	if dim < 0.1: we.set_meta("night", true)
	g.add_child(we)
	Gfx.mark(we, "env")
	return sun.basis.z

## Everything that is only for the eye: plants, light, sky, mist and animals.
static func decorate(g: Node3D, map: int) -> void:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 1 if map == 6 else map      # the same forest
	match map:
		1, 6:
			var late := dark(map)
			var fog := Color(0.012, 0.018, 0.03) if late else Color(0.47, 0.57, 0.5)
			var way: Vector3
			if late:
				way = light(g, fog, 0.035, Vector3(-48, 35, 0), Color(0.55, 0.7, 1), 0.05, Color(0.4, 0.55, 0.9), 0.045)
				Scenery.sky(g, {low = fog, high = Color(0.02, 0.035, 0.07), hill = Color(0.008, 0.013, 0.02), sun = Color(0.1, 0.13, 0.18), way = way, tall = 0.34, woods = 1.0, clouds = 0.5, night = 1.0})
			else:
				way = light(g, fog, 0.017, Vector3(-48, 35, 0), Color(1, 0.93, 0.76), 1.25, Color(0.62, 0.76, 0.78), 0.55, true)
				Scenery.sky(g, {low = fog, high = Color(0.42, 0.6, 0.62), hill = Color(0.12, 0.24, 0.2), way = way, tall = 0.34, woods = 1.0, clouds = 0.3})
			for i in 38:       # more forest behind the first trees
				var t := i * TAU / 38 + rnd.randf_range(-0.04, 0.04)
				Scenery.tree(g, Vector3(cos(t), 0, sin(t)) * rnd.randf_range(37, 50), 0.7, rnd.randf_range(15, 24), i % 9 == 4, false)
			var far := Scenery.put(g, slab(Vector3(130, 0.5, 130)), look("grass", GRASS), Vector3(0, -0.4, 0), false)
			far.layers = 2
			Scenery.scatter(g, [["grass", 12000, 0.4, 0.55, 1.15], ["fern", 1100, 0.72, 0.6, 1.15], ["bilberry", 1700, 0.5, 0.6, 1.2], ["berry", 500, 0.6, 0.7, 1.2], ["flower", 420, 0.8, 0.8, 1.2], ["mushroom", 190, 0.6, 0.8, 1.6], ["twig", 900, 0.2, 0.7, 1.3], ["cone", 700, 0.3, 0.8, 1.2], ["fallen", 900, 0.4, 0.8, 1.3], ["pebble", 500, 0.5, 0.4, 1.3], ["moss", 1500, 0.5, 0.7, 1.6], ["sorrel", 1500, 0.55, 0.8, 1.5], ["seedling", 130, 0.6, 0.6, 1.3], ["cobble", 60, 0.6, 0.3, 0.8]], 4)
			Scenery.skirt(g, [["fern", 0.7], ["moss", 1.8], ["sorrel", 1.2], ["pebble", 0.7], ["mushroom", 0.4], ["bilberry", 0.6]], [["moss", 1.6], ["grass", 0.7], ["sorrel", 0.8], ["cone", 0.4]], 5)
			var beams := []
			for i in 9: beams.append(Vector3(rnd.randf_range(-19, 19), 0, rnd.randf_range(-19, 19)))
			if late:            # only some small fireflies
				Scenery.mist(g, Vector3(0, 0.55, 0), Vector2(75, 75), Color(0.03, 0.045, 0.07, 0.4), 0.01)
				Scenery.motes(g, "glow", 26, Vector3(0, 1.2, 0), Vector3(22, 0.9, 22), 0.05, Color(0.6, 0.85, 0.3, 0.5), Vector3(0.15, 0.08, 0.1), 6, true, 180)
				return
			Scenery.shafts(g, beams, way, Color(1, 0.92, 0.62, 0.2))
			Scenery.mist(g, Vector3(0, 0.55, 0), Vector2(75, 75), Color(0.72, 0.82, 0.74, 0.3), 0.01)
			Scenery.motes(g, "glow", 90, Vector3(0, 2.4, 0), Vector3(22, 2.2, 22), 0.07, Color(1, 0.9, 0.5, 0.8), Vector3(0.12, 0.08, 0.05), 9, true, 180)
			Scenery.motes(g, "leaf", 36, Vector3(0, 9, 0), Vector3(22, 3, 22), 0.09, Color(0.5, 0.48, 0.16), Vector3(0.3, -1.1, 0.1), 9)
		2:
			var fog := Color(0.72, 0.8, 0.89)
			var way := light(g, fog, 0.005, Vector3(-32, 48, 0), Color(1, 0.9, 0.74), 1.25, Color(0.66, 0.76, 0.95))
			Scenery.sky(g, {low = fog, high = Color(0.26, 0.47, 0.75), hill = Color(0.2, 0.29, 0.42), way = way, tall = 0.42, snow = 1.0, clouds = 0.85})
			Scenery.mist(g, Vector3(0, -8, 0), Vector2(230, 230), Color(0.93, 0.96, 1, 0.9), 0.008)
			Scenery.scatter(g, [["grass", 3200, 0.72, 0.45, 0.9], ["heather", 2300, 0.68, 0.7, 1.4], ["bilberry", 600, 0.8, 0.5, 0.8], ["pebble", 2600, 0.45, 0.35, 1.7], ["moss", 1100, 0.6, 0.6, 1.3], ["cobble", 170, 0.55, 0.3, 0.9]], 6, 20.0)
			Scenery.skirt(g, [["pebble", 2.2], ["cobble", 0.35], ["heather", 0.6], ["moss", 1.2], ["grass", 0.6]], [["moss", 0.8], ["pebble", 0.4]], 7)
			for p in [Vector3(-11, 2.2, 3.9), Vector3(17.8, 0, 1.0), Vector3(-16, 0, 12.0)]: cairn(g, p)
			Scenery.motes(g, "soft", 130, Vector3(-6, 4, 0), Vector3(26, 5, 22), 0.07, Color(1, 1, 1, 0.9), Vector3(3.2, -0.7, 0.8), 7)
			Scenery.birds(g, Vector3(0, 21, 0), 3, 24)
		3:
			var fog := Color(0.66, 0.79, 0.8)
			var way := light(g, fog, 0.007, Vector3(-44, 62, 0), Color(1, 0.96, 0.82), 1.25, Color(0.66, 0.8, 0.88))
			Scenery.sky(g, {low = fog, high = Color(0.3, 0.55, 0.72), hill = Color(0.16, 0.32, 0.33), way = way, tall = 0.36, woods = 0.6, snow = 0.35, clouds = 0.8})
			Scenery.falls(g, [Vector3(-25.2, 12.9, 0), Vector3(-24.3, 12.7, 0), Vector3(-23.9, 11.5, 0), Vector3(-23.7, 8, 0), Vector3(-23.6, 4, 0), Vector3(-23.5, 0, 0), Vector3(-23.4, -1, 0)], 4.5, 14)
			Scenery.falls(g, [Vector3(20.6, -0.74, 0), Vector3(21.6, -0.95, 0), Vector3(22.6, -2, 0), Vector3(23.3, -4.5, 0), Vector3(23.8, -8, 0), Vector3(24, -16, 0)], 6.4, 16)
			for i in 22: Scenery.tree(g, Vector3(-28.5 + rnd.randf_range(-1.5, 1.2), 12.9, -28 + i * 2.7) if absf(i - 10.4) > 2 else Vector3(-34, 11, i * 2.7 - 28), 0.4, rnd.randf_range(6, 11), i % 4 == 0)
			for i in 26: Scenery.tree(g, Vector3(-24 + i * 1.9, 0, rnd.randf_range(29, 37) * (1 if i % 2 else -1)), 0.6, rnd.randf_range(13, 20), i % 6 == 1, false)
			for s in [-1, 1]: Scenery.put(g, slab(Vector3(50, 4, 24)), look("grass", GRASS), Vector3(0, -2.02, 34 * s), false)
			Scenery.scatter(g, [["grass", 11000, 0.3, 0.55, 1.2], ["fern", 480, 0.75, 0.6, 1.05], ["flower", 1100, 0.65, 0.8, 1.3], ["bilberry", 700, 0.65, 0.6, 1.1], ["fireweed", 420, 0.88, 0.6, 1.0], ["fallen", 900, 0.45, 0.8, 1.3], ["twig", 350, 0.4, 0.6, 1.1], ["pebble", 700, 0.5, 0.4, 1.4], ["moss", 900, 0.6, 0.7, 1.5], ["sorrel", 1300, 0.55, 0.8, 1.5], ["seedling", 90, 0.7, 0.6, 1.2]], 8)
			Scenery.skirt(g, [["fern", 0.6], ["moss", 1.6], ["pebble", 1.0], ["sorrel", 1.0], ["flower", 0.7], ["bilberry", 0.5]], [["moss", 1.4], ["grass", 0.8], ["flower", 0.4]], 9)
			var bank := {cobble = [], pebble = [], reed = [], grass = []}      # both sides of the river
			for i in 620:
				var side := 1 if i % 2 else -1
				var what: String = ["cobble", "pebble", "pebble", "grass", "reed"][i % 5 if i % 5 < 4 or i % 3 == 0 else 1]
				var z: float = {cobble = rnd.randf_range(5.9, 7.4), pebble = rnd.randf_range(5.8, 7.9), reed = rnd.randf_range(6.1, 6.7), grass = rnd.randf_range(7.4, 8.2)}[what]
				bank[what].append(Transform3D(Basis(Vector3.UP, rnd.randf() * TAU).scaled(Vector3.ONE * rnd.randf_range(0.45, 1.05)), Vector3(rnd.randf_range(-23, 20), minf(0, -1.5 + (z - 5) * 0.4918) - 0.03, z * side)))
			for i in 760:           # grass hanging over the edge
				bank.grass.append(Transform3D(Basis(Vector3.UP, rnd.randf() * TAU).scaled(Vector3.ONE * rnd.randf_range(0.45, 0.95)), Vector3(rnd.randf_range(-24, 21), -0.03, rnd.randf_range(8.0, 8.7) * (1 if i % 2 else -1))))
			for what in bank: Scenery.grow(g, what, bank[what])
			Scenery.motes(g, "soft", 44, Vector3(-22.6, -0.2, 0), Vector3(0.7, 0.4, 4.6), 2.4, Color(0.93, 0.98, 1, 0.42), Vector3(1.3, 1.0, 0), 2.6)
			Scenery.motes(g, "soft", 26, Vector3(22.4, -1.6, 0), Vector3(0.8, 0.6, 6), 2.2, Color(0.93, 0.98, 1, 0.3), Vector3(0.8, 0.7, 0), 3)
			Scenery.motes(g, "glow", 40, Vector3(0, 1.6, 0), Vector3(22, 1.2, 20), 0.05, Color(1, 0.95, 0.7, 0.7), Vector3(0.15, 0.05, 0.1), 8, true, 180)
			Scenery.birds(g, Vector3(4, 19, 0), 2, 17)
		4:
			var fog := Color(0.75, 0.74, 0.72)
			var way := light(g, fog, 0.015, Vector3(-30, 150, 0), Color(1, 0.84, 0.66), 1.2, Color(0.7, 0.76, 0.88))
			Scenery.sky(g, {low = fog, high = Color(0.5, 0.6, 0.72), sun = Color(1, 0.75, 0.5), hill = Color(0.24, 0.31, 0.36), way = way, tall = 0.3, woods = 0.7, clouds = 0.6})
			for i in 44:
				var t := i * TAU / 44
				Scenery.tree(g, Vector3(cos(t), 0, sin(t)) * rnd.randf_range(40, 52), 0.6, rnd.randf_range(12, 19), i % 4 == 1, false)
			for i in 40:       # a low shore under the trees
				var t := i * TAU / 40
				var q := Scenery.put(g, Scenery.plant_bank(), look("grass", GRASS), Vector3(cos(t), -0.35, sin(t)) * Vector3(40, 1, 40), false)
				q.scale = Vector3(1.4, rnd.randf_range(0.7, 1.2), 1.4)
			var reeds := []
			var lilies := []
			for i in 4:
				for ring_ in [[Vector3(0, 0, 15.5), 5.0, i], [Vector3(0, 0, 16.5), 2.6, i + 0.5]]:
					var c: Vector3 = ring_[0].rotated(Vector3.UP, ring_[2] * TAU / 4)
					for k in (16 if ring_[1] > 3 else 9):
						var t := rnd.randf() * TAU
						var p: Vector3 = c + Vector3(cos(t), 0, sin(t)) * (ring_[1] + rnd.randf_range(0.2, 0.7))
						if p.length() > c.length() - 1: reeds.append(Transform3D(Basis(Vector3.UP, t).scaled(Vector3.ONE * rnd.randf_range(0.6, 1.0)), Vector3(p.x, -0.75, p.z)))
			for i in 110:
				var p := Vector3(rnd.randf_range(-24, 24), -0.28, rnd.randf_range(-24, 24))
				if Scenery.free_ground_far(p, 1.0): lilies.append(Transform3D(Basis(Vector3.UP, rnd.randf() * TAU).scaled(Vector3.ONE * rnd.randf_range(0.7, 1.3)), p))
			Scenery.crowd(g, Scenery.plant("reed"), reeds)
			Scenery.crowd(g, Scenery.plant("lily"), lilies)
			Scenery.scatter(g, [["grass", 12000, 0.15, 0.55, 1.15], ["flower", 900, 0.6, 0.8, 1.2], ["heather", 700, 0.72, 0.7, 1.1], ["bilberry", 700, 0.65, 0.6, 1.0], ["fireweed", 260, 0.8, 0.55, 0.9], ["fallen", 1300, 0.4, 0.8, 1.3], ["pebble", 800, 0.45, 0.4, 1.3], ["moss", 900, 0.6, 0.7, 1.4], ["sorrel", 900, 0.6, 0.8, 1.4]], 10)
			Scenery.skirt(g, [["moss", 1.6], ["pebble", 1.4], ["heather", 0.5], ["grass", 0.8]], [["moss", 1.2], ["grass", 0.5]], 11)
			Scenery.mist(g, Vector3(0, 0.35, 0), Vector2(130, 130), Color(0.95, 0.92, 0.89, 0.34), 0.012)
			Scenery.motes(g, "glow", 60, Vector3(0, 1.4, 0), Vector3(22, 1.2, 22), 0.06, Color(1, 0.86, 0.5, 0.8), Vector3(0.15, 0.06, 0.1), 8, true, 180)
			Scenery.nokken(g, Vector3(25.5, -0.3, 27), 0.0)
			Scenery.nokken(g, Vector3(-28, -0.3, -24), 3.4)
		5:
			var fog := Color(0.68, 0.77, 0.78)
			var way := light(g, fog, 0.002)
			Scenery.sky(g, {low = fog, high = Color(0.34, 0.54, 0.7), hill = Color(0.2, 0.33, 0.33), way = way, tall = 0.5, woods = 0.6, snow = 0.4, clouds = 0.8})
			for i in 40:
				var t := i * TAU / 40
				Scenery.tree(g, Vector3(cos(t), 0, sin(t)) * rnd.randf_range(38, 46), 0.6, rnd.randf_range(16, 24), i % 5 == 1, false)
			Scenery.scatter(g, [["grass", 3000, 0.6, 0.45, 0.8], ["flower", 300, 0.8, 0.8, 1.1], ["pebble", 300, 0.5, 0.4, 0.9]], 3, 24.0)

## A pile of stones that shows the way in the mountains.
static func cairn(g: Node3D, at: Vector3) -> void:
	var y := 0.0
	for i in 6:
		var w := 0.62 - i * 0.085
		var m := Scenery.put(g, Scenery.stone(Vector3(w, 0.17, w * 0.85), true, i + int(at.x), 0.05, 4), look("crag", ROCK), at + Vector3(sin(i * 2.0) * 0.04, y + 0.08, cos(i * 3.0) * 0.04))
		m.rotation.y = i * 1.3
		y += 0.155

static func texture() -> ImageTexture:
	if squares == null:
		var im := Image.create(64, 64, true, Image.FORMAT_RGB8)
		im.fill(Color.WHITE)
		im.fill_rect(Rect2i(0, 0, 64, 2), Color(0.75, 0.75, 0.75))
		im.fill_rect(Rect2i(0, 0, 2, 64), Color(0.75, 0.75, 0.75))
		im.generate_mipmaps()
		squares = ImageTexture.create_from_image(im)
	return squares
