extends Node
## The night forest: what you see with and without a torch, and rivals with and without one, in shots/night*.
func _ready() -> void:
	Cfg.shake = 0.0
	Cfg.fighter = int(Cfg.args.get("fighter", 2))
	var w := World.new()
	w.map = 6
	w.size = 4
	add_child(w)
	var v := View.new(w)
	add_child(v)
	w.start()
	w.set_phase(World.FIGHT, 90, "")
	var others: Array = w.fighters.values().filter(func(f): return f != w.me)
	for i in 3:
		others[i].next_kind = [0, 4, 1][i]
	w.new_round()
	w.set_phase(World.FIGHT, 90, "")
	for f in others: f.brain = load("res://tests/suite.gd").Puppet.new()
	w.sampler = func(): return [0, v.pad.yaw, v.pad.pitch]
	# [our torch, theirs, how far they stand]
	var n := 0
	for s in [[true, true, 7.0], [false, false, 7.0], [false, true, 16.0], [true, false, 9.0], [false, false, 14.0], [false, false, 3.5]]:
		for i in 3:
			others[i].global_position = Vector3((i - 1) * 2.6, 0.1, 17 - s[2])
			others[i].velocity = Vector3.ZERO
			others[i].torch = s[1]
			others[i].brain.yaw = PI
		w.me.global_position = Vector3(0, 0.1, 17)
		w.me.torch = s[0]
		v.pad.yaw = 0.0
		await get_tree().create_timer(0.7).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://shots/night%d.png" % n)
		n += 1
	get_tree().quit()
