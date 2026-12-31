class_name Torch
extends Node3D
## A light to carry in the dark. Trolls hold a burning torch, trees a branch with glowing mushrooms.
## Both reach equally far, and the glow itself is seen from the other end of the map.
const REACH := 11.0
const HANDS := 4           # the layer our own arms are drawn on
var light := OmniLight3D.new()
var halo: MeshInstance3D
var tree := false
var time := randf() * 9

func _init(is_tree: bool, others: bool) -> void:
	tree = is_tree
	var col := Color(0.45, 1.0, 0.72) if tree else Color(1.0, 0.62, 0.28)
	var stick := Body.rod(0.035, 0.025, 0.62)
	_part(stick, Vector3(0, 0.1, 0), Color(0.23, 0.16, 0.1))
	if tree:
		for i in 6:
			var a := i * 2.2
			var at := Vector3(cos(a) * 0.05, 0.24 + i * 0.045, sin(a) * 0.05)
			_part(Body.rod(0.012, 0.016, 0.09), at + Vector3(cos(a) * 0.03, 0.02, sin(a) * 0.03), Color(0.75, 0.9, 0.8))
			_part(Body.ball(0.055 + 0.012 * (i % 3), 0.62), at + Vector3(cos(a) * 0.045, 0.07, sin(a) * 0.045), col, 1.5)
	else:
		_part(Body.rod(0.065, 0.045, 0.16), Vector3(0, 0.4, 0), Color(0.12, 0.08, 0.06))
		_part(Body.ball(0.05, 1.5), Vector3(0, 0.5, 0), Color(1, 0.8, 0.4), 2.2)
		var p := CPUParticles3D.new()
		p.amount = 16
		p.lifetime = 0.55
		p.position.y = 0.45
		var q := QuadMesh.new()
		q.material = Fx.card("soft", true).duplicate()
		(q.material as StandardMaterial3D).proximity_fade_enabled = false
		(q.material as StandardMaterial3D).disable_fog = true
		p.mesh = q
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.035
		p.direction = Vector3.UP
		p.spread = 12
		p.gravity = Vector3(0, 1.2, 0)
		p.initial_velocity_min = 0.35
		p.initial_velocity_max = 0.8
		p.scale_amount_min = 0.13
		p.scale_amount_max = 0.24
		var thin := Curve.new()
		thin.add_point(Vector2(0, 0.7)); thin.add_point(Vector2(0.25, 1)); thin.add_point(Vector2(1, 0.05))
		p.scale_amount_curve = thin
		var g := Gradient.new()
		g.offsets = [0.0, 0.35, 1.0]
		g.colors = [Color(1, 0.85, 0.45, 0.9), Color(1, 0.42, 0.1, 0.7), Color(0.6, 0.08, 0.02, 0)]
		p.color_ramp = g
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.layers = 2
		add_child(p)
	if others:                 # what is seen from far away
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 1.5
		var m: StandardMaterial3D = Fx.card("glow", true).duplicate()
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.disable_fog = true
		m.vertex_color_use_as_albedo = false
		m.albedo_color = Color(col, 0.55)
		halo = MeshInstance3D.new()
		halo.mesh = quad
		halo.material_override = m
		halo.position.y = 0.45
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(halo)
		light.shadow_blur = 1.5
		light.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID      # two pictures instead of six
		Gfx.mark(light, "torch")
	light.light_color = col
	light.omni_range = REACH
	light.omni_attenuation = 0.9
	light.position.y = 0.6
	add_child(light)
	if not others:             # our own hands are so close that they get a weaker light of their own
		light.light_cull_mask = ~HANDS
		var near := OmniLight3D.new()
		near.light_color = col
		near.light_energy = 0.55
		near.omni_range = 3.0
		near.light_cull_mask = HANDS
		near.position = Vector3(0.3, 0.7, 0.2)
		add_child(near)

func _part(mesh: Mesh, at: Vector3, col: Color, shine := 0.0) -> void:
	var m := Body.part(self, mesh, at, col)
	m.layers = 2
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if shine > 0:
		var mat: StandardMaterial3D = m.material_override
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = shine
		mat.disable_fog = true

## Fire flickers, mushrooms breathe.
func burn(dt: float, on: bool) -> void:
	visible = on
	time += dt
	var k := 1.0 + 0.06 * sin(time * 1.6) if tree else 1.0 + 0.07 * sin(time * 11) + 0.06 * sin(time * 17.3) + 0.04 * sin(time * 29)
	light.light_energy = 2.4 * k
	if halo: halo.scale = Vector3.ONE * k
