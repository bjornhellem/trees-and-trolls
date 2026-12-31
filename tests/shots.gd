extends Node
## Saves pictures of the menu and of play to shots/. Opens a window for a few seconds.
func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % n)

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func scene(kind: int, foe: int) -> Array:
	var w := World.new()
	w.size = 2
	add_child(w)
	var v := View.new(w)
	add_child(v)
	v.set_process_unhandled_input(false)
	var a := w.add_fighter(1, "You", kind)
	var b := w.add_fighter(0, "Rival", foe)
	w.new_round()
	b.setup(foe)
	b.brain = load("res://tests/suite.gd").Puppet.new()
	a.spawn(Vector3(0, 0.1, 22), 0)
	b.spawn(Vector3(0.4, 0.1, 18.9), PI)
	b.brain.yaw = PI
	v.pad.yaw = 0.0
	w.set_phase(World.FIGHT, 90, "")
	await wait(0.3)
	return [w, v, a, b]

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	DirAccess.make_dir_absolute("res://shots")
	var m: Node = load("res://main.tscn").instantiate()
	add_child(m)
	await wait(0.5)
	await snap("menu")
	m.free()
	m = load("res://main.tscn").instantiate()
	add_child(m)
	m.options()
	await wait(0.3)
	await snap("settings")
	m.free()
	Cfg.fighter = 0
	m = load("res://main.tscn").instantiate()
	add_child(m)
	m.begin(0, 2, true, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await wait(0.5)
	m.world.hurt(m.world.dummy, m.world.me, 22, Vector3.ZERO, {})
	await wait(0.2)
	await snap("training")
	m.world.me.global_position = Vector3(-14, 3.1, -4)
	m.view.pad.yaw = -PI / 2
	await wait(0.2)
	await snap("training_blocks")
	m.view.pad.yaw = 0.0
	m.pause()
	await wait(0.2)
	await snap("training_menu")
	get_tree().paused = false
	m.free()
	# [name, our fighter, rival, our button, combo step, seconds until the picture]
	for c in [["troll_punch", 0, 1, Fighter.ATTACK, 0, 0.26], ["troll_slam_ready", 0, 1, Fighter.ATTACK, 2, 0.17], ["troll_slam", 0, 1, Fighter.ATTACK, 2, 0.27],
			["troll_boulder", 0, 1, Fighter.A1, 0, 0.35], ["troll_roar", 0, 1, Fighter.A3, 0, 0.45],
			["birch_shards", 1, 0, Fighter.ATTACK, 2, 0.16], ["birch_whip", 1, 0, Fighter.A1, 0, 0.26], ["birch_hurt", 1, 0, 0, 0, 0.3]]:
		var s: Array = await scene(c[1], c[2])
		s[2].combo = c[4]
		s[2].combo_t = 0.9
		if c[3]: s[1].pad.tap(c[3])
		else: s[3].brain.bits = Fighter.ATTACK | Fighter.FWD
		await wait(c[5])
		await snap(c[0])
		s[0].free(); s[1].free()
	get_tree().quit()
