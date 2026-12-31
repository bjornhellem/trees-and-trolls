extends Node
## Close pictures of every fighter: front, back, punching, running, and their own arms. In shots/.
func ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % n)

func _ready() -> void:
	Cfg.shake = 0.0
	var P = load("res://tests/suite.gd").Puppet
	for k in Cfg.fighters.size():
		if OS.get_environment("PART") not in ["", str(k % 2)] or OS.get_environment("ONLY") not in ["", Cfg.fighters[k].id]: continue      # two halves at once
		var id: String = Cfg.fighters[k].id
		var w := World.new()
		w.map = 1
		add_child(w)
		var v := View.new(w)
		add_child(v)
		w.add_fighter(1, "You", k)
		var others := []
		for i in 4:
			var f := w.add_fighter(0, "", k)
			f.brain = P.new()
			f.team = 5
			others.append(f)
		w.me.team = 9
		var gap := 2.6 if k in [0, 3, 4, 6] else 2.0
		for i in 4:
			others[i].spawn(Vector3(3 + (i - 1.5) * gap, 0.05, 14), 0)
			others[i].brain.yaw = [PI, 0.5, PI - 0.7, PI - 1.2][i]
		others[3].brain.bits = Fighter.BLOCK
		w.me.spawn(Vector3(3, 0.05, 28), 0)
		w.set_phase(World.FIGHT, 90, "")
		v.pad.yaw = 0.0
		v.pad.pitch = -0.12
		await ticks(30)
		others[2].brain.bits = Fighter.ATTACK
		var melee: bool = others[2].def.attack.kind == "melee"
		await ticks(int(float(others[2].def.attack.get("wind", 0.2)) * 60) + (5 if melee else 6))
		v.hands.visible = false
		v.hud.visible = false
		var lens := Camera3D.new()
		add_child(lens)
		lens.fov = 41
		lens.position = Vector3(3, 1.7, 14 + gap * 2.95)
		lens.look_at(Vector3(3, float(others[0].def.height) * 0.53, 14))
		lens.current = true
		for b in v.bodies.values(): b.tag.scale = Vector3.ONE * 0.001
		await snap("model_" + id)
		v.hud.visible = true
		lens.free()
		v.cam.current = true
		w.me.spawn(Vector3(3, 0.05, 6), 0)
		v.pad.pitch = 0.0
		others[2].brain.bits = 0
		v.hands.visible = true
		await ticks(20)
		await snap("arms_" + id)
		v.free(); w.free()
	get_tree().quit()
