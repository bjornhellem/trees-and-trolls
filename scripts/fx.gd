class_name Fx
extends Node3D
## Effects made of small building blocks: smoke, leaves, rocks, drops, waves, swipes, cracks and stains,
## and what can be seen on a fighter while something is going on (rooted, marked, flying ...).
const PROP_STYLE := {"boulder": 3, "shard": 1, "thorn": 2, "spike": 3, "plate": 3, "claw": 2, "sapling": 2, "giant": 2, "rootwall": 2, "root": 2, "ice": 3}
const EARTH := Color(0.36, 0.29, 0.21)
const DUST := Color(0.62, 0.58, 0.5)
const GOLD := Color(0.98, 0.72, 0.16)
const GREEN := Color(0.55, 0.85, 0.35)
const STAINS := 40
static var made := {}        # textures, meshes and paints, made once
var w: World
var stains: Array[Decal] = []
var auras := {}              # "slot name" -> node
var sap_hits := {}
var life := 0.0

## Make and load everything before the fight, so nothing stutters the first time it is seen.
func _ready() -> void:
	for t in ["soft", "glow", "star", "leaf", "splat", "crack"]: tex(t)
	arc()
	cone()
	for s in [-1, 1]: wing(s)
	for p in ["boulder", "stone", "skip", "shard", "thorn", "needle", "sap", "pinecone", "claw", "coin", "spike", "mound", "plate", "shroom", "sapling", "giant", "rootwall", "root", "berry", "bunch", "bird", "wing", "ice", "snow"]:
		made["mesh " + p] = load("res://models/prop_%s.res" % p)
	made["mesh wolf"] = load("res://models/wolf.res")
	for q in ["wave", "slash", "thrust", "swirl", "shield"]: made["shader " + q] = load("res://shaders/%s.gdshader" % q)

## Draws one of everything, far too small to see, so the graphics card has prepared it all before the fight.
func warm(cam: Camera3D) -> void:
	var n := Node3D.new()
	cam.add_child(n)
	n.position = Vector3(0, 0, -1)
	n.scale = Vector3.ONE * 0.001
	for p in ["boulder", "stone", "sap", "shard", "thorn", "giant", "ice", "snow", "bird", "bunch"]: prop(p, n)
	var pine := Body.jointed("wolf", Body.paint_of(0))
	n.add_child(pine)
	for see in [0.0, 0.93]:      # hidden fighters are drawn in another way
		for id in Body.STYLE:
			var b := Body.jointed(id, Body.skin(id))
			(b.get_child(0) as MeshInstance3D).transparency = see
			n.add_child(b)
	for q in ["wave", "swirl", "shield"]: shape(Body.ball(1), shader(q, Color.WHITE), Vector3.ZERO, n)
	shape(Body.rod(1, 1, 1), shader("swirl", Color.WHITE), Vector3.ZERO, n)
	shape(PlaneMesh.new(), shader("wave", Color.WHITE), Vector3.ZERO, n)
	shape(arc(), shader("slash", Color.WHITE), Vector3.ZERO, n)
	shape(cone(), shader("thrust", Color.WHITE), Vector3.ZERO, n)
	shape(wing(1), null, Vector3.ZERO, n)
	var star := shape(QuadMesh.new(), card("star", true).duplicate(), Vector3.ZERO, n)
	star.material_override.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	Body.part(n, Body.rod(1, 1, 1), Vector3.ZERO, Color.BROWN)
	for what in ["soft", "leaf", "star", "glow", "rock", "drop", "streak"]:
		bits(what, Vector3.ZERO, Color.WHITE, {n = 2, speed = 0.0, size = 0.0002, life = 1.0, grav = 0.0, loop = true, to = n})
	var l := OmniLight3D.new()
	l.omni_range = 3
	n.add_child(l)
	var d := Decal.new()
	d.texture_albedo = tex("splat")
	n.add_child(d)
	get_tree().create_timer(0.6).timeout.connect(n.queue_free)

# --- textures ---------------------------------------------------------------
static func tex(what: String) -> Texture2D:
	if made.has(what): return made[what]
	var n := 128 if what in ["crack", "splat"] else 64
	var im := Image.create(n, n, true, Image.FORMAT_RGBA8)
	im.fill(Color(1, 1, 1, 0))
	var noise := FastNoiseLite.new()
	noise.frequency = 5.0 / n
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	if what == "crack":
		for i in 9:
			var p := Vector2(64, 64)
			var a := i * TAU / 9 + dice.randf_range(-0.25, 0.25)
			var far := dice.randi_range(34, 58)
			for s in far:
				if s % 7 == 0: a += dice.randf_range(-0.5, 0.5)
				p += Vector2.from_angle(a)
				var wide := 3.4 * (1.0 - float(s) / far) + 0.5
				for x in range(-4, 5):
					for y in range(-4, 5):
						var q := Vector2i(int(p.x) + x, int(p.y) + y)
						if Vector2(x, y).length() <= wide and Rect2i(0, 0, n, n).has_point(q): im.set_pixelv(q, Color(1, 1, 1, 0.95))
	else:
		var drops := []
		for i in 16: drops.append([Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(0.5, 0.88), dice.randf_range(0.03, 0.1)])
		for y in n:
			for x in n:
				var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / n * 2 - Vector2.ONE
				var d := p.length()
				var c := Color(1, 1, 1, 0)
				match what:
					"soft": c.a = smoothstep(1.0, 0.15, d + noise.get_noise_2d(x, y) * 0.55) * smoothstep(1.0, 0.8, d)
					"glow": c.a = pow(maxf(0, 1 - d), 2.2)
					"star":
						var spike := maxf(0.05 / (absf(p.x) + 0.05) * (1 - absf(p.y)), 0.05 / (absf(p.y) + 0.05) * (1 - absf(p.x)))
						c.a = clampf(spike * spike * 1.2 + pow(maxf(0, 1 - d * 1.7), 2), 0, 1) * smoothstep(1.0, 0.7, d)
					"leaf":
						var wide := 0.5 * pow(maxf(0, sin((p.y + 1) * PI / 2)), 0.75) * (1.0 - p.y * 0.25)
						c.a = 1.0 if absf(p.x) < wide else 0.0
						var shade := 0.72 if absf(p.x) < 0.05 else 0.92 + 0.08 * signf(p.x)
						c = Color(shade, shade, shade, c.a)
					"splat":
						var a := p.angle()
						c.a = smoothstep(0.03, -0.03, d - 0.42 - 0.16 * sin(a * 5 + 1) * sin(a * 3) - noise.get_noise_2d(x, y) * 0.3)
						for q in drops: c.a = maxf(c.a, smoothstep(0.02, -0.02, p.distance_to(q[0]) - q[1]))
				im.set_pixel(x, y, c)
	im.generate_mipmaps()
	made[what] = ImageTexture.create_from_image(im)
	return made[what]

## Paint for a flat picture that always faces the camera.
static var shade := Color.WHITE

## Dust, leaves and other things that do not shine are dark at night.
static func night(on: bool) -> void:
	shade = Color(0.16, 0.18, 0.24) if on else Color.WHITE
	for k in made:
		if str(k).begins_with("card ") and str(k).ends_with("false"): made[k].albedo_color = shade

static func card(what: String, bright := false) -> StandardMaterial3D:
	var key := "card " + what + str(bright)
	if not made.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex(what)
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if what == "leaf":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		else:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			if what == "soft":
				m.proximity_fade_enabled = true
				m.proximity_fade_distance = 0.5
		if bright: m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		else: m.albedo_color = shade
		made[key] = m
	return made[key]

# --- sculpted things ----------------------------------------------------------
static func prop(what: String, to: Node3D, at := Vector3.ZERO, size := 1.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = load("res://models/prop_%s.res" % what)
	var style: int = PROP_STYLE.get(what, 0)
	if not made.has(style): made[style] = Body.paint_of(style)
	m.material_override = made[style]
	m.layers = 2                # stains and cracks stay on the ground
	m.position = at
	m.scale = Vector3.ONE * size
	to.add_child(m)
	return m

static func shader(file: String, col: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % file)
	m.set_shader_parameter("color", col)
	return m

func shape(mesh: Mesh, mat: Material, at: Vector3, to: Node3D = self) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.layers = 2
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(m)
	if to == self: m.global_position = at
	else: m.position = at
	return m

# --- particles ------------------------------------------------------------------
## o: n, speed, size, life, grav, dir, spread, radius, col2, damp, grow, loop, to (parent)
func bits(what: String, at: Vector3, col: Color, o := {}) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	var size: float = o.get("size", 0.2)
	var flat := what in ["soft", "leaf", "star", "glow"]
	if flat:
		if not made.has("quad"): made.quad = QuadMesh.new()
		p.mesh = made.quad
		p.material_override = card(what, what in ["star", "glow"])
		p.angle_max = 360
		p.angular_velocity_max = 320 if what == "leaf" else 40
		p.angular_velocity_min = -p.angular_velocity_max
	elif what == "rock":
		p.mesh = load("res://models/prop_stone.res")
		if not made.has(0): made[0] = Body.paint_of(0)
		p.material_override = made[0]
	else:                    # drop, streak
		if not made.has(what):
			var b := Body.ball(0.5, 1.7 if what == "drop" else 14.0)
			b.radial_segments = 6
			b.rings = 4
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.vertex_color_is_srgb = true
			mat.roughness = 0.12
			if what == "streak":
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			b.material = mat
			made[what] = b
		p.mesh = made[what]
		p.particle_flag_align_y = true
	p.layers = 2
	if what != "rock": p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.amount = maxi(1, o.get("n", 10))
	p.lifetime = o.get("life", 0.8)
	p.lifetime_randomness = 0.35
	p.one_shot = not o.get("loop", false)
	p.explosiveness = 0.0 if o.get("loop", false) else 0.95
	p.direction = o.get("dir", Vector3.UP)
	p.spread = o.get("spread", 180.0)
	p.initial_velocity_max = o.get("speed", 3.0)
	p.initial_velocity_min = p.initial_velocity_max * 0.4
	p.gravity = Vector3(0, o.get("grav", -14.0), 0)
	p.damping_max = o.get("damp", 0.0)
	p.damping_min = p.damping_max * 0.6
	p.orbit_velocity_max = 0
	if o.has("radius"):
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = o.radius
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.3
	var curve := Curve.new()
	curve.max_value = 4
	if o.has("grow"):
		curve.add_point(Vector2(0, 1.0 / o.grow))
		curve.add_point(Vector2(1, 1))
		p.scale_amount_min *= o.grow
		p.scale_amount_max *= o.grow
	else:
		curve.add_point(Vector2(0, 1))
		curve.add_point(Vector2(0.65, 0.95))
		curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	p.color = Color.WHITE
	var pick := Gradient.new()
	pick.set_color(0, col)
	pick.set_color(1, o.get("col2", col.lightened(0.15)))
	p.color_initial_ramp = pick
	if what in ["soft", "glow", "star", "streak"]:
		var out := Gradient.new()
		out.set_color(0, Color.WHITE)
		out.set_color(1, Color(1, 1, 1, 0))
		p.color_ramp = out
	var to: Node3D = o.get("to", self)
	to.add_child(p)
	if to == self: p.global_position = at
	else: p.position = at
	p.restart()
	p.emitting = true
	if p.one_shot: get_tree().create_timer(p.lifetime * 1.5 + 0.2).timeout.connect(p.queue_free)
	return p

func dust(at: Vector3, n: int, speed: float, col := DUST) -> void:
	if n < 1: return
	bits("soft", at + Vector3.UP * 0.2, Color(col, 0.55), {n = clampi(n / 2, 2, 16), speed = speed, size = 0.35 + speed * 0.05, grow = 2.2, life = 0.9, grav = 0.5, damp = speed * 1.6, radius = 0.25, dir = Vector3.UP, spread = 85.0})

func rocks(at: Vector3, n: int, speed: float, size := 0.13) -> void:
	bits("rock", at, Color.WHITE, {n = n, speed = speed, size = size, life = 1.0, grav = -18.0, spread = 65.0, radius = 0.3})

func leaves(at: Vector3, n: int, speed: float, a := Color(0.45, 0.6, 0.18), b := GOLD, size := 0.17) -> void:
	bits("leaf", at, a, {n = n, speed = speed, size = size, life = 1.5, grav = -2.2, damp = speed * 0.9, radius = 0.4, col2 = b})

func drops(at: Vector3, col: Color, n: int, speed: float, size := 0.07, dir := Vector3.UP, spread := 180.0) -> void:
	bits("drop", at, col, {n = n, speed = speed, size = size, life = 0.75, col2 = col.darkened(0.25), dir = dir, spread = spread})

## A short flash with sparks, where something lands.
func flash(at: Vector3, col: Color, size: float) -> void:
	bits("star", at, col, {n = 1, speed = 0.0, size = size, life = 0.16, grav = 0.0})
	bits("streak", at, Color(col, 0.9), {n = int(4 + size * 4), speed = 5 + size * 4, size = 0.035, life = 0.22, grav = 0.0})

func light(at: Vector3, col: Color, power: float, reach: float, time: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = power
	l.omni_range = reach
	add_child(l)
	l.global_position = at
	var t := l.create_tween()
	t.tween_property(l, "light_energy", 0.0, time).set_ease(Tween.EASE_IN)
	t.tween_callback(l.queue_free)

# --- on the ground ----------------------------------------------------------------
## A ring that runs outwards, or (time 0) a circle that stays. up is what it lies flat against.
func wave(at: Vector3, r: float, col: Color, time: float, up := Vector3.UP) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(r, r) * 2
	var mat := shader("wave", col)
	mat.set_shader_parameter("seed", randf() * 20)
	mat.set_shader_parameter("stay", 0.0 if time > 0 else 1.0)
	var m := shape(plane, mat, at + up * 0.08)
	if up != Vector3.UP: m.global_basis = Basis(Quaternion(Vector3.UP, up))
	if time > 0:
		var t := m.create_tween()
		t.tween_method(func(k: float): mat.set_shader_parameter("t", k), 0.0, 1.0, time)
		t.tween_callback(m.queue_free)
	return m

## Something painted on the ground: blood, sap or cracks. The oldest ones go first.
func stain(at: Vector3, what: String, col: Color, size: float, time := 14.0) -> void:
	var land := w.ground(at)
	if at.y - land.y > 4 or land == at and absf(at.y) > 0.3: return
	while stains.size() >= STAINS:
		var old: Decal = stains.pop_front()
		if is_instance_valid(old): old.queue_free()
	var d := Decal.new()
	d.texture_albedo = tex(what)
	d.modulate = col
	d.size = Vector3(size, 1.0, size)
	d.cull_mask = 1
	d.normal_fade = 0.4
	add_child(d)
	d.global_position = land
	d.rotation.y = randf() * TAU
	stains.append(d)
	var t := d.create_tween()
	t.tween_interval(time)
	t.tween_property(d, "albedo_mix", 0.0, 3.0)
	t.tween_callback(func(): stains.erase(d); d.queue_free())

## Something heavy hits the ground.
func quake(at: Vector3, r: float, power := 1.0) -> void:
	wave(at, r, Color(0.95, 0.88, 0.7, 0.6), 0.45)
	stain(at, "crack", Color(0.06, 0.045, 0.03), r * 1.3, 6.0)
	rocks(at + Vector3.UP * 0.2, int(12 * power) + 3, 7.5 * power + 1, 0.12)
	dust(at, int(22 * power) + 4, 5.5 * power)
	bits("soft", at + Vector3.UP * 0.2, Color(DUST, 0.4), {n = 14, speed = r * 2.4, size = 0.7, grow = 2.0, life = 0.7, grav = 0.3, damp = r * 3, dir = Vector3.RIGHT, spread = 180.0, radius = 0.4})

## A pillar of light and a great ring: somebody used their ultimate.
## Our own is without the pillar: we would be looking through it.
func ultimate(f: Fighter, col: Color, r := 6.0) -> void:
	var at := f.global_position
	wave(at, r, Color(col, 0.8), 0.7)
	light(at + Vector3.UP * 2, col, 2.0 if f == w.me else 6.0, 14.0, 1.0)
	if f == w.me:
		bits("glow", at + Vector3.UP * 0.3, col, {n = 22, speed = 5.0, size = 0.12, life = 1.2, grav = 2.0, spread = 85.0, radius = 1.6})
		return
	var tube := Body.rod(1.5, 1.1, 9)
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 24
	var mat := shader("swirl", Color(col, 0.7))
	mat.set_shader_parameter("up", 1.0)
	mat.set_shader_parameter("spin", 1.5)
	var m := shape(tube, mat, at + Vector3.UP * 4.4)
	var t := m.create_tween().set_parallel()
	t.tween_property(m, "scale", Vector3(1.7, 1.1, 1.7), 1.0)
	t.tween_method(func(k: float): mat.set_shader_parameter("fade", k), 1.0, 0.0, 1.0)
	t.chain().tween_callback(m.queue_free)
	bits("glow", at + Vector3.UP * 0.5, col, {n = 26, speed = 6.0, size = 0.22, life = 1.3, grav = 2.0, spread = 40.0, radius = 1.4})

# --- in the air ---------------------------------------------------------------------
static func arc() -> ArrayMesh:
	if not made.has("arc"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 24:
			for k in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var u: float = (i + k[0]) / 24.0
				var a := (u - 0.5) * 2.5
				var r: float = 0.78 + 0.22 * k[1]
				st.set_uv(Vector2(u, k[1]))
				st.add_vertex(Vector3(sin(a) * r, (k[1] - 0.5) * 0.32, -cos(a) * r))      # leaning, so it is never seen edge-on
		made.arc = st.commit()
	return made.arc

## The push of air around an arm that strikes straight ahead: thin at the shoulder (z 0), wide at the fist (z -1).
static func cone() -> ArrayMesh:
	if not made.has("cone"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for row in 6:
			for i in 20:
				for k in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
					var a: float = (i + k[0]) / 20.0
					var z: float = (row + k[1]) / 6.0
					var r := 0.45 + 0.55 * sin(z * 2.3)
					st.set_uv(Vector2(a, z))
					st.add_vertex(Vector3(cos(a * TAU) * r, sin(a * TAU) * r, -z))
		made.cone = st.commit()
	return made.cone

## A straight blow, from the shoulder to where the fist lands.
func thrust(to: Node3D, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var mat := shader("thrust", col)
	mat.set_shader_parameter("seed", randf() * 20)
	var m := shape(cone(), mat, a, to)
	m.basis = Basis.looking_at(b - a, Vector3.UP).scaled_local(Vector3(r, r, a.distance_to(b)))
	var t := m.create_tween()
	t.tween_method(func(k: float): mat.set_shader_parameter("t", k), 0.0, 1.0, 0.26)
	t.tween_callback(m.queue_free)

## What flies off a fighter who strikes: pebbles, water, needles, bark or leaves.
func nature(id: String, at: Vector3, way: Vector3, n: int, speed: float) -> void:
	match id:
		"mountain_troll":
			bits("rock", at, Color.WHITE, {n = n, speed = speed, size = 0.05, life = 0.5, dir = way, spread = 28.0, radius = 0.15})
			bits("soft", at, Color(DUST, 0.4), {n = n / 2 + 1, speed = speed * 0.7, size = 0.3, grow = 2.0, life = 0.45, grav = 0.3, damp = speed, dir = way, spread = 25.0})
		"bridge_troll":
			bits("drop", at, Color(0.62, 0.8, 0.9), {n = n + 5, speed = speed, size = 0.05, life = 0.5, dir = way, spread = 30.0, radius = 0.15})
			bits("rock", at, Color.WHITE, {n = n / 2 + 1, speed = speed, size = 0.045, life = 0.5, dir = way, spread = 25.0, radius = 0.15})
		"frost_troll":
			bits("streak", at, Color(0.8, 0.95, 1, 0.8), {n = n, speed = speed, size = 0.025, life = 0.35, dir = way, spread = 26.0, radius = 0.15})
			bits("soft", at, Color(0.9, 0.96, 1, 0.45), {n = n / 2 + 1, speed = speed * 0.6, size = 0.3, grow = 2.0, life = 0.5, grav = -0.3, damp = speed, dir = way, spread = 28.0})
		_:
			var pick: Array = {"rowan": [Color(0.85, 0.25, 0.08), Color(0.98, 0.65, 0.2)], "old_spruce": [Color(0.2, 0.42, 0.2), Color(0.5, 0.7, 0.35)], "twisted_pine": [Color(0.7, 0.42, 0.24), Color(0.4, 0.58, 0.28)], "birch": [Color(0.95, 0.92, 0.82), GOLD]}.get(id, [Color(0.55, 0.36, 0.2), Color(0.5, 0.62, 0.25)])
			bits("leaf", at, pick[0], {n = n + 2, speed = speed, size = 0.11, life = 0.6, grav = -3.0, damp = speed * 0.8, dir = way, spread = 26.0, radius = 0.15, col2 = pick[1]})

## The swipe of a blow from the side or, for the last one in a combo (i = 2), from above.
func slash(to: Node3D, at: Vector3, reach: float, i: int, col: Color, claws: bool, turn := Vector3.ZERO) -> void:
	var mat := shader("slash", col)
	mat.set_shader_parameter("claws", 1.0 if claws else 0.0)
	var m := shape(arc(), mat, at, to)
	m.rotation = turn
	m.rotate_object_local(Vector3.BACK, [0.35, -0.35, -PI / 2][clampi(i, 0, 2)])
	m.scale = Vector3(reach * (-1 if i == 1 else 1), reach, reach)
	var t := m.create_tween()
	t.tween_method(func(k: float): mat.set_shader_parameter("t", k), 0.0, 1.0, 0.24 if i < 2 else 0.3)
	t.tween_callback(m.queue_free)

## Rings of sound that travel forward.
func roar(at: Vector3, way: Vector3, reach: float) -> void:
	for i in 5:
		get_tree().create_timer(i * 0.07).timeout.connect(func():
			var m := wave(at + way * 0.8, 1.0, Color(1, 0.93, 0.78, 0.8), 0.55, way)
			var t := m.create_tween().set_parallel()
			t.tween_property(m, "global_position", at + way * reach, 0.55)
			t.tween_property(m, "scale", Vector3.ONE * reach * 0.6, 0.55))
	bits("soft", at + way, Color(DUST, 0.35), {n = 16, speed = reach * 2.2, size = 0.5, grow = 3.0, life = 0.6, grav = 0.0, dir = way, spread = 32.0, damp = reach})
	leaves(at + way * 2, 14, reach)

## Coins from the one who pays to the one who collects.
func pay(from: Fighter, to: Fighter, n: int) -> void:
	for i in n:
		var c := prop("coin", self)
		var a := from.middle() + Vector3(randf_range(-0.5, 0.5), randf_range(0, 0.6), randf_range(-0.5, 0.5))
		c.global_position = a
		var t := c.create_tween()
		t.tween_method(func(k: float):
			if is_instance_valid(to): c.global_position = a.lerp(to.middle(), k) + Vector3.UP * sin(k * PI) * 1.6
			c.rotation.y = k * 14, 0.0, 1.0, 0.5 + i * 0.09)
		t.tween_callback(c.queue_free)

## The moon comes up behind the wolves.
func moon(at: Vector3, yaw: float) -> void:
	var col := Color(0.75, 0.88, 1.0)
	var m := bits("glow", at + Basis(Vector3.UP, yaw) * Vector3(0, 4.5, 3), Color(col, 0.7), {n = 1, speed = 0.0, size = 6.5, life = 1.8, grav = 0.6})
	m.lifetime_randomness = 0
	bits("soft", at + Vector3.UP * 0.3, Color(col, 0.35), {n = 16, speed = 3.0, size = 1.0, grow = 2.4, life = 1.8, grav = 0.2, damp = 2.0, radius = 1.5})

## What a shot leaves behind it on its way.
func trail(shot: Node3D, what: String, r: float) -> void:
	var col: Color = {"shard": Color(0.96, 0.93, 0.8), "sap": GOLD, "stone": Color(0.62, 0.45, 0.28), "skip": Color(0.7, 0.87, 0.95), "thorn": Color(0.55, 0.75, 0.35), "needle": Color(0.5, 0.75, 0.35), "berry": Color(0.95, 0.4, 0.12), "bird": Color(0.85, 0.72, 0.6)}.get(what, DUST)
	var tube := Body.rod(r * 0.75, 0.0, r * (16 if what != "stone" else 9))
	tube.cap_top = false
	var mat := shader("swirl", Color(col, 0.75))
	mat.set_shader_parameter("up", 1.0)
	mat.set_shader_parameter("spin", 3.0)
	var m := shape(tube, mat, Vector3(0, 0, tube.height / 2 + r), shot)
	m.rotation.x = -PI / 2
	if what == "skip":       # water off a river stone
		bits("drop", Vector3.ZERO, Color(0.7, 0.87, 0.95), {n = 14, speed = 1.0, size = 0.045, life = 0.4, grav = -8.0, radius = r, loop = true, to = shot})
	elif what in ["stone", "thorn", "berry"]:
		bits("leaf", Vector3.ZERO, col, {n = 6, speed = 0.6, size = 0.08, life = 0.5, grav = -2.0, loop = true, to = shot, col2 = Color(0.45, 0.6, 0.25)})
	elif what == "sap":
		bits("glow", Vector3.ZERO, col, {n = 12, speed = 0.6, size = r * 0.9, life = 0.4, grav = -2.0 if what == "sap" else 0.0, loop = true, to = shot})

# --- on the fighters ------------------------------------------------------------------
func aura(slot: int, what: String, on: bool, make: Callable) -> Node3D:
	var key := "%d %s" % [slot, what]
	if on and not auras.has(key):
		var n := Node3D.new()
		add_child(n)
		make.call(n)
		auras[key] = n
	elif not on and auras.has(key):
		auras[key].queue_free()
		auras.erase(key)
	return auras.get(key)

## A waxwing that beats its wings: child 0 the body, then two wings.
static func bird(to: Node3D, at := Vector3.ZERO, size := 1.0) -> Node3D:
	var n := Node3D.new()
	n.position = at
	n.scale = Vector3.ONE * size
	to.add_child(n)
	prop("bird", n)
	for s in [1, -1]: prop("wing", n, Vector3(0.05 * s, 0.03, -0.03)).scale.x = s
	return n

static func flap(n: Node3D, t: float) -> void:
	for i in 2: n.get_child(1 + i).rotation.z = (0.25 + 0.85 * sin(t * 26)) * (1 if i == 0 else -1)

## A bolt from the sky, jagged and bright for a moment.
func bolt(at: Vector3) -> void:
	var n := Node3D.new()
	add_child(n)
	n.global_position = at
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.97, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var paths := [[Vector3.ZERO, 16, 0.075], [Vector3(0, 7, 0), 5, 0.035], [Vector3(0, 12, 0), 5, 0.035]]
	for p in paths:
		var a: Vector3 = p[0]
		for i in int(p[1]):
			var b := a + Vector3(randf_range(-0.7, 0.7), 1.5 if p[0] == Vector3.ZERO else -0.8, randf_range(-0.7, 0.7)) + (Vector3.ZERO if p[0] == Vector3.ZERO else Vector3(0.7 * signf(p[0].y - 10), 0, 0))
			var m := shape(Body.rod(p[2], p[2], a.distance_to(b) * 1.03), mat, (a + b) / 2, n)
			m.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
			a = b
	light(at + Vector3.UP * 2, Color(0.85, 0.9, 1), 14, 18, 0.35)
	flash(at + Vector3.UP * 0.5, Color(1, 0.95, 0.8), 3.0)
	var t := n.create_tween()
	t.tween_interval(0.07)
	t.tween_property(mat, "albedo_color:a", 0.25, 0.05)
	t.tween_property(mat, "albedo_color:a", 1.0, 0.03)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.22)
	t.tween_callback(n.queue_free)

## Splinters of ice and a puff of snow.
func splinters(at: Vector3, n: int, speed: float) -> void:
	bits("rock", at, Color(1.6, 2.1, 2.4), {n = n, speed = speed, size = 0.09, life = 0.8, spread = 180.0, radius = 0.4})
	bits("streak", at, Color(0.8, 0.95, 1, 0.8), {n = n / 2 + 1, speed = speed * 1.2, size = 0.03, life = 0.35, grav = -4.0, spread = 180.0, radius = 0.3})
	snow(at, n / 2 + 3, speed * 0.4)

func snow(at: Vector3, n: int, speed: float, size := 0.6) -> void:
	bits("soft", at, Color(0.93, 0.97, 1, 0.6), {n = n, speed = speed, size = size, grow = 2.0, life = 0.8, grav = 0.0, damp = speed, spread = 180.0, radius = 0.4})

func roots(n: Node3D, r: float, count: int, size: float) -> void:
	for i in count:
		var a := i * TAU / count + 0.3
		var m := prop("root", n, Vector3(sin(a) * r, 0, cos(a) * r), size * (0.85 + 0.3 * (i % 3) / 2.0))
		m.rotation.y = a
	for m in n.get_children():
		var tall: float = m.scale.y
		m.scale.y = 0.05
		m.create_tween().tween_property(m, "scale:y", tall, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## A wing of golden leaves; s is the side.
static func wing(s: int) -> ArrayMesh:
	var key := "wing%d" % s
	if not made.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for row in 3:
			for i in 9:
				var u := i / 8.0
				var root := Vector3((0.15 + u * 1.1) * s, 0.25 * sin(u * 2.6) + 0.05 - row * 0.1, 0.02 * row)
				var way := Vector3(0.35 * s + 0.75 * s * u, -1.0 + u * 0.9, 0.12).normalized() * (0.75 - row * 0.17) * (0.7 + 0.5 * u)
				var side := way.cross(Vector3.BACK).normalized() * 0.15
				st.set_color(GOLD.lerp(Color(0.9, 0.36, 0.08), (row * 3 + i) % 5 / 5.0))
				for k in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
					st.set_uv(Vector2((k[0] + 1) / 2.0, k[1]))
					st.set_normal(Vector3.BACK)
					st.add_vertex(root + side * k[0] + way * k[1])
		var mat := card("leaf").duplicate()
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		st.set_material(mat)
		made[key] = st.commit()
	return made[key]

func follow(dt: float, bodies: Dictionary) -> void:
	life += dt
	for key in auras.keys():      # somebody left
		if not w.fighters.has(int(key)):
			auras[key].queue_free()
			auras.erase(key)
	for f in w.fighters.values():
		if not bodies.has(f.slot): continue
		var own: bool = f == w.me
		var here: Vector3 = bodies[f.slot].global_position
		var up: bool = f.alive and f.dig_t <= 0
		var tall := float(f.def.height) * float(bodies[f.slot].size)
		var wide := float(f.def.radius)
		var n := aura(f.slot, "root", up and f.root > 0, func(q): roots(q, wide + 0.3, 6, 1.0 + wide * 0.5))
		if n: n.global_position = here
		n = aura(f.slot, "heal", up and f.heal_t > 0, func(q):
			roots(q, wide + 0.55, 8, 1.2)
			wave(Vector3.ZERO, 2.2, Color(GREEN, 0.5), 0.0).reparent(q)
			bits("glow", Vector3.UP * 0.2, Color(0.6, 1, 0.4), {n = 26, speed = 2.6, size = 0.2, life = 1.4, grav = 0.8, spread = 12.0, radius = 1.2, loop = true, to = q})
			bits("leaf", Vector3.UP * 0.4, Color(0.5, 0.8, 0.3), {n = 10, speed = 2.0, size = 0.16, life = 1.5, grav = 0.4, spread = 30.0, radius = 1.1, loop = true, to = q, col2 = Color(0.8, 0.95, 0.5)}))
		if n: n.global_position = here
		n = aura(f.slot, "mirror", up and f.armor_t > 0, func(q):
			for i in 6: prop("plate", q, Vector3(sin(i * TAU / 6), 0, cos(i * TAU / 6)) * (wide + 0.65), 1.15).rotation.y = i * TAU / 6)
		if n:
			n.global_position = here + Vector3.UP * tall * (0.4 if own else 0.5)
			n.rotation.y = life * 3.2
			for i in n.get_child_count(): n.get_child(i).position.y = sin(life * 5 + i * 2) * 0.16
		n = aura(f.slot, "toll", up and f.toll_t > 0 and not own, func(q):
			for i in 5: prop("coin", q, Vector3(sin(i * TAU / 5), 0, cos(i * TAU / 5)) * 0.62, 1.1).rotation.y = i * TAU / 5
			bits("glow", Vector3.ZERO, GOLD, {n = 8, speed = 0.4, size = 0.2, life = 0.8, grav = -0.6, radius = 0.6, loop = true, to = q}))
		if n:
			n.global_position = here + Vector3.UP * (tall + 0.35)
			n.rotation.y = life * 2.6
		n = aura(f.slot, "sap", up and f.sap_t > 0 and not own, func(q):
			sap_hits[f.slot] = 0
			prop("sap", q, Vector3.ZERO, 0.26)
			bits("drop", Vector3.DOWN * 0.15, GOLD, {n = 7, speed = 0.3, size = 0.06, life = 0.6, grav = -6.0, radius = 0.15, loop = true, to = q}))
		if n:
			n.global_position = here + Vector3.UP * tall * 0.6 + Basis(Vector3.UP, f.yaw) * Vector3(0, 0, -wide * 0.95)
			n.rotation.y = f.yaw
			var grow: float = 1.0 + 0.16 * sap_hits.get(f.slot, 0)
			n.scale = n.scale.lerp(Vector3.ONE * grow * (1 + 0.16 * sin(life * (10 + (2.5 - f.sap_t) * 12))), minf(1, 14 * dt))
		n = aura(f.slot, "fear", up and f.fear > 0 and not own, func(q):
			bits("soft", Vector3.ZERO, Color(0.34, 0.2, 0.5, 0.8), {n = 14, speed = 0.9, size = 0.3, life = 0.7, grav = 1.6, radius = 0.35, loop = true, to = q, col2 = Color(0.15, 0.1, 0.25, 0.8)}))
		if n: n.global_position = here + Vector3.UP * (tall + 0.05)
		n = aura(f.slot, "dizzy", up and f.stun > 0.15 and not own, func(q):
			for i in 4:
				var s := shape(QuadMesh.new(), card("star", true).duplicate(), Vector3(sin(i * PI / 2), 0, cos(i * PI / 2)) * 0.5, q)
				s.material_override.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
				s.material_override.albedo_color = Color(1, 0.85, 0.4)
				s.scale = Vector3.ONE * 0.36)
		if n:
			n.global_position = here + Vector3.UP * (tall + 0.15)
			n.rotation.y = life * 6
		n = aura(f.slot, "giant", up and f.giant > 0, func(q):
			for i in 7: prop("stone", q, Vector3.ZERO, 0.12 + 0.05 * (i % 3))
			bits("soft", Vector3.UP * 0.2, Color(DUST, 0.4), {n = 14, speed = 1.6, size = 0.7, grow = 2.0, life = 1.1, grav = 0.3, spread = 80.0, radius = 1.3, loop = true, to = q}))
		if n:
			n.global_position = here
			for i in 7: n.get_child(i).position = Vector3(sin(life * 1.6 + i * 0.9) * 2.1, 0.4 + 0.55 * i + 0.2 * sin(life * 2 + i), cos(life * 1.6 + i * 0.9) * 2.1)
		n = aura(f.slot, "fly", up and f.fly_t > 0, func(q):
			for s in [-1, 1]:
				if not own: shape(wing(s), null, Vector3(0, tall * 0.62, wide * 0.55), q)
			bits("leaf", Vector3.UP * 0.5, GOLD, {n = 16 if own else 26, speed = 1.2, size = 0.17, life = 1.4, grav = -2.4, radius = 0.8, loop = true, to = q, col2 = Color(0.9, 0.36, 0.08)}))
		if n:
			n.global_position = here
			n.rotation.y = f.yaw
			if not own:
				for i in 2:
					n.get_child(i).scale = Vector3.ONE * 1.35
					n.get_child(i).rotation = Vector3(0, (0.3 + 0.55 * sin(life * 11)) * (1 if i else -1), 0)
		n = aura(f.slot, "ice", up and f.ice > 0 and not own, func(q):
			for i in 7: prop("ice", q, Vector3(sin(i * TAU / 7), 0, cos(i * TAU / 7)) * wide * 0.8, tall * (0.42 + 0.2 * (i * 3 % 4) / 3.0)).rotation = Vector3(0.12 * cos(i * TAU / 7), i * 1.7, -0.12 * sin(i * TAU / 7))
			bits("star", Vector3.UP * tall * 0.5, Color(0.8, 0.95, 1), {n = 8, speed = 0.2, size = 0.2, life = 0.8, grav = 0.0, radius = wide + 0.3, loop = true, to = q}))
		if n: n.global_position = here
		n = aura(f.slot, "chill", up and f.chill > 25 and f.ice <= 0 and not own, func(q):
			bits("soft", Vector3.ZERO, Color(0.85, 0.95, 1, 0.5), {n = 10, speed = 0.4, size = 0.35, life = 0.9, grav = -0.6, radius = wide, loop = true, to = q}))
		if n: n.global_position = here + Vector3.UP * tall * 0.6
		n = aura(f.slot, "breath", up and f.storm_t > 0, func(q):
			var d: Dictionary = f.info(2)
			bits("soft", Vector3.ZERO, Color(0.86, 0.95, 1, 0.16 if own else 0.5), {n = 26 if own else 46, speed = float(d.range) * 2.3, size = 0.3, grow = 5.0, life = 0.5, grav = 0.0, dir = Vector3.FORWARD, spread = float(d.arc) * 0.6, damp = 6.0, loop = true, to = q})
			bits("streak", Vector3.ZERO, Color(0.8, 0.95, 1, 0.8), {n = 26, speed = float(d.range) * 2.6, size = 0.022, life = 0.4, grav = 0.0, dir = Vector3.FORWARD, spread = float(d.arc) * 0.6, loop = true, to = q}))
		if n:
			n.global_position = here + Vector3.UP * (float(f.def.eye) - 0.25) + f.look() * (wide * 0.9 if not own else 0.5)
			n.global_basis = Basis.from_euler(Vector3(f.pitch, f.yaw, 0))
		n = aura(f.slot, "skate", up and f.skate_t > 0, func(q):
			bits("soft", Vector3.UP * 0.15, Color(0.92, 0.97, 1, 0.55), {n = 16, speed = 1.6, size = 0.4, grow = 2.0, life = 0.6, grav = 0.3, spread = 70.0, radius = 0.4, loop = true, to = q})
			bits("streak", Vector3.UP * 0.1, Color(0.8, 0.95, 1, 0.8), {n = 12, speed = 4.0, size = 0.02, life = 0.35, spread = 60.0, radius = 0.4, loop = true, to = q}))
		if n: n.global_position = here
		n = aura(f.slot, "birds", up and f.birds > 0, func(q):
			for i in 5: bird(q, Vector3.ZERO, 1.35))
		if n:
			n.global_position = here + Vector3.UP * (tall + 0.15 if not own else float(f.def.eye) + 0.45)
			for i in 5:
				var a := life * 3.4 + i * TAU / 5
				var q: Node3D = n.get_child(i)
				q.visible = i < int(f.birds)
				q.position = Vector3(sin(a) * 1.5, 0.22 * sin(life * 2.3 + i * 2), cos(a) * 1.5)
				q.rotation = Vector3(0, a - PI / 2, 0.35)
				flap(q, life + i * 0.13)
		n = aura(f.slot, "dig", f.alive and f.dig_t > 0, func(q):
			if not own: prop("mound", q)
			bits("soft", Vector3.UP * 0.2, Color(EARTH.lightened(0.2), 0.6), {n = 12, speed = 1.8, size = 0.5, grow = 2.0, life = 0.7, grav = 0.5, spread = 70.0, radius = 0.5, loop = true, to = q})
			bits("rock", Vector3.UP * 0.2, Color.WHITE, {n = 9, speed = 4.0, size = 0.08, life = 0.6, grav = -14.0, spread = 50.0, radius = 0.6, loop = true, to = q}))
		if n:
			n.global_position = here
			n.rotation.y = f.yaw + 0.12 * sin(life * 24)
