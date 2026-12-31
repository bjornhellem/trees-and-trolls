extends Node
## Pictures of the special abilities, in shots/.
func ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _ready() -> void:
	Cfg.shake = 0.0
	# [name, who, their button, ticks until the picture, whether we look through their eyes]
	var list := [["punch", 0, Fighter.ATTACK, 17, true, 2.4], ["roll", 0, Fighter.A1, 42, false, 8.0], ["grab", 0, Fighter.A2, 45, true, 2.6], ["roar", 0, Fighter.A3, 34, false, 6.0], ["giant", 0, Fighter.ULT, 45, false, 8.0], ["slam", 0, Fighter.JUMP, 0, false, 3.5],
		["shard", 1, Fighter.ATTACK, 12, false, 9.0], ["decoy", 1, Fighter.A1, 12, false, 8.0], ["whirlwind", 1, Fighter.A2, 45, true, 8.0], ["sapbomb", 1, Fighter.A3, 45, true, 5.0], ["sapburst", 1, Fighter.A3, 172, true, 5.0], ["flying", 1, Fighter.ULT, 34, false, 8.0],
		["skip", 2, Fighter.A1, 19, false, 9.0], ["hook", 2, Fighter.A2, 12, false, 12.0], ["mushroom", 2, Fighter.A3, 40, true, 8.0], ["wolves", 2, Fighter.ULT, 55, true, 12.0], ["wolves2", 2, Fighter.ULT, 62, false, 12.0], ["punch2", 0, Fighter.ATTACK, 14, true, 5.0], ["punch3", 3, Fighter.ATTACK, 17, false, 3.0], ["punch4", 5, Fighter.ATTACK, 10, true, 5.0], ["rush", 3, Fighter.ATTACK, 4, true, 9.0], ["claw", 5, Fighter.ATTACK, 11, false, 5.0], ["cone", 2, Fighter.ATTACK, 17, false, 9.0], ["finisher", 4, Fighter.ATTACK, 22, false, 5.0], ["fault", 3, Fighter.A1, 48, true, 8.0],
		["toll", 3, Fighter.A2, 40, true, 4.0], ["mirror", 3, Fighter.A3, 30, false, 6.0], ["dig", 3, Fighter.ULT, 60, false, 9.0], ["burst", 3, Fighter.ULT, 210, false, 5.0], ["heal", 4, Fighter.A1, 70, false, 7.0], ["reel", 4, Fighter.A2, 24, false, 8.0],
		["sapling", 4, Fighter.A3, 60, true, 8.0], ["cage", 4, Fighter.ULT, 80, true, 5.0], ["trap", 5, Fighter.A1, 40, true, 3.6], ["rootwall", 5, Fighter.A2, 45, true, 9.0], ["thorn", 5, Fighter.A3, 19, false, 9.0], ["tangle", 5, Fighter.ULT, 60, true, 5.0],
		["breath", 6, Fighter.A1, 50, false, 5.0], ["breath2", 6, Fighter.A1, 45, true, 5.0], ["frozen", 6, Fighter.A1, 95, true, 4.5], ["slide", 6, Fighter.A2, 70, false, 14.0], ["icicle", 6, Fighter.A3, 52, false, 6.0], ["icicle2", 6, Fighter.A3, 64, true, 7.0], ["avalanche", 6, Fighter.ULT, 62, false, 12.0], ["avalanche2", 6, Fighter.ULT, 75, true, 12.0], ["punch5", 6, Fighter.ATTACK, 14, true, 5.0],
		["berry", 7, Fighter.ATTACK, 17, false, 9.0], ["flock", 7, Fighter.A1, 40, false, 9.0], ["bunches", 7, Fighter.A2, 40, true, 9.0], ["ward", 7, Fighter.A3, 45, false, 8.0], ["ward2", 7, Fighter.A3, 45, true, 7.0], ["thunder", 7, Fighter.ULT, 72, true, 8.0], ["thunder2", 7, Fighter.ULT, 109, false, 8.0]]
	for n in list.size():
		var c: Array = list[n]
		if OS.get_environment("PART") not in ["", str(n % 3)] or OS.get_environment("ONLY") not in ["", c[0]]: continue
		var w := World.new()
		w.map = 1
		add_child(w)
		var v := View.new(w)
		add_child(v)
		var P = load("res://tests/suite.gd").Puppet
		var who := w.add_fighter(1 if c[4] else 0, Cfg.fighters[c[1]].name, c[1])
		var foe := w.add_fighter(0, "Rival", 1 if c[1] != 1 else 3)
		if not c[4]: w.add_fighter(1, "You", 5)
		for f in w.fighters.values():
			if f.peer == 0: f.brain = P.new()
			f.team = 10 + f.slot
		var gap: float = c[5]
		who.spawn(Vector3(3, 0.05, 16), 0)
		foe.spawn(Vector3(3, 0.05, 16 - gap), PI)
		foe.brain.yaw = PI
		who.ult = 100
		if c[0] == "wolves2": w.me.team = who.team
		w.set_phase(World.FIGHT, 90, "")
		if c[4]:
			v.pad.yaw = 0.0
			v.pad.pitch = 0.0
			await ticks(3)
			if c[0] == "rush": v.act(who.slot, 7, 0)      # the look of it only
			else: v.pad.tap(c[2])
			if c[0] == "grab": v.pad.pitch = 0.5
		else:
			w.me.spawn(Vector3(-3.5, 0.05, 18), 0)
			v.pad.yaw = -0.85
			await ticks(3)
			who.brain.bits = c[2]
			await ticks(3)
			who.brain.bits = Fighter.JUMP if c[0] == "flying" else (Fighter.FWD if c[0] == "slide" else 0)
			if c[0] == "slam":
				await ticks(38)
				who.brain.bits = Fighter.ATTACK
				for q in 60:
					await ticks(1)
					if who.grounded: break
				await ticks(5)
			if c[0] == "mirror": foe.brain.bits = Fighter.ATTACK
		if c[0] == "sapburst":
			await ticks(30)
			for q in 4:
				v.pad.tap(Fighter.ATTACK)
				await ticks(20)
			await ticks(c[3] - 110)
		else: await ticks(c[3])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://shots/power_%s.png" % c[0])
		v.free(); w.free()
	get_tree().quit()
