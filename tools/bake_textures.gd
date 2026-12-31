extends SceneTree
## Paints the textures in textures/: godot --headless --path . -s tools/bake_textures.gd
## leaves: spruce bough, birch twigs, fern and grass. turf, litter and grain: shade, height and slope, for the ground, rocks, bark and skin.
var dice := RandomNumberGenerator.new()
var px: PackedFloat32Array      # shade red green blue, cover
var size := 1024
var zoom := 1.0                 # strokes are given for a picture of 1024, and painted this much larger

func _init() -> void:
	dice.seed = 4
	leaves()
	mat("turf", 512)
	mat("litter", 512)
	grain()
	quit()

func R(a: float, b: float) -> float:
	return dice.randf_range(a, b)

func start(n: int) -> void:
	size = n
	px = PackedFloat32Array()
	px.resize(n * n * 4)

## A stroke that gets thinner. Stays inside its own quarter of the picture when `box` is given.
func stroke(a: Vector2, b: Vector2, w0: float, w1: float, c: Color, box := Rect2i(), wrap := false) -> void:
	a *= zoom; b *= zoom; w0 *= zoom; w1 *= zoom
	box = Rect2i(box.position * int(zoom), box.size * int(zoom))
	var steps := maxi(1, int(a.distance_to(b) * (1.3 if zoom < 2 else 0.8)))
	for i in steps + 1:
		var t := float(i) / steps
		var p := a.lerp(b, t)
		var w := lerpf(w0, w1, t)
		var far := ceili(w + 0.5)
		for y in range(int(p.y) - far, int(p.y) + far + 1):
			for x in range(int(p.x) - far, int(p.x) + far + 1):
				var k := clampf(w + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(p), 0, 1)
				if k <= 0: continue
				var q := Vector2i(posmod(x, size), posmod(y, size)) if wrap else Vector2i(x, y)
				if not wrap and not box.has_point(q): continue
				var j := (q.y * size + q.x) * 4
				var lit := 1.0 + 0.16 * (1 - absf(t - 0.5) * 2)
				for n in 3: px[j + n] = lerpf(px[j + n], c[n] * lit, k)
				px[j + 3] = maxf(px[j + 3], k * c.a)

func leaves() -> void:
	start(2048)
	zoom = 2.0
	# a spruce bough, pointing up the picture from the bottom
	var box := Rect2i(2, 2, 508, 508)
	for i in 34:
		var t := i / 34.0
		var root := Vector2(256 + sin(t * 5) * 5, 506 - t * 440)
		var s := -1.0 if i % 2 else 1.0
		var long := 235.0 * sin(PI * (0.2 + 0.76 * t)) * R(0.8, 1.05)
		var way := Vector2(s * 0.86, -0.52 - 0.3 * t).normalized()
		twig(root, way, long, box)
	twig(Vector2(256, 506), Vector2(0, -1), 495, box)
	# a few hanging side twigs, so the edge is not so even
	for i in 16:
		var t := R(0.05, 0.8)
		var s := -1.0 if i % 2 else 1.0
		twig(Vector2(256 + s * R(40, 150) * (1 - t * 0.6), 506 - t * 440 - R(20, 60)), Vector2(s * R(0.3, 0.8), -0.7).normalized(), R(35, 75), box)
	# birch: thin twigs with many small leaves
	box = Rect2i(514, 2, 508, 508)
	for i in 21:
		var a := i * TAU / 21 + R(-0.2, 0.2)
		var from := Vector2(768, 256)
		var to := from + Vector2.from_angle(a) * R(150, 235)
		stroke(from, to, 2.4, 1.0, Color(0.35, 0.22, 0.14), box)
		for k in 24:
			var p := from.lerp(to, R(0.12, 1.0)) + Vector2(R(-20, 20), R(-20, 20))
			var way := Vector2.from_angle(a + R(-1.3, 1.3))
			var g := R(0.6, 1.0)
			var c := Color(g, g, g * R(0.75, 1.0))
			var l := R(17, 28)
			stroke(p, p + way * l * 0.45, 3, 7.5, c, box)
			stroke(p + way * l * 0.45, p + way * l, 7.5, 0.4, c * 0.97, box)
			stroke(p, p + way * l * 0.85, 0.9, 0.4, Color(c.r * 0.72, c.g * 0.74, c.b * 0.7), box)
	# a fern frond
	box = Rect2i(2, 514, 508, 508)
	for i in 25:
		var t := i / 25.0
		var root := Vector2(256, 1010 - t * 478)
		var long := 235.0 * (1 - pow(t, 1.4)) * smoothstep(-0.12, 0.2, t) + 6
		for s in [-1.0, 1.0]:
			var way := Vector2(s, -0.32).normalized()
			var g := R(0.65, 1.0)
			for k in int(long / 7):
				var p: Vector2 = root + way * k * 7
				var l := 15.0 * (1 - k * 7 / long) * (1 - t * 0.5) + 3
				for e in [-1.0, 1.0]: stroke(p, p + (way * 0.5 + Vector2(0, e)).normalized() * l, 3.4, 0.8, Color(g, g, g * 0.85), box)
			stroke(root, root + way * long, 1.7, 0.7, Color(g, g, 0.7) * 0.72, box)
	stroke(Vector2(256, 1020), Vector2(256, 525), 4, 1, Color(0.6, 0.55, 0.35), box)
	# grass
	box = Rect2i(514, 514, 508, 508)
	for i in 170:
		var x := 768 + R(-150, 150)
		var h := R(170, 470) * (1 - absf(x - 768) / 380)
		var bend := R(-0.4, 0.4) + (x - 768) / 420
		var g := R(0.5, 1.0)
		var p := Vector2(x, 1021)
		for k in 7:
			var t := (k + 1) / 7.0
			var q := Vector2(x + bend * h * t * t, 1021 - h * t * (1 - 0.12 * absf(bend) * t))
			stroke(p, q, 2.9 * (1 - t * 0.85 + 0.12), 2.9 * (1 - t) + 0.3, Color(g, g, g * 0.8) * (0.55 + 0.45 * t), box)
			p = q
	var im := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var j := (y * size + x) * 4
			var a := px[j + 3]
			im.set_pixel(x, y, Color(px[j], px[j + 1], px[j + 2], a) if a > 0.02 else Color(0.62, 0.62, 0.55, 0))
	im.generate_mipmaps()
	save(im, "leaves")
	zoom = 1.0

func twig(root: Vector2, way: Vector2, long: float, box: Rect2i) -> void:
	stroke(root, root + way * long, 2.0, 0.8, Color(0.42, 0.3, 0.2), box)
	for k in int(long / 2.3):
		var t := k * 2.3 / long
		for e in [-1.0, 1.0]:
			var d := way.rotated(e * R(0.5, 1.0))
			var g := lerpf(0.35, 1.0, clampf(t * 0.6 + R(0, 0.4), 0, 1))
			stroke(root + way * long * t, root + way * long * t + d * R(6, 12.5) * (1.1 - 0.35 * t), 0.8, 0.35, Color(g * 0.95, g, g * 0.85), box)

## The forest floor from above: moss and grass, or old needles, bark and small stones.
func mat(what: String, n: int) -> void:
	start(n)
	for i in n * n: px[i * 4] = 0.3; px[i * 4 + 3] = 0.0
	var many := 11000 if what == "turf" else 3600
	for i in many:
		var p := Vector2(R(0, n), R(0, n))
		var high := float(i) / many
		var g := R(0.35, 0.75) + 0.3 * high
		var d := Vector2.from_angle(R(0, TAU))
		if what == "turf": stroke(p, p + d * R(8, 26), 1.7, 0.5, Color(g, high, 0, 1), Rect2i(), true)
		elif i % 9 == 0: stroke(p, p + d * R(0, 7), R(2, 8), R(2, 6), Color(g * 1.05, high * 0.7 + 0.3, 0, 1), Rect2i(), true)
		else: stroke(p, p + d * R(12, 30), 1.2, 0.8, Color(g, high, 0, 1), Rect2i(), true)
	var shade := PackedFloat32Array(); var high_ := PackedFloat32Array()
	shade.resize(n * n); high_.resize(n * n)
	for i in n * n: shade[i] = px[i * 4]; high_[i] = px[i * 4 + 1]
	pack(what, n, shade, high_, 1.1)

func grain() -> void:
	var n := 512
	var noise := FastNoiseLite.new()
	noise.frequency = 0.01
	noise.fractal_octaves = 6
	noise.fractal_gain = 0.55
	var a := noise.get_seamless_image(n, n)
	noise.seed = 9
	noise.frequency = 0.0225
	var b := noise.get_seamless_image(n, n)
	a.convert(Image.FORMAT_L8); b.convert(Image.FORMAT_L8)
	var da := a.get_data(); var db := b.get_data()
	var x := PackedFloat32Array(); var y := PackedFloat32Array()
	x.resize(n * n); y.resize(n * n)
	for i in n * n: x[i] = da[i] / 255.0; y[i] = db[i] / 255.0
	pack("grain", n, x, y, 5.0)

## Red shade, green height, blue and alpha the slope of the height.
func pack(what: String, n: int, shade: PackedFloat32Array, high: PackedFloat32Array, steep: float) -> void:
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var dx := high[y * n + (x + 1) % n] - high[y * n + (x + n - 1) % n]
			var dy := high[(y + 1) % n * n + x] - high[(y + n - 1) % n * n + x]
			im.set_pixel(x, y, Color(shade[y * n + x], high[y * n + x], clampf(0.5 + dx * steep * 0.5, 0, 1), clampf(0.5 + dy * steep * 0.5, 0, 1)))
	im.generate_mipmaps()
	save(im, what)

func save(im: Image, what: String) -> void:
	var t := ImageTexture.create_from_image(im)
	ResourceSaver.save(t, "res://textures/%s.res" % what, ResourceSaver.FLAG_COMPRESS)
	im.clear_mipmaps()
	if OS.get_cmdline_user_args().size(): im.save_png(OS.get_cmdline_user_args()[0] + "/" + what + ".png")
	print(what)
