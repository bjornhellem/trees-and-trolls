extends Node
## Pictures of every map and every fighter, in shots/.
func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % n)

func ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _ready() -> void:
	Cfg.shake = 0.0
	for m in range(1, 5):
		var w := World.new()
		w.map = m
		w.size = 4
		add_child(w)
		var v := View.new(w)
		add_child(v)
		w.start()
		w.sampler = func(): return [0, v.pad.yaw, 0.0]
		if m == 1: w.emit("timber", [w.me.global_position + Vector3(0, 0, -7).rotated(Vector3.UP, w.me.yaw), w.me.yaw + 1.2])
		await ticks(85)
		await snap("map%d" % m)
		v.free(); w.free()
	for side in ["troll", "tree"]:
		var w := World.new()
		w.map = 0
		add_child(w)
		var v := View.new(w)
		add_child(v)
		var me := w.add_fighter(1, "You", 0)
		var kinds := range(6).filter(func(k): return Cfg.fighters[k].side == side)
		var i := 0
		for k in kinds:
			var f := w.add_fighter(0, Cfg.fighters[k].name, k)
			f.brain = load("res://tests/suite.gd").Puppet.new()
			f.brain.yaw = PI - 0.3
			f.spawn(Vector3((i - 1) * 2.7, 0.1, 17.6), PI)
			i += 1
		me.spawn(Vector3(0, 0.1, 23), 0)
		v.pad.yaw = 0.0
		w.set_phase(World.FIGHT, 90, "")
		await ticks(25)
		v.hands.visible = false
		await snap("all_" + side)
		if side == "tree":        # zones, traps and walls
			for f in w.fighters.values():
				if f != me: f.team = me.team
			var pine: Fighter = w.fighters[3]
			w.fire(pine, 5, 0)
			w.fire(pine, 2, 0)
			pine.yaw = PI
			w.fire(pine, 3, 0)
			me.global_position.x = 8
			v.pad.yaw = 0.7
			await ticks(20)
			await snap("roots")
		v.free(); w.free()
	get_tree().quit()
