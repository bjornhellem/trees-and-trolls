extends Node
## Step 2: input buffering, controller input, camera shake, sounds, then a full bot match with the view attached.
var bad := 0
func ok(what: String, good: bool) -> void:
	print(("ok    " if good else "FAIL  ") + what)
	if not good: bad += 1

func button(b: int, down := true) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = down
	return e

func axis(a: int, x: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = x
	return e

func until(n: int) -> void:
	for i in n: await get_tree().process_frame

func training(old: World, old_view: View) -> void:
	old_view.free()
	old.free()
	Cfg.sway = 1.0
	Cfg.shake = 0.0
	Cfg.fighter = 0
	var w := World.new()
	w.training = true
	add_child(w)
	var v := View.new(w)
	add_child(v)
	w.start()
	var bits := [0]
	w.sampler = func(): return [bits[0], v.pad.yaw, 0.0]
	await until(5)
	for k in Cfg.fighters.size():          # everyone: setting off, then landing
		var top := float(w.me.def.speed)
		w.me.global_position = Vector3(8, 0.05, 15)
		w.me.prev_pos = w.me.global_position
		await until(20)
		bits[0] = Fighter.FWD
		await until(5)
		var soon := w.me.velocity.length()
		var pull := v.push.length()
		await until(35)
		ok("%s builds up speed (%.1f, then %.1f of %.1f)" % [w.me.def.name, soon, w.me.velocity.length(), top], soon < top * 0.65 and w.me.velocity.length() > top * 0.95 and pull > 0.3)
		bits[0] = 0
		await until(40)
		bits[0] = Fighter.JUMP
		await until(2)
		bits[0] = 0
		var low := 0.0
		var high := 0.0
		for i in 130:
			await get_tree().process_frame
			low = maxf(low, v.dip)
			if low > 0.1: high = minf(high, v.dip)
		ok("landing gives way and springs back (%.2f m down, %.2f m over)" % [low, -high], low > 0.12 and high < -0.01 and absf(v.dip) < 0.02)
		var tilt := 0.0
		for i in 120:        # side to side, changing direction twice a second
			bits[0] = Fighter.LEFT if i / 30 % 2 == 0 else Fighter.RIGHT
			await get_tree().process_frame
			tilt = maxf(tilt, rad_to_deg(absf(v.cam.rotation.z)))
		bits[0] = 0
		ok("walking side to side barely tilts the view (%.1f degrees)" % tilt, tilt < 1.2)
		w.hurt(w.dummy, w.me, 1, Vector3.ZERO, {})
		for b in [Fighter.A1, Fighter.A2, Fighter.ATTACK, Fighter.A3, Fighter.ULT, Fighter.ATTACK]:     # everything once, with all its effects
			bits[0] = b
			await until(50)
		w.reset_training()
		bits[0] = Fighter.JUMP
		await until(12)
		bits[0] = Fighter.ATTACK
		v.pad.pitch = -1.2
		await until(60)
		bits[0] = 0
		v.train(1)
		await until(5)
	ok("the training ground has a dummy", w.dummy.alive and w.me.kind == 0)
	for k in Cfg.fighters.size():
		var twin := Fighter.new()
		twin.setup(k)
		var b := Body.new()
		add_child(b)
		b.build(twin)
		var arm_mesh: Mesh = load("res://models/%s_arm.res" % twin.def.id)
		var tall: float = b.bones.get_child(0).mesh.get_aabb().size.y
		twin.alive = true
		twin.act = 1
		for i in 20: b.limbs(0.016, 0.0, Vector3.ZERO)
		var ready: Quaternion = b.bones.get_bone_pose_rotation(Body.ARML)
		twin.act = 0
		b.release(1, 0)
		for i in 6: b.limbs(0.016, 0.0, Vector3.ZERO)
		ok("%s has a jointed model, arms, and swings them (%.1f m)" % [twin.def.name, tall], b.bones.get_bone_count() == 13 and arm_mesh != null and absf(tall - float(twin.def.height)) < 0.6 and ready.angle_to(b.bones.get_bone_pose_rotation(Body.ARML)) > 0.5)
		b.free()
		twin.free()
	var whole := 0
	for m in Fx.made:
		if str(m).begins_with("mesh ") and Fx.made[m] != null and (Fx.made[m] as Mesh).get_aabb().size.length() > 0.1: whole += 1
	ok("all 19 sculpted things are there", whole == 19)
	var quiet := v.fx.get_child_count()
	for i in 60: v.fx.stain(w.me.global_position, "splat", Color.RED, 1.0, 0.2)
	ok("old stains make room for new ones", v.fx.stains.size() <= Fx.STAINS)
	v.fx.ultimate(w.dummy, Fx.GOLD)
	v.fx.quake(w.me.global_position, 4)
	v.fx.roar(w.me.eye(), Vector3.FORWARD, 9)
	v.fx.pay(w.dummy, w.me, 3)
	v.fx.moon(w.me.global_position, 0)
	for i in 3: v.swipe(w.me, i, 3); v.swipe(w.dummy, i, 3)
	w.dummy.root = 0.3; w.dummy.toll_t = 0.3; w.dummy.fear = 0.3; w.dummy.armor_t = 0.3; w.dummy.heal_t = 0.3
	await until(4)
	ok("you can see what is wrong with a fighter", v.fx.auras.size() >= 5)
	await get_tree().create_timer(9.0, true, true).timeout
	ok("effects clean up after themselves (%d left)" % (v.fx.get_child_count() - quiet), v.fx.get_child_count() <= quiet + 2)
	v.tally.at = -9.0
	w.hurt(w.dummy, w.me, 30, Vector3.ZERO, {})
	ok("damage is counted", v.tally.total == 30 and v.tally.hits == 1)
	await until(140)
	ok("the dummy heals", w.dummy.hp == float(w.dummy.def.hp))
	w.hurt(w.dummy, w.me, 999, Vector3.ZERO, {})
	await until(110)
	ok("a felled dummy comes back, with no rounds", w.dummy.alive and w.phase == World.FIGHT and w.wins.is_empty())
	bits[0] = Fighter.A3
	await until(100)
	ok("cooldowns are off", w.me.cds[2] <= 0 and w.me.acts > 1)
	bits[0] = 0
	v.train(4)
	bits[0] = Fighter.A3
	await until(60)
	ok("and can be turned on", w.me.cds[2] > 5)
	bits[0] = 0
	v.train(2)
	ok("the dummy can change fighter", w.dummy.kind == 2)
	for d in Dummy.DOES.size():
		var hp := w.me.hp
		w.reset_training()
		await until(240)
		if w.dummy.brain.does == 1: ok("the dummy blocks", w.dummy.blocking)
		if w.dummy.brain.does == 2: ok("the dummy attacks", w.me.hp < float(w.me.def.hp))
		v.train(3)

func _ready() -> void:
	seed(3)
	var c := Controls.new()
	var f := Fighter.new()
	f.setup(1)
	f.grounded = true
	c.event(button(JOY_BUTTON_X))
	ok("controller X uses the first ability", c.command(f, 0.016)[0] & Fighter.A1 and Cfg.pad)
	ok("an early press is remembered", c.command(f, 0.016)[0] & Fighter.A1)
	f.act = 2
	c.command(f, 0.016)
	f.act = 0
	ok("and forgotten once used", c.command(f, 0.016)[0] == 0)
	c.event(button(JOY_BUTTON_A))
	var jumps := 0
	for i in 10: jumps += 1 if c.command(f, 0.016)[0] & Fighter.JUMP else 0
	ok("one press is one jump", jumps == 1)
	f.dodge_cd = 0.1
	c.event(button(JOY_BUTTON_B))
	var early: int = c.command(f, 0.016)[0] & Fighter.DODGE
	f.dodge_cd = 0.0
	ok("a dodge pressed early waits for its cooldown", early == 0 and c.command(f, 0.016)[0] & Fighter.DODGE)
	c.event(axis(JOY_AXIS_LEFT_Y, -1)); c.event(axis(JOY_AXIS_TRIGGER_LEFT, 1))
	ok("stick walks and left trigger blocks", c.command(f, 0.016)[0] == Fighter.FWD | Fighter.BLOCK)
	c.event(axis(JOY_AXIS_RIGHT_X, 1))
	c.turn(0.1, false)
	ok("right stick turns right", c.yaw < -0.2)
	c.clear()
	c.event(axis(JOY_AXIS_RIGHT_X, 0.1))
	var y := c.yaw
	c.turn(0.1, false)
	ok("stick drift is ignored", c.yaw == y)
	Cfg.pad = false
	f.free()

	var w := World.new()
	w.size = 4
	add_child(w)
	var v := View.new(w)
	add_child(v)
	w.start()
	var mover := Bot.new(w.me)          # a bot plays our fighter, seen through our eyes
	w.sampler = func():
		if w.me == null: return [0, 0.0, 0.0]
		mover.f = w.me
		var r := mover.command(w, World.DT)
		v.pad.yaw = r[1]; v.pad.pitch = r[2]
		return r
	Cfg.shake = 0.0
	Cfg.sway = 0.0
	var tilted := false
	var most := 0.0
	var paused := false
	var kinds := {}
	w.happened.connect(func(t, _a): kinds[t] = true)
	for i in 60 * 60:
		await get_tree().process_frame
		if i % 1800 == 1799:              # try the other fighter too
			w.me.next_kind = (w.me.kind + 1) % Cfg.fighters.size()
			w.new_round()
		if i == 1800: Cfg.shake = 0.6
		for f2 in w.fighters.values():
			if w.phase == World.FIGHT and f2.ult < 100 and i % 300 == 0: f2.ult = 100
		most = maxf(most, v.shake)
		paused = paused or v.hold > 0
		if i < 1800 and w.me and w.me.alive and v.watch == null and v.hands.visible and absf(v.cam.rotation.z) > 0.0001: tilted = true
	ok("shake set to off keeps the camera still", not tilted)
	ok("hits shake the camera when it is on (peak %.2f)" % most, most > 0.3)
	ok("our blows pause when they land", paused)
	ok("the match had every kind of moment %s" % [kinds.keys()], kinds.has_all(["act", "hit", "shot", "pop", "dead", "thing", "phase"]))
	ok("every sound exists (%d in the bank)" % Sfx.bank.size(), Sfx.missing.is_empty() and Sfx.bank.size() == 60)
	await training(w, v)
	print("%d failed" % bad)
	get_tree().quit(1 if bad else 0)
