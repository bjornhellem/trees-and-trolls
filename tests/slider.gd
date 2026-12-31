extends Node
## Moves the graphics slider back and forth during a game, and takes a picture of each level.
func _ready() -> void:
	var w := World.new()
	w.map = int(OS.get_environment("MAP")) if OS.has_environment("MAP") else 1
	w.size = 4
	add_child(w)
	add_child(View.new(w))
	w.start()
	w.set_phase(World.FIGHT, 90, "")
	for f in w.fighters.values(): f.brain = load("res://tests/suite.gd").Puppet.new()
	w.me.global_position = Vector3(0, 0.1, 12)
	for f in w.fighters.values():
		if f != w.me: f.global_position = Vector3(f.slot * 2.0 - 4, 0.1, 4); f.torch = f.slot == 2
	w.me.torch = false
	for level in [4, 0, 1, 2, 3, 4, 0, 3]:
		Gfx.use(level, get_tree())
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_jpg("res://shots/level%d.jpg" % level, 0.92)
	Cfg.fps_max = 40
	Gfx.pace()
	await get_tree().create_timer(2.2).timeout
	print("limit 40 gives %d" % Engine.get_frames_per_second())
	Cfg.fps_max = 60
	Gfx.pace()
	Gfx.use(1, get_tree())
	await get_tree().create_timer(2.2).timeout
	print("limit 60 gives %d" % Engine.get_frames_per_second())
	get_tree().quit()
