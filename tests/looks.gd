extends Node
## Two pictures of every map, as a player sees it, in shots/look*. MAPS="1 3" picks some.
const FROM := {1: [[Vector3(0, 0.1, 19), 0.0, 0.0], [Vector3(-16, 0.1, 6), -1.2, 0.02]], 2: [[Vector3(9, 0.1, 11), 0.65, 0.02], [Vector3(-11, 2.3, 0), -2.1, 0.0]],
	3: [[Vector3(6, 0.1, 13), 1.0, 0.05], [Vector3(-10, 0.1, -10), -2.3, -0.05]], 4: [[Vector3(0, 0.1, 15.5), 0.0, 0.0], [Vector3(-1, 0.1, 4), -2.4, 0.02]], 5: [[Vector3(0, 0.1, 20), 0.0, 0.0], [Vector3(-14, 3.1, -4), -1.57, 0.0]]}
func _ready() -> void:
	Cfg.shake = 0.0
	Cfg.fighter = 5 if OS.has_environment("EXTRA") else 1
	for m in OS.get_environment("MAPS").split_floats(" "):
		var w := World.new()
		w.map = int(m)
		w.size = 4
		add_child(w)
		var v := View.new(w)
		add_child(v)
		var t := Time.get_ticks_msec()
		w.start()
		t = Time.get_ticks_msec()
		w.load_map(int(m))
		print("built map %d in %d ms" % [m, Time.get_ticks_msec() - t])
		w.sampler = func(): return [0, v.pad.yaw, v.pad.pitch]
		for k in 2:
			await get_tree().create_timer(0.8 if k == 0 else 0.3).timeout
			w.me.global_position = FROM[int(m)][k][0]
			w.me.velocity = Vector3.ZERO
			v.pad.yaw = FROM[int(m)][k][1]
			v.pad.pitch = FROM[int(m)][k][2]
			v.hud.visible = false
			if OS.has_environment("EXTRA"):
				var fwd := Vector3(-sin(v.pad.yaw), 0, -cos(v.pad.yaw))
				if k == 0: w.emit("timber", [w.me.global_position + fwd * 9, v.pad.yaw + 1.2])
				w.fire(w.me, 2, 0)
				await get_tree().create_timer(1.1).timeout
			await get_tree().create_timer(0.5).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://shots/look%d%s.png" % [m, "ab"[k]])
		v.free(); w.free()
	get_tree().quit()
