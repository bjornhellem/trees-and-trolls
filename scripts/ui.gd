class_name Ui
extends RefCounted
## The look of the menus: carved wood, moss and gold.
const GOLD := Color(0.98, 0.83, 0.5)
const PALE := Color(0.86, 0.9, 0.82)
static var made := {}

static func title_font() -> Font:
	return preload("res://fonts/Almendra-Bold.ttf")

## Words suit the storybook letters; numbers and single letters are easier to read in plain ones.
static func wordy(s: String) -> bool:
	if s.length() < 3: return false
	for c in "0123456789":
		if c in s: return false
	return true

## A plank with worn edges, stretched in the middle to fit.
static func plank(base: Color, edge: Color, see := 1.0, pad := Vector2(18, 7)) -> StyleBoxTexture:
	var key := str(base, edge, see, pad)
	if made.has(key): return made[key]
	var w := 160
	var h := 56
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.frequency = 0.05
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			var worn := n.get_noise_2d(x * 1.6, y * 1.6) * 2.2
			var q := (p - Vector2(w, h) / 2).abs() - Vector2(w, h) / 2 + Vector2(11, 11)
			var d := Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0) - 10 + worn      # below 0 is inside
			var line := n.get_noise_2d(x * 0.28, y * 5.0) * 0.5 + n.get_noise_2d(x * 0.7 + 90, y * 13.0) * 0.3
			var c := base * (1.0 + line * 0.55)
			c = c.lerp(edge, smoothstep(-5.0, -3.0, d) * smoothstep(-0.6, -2.2, d) * 0.85)
			c = c.lerp(base.darkened(0.75), smoothstep(-2.0, -0.6, d))
			if y < h / 2: c = c.lightened(0.05 * (1.0 - y / (h / 2.0)))
			c.a = smoothstep(0.7, -0.7, d) * see
			im.set_pixel(x, y, c)
	var s := StyleBoxTexture.new()
	s.texture = ImageTexture.create_from_image(im)
	s.set_texture_margin_all(16)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	made[key] = s
	return s

static func round_(col: Color, edge: Color, r: int) -> StyleBoxFlat:
	var key := str(col, edge, r)
	if not made.has(key):
		var s := StyleBoxFlat.new()
		s.bg_color = col
		s.border_color = edge
		s.set_border_width_all(2 if edge.a > 0 else 0)
		s.set_corner_radius_all(r)
		made[key] = s
	return made[key]

static func panel() -> StyleBoxTexture:
	return plank(Color(0.075, 0.11, 0.085), Color(0.4, 0.36, 0.22), 0.9, Vector2(28, 22))

static func theme() -> Theme:
	if made.has("theme"): return made.theme
	var t := Theme.new()
	var wood := Color(0.27, 0.185, 0.115)
	var rim := Color(0.5, 0.37, 0.22)
	t.set_stylebox("normal", "Button", plank(wood, rim))
	t.set_stylebox("hover", "Button", plank(wood.lightened(0.12), Color(0.9, 0.7, 0.35)))
	t.set_stylebox("pressed", "Button", plank(Color(0.2, 0.33, 0.15), Color(0.95, 0.8, 0.42)))
	t.set_stylebox("hover_pressed", "Button", plank(Color(0.24, 0.39, 0.18), Color(1, 0.86, 0.5)))
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color(1, 0.9, 0.6)
	ring.set_border_width_all(3)
	ring.set_corner_radius_all(9)
	ring.set_expand_margin_all(2)
	t.set_stylebox("focus", "Button", ring)
	t.set_stylebox("focus", "CheckButton", ring)
	for c in ["normal", "hover", "pressed", "hover_pressed"]: t.set_stylebox(c, "CheckButton", StyleBoxEmpty.new())
	t.set_font("font", "Button", title_font())
	t.set_font("font", "CheckButton", ThemeDB.fallback_font)
	t.set_color("font_color", "Button", Color(0.94, 0.89, 0.76))
	for c in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]: t.set_color(c, "Button", Color(1, 0.95, 0.78))
	t.set_color("font_outline_color", "Button", Color(0.07, 0.05, 0.03, 0.8))
	t.set_constant("outline_size", "Button", 5)
	t.set_stylebox("normal", "LineEdit", plank(Color(0.05, 0.07, 0.055), Color(0.36, 0.32, 0.2)))
	t.set_stylebox("focus", "LineEdit", plank(Color(0.07, 0.1, 0.075), Color(0.95, 0.8, 0.42)))
	t.set_stylebox("panel", "PanelContainer", panel())
	var groove := StyleBoxFlat.new()
	groove.bg_color = Color(0.04, 0.055, 0.045)
	groove.set_corner_radius_all(5)
	groove.content_margin_top = 5
	groove.content_margin_bottom = 5
	t.set_stylebox("slider", "HSlider", groove)
	var full: StyleBoxFlat = groove.duplicate()
	full.bg_color = Color(0.72, 0.56, 0.24)
	t.set_stylebox("grabber_area", "HSlider", full)
	t.set_stylebox("grabber_area_highlight", "HSlider", full)
	t.set_stylebox("background", "ProgressBar", groove)
	t.set_stylebox("fill", "ProgressBar", full)
	made.theme = t
	return t

## Dark at one side and clear at the other, so words can be read over the forest.
static func shade(from: Vector2, to: Vector2, dark: float) -> TextureRect:
	var g := Gradient.new()
	g.colors = [Color(0.02, 0.05, 0.035, dark), Color(0.02, 0.05, 0.035, 0)]
	var x := GradientTexture2D.new()
	x.gradient = g
	x.fill_from = from
	x.fill_to = to
	var r := TextureRect.new()
	r.texture = x
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
