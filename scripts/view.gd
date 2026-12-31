class_name View
extends Node3D
## What one player sees: camera, own arms, other bodies, projectiles, blood and sap, and the HUD.
const SKINS := {"boulder": Color(0.45, 0.44, 0.42), "shard": Color(0.9, 0.88, 0.8), "sap": Color(0.95, 0.65, 0.12),
	"stone": Color(0.52, 0.51, 0.48), "moss": Color(0.35, 0.5, 0.2), "thorn": Color(0.4, 0.27, 0.16),
	"skip": Color(0.62, 0.66, 0.7), "needle": Color(0.2, 0.42, 0.22), "berry": Color(0.9, 0.3, 0.08), "bird": Color(0.72, 0.58, 0.48)}
const SWING := {"mountain_troll": Color(1, 0.92, 0.75), "bridge_troll": Color(0.75, 0.9, 1), "old_spruce": Color(0.75, 0.95, 0.6), "twisted_pine": Color(1, 0.75, 0.45), "birch": Color(1, 0.95, 0.8), "frost_troll": Color(0.7, 0.93, 1), "rowan": Color(1, 0.62, 0.35)}
const FRIEND := Color(0.6, 0.9, 1)
const FOE := Color(1, 0.75, 0.6)
var w: World
var cam := Camera3D.new()
var hands := Node3D.new()
var bodies := {}
var rocks := {}
var marks := {}          # what lies on the ground
var hud: Hud
var pad := Controls.new()
var locked := true       # false while a menu is open
var hands_kind := -1
var swing := 0.0
var did := 1
var did_i := 0
var rock: MeshInstance3D    # what our hands hold while getting ready
var rock_is := ""
var fx: Fx
var hold := 0.0            # hit pause for our own arms
var shake := 0.0
var kick := Vector3.ZERO   # short camera tilts
var dip := 0.0             # how far the legs have given way, a spring
var dip_v := 0.0
var drift := Vector3.ZERO
var push := Vector3.ZERO   # the pull we feel when speeding up, stopping or turning
var tally := {last=0.0, total=0.0, hits=0, first=0.0, at=-9.0}   # training numbers
var sway := Vector2.ZERO
var look_was := Vector2.ZERO
var ready_was := [true, true, true, false]
var warned := 0.0
var wet_was := false
var height := 0.0
var beep := 9
var watch: Fighter = null
var torch: Torch = null    # in our own left hand

func _init(world: World) -> void:
	w = world

func _ready() -> void:
	fx = Fx.new()
	fx.w = w
	add_child(fx)
	add_child(cam)
	cam.fov = 85
	cam.near = 0.03
	cam.current = true
	cam.add_child(hands)
	fx.warm(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.v = self
	hud.w = w
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)
	fade_in(layer)
	w.sampler = sample
	w.happened.connect(on_event)

## Covers the first frames, before the sky and the effects are ready.
func fade_in(layer: CanvasLayer) -> void:
	var dark := ColorRect.new()
	dark.color = Color(0.09, 0.14, 0.12)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(dark)
	for i in 3: await get_tree().process_frame
	if not is_instance_valid(dark): return
	var t := dark.create_tween()
	t.tween_property(dark, "color:a", 0.0, 0.35)
	t.tween_callback(dark.queue_free)

func _unhandled_input(e: InputEvent) -> void:
	if locked:
		if w.training and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_5:
			train(e.physical_keycode - KEY_0)
		pad.event(e)

func set_locked(on: bool) -> void:
	locked = on
	hud.visible = on
	pad.clear()

func sample() -> Array:
	return pad.command(w.me, World.DT)

func _process(dt: float) -> void:
	var k := Engine.get_physics_interpolation_fraction()
	for s in bodies.keys():
		if not w.fighters.has(s) or bodies[s].f != w.fighters[s] or bodies[s].get_meta("kind") != w.fighters[s].kind:
			bodies[s].queue_free()
			bodies.erase(s)
	var me := w.me
	if locked:
		pad.turn(dt, on_target())
	for f in w.fighters.values():
		if not bodies.has(f.slot):
			var b := Body.new()
			add_child(b)
			b.build(f)
			b.set_meta("kind", f.kind)
			b.happened.connect(from_body.bind(f.slot))
			bodies[f.slot] = b
		bodies[f.slot].own = f == me
		bodies[f.slot].known = w.seen(me, f)
		bodies[f.slot].update(dt, f.prev_pos.lerp(f.global_position, k), FRIEND if me and f.team == me.team else FOE)
	for id in rocks:
		if w.shots.has(id):
			var way: Vector3 = w.shots[id].pos - w.shots[id].last
			rocks[id].global_position = w.shots[id].last.lerp(w.shots[id].pos, k)
			if way.length() > 0.01: aim(rocks[id], way)
			var m: Node3D = rocks[id].get_child(0)
			match str(w.shots[id].shape):
				"stone": m.rotate_object_local(Vector3.RIGHT, dt * 14)
				"berry": m.rotate_object_local(Vector3(0.6, 0.8, 0), dt * 9)
				"bird": Fx.flap(m, fx.life)
				"skip": m.rotate_object_local(Vector3.UP, dt * 22)
				"shard", "thorn": m.rotate_object_local(Vector3.BACK, dt * 9)
				"sap": m.scale = m.get_meta("size") * Vector3(1 + 0.12 * sin(fx.life * 21), 1 + 0.12 * cos(fx.life * 17), 1.1)
	hands.visible = me != null and me.alive and me.dig_t <= 0
	follow_things(dt)
	fx.follow(dt, bodies)
	if me and me.alive:
		watch = null
		height = lerpf(height, 0.45 if me.dig_t > 0 else float(me.def.eye) * me.bulk(), minf(1, 7 * dt)) if height > 0 else float(me.def.eye)
		cam.global_position = me.prev_pos.lerp(me.global_position, k) + w.slip + Vector3.UP * height
		cam.rotation = Vector3(pad.pitch, pad.yaw, 0)
		move_camera(dt, me)
		move_hands(dt, me)
		listen(dt, me)
	else:                # watch someone who is still fighting
		if watch == null or not is_instance_valid(watch) or not watch.alive:
			watch = null
			for f in w.fighters.values():
				if f.alive:
					watch = f
		if watch:
			var back := Basis.from_euler(Vector3(-0.35, pad.yaw, 0)) * Vector3(0, 0.5, 6.5)
			cam.global_position = cam.global_position.lerp(watch.global_position + Vector3.UP * 2.5 + back, minf(1, 8 * dt))
			cam.look_at(watch.middle())
	if w.phase == World.COUNTDOWN and ceili(w.clock) < beep and w.clock > 0:
		beep = ceili(w.clock)
		Sfx.play("count", null, -5)
	hud.queue_redraw()

func move_hands(dt: float, f: Fighter) -> void:
	if hands_kind != f.kind:
		hands_kind = f.kind
		for c in hands.get_children():
			c.free()
		rock = null
		torch = null
		for s in [-1, 1]:
			var a := Node3D.new()
			hands.add_child(a)
			var m := MeshInstance3D.new()
			m.mesh = load("res://models/%s_arm.res" % f.def.id)
			m.material_override = Body.skin(f.def.id, true)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.scale.x = s
			m.layers = Torch.HANDS
			a.add_child(m)
	if torch == null and Arena.dark(w.map):
		torch = Torch.new(f.def.side == "tree", false)
		torch.scale = Vector3.ONE * 0.62
		hands.get_child(0).add_child(torch)
	if torch: torch.burn(dt, f.shines())
	# what an ability throws or plants is seen in our hands first
	var item := ""
	if f.act > 1:
		var info := f.info(f.act)
		item = {"roll": "boulder", "hook": "claw", "toll": "coin", "armor": "plate", "shroom": "shroom", "sapling": "sapling", "trap": "root", "wall": "root", "berries": "bunch", "icicle": "ice", "shot": str(info.get("shape", ""))}.get(str(info.kind), "")
	if item != rock_is or rock == null:
		rock_is = item
		if rock: rock.free()
		rock = Fx.prop(item if item else "stone", hands, Vector3(0, 0.32, -0.75) if item == "boulder" else Vector3(0.3, -0.06, -0.68), {"boulder": 0.32, "coin": 0.35, "claw": 0.5, "plate": 0.35, "shroom": 0.13, "sapling": 0.17, "root": 0.17, "bunch": 0.22, "ice": 0.3, "berry": 0.09, "sap": 0.1, "skip": 0.09}.get(item, 0.045))
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if rock_is != "boulder": rock.rotation.y += dt * 5
	if hold > 0:             # the fist stays on the target for a moment when it lands
		hold -= dt
	else:
		swing = maxf(0, swing - dt * 3.8)
	var pace := Vector2(f.velocity.x, f.velocity.z).length() / float(f.def.speed) if f.grounded else 0.0
	var t := Time.get_ticks_msec() * 0.001
	var look := Vector2(pad.yaw, pad.pitch)
	var moved := Vector2(angle_difference(look_was.x, look.x), look.y - look_was.y)
	look_was = look
	sway = sway.lerp((moved * 1.2).limit_length(0.09), minf(1, 12 * dt))
	rock.visible = rock_is != ""
	for i in 2:
		var s := -1 if i == 0 else 1
		var goal := Vector3(0.36 * s, -0.33, -0.62)
		var turn := Vector3(0, -0.15 * s, 0)
		if swing > 0.12:
			var p := pose(f, did, did_i, s, true)
			goal = p[0]; turn = p[1]
		if f.act != 0:
			var p := pose(f, f.act, f.combo, s, false)
			goal = p[0]; turn = p[1]
		if s < 0 and torch and torch.visible and f.act == 0 and swing <= 0.12: goal = Vector3(-0.44, -0.24, -0.68)
		if f.blocking: goal = Vector3(0.14 * s, -0.13, -0.5); turn = Vector3(0.9, 0.35 * s, 0)
		if f.storm_t > 0: goal = Vector3(0.34 * s, -0.24 + randf() * 0.012, -0.72); turn = Vector3(0.5, -0.3 * s, 0)
		if f.skate_t > 0 and f.act == 0 and swing <= 0.12: goal = Vector3((0.5 + 0.05 * sin(t * 4) * s) * s, -0.36, -0.5 + 0.1 * sin(t * 4) * s); turn = Vector3(-0.2, -0.4 * s, 0)
		if f.carry > 0: goal = Vector3(0.24 * s, 0.24, -0.5); turn = Vector3(1.1, 0, 0)
		if f.fear > 0: goal = Vector3(0.12 * s + randf() * 0.02, 0.02 + randf() * 0.02, -0.5); turn = Vector3(1.0, 0.3 * s, 0)
		if f.stun > 0: goal += Vector3(0.12 * s, -0.12, 0.1)
		goal += Vector3(sway.x + cos(t * 5 + i * PI) * 0.012 * pace, sway.y * -1 + sin(t * 10 + i * PI) * 0.022 * pace + sin(t * 1.7 + i) * 0.006 - (dip * 0.45 + clampf(f.velocity.y, -9, 9) * 0.009) * Cfg.sway, 0)
		goal -= push * Vector3(0.005, 0, 0.022) * Cfg.sway
		var a: Node3D = hands.get_child(i)
		var rate := minf(1, (55 if swing > 0.6 else 15) * dt)
		a.position = a.position.lerp(goal, rate)
		a.rotation = a.rotation.lerp(turn, rate)

## Where our hands go to get ready (go = false) and to strike (go = true): [place, turn].
func pose(f: Fighter, a: int, i: int, s: int, go: bool) -> Array:
	var d := f.info(a)
	match str(d.kind):
		"melee":
			if i == 2: return [Vector3(0.15 * s, -0.36, -0.95), Vector3(0.12, 0.12 * s, 0)] if go else [Vector3(0.2 * s, 0.24, -0.5), Vector3(0.9, 0, 0)]
			if s == (-1 if i == 0 else 1): return [Vector3(-0.02 * s, -0.17, -1.05), Vector3(0, 0.35 * s, -0.6 * s)] if go else [Vector3(0.5 * s, -0.24, -0.3), Vector3(0.1, -0.5 * s, 0.4 * s)]
			return [Vector3(0.32 * s, -0.3, -0.5), Vector3(0.2, 0, 0)]
		"shot":
			if d.shape == "boulder": return [Vector3(0.2 * s, -0.2, -1.0), Vector3(-0.4, 0, 0)] if go else [Vector3(0.27 * s, 0.22, -0.62), Vector3(1.0, 0, 0)]
			if a == 1 and i < 2 and s != (-1 if i == 0 else 1): return [Vector3(0.36 * s, -0.33, -0.6), Vector3(0, -0.15 * s, 0)]
			if d.shape == "sap" and s < 0: return [Vector3(-0.36, -0.36, -0.6), Vector3.ZERO]
			return [Vector3(0.16 * s, -0.19, -0.95), Vector3.ZERO] if go else [Vector3(0.36 * s, -0.24, -0.42), Vector3(0.3, -0.2 * s, 0)]
		"roll": return [Vector3(0.2 * s, -0.4, -1.0), Vector3(-0.3, 0, 0)] if go else [Vector3(0.27 * s, 0.22, -0.62), Vector3(1.0, 0, 0)]
		"breath": return [Vector3(0.34 * s, -0.24, -0.72), Vector3(0.5, -0.3 * s, 0)]
		"flock", "thunder", "icicle": return [Vector3(0.3 * s, 0.2, -0.75), Vector3(1.0, -0.2 * s, 0)] if go else [Vector3(0.34 * s, -0.1, -0.6), Vector3(0.6, 0, 0)]
		"twister", "toll", "hook", "fault", "avalanche", "berries": return [Vector3(0.16 * s, -0.14, -1.0), Vector3(0, 0.1 * s, 0)] if go else [Vector3(0.5 * s, -0.2, -0.45), Vector3(0.3, -0.4 * s, 0)]
		"giant", "ward": return [Vector3(0.6 * s, 0.05, -0.7), Vector3(0.8, -0.4 * s, 0)]
		"grab", "reel": return [Vector3(0.2 * s, 0.2, -0.85), Vector3(0.9, 0, 0)] if go else [Vector3(0.32 * s, -0.25, -0.95), Vector3(0, 0.4 * s, 0)]
		"burst":
			if float(d.arc) > 100: return [Vector3(0.62 * s, -0.14, -0.75), Vector3(0.1, -0.2 * s, 0)] if go else [Vector3(-0.08 * s, -0.16, -0.55), Vector3(0, 0.9 * s, 0)]
			return [Vector3(0.55 * s, -0.05, -0.75), Vector3(0.7, -0.5 * s, 0)] if go else [Vector3(0.16 * s, -0.25, -0.5), Vector3(0.4, 0.4 * s, 0)]
		"dash", "leap", "skate": return [Vector3(0.45 * s, -0.42, -0.35), Vector3(-0.3, -0.4 * s, 0)]
		"rush": return [Vector3(0.12 * s, -0.2, -1.05), Vector3(0.1, 0.25 * s, 0)] if go else [Vector3(0.48 * s, -0.3, -0.35), Vector3(0.2, -0.4 * s, 0)]
	return [Vector3(0.17 * s, -0.36, -0.95), Vector3(0.12, 0.12 * s, 0)] if go else [Vector3(0.24 * s, 0.22, -0.6), Vector3(1.0, 0, 0)]

## Training: damage in a row, until two seconds pass without a hit.
func count(dmg: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - tally.at > 2.0:
		tally = {last=0.0, total=0.0, hits=0, first=now, at=now}
	tally.last = dmg
	tally.total += dmg
	tally.hits += 1
	tally.at = now

## Training keys, also in the menu: 1 fighter, 2 dummy, 3 what it does, 4 cooldowns, 5 start over.
func train(k: int) -> void:
	match k:
		1:
			Cfg.fighter = (Cfg.fighter + 1) % Cfg.fighters.size()
			w.me.next_kind = Cfg.fighter
			w.reset_training()
		2:
			w.dummy.next_kind = (w.dummy.next_kind + 1) % Cfg.fighters.size()
			w.reset_training()
		3: w.dummy.brain.does = (w.dummy.brain.does + 1) % Dummy.DOES.size()
		4: w.free_cast = not w.free_cast
		5: w.reset_training()
	Sfx.play("click")

# --- camera feel. Cfg.shake scales all of it, and 0 turns it off. -----------
func jolt(amount: float) -> void:
	shake = minf(1, shake + amount)

## A jolt that fades with distance.
func thud(at: Vector3, amount: float, reach: float) -> void:
	jolt(amount * clampf(1 - at.distance_to(cam.global_position) / reach, 0, 1))

func move_camera(dt: float, f: Fighter) -> void:
	shake = maxf(0, shake - dt * 1.9)
	kick = kick.lerp(Vector3.ZERO, minf(1, 9 * dt))
	var t := Time.get_ticks_msec() * 0.001
	var k := shake * shake * 0.035
	cam.rotation += (Vector3(sin(t * 47) + sin(t * 31), sin(t * 41) + sin(t * 29), sin(t * 37)) * k + kick) * Cfg.shake
	carry(dt, f)
	var rush := 9.0 if f.dash_t > 0 else (5.0 if f.dodge_t > 0 else 0.0)
	var ahead := clampf(-(Basis(Vector3.UP, pad.yaw).inverse() * f.velocity).z / float(f.def.speed), 0, 1.4)
	cam.fov = lerpf(cam.fov, 85 + rush * Cfg.shake + ahead * 6.0 * Cfg.sway, minf(1, (12.0 if rush > 0 else 5.0) * dt))

## The weight of the body: bobbing with the steps, leaning when changing speed, and legs that
## give way on landing and push back up. Cfg.sway scales it, and 0 turns it off.
func carry(dt: float, f: Fighter) -> void:
	var big := f.big()
	var local := Basis(Vector3.UP, pad.yaw)
	var flat := Vector3(f.velocity.x, 0, f.velocity.z)
	drift = drift.lerp(flat, minf(1, (4.5 if big else 6.5) * dt))
	push = push.lerp((local.inverse() * (flat - drift)).limit_length(8), minf(1, 14 * dt))
	var left := dt
	while left > 0:          # small steps keep the spring steady at low frame rates
		var h := minf(left, 0.008)
		left -= h
		dip_v += (-(150.0 if big else 230.0) * dip - (11.0 if big else 15.0) * dip_v) * h
		dip = clampf(dip + dip_v * h, -0.25, 0.75)
	var pace := minf(1, flat.length() / float(f.def.speed)) if f.grounded and f.dodge_t <= 0 else 0.0
	var step: float = bodies[f.slot].stride if bodies.has(f.slot) else 0.0
	var bob := Vector3(cos(step) * 0.014, absf(sin(step)) * 0.085 - 0.04, 0) * pace * (1.0 if big else 0.55)
	cam.position += (local * (bob - push * Vector3(0.007, 0, 0.028)) + Vector3.DOWN * dip) * Cfg.sway
	cam.rotation += Vector3(-push.z * 0.0075 - dip * 0.16, 0, -push.x * 0.002 - cos(step) * 0.0015 * pace) * Cfg.sway

func on_target() -> bool:
	if w.me == null or not w.me.alive:
		return false
	for f in w.fighters.values():
		if w.hostile(w.me, f) and w.seen(w.me, f):
			var to: Vector3 = f.middle() - cam.global_position
			var size := (float(f.def.radius) + 0.4) / maxf(1, to.length())
			if to.length() < 35 and (-cam.global_basis.z).angle_to(to) < size:
				return true
	return false

## Small sounds for our own state: an ability is ready, someone attacks from behind, the clock.
func listen(dt: float, me: Fighter) -> void:
	for i in 4:
		var now: bool = me.cds[i] <= 0 if i < 3 else me.ult >= 100
		if now and not ready_was[i] and w.phase == World.FIGHT:
			Sfx.play("ready", null, -10 if i < 3 else -3, 1.0 if i < 3 else 0.75)
		ready_was[i] = now
	var wet := Arena.wade(w.map, me.global_position) < 1
	if wet and not wet_was: Sfx.play("splash", null, -6)
	wet_was = wet
	warned -= dt
	if warned <= 0 and w.phase == World.FIGHT and not hud.behind(me).is_empty():
		warned = 0.8
		Sfx.play("warn", null, -9)

func from_body(what: String, at: Vector3, slot: int) -> void:
	var f: Fighter = w.fighters.get(slot)
	if f == null:
		return
	var big := f.big()
	match what:
		"step":
			if big:
				dust(at, 4, 1.2)
				thud(at, 0.05 if f == w.me else 0.16, 9)
		"puff": dust(at, 8, 2.5)
		"land":
			var hard := clampf(-bodies[slot].fall / 9.0, 0.4, 1.8)
			dust(at, int((20 if big else 9) * hard), (4.0 if big else 2.4) * hard)
			if big and hard > 1: fx.wave(at, 2.2 * hard, Color(0.95, 0.88, 0.7, 0.4), 0.35)
			thud(at, (0.42 if big else 0.14) * hard, 12)
			if f == w.me:
				dip_v += (8.5 if big else 5.5) * hard
				Sfx.rumble(0.3 * hard, 0.5 * hard if big else 0.1, 0.12)
		"scuff": dust(at, 7 if big else 4, 2.2)
		"jump":
			if f.velocity.y > 11:
				Sfx.play("boing", at, 0)
				bounce(at)
			dust(at, 6 if big else 3, 1.8)
			if f == w.me: dip_v -= 1.6

## Things that move or are alive: boulders, whirlwinds, wolves, saplings.
func follow_things(dt: float) -> void:
	for id in marks:
		var g: Dictionary = w.things.get(id, {})
		if g.is_empty(): continue
		var n: Node3D = marks[id]
		match str(g.kind):
			"roll":
				n.global_position = n.global_position.lerp(g.at, minf(1, 25 * dt))
				n.get_child(0).rotate_object_local(Vector3.RIGHT, -dt * 15.0 / float(g.r))
			"twister":
				n.global_position = n.global_position.lerp(g.at, minf(1, 20 * dt))
				for i in 3: n.get_child(i).position.x = sin(fx.life * 6 + i * 1.5) * 0.14
			"avalanche":
				n.global_position = n.global_position.lerp(g.at, minf(1, 22 * dt))
				for i in 13:
					var c: Node3D = n.get_child(i)
					c.rotate_object_local(Vector3.RIGHT, -dt * (7 + i % 3 * 2))
					c.position.y = c.get_meta("y") + absf(sin(fx.life * 6 + i * 1.9)) * 0.35
				n.scale = n.scale.lerp(Vector3.ONE, minf(1, 7 * dt))
				thud(n.global_position, 1.6 * dt, 16)
			"ward":
				n.get_child(0).rotation.y += dt * 0.7
			"wolf": run_wolf(n, g, dt)
			"shroom", "sapling", "bunch":
				n.scale = n.scale.lerp(Vector3.ONE, minf(1, 9 * dt))
				if g.kind == "sapling": n.rotation.z = 0.05 * sin(fx.life * 2.4 + id)

## Wolves gallop: front legs together, hind legs together, and the back bends between them.
func run_wolf(n: Node3D, g: Dictionary, dt: float) -> void:
	var sk: Skeleton3D = n.get_child(0)
	var was := n.global_position
	n.global_position = was.lerp(g.at, minf(1, 12 * dt))
	n.rotation.y = lerp_angle(n.rotation.y, g.yaw, minf(1, 12 * dt))
	var pace := was.distance_to(n.global_position) / maxf(dt, 0.001)
	var go: float = lerpf(n.get_meta("go", 0.0), minf(1, pace / 5), minf(1, 8 * dt))
	var step: float = n.get_meta("step", 0.0) + dt * (4 + 11 * go)
	var bite: float = maxf(0, n.get_meta("bite", 0.0) - dt * 3)
	n.set_meta("go", go)
	n.set_meta("step", step)
	n.set_meta("bite", bite)
	for i in 2:
		turn(sk, Body.ARML + i, sin(step + i * 0.5) * 0.85 * go)
		turn(sk, Body.FOREL + i, -maxf(0, cos(step + i * 0.5)) * 1.0 * go)
		turn(sk, Body.LEGL + i, sin(step + 2.6 + i * 0.5) * 0.85 * go)
		turn(sk, Body.SHINL + i, maxf(0, cos(step + 2.6 + i * 0.5)) * 0.8 * go)
	turn(sk, Body.TORSO, sin(step + 0.6) * 0.14 * go + bite * 0.25)
	sk.position.y = absf(sin(step * 0.5)) * 0.16 * go
	turn(sk, Body.HEAD, -sin(step + 0.6) * 0.16 * go - bite * 0.3)
	turn(sk, Body.JAW, -0.25 - bite * 0.5 - 0.1 * sin(fx.life * 9))
	turn(sk, Body.TAIL, 0.5 * go + 0.1 * sin(step), 0.3 * sin(fx.life * 7))

func turn(sk: Skeleton3D, bone: int, x: float, y := 0.0) -> void:
	sk.set_bone_pose_rotation(bone, Quaternion.from_euler(Vector3(x, y, 0)))

func aim(n: Node3D, way: Vector3) -> void:
	n.look_at(n.global_position + way, Vector3.UP if absf(way.normalized().y) < 0.99 else Vector3.RIGHT)

## The mushroom somebody jumped from gives way and springs back.
func bounce(at: Vector3) -> void:
	for id in marks:
		var g: Dictionary = w.things.get(id, {})
		if g.get("kind") != "shroom" or at.distance_to(g.at) > 3: continue
		marks[id].scale = Vector3(1.35, 0.45, 1.35)
		fx.bits("glow", g.at + Vector3.UP, Color(1, 0.85, 0.5), {n = 22, speed = 4.5, size = 0.16, life = 1.2, grav = -2.0, spread = 75.0, radius = 0.8})
		fx.dust(g.at + Vector3.UP * 0.8, 12, 3, Color(0.95, 0.8, 0.6))

func boom(at: Vector3, what: String) -> void:
	match what:
		"sap":
			fx.drops(at, SKINS.sap, 46, 9, 0.11)
			fx.flash(at, Color(1, 0.8, 0.3), 2.6)
			fx.light(at, Fx.GOLD, 5, 9, 0.35)
			fx.bits("soft", at, Color(1, 0.7, 0.2, 0.6), {n = 12, speed = 5.0, size = 0.7, grow = 2.0, life = 0.5, grav = 0.0, damp = 7.0})
			fx.stain(at, "splat", Color(0.95, 0.6, 0.08), 3.4)
			Sfx.play("sap_hit", at, 4, 0.8)
			Sfx.play("hit_big", at, 0)
			thud(at, 0.4, 12)
		"decoy":
			fx.leaves(at, 40, 8, Color(0.95, 0.92, 0.82), Fx.GOLD, 0.22)
			fx.flash(at, Color(1, 0.95, 0.8), 2.2)
			fx.wave(w.ground(at), 3.5, Color(1, 0.9, 0.6, 0.8), 0.4)
			Sfx.play("guard_break", at, 1, 1.2)
		"dig":
			fx.quake(at, 5.5, 1.6)
			fx.light(at + Vector3.UP, Color(0.5, 0.95, 0.9), 6, 12, 0.6)
			for i in 7: rise("spike", at + Vector3(2.6, 0, 0).rotated(Vector3.UP, i * TAU / 7), 0.6 + 0.1 * (i % 3), 0.6)
			Sfx.play("slam", at, 6, 0.75)
			thud(at, 1.0, 22)
		"avalanche":
			fx.snow(at, 30, 6, 1.4)
			fx.splinters(at, 14, 6)
			Sfx.play("slam", at, 2, 0.8)
		"twister":
			dust(at, 14, 3)
			fx.leaves(at + Vector3.UP, 24, 6)
		_:           # a boulder breaking, or somebody thrown into a wall
			fx.rocks(at, 22, 8, 0.2)
			fx.dust(at, 26, 5)
			fx.flash(at, Color(1, 0.9, 0.7), 1.6)
			fx.stain(at, "crack", Color(0.06, 0.045, 0.03), 3.2, 5.0)
			Sfx.play("boulder_hit", at, 3)
			thud(at, 0.55, 16)

## Something is about to come down: a ring on the ground, and the icicle that grows above it.
func aimed(at: Vector3, what: String, r: float, time: float) -> void:
	var col := Color(0.65, 0.92, 1, 0.85) if what == "icicle" else Color(1, 0.85, 0.4, 0.85)
	var ring := fx.wave(at, r, col, 0.0)
	ring.create_tween().tween_callback(ring.queue_free).set_delay(time)
	if what == "bolt":
		fx.bits("star", at + Vector3.UP * 0.3, Color(1, 0.92, 0.6), {n = 12, speed = 2.0, size = 0.2, life = time, grav = 2.0, spread = 60.0, radius = r * 0.6})
		return
	Sfx.play("freeze", at, 0, 1.2)
	var m := Fx.prop("ice", self, Vector3.ZERO, 0.2)
	m.global_position = at + Vector3.UP * 6.5
	m.rotation.x = PI
	fx.snow(m.global_position, 10, 1.5)
	var t := m.create_tween()
	t.tween_property(m, "scale", Vector3(1.5, 2.9, 1.5), time * 0.72).set_ease(Tween.EASE_OUT)
	t.tween_property(m, "global_position", at + Vector3.UP * 2.4, time * 0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(m.queue_free)

func strike(at: Vector3, what: String, r: float) -> void:
	if what == "icicle":
		fx.splinters(at + Vector3.UP * 0.6, 26, 8)
		rise("ice", at, 0.8, 0.5)
		fx.wave(at, r * 1.4, Color(0.75, 0.94, 1, 0.8), 0.4)
		fx.stain(at, "crack", Color(0.75, 0.9, 1), 3.0, 4.0)
		Sfx.play("shatter", at, 2)
		thud(at, 0.4, 14)
	else:
		fx.bolt(at)
		fx.quake(at, r * 1.3, 0.5)
		fx.stain(at, "splat", Color(0.04, 0.03, 0.02), 2.2, 6.0)
		Sfx.play("thunder", at, 3)
		thud(at, 0.55, 20)

## A stone spike that shoots up and sinks back.
func spike(at: Vector3) -> void:
	rise("spike", at, randf_range(0.85, 1.1), 0.5)
	fx.rocks(at, 6, 6, 0.1)
	fx.stain(at, "crack", Color(0.06, 0.045, 0.03), 3.0, 5.0)
	dust(at, 10, 3)
	Sfx.play("boulder_hit", at, -6, 1.3)
	thud(at, 0.25, 9)

## Something breaks out of the ground, stays a moment and sinks back.
func rise(what: String, at: Vector3, size: float, time: float) -> void:
	var m := Fx.prop(what, self, Vector3.ZERO, size)
	m.global_position = at + Vector3.DOWN * 2.8 * size
	m.rotation.y = randf() * TAU
	var t := m.create_tween()
	t.tween_property(m, "position:y", at.y, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(time)
	t.tween_property(m, "position:y", at.y - 2.9 * size, 0.45).set_ease(Tween.EASE_IN)
	t.tween_callback(m.queue_free)

## A branch with twigs, or a thorny vine, from one fighter to a rival or a place.
func vine(a: Array) -> void:
	var f: Fighter = w.fighters.get(a[0])
	if f == null: return
	var v: Fighter = w.fighters.get(a[1])
	var tree: bool = f.def.side == "tree"
	var to: Vector3 = v.middle() if v else a[2]
	Sfx.play("whip", to, 2, 0.9)
	var n := Node3D.new()
	add_child(n)
	var parts := []
	for i in 14:
		var m := MeshInstance3D.new()
		m.mesh = Body.rod(0.085 - i * 0.0045, 0.09 - i * 0.0045, 1.0) if tree else Body.rod(0.036, 0.042, 1.0)
		m.layers = 2
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.36, 0.25, 0.17) if tree else Color(0.36, 0.42, 0.18).darkened(0.15 * (i % 2))
		mat.roughness = 0.95
		m.material_override = mat
		n.add_child(m)
		parts.append(m)
		if not tree:             # thorns, and a leaf here and there
			for q in 2: Body.part(m, Body.rod(0.0, 0.02, 0.13), Vector3(0.06 * (1 - 2 * q), 0.25 - 0.5 * q, 0), Color(0.5, 0.26, 0.17), Vector3(0, i * 70, 70 * (2 * q - 1))).layers = 2
			var leaf := fx.shape(Fx.made.quad if Fx.made.has("quad") else QuadMesh.new(), Fx.card("leaf").duplicate(), Vector3(0.11, 0, 0).rotated(Vector3.UP, i * 2.1), m)
			leaf.material_override.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
			leaf.material_override.albedo_color = Color(0.42, 0.6, 0.24)
			leaf.scale = Vector3(0.2, 0.2, 0.2)
			leaf.rotation = Vector3(0.6, i * 2.1, 1.2)
	var tip := Fx.prop("root" if tree else "claw", n, Vector3.ZERO, 0.75 if tree else 1.3)
	if tree:
		fx.leaves(to, 16, 4, Color(0.2, 0.42, 0.2), Color(0.45, 0.65, 0.3))
	else:
		fx.leaves(to, 12, 3, Color(0.42, 0.6, 0.24), Color(0.5, 0.3, 0.18), 0.13)
	var time: float = 0.5 if tree else maxf(0.25, f.middle().distance_to(to) / 25.0)
	var stretch := func(k: float):
		if not is_instance_valid(f): return
		var s: Vector3 = f.middle() + Basis(Vector3.UP, f.yaw) * Vector3(0.4, 0.2, -0.3)
		var e: Vector3 = v.middle() if v and is_instance_valid(v) else to
		if not v: e = s.lerp(e, minf(1, (1 - k) * 5) if tree else 1.0)
		var long := s.distance_to(e)
		if long < 0.3: return
		var side := (e - s).cross(Vector3.UP).normalized()
		var at := func(q: float) -> Vector3:
			return s.lerp(e, q) + (Vector3.UP * sin(q * 9 + 1) + side * sin(q * 12)) * (0.16 * k if tree else 0.05 * k) * sin(q * PI) * minf(2, long * 0.3)
		for i in parts.size():
			var p: Vector3 = at.call(i / 14.0)
			var q: Vector3 = at.call((i + 1) / 14.0)
			var d := q - p
			parts[i].global_transform = Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())).scaled_local(Vector3(1, d.length() * 1.06, 1)), (p + q) / 2)
		tip.global_position = e
		aim(tip, e - s)
		if tree: tip.rotate_object_local(Vector3.RIGHT, -PI / 2)
	stretch.call(1.0)
	var t := n.create_tween()
	t.tween_method(stretch, 1.0, 0.0, time)
	t.tween_callback(n.queue_free)

## Zones, traps and root walls. Rivals' traps are hard to see, but not hidden.
func show_thing(a: Array) -> void:
	var f: Fighter = w.fighters.get(a[2])
	var ours := f != null and w.me != null and f.team == w.me.team
	var root := Node3D.new()
	add_child(root)
	root.global_position = a[3]
	root.rotation.y = a[4]
	marks[a[0]] = root
	var brown := Color(0.36, 0.25, 0.16)
	match a[1]:
		"zone":
			var tree: bool = f != null and f.def.side == "tree"
			fx.wave(a[3], a[5], Color(0.45, 0.8, 0.3, 0.75), 0.0).reparent(root)
			for i in 26:
				var p := Vector3(sqrt((i + 0.5) / 26.0) * float(a[5]), 0, 0).rotated(Vector3.UP, i * 2.4)
				sprout("root", root, p, 0.8 + 0.5 * (i * 7 % 5) / 4.0, i * 1.9, 0.02 * i)
			fx.quake(a[3], a[5], 0.7)
		"trap":
			if ours: fx.wave(a[3], a[5], Color(0.55, 0.9, 0.35, 0.5), 0.0).reparent(root)
			for i in 6: sprout("root", root, Vector3(0.42, -0.16, 0).rotated(Vector3.UP, i * TAU / 6), 0.36, i * TAU / 6 + PI / 2, 0.0)
			fx.leaves(a[3], 10, 2, Color(0.4, 0.45, 0.2), Color(0.5, 0.34, 0.16))
		"roll":
			Fx.prop("boulder", root, Vector3.UP * float(a[5]), a[5])
			fx.dust(a[3], 16, 4)
			fx.bits("soft", Vector3.UP * 0.2, Color(Fx.DUST, 0.5), {n = 22, speed = 1.6, size = 0.6, grow = 2.4, life = 0.9, grav = 0.4, spread = 70.0, radius = 0.5, loop = true, to = root})
			fx.bits("rock", Vector3.UP * 0.2, Color.WHITE, {n = 9, speed = 4.0, size = 0.08, life = 0.7, spread = 60.0, radius = 0.5, loop = true, to = root})
		"twister":
			for i in 3:
				var tube := Body.rod(1.75 - i * 0.45, 0.45 - i * 0.12, 4.8 - i * 0.5)
				tube.cap_top = false
				tube.cap_bottom = false
				tube.radial_segments = 24
				tube.rings = 6
				var mat := Fx.shader("swirl", [Color(0.9, 0.93, 0.85, 0.65), Color(0.95, 0.82, 0.45, 0.55), Color(0.75, 0.8, 0.72, 0.7)][i])
				mat.set_shader_parameter("spin", 7.0 + i * 3)
				fx.shape(tube, mat, Vector3.UP * 2.4, root)
			for i in 3:
				var p := fx.bits("leaf", Vector3.UP * (0.6 + i * 1.3), Color(0.7, 0.75, 0.25), {n = 14, speed = 1.0, size = 0.2, life = 1.2, grav = 1.6, radius = 0.5 + i * 0.35, loop = true, to = root, col2 = Fx.GOLD})
				p.tangential_accel_min = 16
				p.tangential_accel_max = 26
				p.radial_accel_min = -14
				p.radial_accel_max = -8
				p.local_coords = true
			fx.bits("soft", Vector3.UP * 0.2, Color(Fx.DUST, 0.45), {n = 16, speed = 2.2, size = 0.6, grow = 2.0, life = 0.8, grav = 1.0, spread = 85.0, radius = 0.7, loop = true, to = root})
		"ice":
			var sheet := fx.wave(a[3], a[5], Color(0.72, 0.92, 1, 1.0), 0.0)
			sheet.reparent(root)
			for i in 4: sprout("ice", root, Vector3(float(a[5]) * (0.55 + 0.12 * i), -0.05, 0).rotated(Vector3.UP, i * 2.4 + a[0]), 0.16 + 0.05 * (i % 3), i * 1.3, 0.0)
			fx.stain(a[3], "splat", Color(0.8, 0.94, 1), float(a[5]) * 2.3, float(a[6]) - 2.0)
			Sfx.play("ice", a[3], -10, 1.2)
		"avalanche":
			for i in 13:
				var x := (i % 7 - 3.0) / 3.0 * float(a[5]) if i < 7 else (i - 9.5) / 2.5 * float(a[5]) * 0.85
				var m := Fx.prop("snow", root, Vector3(x, 0.75 if i < 7 else 1.5, 0.35 * absf(x) * 0.6 + (0.0 if i < 7 else 0.8)), 1.05 + 0.25 * (i * 5 % 4) / 3.0)
				m.set_meta("y", m.position.y - 0.2)
				m.rotation = Vector3(i, i * 2, 0)
			for i in 3:
				fx.bits("soft", Vector3((i - 1) * float(a[5]) * 0.65, 0.8, 0.4), Color(0.94, 0.98, 1, 0.65), {n = 24, speed = 2.4, size = 1.1, grow = 2.4, life = 1.0, grav = 0.5, spread = 80.0, radius = 1.0, loop = true, to = root})
				fx.bits("rock", Vector3((i - 1) * float(a[5]) * 0.65, 0.8, -0.3), Color(1.7, 2.0, 2.2), {n = 12, speed = 5.0, size = 0.12, life = 0.7, spread = 60.0, radius = 1.0, loop = true, to = root})
			root.scale = Vector3(0.3, 0.15, 0.3)
		"bunch":
			Fx.prop("bunch", root, Vector3.ZERO, 1.15)
			fx.wave(a[3], 0.8, Color(FRIEND if ours else FOE, 0.7), 0.0).reparent(root)
			fx.bits("glow", Vector3.UP * 0.4, Color(1, 0.55, 0.2), {n = 5, speed = 0.4, size = 0.12, life = 1.6, grav = 0.4, radius = 0.4, loop = true, to = root})
			root.scale = Vector3.ONE * 0.1
		"ward":
			var spin := Node3D.new()
			root.add_child(spin)
			for i in 14:
				var p := Vector3(float(a[5]), 0, 0).rotated(Vector3.UP, i * TAU / 14)
				if i % 2: sprout("bunch", spin, p, 0.75, i * 1.1, 0.02 * i)
				else: sprout("root", spin, p, 0.95, i * TAU / 14 + PI / 2, 0.02 * i)
			fx.wave(a[3], a[5], Color(1, 0.5, 0.18, 0.8) if ours else Color(1, 0.25, 0.1, 0.9), 0.0).reparent(root)
			var tube := Body.rod(float(a[5]), float(a[5]), 2.6)
			tube.cap_top = false
			tube.cap_bottom = false
			tube.radial_segments = 40
			var mat := Fx.shader("swirl", Color(1, 0.55, 0.2, 0.32))
			mat.set_shader_parameter("up", 1.0)
			mat.set_shader_parameter("spin", 0.8)
			fx.shape(tube, mat, Vector3.UP * 1.3, root)
			var leaves := fx.bits("leaf", Vector3.UP * 0.8, Color(0.85, 0.25, 0.08), {n = 26, speed = 0.8, size = 0.16, life = 1.6, grav = 0.3, radius = float(a[5]) * 0.95, loop = true, to = root, col2 = Color(0.98, 0.65, 0.2)})
			leaves.tangential_accel_min = 3
			leaves.tangential_accel_max = 6
		"wolf":
			root.add_child(Body.jointed("wolf", Body.paint_of(0)))
			fx.bits("soft", a[3] + Vector3.UP * 0.5, Color(0.75, 0.86, 1, 0.6), {n = 9, speed = 2.0, size = 0.9, grow = 2.0, life = 1.0, grav = 0.4, radius = 0.5})
		"shroom":
			Fx.prop("shroom", root, Vector3.ZERO, float(a[5]) / 1.1)
			fx.bits("glow", Vector3.UP * 0.9, Color(1, 0.8, 0.45), {n = 6, speed = 0.5, size = 0.12, life = 2.0, grav = 0.3, radius = 0.9, loop = true, to = root})
			fx.dust(a[3], 8, 2, Fx.EARTH)
			root.scale = Vector3.ONE * 0.1
		"sapling":
			Fx.prop("sapling", root)
			fx.wave(a[3], 0.8, Color(FRIEND if ours else FOE, 0.7), 0.0).reparent(root)
			fx.dust(a[3], 8, 2, Fx.EARTH)
			fx.leaves(a[3] + Vector3.UP * 0.5, 10, 3, Color(0.2, 0.42, 0.2), Color(0.5, 0.7, 0.35))
			root.scale = Vector3.ONE * 0.1
		"cage":
			for i in 22:
				var t := i * TAU / 22
				var tree := Fx.prop("giant", root, Vector3(sin(t), 0, cos(t)) * float(a[5]) + Vector3.DOWN * 11.5, 0.92 + 0.08 * (i % 3))
				tree.rotation = Vector3(0.05 * sin(i * 3), t, 0.05 * cos(i * 5))
				var up := tree.create_tween()
				up.tween_interval(0.012 * (i * 7 % 22))
				up.tween_property(tree, "position:y", 0.0, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				if i % 2 == 0: fx.dust(a[3] + Vector3(sin(t), 0, cos(t)) * float(a[5]), 10, 4, Fx.EARTH.lightened(0.15))
			fx.wave(a[3], a[5], Color(Fx.GREEN, 0.9), 0.9)
			fx.stain(a[3], "crack", Color(0.06, 0.045, 0.03), float(a[5]) * 1.6, 6.0)
		"decoy":
			if f:
				var twin := Fighter.new()        # never enters the world, only lends its looks
				twin.setup(f.kind)
				twin.torch = f.torch
				var b := Body.new()
				root.add_child(b)
				b.build(twin)
				b.tag.text = "%s\n%d" % [f.pname, ceili(f.hp)]
				b.tag.modulate = FRIEND if ours else FOE
				b.tag.visible = not Arena.dark(w.map) or f.torch
				if f.torch: b.light_up(true)
				root.tree_exited.connect(twin.free)
		"wall":
			var m := Fx.prop("rootwall", root, Vector3.DOWN * 3.2)
			m.create_tween().tween_property(m, "position:y", 0.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			for i in 5:
				var p := root.to_global(Vector3(-2.4 + i * 1.2, 0, 0))
				fx.dust(p, 8, 3, Fx.EARTH.lightened(0.15))
				fx.rocks(p, 3, 5, 0.09)

## One root that shoots up out of the ground.
func sprout(what: String, to: Node3D, at: Vector3, size: float, y: float, wait: float) -> void:
	var m := Fx.prop(what, to, at, size)
	m.rotation.y = y
	m.scale.y = 0.02
	var t := m.create_tween()
	t.tween_interval(wait * 0.5)
	t.tween_property(m, "scale:y", size, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## What stood on the ground goes away: it sinks, and the wind scatters.
func leave(n: Node3D, what: String) -> void:
	if what in ["roll", "decoy", "wolf"]:
		if what == "wolf": fx.bits("soft", n.global_position + Vector3.UP * 0.6, Color(0.75, 0.86, 1, 0.6), {n = 9, speed = 1.6, size = 0.8, grow = 2.0, life = 0.9, grav = 0.8, radius = 0.4})
		n.queue_free()
		return
	var t := n.create_tween()
	if what == "twister": t.tween_property(n, "scale", Vector3(1.8, 0.1, 1.8), 0.25)
	elif what == "avalanche":
		fx.snow(n.global_position + Vector3.UP, 26, 5, 1.6)
		t.tween_property(n, "scale", Vector3(1.15, 0.05, 1.3), 0.35)
	elif what == "ice": t.tween_property(n, "scale", Vector3(0.7, 0.05, 0.7), 0.3)
	elif what in ["shroom", "sapling", "bunch"]: t.tween_property(n, "scale", Vector3.ONE * 0.05, 0.2)
	else: t.tween_property(n, "position:y", n.position.y - (11.5 if what == "cage" else 3.4), 0.5).set_ease(Tween.EASE_IN)
	t.tween_callback(n.queue_free)
	if what == "cage": Sfx.play("grow", n.global_position, -2, 0.7)

## A tree about to fall: its line on the ground first, then the trunk.
func fell(at: Vector3, y: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_position = at
	root.rotation.y = y
	var m := Body.part(root, Body.box(Vector3(2.4, 0.05, 16)), Vector3.UP * 0.06, Color(1, 0.3, 0.1, 0.35))
	(m.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	(m.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	Sfx.play("timber", at, 5)
	var hinge := Node3D.new()
	hinge.position = Vector3(0, 0.5, 8)
	root.add_child(hinge)
	Scenery.tree(hinge, Vector3.ZERO, 0.6, 16)
	var t := root.create_tween()
	t.tween_interval(0.9)
	t.tween_property(hinge, "rotation:x", -PI / 2, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func():
		m.queue_free()
		Sfx.play("slam", at, 5, 0.8)
		thud(at, 0.9, 26)
		for i in 5: dust(root.to_global(Vector3(0, 0, -7 + i * 3.5)), 10, 4))
	t.tween_interval(1.2)
	t.tween_property(root, "position:y", -4.0, 1.5)
	t.tween_callback(root.queue_free)

func dust(at: Vector3, n: int, speed: float) -> void:
	fx.dust(at, n, speed)

func act(slot: int, a: int, i: int) -> void:
	var f: Fighter = w.fighters.get(slot)
	if f == null or not f.alive:
		return
	var mine := f == w.me
	if bodies.has(slot): bodies[slot].release(a, i)
	if mine:
		swing = 1.0
		did = a
		did_i = i
	var d := f.info(a)
	var at := f.middle()
	var db := -5.0 if mine else 0.0
	match str(d.kind):
		"melee":
			Sfx.play("whoosh_big" if i == 2 else "whoosh", at, db, 0.8)
			if i == 2: swipe(f, i, float(d.range))
			else: punch(f, -1 if i == 0 else 1, float(d.range), false)
			if mine: kick += Vector3(-0.05, 0, 0) if i == 2 else Vector3(-0.012, 0, 0.025 * (1 if i == 0 else -1))
		"shot":
			Sfx.play({"boulder": "throw", "sap": "sap", "berry": "berry"}.get(d.shape, "shard"), at, db, 0.85 if a == 1 and i == 2 else 1.0)
			if mine: kick += Vector3(0.01, 0, 0)
			var from := f.eye() + f.look() * (0.9 if mine else 0.7) + Vector3.DOWN * 0.25
			match str(d.shape):
				"shard": fx.leaves(from, 4 if i < 2 else 9, 3, Color(0.95, 0.92, 0.82), Fx.GOLD, 0.1)
				"berry": fx.leaves(from, 5, 3, Color(0.85, 0.25, 0.08), Color(0.98, 0.65, 0.2), 0.09)
				"thorn": fx.leaves(from, 8, 4, Color(0.4, 0.6, 0.25), Color(0.3, 0.45, 0.2), 0.12)
				"sap": fx.drops(from, SKINS.sap, 10, 3, 0.05)
				"skip": fx.drops(from, Color(0.7, 0.87, 0.95), 14, 4, 0.05)
				"stone": fx.leaves(from, 3, 3, Color(0.55, 0.36, 0.2), Color(0.45, 0.6, 0.25), 0.08)
		"hurl":
			Sfx.play("whoosh_big", at, db, 0.7)
			if mine: kick += Vector3(0.06, 0, 0)
		"burst":
			if float(d.arc) > 100:
				Sfx.play("whip", at, db)
				fx.quake(f.global_position, float(d.range), 0.6)
				if mine: kick += Vector3(0, 0, 0.05)
			else:
				Sfx.play("roar", at, db + 2)
				fx.roar(f.eye() + Vector3.DOWN * 0.3, f.look(), float(d.range))
				thud(at, 0.55, 16)
				if mine: Sfx.rumble(0.3, 0.7, 0.5)
		"dash": Sfx.play("dash", at, db)
		"leap":
			Sfx.play("dash", at, db, 1.2)
			dust(f.global_position, 10, 3)
		"rush":
			Sfx.play("whoosh_big", at, db + 2, 0.75)
			Sfx.play("grunt" if f.def.side == "troll" else "creak", at, db)
			var back := Basis(Vector3.UP, f.yaw) * Vector3.BACK
			fx.bits("streak", at - back * (1.5 if mine else 0.3), Color(0.95, 0.95, 0.9, 0.55), {n = 14, speed = 9.0, size = 0.05, life = 0.3, grav = 0.0, dir = back, spread = 6.0, radius = 1.1})
			fx.dust(f.global_position, 20, 4)
			if f.def.id == "birch": swipe(f, 0, float(d.range))      # a spin really does come from the side
			else: punch(f, 0, float(d.range), true)
			if mine: kick += Vector3(-0.04, 0, 0.03)
		"slam":
			var power := i / 100.0
			Sfx.play("slam", at, db + 3 * power, 1.0 if f.big() else 1.25)
			fx.quake(f.global_position, float(d.range), power)
			if power > 0.8: fx.light(f.global_position + Vector3.UP, Color(1, 0.8, 0.5), 3, 8, 0.25)
			thud(f.global_position, 0.75 * power, 16)
			if mine:
				dip_v += 6 * power
				Sfx.rumble(0.5, 1.0, 0.25)
		"roll": Sfx.play("throw", at, db); Sfx.play("roll", at, db)
		"grab", "reel": Sfx.play("whoosh_big", at, db, 0.7)
		"giant":
			Sfx.play("grow", at, db + 3)
			Sfx.play("roar", at, db, 0.6)
			fx.ultimate(f, Color(1, 0.72, 0.35), 7)
			fx.quake(f.global_position, 5, 1.4)
			thud(at, 0.8, 22)
			if mine: Sfx.rumble(0.4, 1.0, 1.0)
		"decoy":
			Sfx.play("whip", at, db - 3, 1.3)
			fx.leaves(at, 30, 5, Color(0.95, 0.92, 0.82), Color(0.75, 0.78, 0.3), 0.2)
			fx.dust(f.global_position, 10, 3)
		"twister": Sfx.play("wind", at, db + 2)
		"fly":
			Sfx.play("wind", at, db + 2, 1.2)
			fx.ultimate(f, Fx.GOLD, 5)
			fx.leaves(at, 50, 8, Fx.GOLD, Color(0.9, 0.36, 0.08), 0.22)
		"hook":
			Sfx.play("whip", at, db, 1.2)
			if mine: kick += Vector3(0.03, 0, 0)
		"shroom": Sfx.play("boing", at, db - 3, 0.7)
		"wolves":
			Sfx.play("howl", at, db + 4)
			fx.ultimate(f, Color(0.65, 0.82, 1), 5)
			fx.moon(f.global_position, f.yaw)
		"fault":
			Sfx.play("slam", at, db)
			fx.quake(f.global_position + Basis(Vector3.UP, f.yaw) * Vector3(0, 0, -1), 2.2, 0.6)
		"toll": Sfx.play("coin", at, db)
		"dig":
			Sfx.play("dig", at, db + 3)
			fx.ultimate(f, Color(0.45, 0.9, 0.85), 5)
			fx.quake(f.global_position, 3, 1.0)
		"sapling": Sfx.play("wall", at, db - 3, 1.4)
		"cage":
			Sfx.play("timber", at, db + 2)
			Sfx.play("grow", at, db + 2)
			fx.ultimate(f, Fx.GREEN, 7)
			thud(at, 0.9, 25)
		"heal": Sfx.play("heal", at, db)
		"breath": Sfx.play("breath", at, db + 3)
		"skate":
			Sfx.play("ice", at, db + 1)
			fx.snow(f.global_position + Vector3.UP * 0.3, 14, 3)
		"icicle": Sfx.play("ice", at, db - 3, 0.8)
		"avalanche":
			Sfx.play("avalanche", at, db + 4)
			Sfx.play("roar", at, db - 2, 0.7)
			fx.ultimate(f, Color(0.75, 0.94, 1), 7)
			thud(at, 0.9, 25)
			if mine: Sfx.rumble(0.4, 1.0, 1.2)
		"flock":
			Sfx.play("bird", at, db + 3)
			Sfx.play("flutter", at, db)
			fx.leaves(at + Vector3.UP * 0.6, 16, 4, Color(0.72, 0.58, 0.48), Color(0.9, 0.3, 0.1), 0.13)
		"berries":
			Sfx.play("berry", at, db, 0.8)
			fx.leaves(at, 14, 4, Color(0.85, 0.25, 0.08), Color(0.98, 0.65, 0.2), 0.14)
		"ward":
			Sfx.play("ward", at, db, 1.2)
			fx.wave(f.global_position, 3.6, Color(1, 0.55, 0.2, 0.9), 0.4)
			fx.leaves(at, 24, 6, Color(0.85, 0.25, 0.08), Color(0.98, 0.65, 0.2), 0.18)
		"thunder":
			Sfx.play("thunder", at, db, 0.6)
			fx.ultimate(f, Color(1, 0.82, 0.4), 7)
			thud(at, 0.7, 25)
		"armor":
			Sfx.play("ward", at, db)
			fx.flash(at, Color(0.75, 0.95, 1), 1.8 if not mine else 0.5)
			fx.wave(f.global_position, 2.2, Color(0.7, 0.92, 1, 0.8), 0.4)
		"wall": Sfx.play("wall", at, db)
		"trap": Sfx.play("creak", at, db - 4)
		"zone":
			Sfx.play("ward", at, db, 0.7)
			fx.ultimate(f, Color(0.6, 1, 0.35), 7)
		"rain":
			Sfx.play("roar", at, db, 0.75)
			if mine: Sfx.rumble(0.2, 0.8, 0.8)

func on_event(type: String, a: Array) -> void:
	match type:
		"act":
			# Clients see others a few ticks late, so their blows wait to match.
			if not Net.is_server() and (w.me == null or a[0] != w.me.slot):
				get_tree().create_timer(0.07).timeout.connect(act.bind(a[0], a[1], a[2]))
			else:
				act(a[0], a[1], a[2])
		"phase":
			beep = 9
			if a[0] == World.FIGHT and not w.training: Sfx.play("fight", null, -4)
			if a[0] == World.ROUND_END: Sfx.play("round", null, -4)
			if a[0] == World.MATCH_END: Sfx.play("match", null, -3)
		"spawn":
			if w.map in [1, 2, 3, 4, 6]: hud.hint = 5.0
			for b in bodies.values():
				b.lag = Vector3.ZERO
				b.hold = 0.0
			for p in a:
				if w.me and p[0] == w.me.slot:
					pad.yaw = p[2]
					pad.pitch = 0.0
		"shot":
			var m := Node3D.new()
			add_child(m)
			m.global_position = a[3]
			if (a[4] as Vector3).length() > 0.1: aim(m, a[4])
			var size: float = a[6] * (1.15 if a[2] == "shard" else 1.0)
			if a[2] == "bird":
				var b := Fx.bird(m, Vector3.ZERO, 1.5)
				b.set_meta("size", 1.5)
				Sfx.play("bird", a[3], -2)
				Sfx.play("flutter", a[3], -6)
			else: Fx.prop("pinecone" if a[2] == "stone" else (a[2] if a[2] in ["shard", "sap", "thorn", "skip", "needle", "berry"] else "boulder"), m, Vector3.ZERO, size).set_meta("size", size)
			fx.trail(m, a[2], a[6])
			if a[2] == "needle":         # the sapling that shot it turns that way and jerks
				for id in marks:
					var g: Dictionary = w.things.get(id, {})
					if g.get("kind") == "sapling" and (a[3] as Vector3).distance_to(g.at) < 1.6:
						marks[id].rotation.y = atan2(-a[4].x, -a[4].z)
						marks[id].scale = Vector3(1.15, 0.8, 1.15)
			rocks[a[0]] = m
		"pop":
			if rocks.has(a[0]):
				if a[2] and w.shots.has(a[0]):
					var shape: String = w.shots[a[0]].shape
					var col: Color = SKINS.get(shape, Color.GRAY)
					match shape:
						"boulder":
							fx.rocks(a[1], 18, 7)
							dust(a[1], 14, 4)
							Sfx.play("boulder_hit", a[1], 2)
							thud(a[1], 0.6, 18)
						"sap":
							fx.drops(a[1], col, 20, 4, 0.08)
							fx.stain(a[1], "splat", Color(0.95, 0.6, 0.08), 1.3)
							Sfx.play("sap_hit", a[1])
						"bird":
							fx.leaves(a[1], 9, 3, Color(0.72, 0.58, 0.48), Color(0.45, 0.4, 0.38), 0.1)
							Sfx.play("flutter", a[1], -3, 1.2)
						"berry":
							fx.drops(a[1], col, 14, 4, 0.06)
							fx.leaves(a[1], 6, 3, Color(0.85, 0.25, 0.08), Color(0.98, 0.65, 0.2), 0.1)
							fx.wave(a[1], 1.3, Color(1, 0.45, 0.15, 0.6), 0.25)
							Sfx.play("berry", a[1], 0)
						_:
							match shape:
								"shard": fx.leaves(a[1], 5, 3, Color(0.95, 0.92, 0.82), Color(0.75, 0.6, 0.4), 0.09)
								"needle", "thorn": fx.leaves(a[1], 5, 3, col.lightened(0.2), col, 0.09)
								"stone": fx.leaves(a[1], 7, 3.5, Color(0.55, 0.36, 0.2), Color(0.4, 0.26, 0.15), 0.1)
								_:
									fx.rocks(a[1], 5, 4, 0.05)
									fx.drops(a[1], Color(0.7, 0.87, 0.95), 14, 4, 0.05)
							Sfx.play("shard_hit", a[1], -7)
				rocks[a[0]].queue_free()
				rocks.erase(a[0])
		"hit":
			var v: Fighter = w.fighters.get(a[0])
			if v == null:
				return
			struck(v, a)
			if v.sap_t > 0 and a[2] > 0 and fx.sap_hits.has(a[0]): fx.sap_hits[a[0]] += 1
			var taker: Fighter = w.fighters.get(a[1])
			if v.toll_t > 0 and taker and taker.def.id == "bridge_troll" and a[2] < 7:
				fx.pay(v, taker, 3)
				Sfx.play("coin", v.middle(), -4)
			if w.training and v == w.dummy and w.me and a[1] == w.me.slot: count(a[2])
			hud.hit(a)
		"dead":
			if w.fighters.has(a[0]):
				var v: Fighter = w.fighters[a[0]]
				bleed(v, 60)
				if v.def.id == "frost_troll": fx.splinters(v.middle(), 34, 8)
				elif v.def.side == "troll":
					fx.rocks(v.middle(), 26, 7, 0.16)
				else:
					fx.leaves(v.middle(), 46, 7, Body.SKIN[v.def.id], {"birch": Color(0.8, 0.8, 0.25), "old_spruce": Color(0.2, 0.42, 0.22), "twisted_pine": Color(0.35, 0.55, 0.25), "rowan": Color(0.88, 0.32, 0.1)}[v.def.id], 0.24)
				fx.stain(v.middle(), "splat", blood(v), 3.2)
				fx.dust(v.global_position, 34, 4)
				Sfx.play("die_troll" if v.def.side == "troll" else "die_tree", v.middle(), 3)
				if v == w.me:
					Sfx.rumble(0.8, 1.0, 0.7)
				elif w.me and a[1] == w.me.slot:
					Sfx.play("hit_big", null, -4, 0.8)
					jolt(0.35)
			hud.dead(a)
		"mark":
			Sfx.play("rumble", a[0], 4)
			fx.wave(a[0], a[1], Color(1, 0.3, 0.1, 0.7), 3.0)
		"thing": show_thing(a)
		"gone":
			if marks.has(a[0]):
				var g: Dictionary = w.things.get(a[0], {})
				if g.get("kind") == "trap" and g.done.size():
					Sfx.play("trap", g.at, 2)
					fx.quake(g.at, 1.9, 0.5)
					fx.leaves(g.at + Vector3.UP * 0.4, 18, 5, Color(0.4, 0.45, 0.2), Color(0.5, 0.34, 0.16))
				leave(marks[a[0]], g.get("kind", ""))
				marks.erase(a[0])
		"timber": fell(a[0], a[1])
		"boom": boom(a[0], a[1])
		"spike": spike(a[0])
		"aimed": aimed(a[0], a[1], a[2], a[3])
		"strike": strike(a[0], a[1], a[2])
		"freeze":
			if w.fighters.has(a[0]):
				var v: Fighter = w.fighters[a[0]]
				Sfx.play("freeze", v.middle(), 3)
				fx.snow(v.middle(), 16, 3)
				fx.flash(v.middle(), Color(0.75, 0.95, 1), 1.8)
				hud.note(a[0], "Frozen solid!")
		"shatter":
			if w.fighters.has(a[0]):
				Sfx.play("shatter", w.fighters[a[0]].middle(), 4)
				fx.splinters(w.fighters[a[0]].middle(), 40, 9)
				thud(w.fighters[a[0]].middle(), 0.4, 14)
		"eat":
			Sfx.play("berry", a[0], 1, 0.8)
			fx.drops(a[0] + Vector3.UP * 0.3, Color(0.85, 0.2, 0.06), 16, 4, 0.06)
			if a[2]:
				Sfx.play("heal", a[0], -4, 1.4)
				fx.bits("glow", a[0] + Vector3.UP * 0.4, Color(0.6, 1, 0.4), {n = 16, speed = 2.6, size = 0.16, life = 1.0, grav = 1.5, spread = 40.0, radius = 0.5})
				hud.note(a[1], "Berries: healthier")
			else: hud.note(a[1], "Berries trampled")
		"vine": vine(a)
		"chip":
			if w.things.has(a[0]):
				Sfx.play("hit_tree", w.things[a[0]].at, -6, 1.3)
				fx.leaves(w.things[a[0]].at + Vector3.UP * 0.8, 7, 3, Color(0.4, 0.3, 0.2), Color(0.3, 0.45, 0.2), 0.11)
				fx.flash(w.things[a[0]].at + Vector3.UP * 0.8, Color(1, 0.95, 0.8), 0.6)
		"bite":
			if w.things.has(a[0]): Sfx.play("bite", w.things[a[0]].at, 0)
			if marks.has(a[0]): marks[a[0]].set_meta("bite", 1.0)
		"bend":
			Sfx.play("shard_hit", a[1], 2, 0.8)
			fx.drops(a[1], Color(0.7, 0.87, 0.95), 16, 5, 0.05)
			fx.rocks(a[1], 5, 4, 0.05)
		"mirror":
			if w.fighters.has(a[0]):
				Sfx.play("mirror", w.fighters[a[0]].middle(), 2)
				fx.flash(w.fighters[a[0]].middle() + w.fighters[a[0]].look() * 0.8, Color(0.75, 0.95, 1), 1.6)
		"toll":
			hud.note(a[0], "You owe the Bridge Troll: every attack costs you health")
			if w.fighters.has(a[0]): fx.flash(w.fighters[a[0]].middle(), Fx.GOLD, 1.8)
		"grab":
			hud.note(a[1], "Grabbed!")
			if w.fighters.has(a[1]):
				Sfx.play("grunt", w.fighters[a[1]].middle(), 2, 0.8)
				fx.dust(w.fighters[a[1]].global_position, 12, 3)
		"throw":
			if w.fighters.has(a[0]): Sfx.play("throw", w.fighters[a[0]].middle(), 3)
			if w.me and a[0] == w.me.slot:
				swing = 1.0; did = 3; did_i = 0
				kick += Vector3(-0.06, 0, 0)
			if w.fighters.has(a[1]):
				var v: Fighter = w.fighters[a[1]]
				fx.bits("streak", v.middle(), Color(1, 0.95, 0.85, 0.6), {n = 16, speed = 7.0, size = 0.05, life = 0.35, grav = 0.0, dir = -v.velocity.normalized(), spread = 10.0, radius = 0.7})
		"stomp":
			var g: Fighter = w.fighters.get(a[0])
			if g:
				Sfx.play("land_heavy", g.global_position, 3, 0.7)
				fx.quake(g.global_position, 3.5, 0.5)
				thud(g.global_position, 0.3, 16)
		"back":
			var v: Fighter = w.fighters.get(a[0])
			if v:
				Sfx.play("splash" if w.map == 3 else "land_heavy", v.middle(), 0)
				dust(v.global_position, 14, 3)
				if bodies.has(a[0]): bodies[a[0]].hold = 0.0
				if v == w.me: hud.note(a[0], Arena.HINTS[w.map])
		"map":
			hands_kind = -1
			for m in marks.values(): m.queue_free()
			for d in fx.stains: d.queue_free()
			fx.stains.clear()
			marks.clear()
		"break":
			hud.note(a[0], "Block broken!")
			if w.fighters.has(a[0]): Sfx.play("guard_break", w.fighters[a[0]].middle(), 2)
			if w.me and a[0] == w.me.slot: jolt(0.6)
		"dodge": hud.note(a[0], "Dodged!")

## A hit landed. How hard it feels follows the damage.
func struck(v: Fighter, a: Array) -> void:
	var by: Fighter = w.fighters.get(a[1])
	var mine := by != null and by == w.me
	if v.slow > 0.5 and v.root > 1.0: Sfx.play("creak", v.middle(), 0, 0.8)
	var heavy := clampf(float(a[2]) / 25.0, 0.1, 1)
	var at := v.middle()
	var close: bool = by != null and (a[3] as Vector3).distance_to(by.global_position) < 0.5
	if a[4]:
		fx.flash(at + (cam.global_position - at).normalized() * (float(v.def.radius) + 0.4), Color(0.6, 0.88, 1), 0.9 + heavy)
		Sfx.play("block", at, 0 if v == w.me or mine else -5)
	else:
		Sfx.play("hit_troll" if v.def.side == "troll" else "hit_tree", at, -9 + 10 * heavy, 1.2 - 0.3 * heavy)
		if heavy > 0.7: Sfx.play("hit_big", at, -2)
		if v != w.me:
			bleed(v, clampi(int(a[2]), 6, 30), a[3])
			if a[2] > 3.5 and by:
				var way := (at - (a[3] as Vector3)) * Vector3(1, 0, 1)
				var side := at + ((cam.global_position - at).normalized() * (float(v.def.radius) + 0.2) if mine else -way.normalized() * float(v.def.radius))
				fx.nature(by.def.id, side, Vector3.UP, int(5 + 12 * heavy), 3 + 4 * heavy)
				fx.dust(side, int(4 + 10 * heavy), 2 + 2 * heavy)
			if heavy > 0.6: fx.dust(at, 10, 4)
	if bodies.has(v.slot):
		bodies[v.slot].flash = 1.0
		if v != w.me and (close or heavy > 0.7): bodies[v.slot].hold = 0.04 + 0.08 * heavy
	if by and close and by != w.me and bodies.has(by.slot):
		bodies[by.slot].hold = 0.03 + 0.06 * heavy
	if mine:
		if close: hold = 0.03 + 0.06 * heavy
		jolt((0.42 if close else 0.12) * heavy + (0.08 if close else 0.0))
		Sfx.rumble(0.5 * heavy, 0.5 * heavy if close else 0.0, 0.12)
	if v == w.me:
		var from: Vector3 = cam.global_basis.inverse() * (a[3] - v.global_position)
		from.y = 0
		from = from.normalized() * (0.03 if a[4] else 0.03 + 0.1 * heavy)
		kick += Vector3(-from.z, 0, from.x)
		jolt(0.15 if a[4] else 0.25 + 0.45 * heavy)
		Sfx.rumble(0.4, 0.3 + 0.7 * heavy, 0.15 + 0.15 * heavy)

## Trolls bleed red; trees bleed golden sap.
func bleed(v: Fighter, n: int, from := Vector3.INF) -> void:
	var at := v.middle()
	if from != Vector3.INF:      # start on the side that was hit
		at += Vector3(from.x - at.x, 0, from.z - at.z).normalized() * (float(v.def.radius) + 0.1)
	var away := (v.middle() - at).normalized() if from != Vector3.INF else Vector3.UP
	fx.drops(at, blood(v), n, 3.5 + n * 0.12, 0.075, (Vector3.UP - away * 0.6).normalized(), 70.0)
	if v.def.side == "tree": fx.leaves(at, n / 5 + 1, 3.5, Body.SKIN[v.def.id], Color(0.55, 0.62, 0.25), 0.12)
	if n > 9: fx.stain(v.global_position + Vector3(randf_range(-0.9, 0.9), 0.3, randf_range(-0.9, 0.9)), "splat", blood(v), 0.5 + n * 0.035)

func blood(v: Fighter) -> Color:
	return Color(0.62, 0.02, 0.02) if v.def.side == "troll" else Color(0.95, 0.6, 0.08)

## What an arm does to the air when it strikes straight ahead. s is the arm: -1 left, 1 right, 0 both together.
func punch(f: Fighter, s: int, reach: float, big: bool) -> void:
	var col: Color = SWING.get(f.def.id, Color(0.85, 1, 0.65))
	var to: Node3D = cam if f == w.me else bodies.get(f.slot)
	if to == null: return
	# our own: from the fist straight on towards the crosshair
	var a := Vector3(0.05 * s, -0.2, -0.85)
	var b := Vector3(0, -0.02, -3.2)
	var r := 0.34
	if f != w.me:
		a = Vector3(float(f.def.radius) * 0.8 * s, float(f.def.height) * 0.66, -0.1)
		b = Vector3(0, float(f.def.height) * 0.64 + sin(f.pitch) * reach * 0.6, -reach * 0.95)
		r = float(f.def.radius) * 0.45 + 0.08
	if big: r *= 1.7
	if f == w.me: fx.wave(cam.to_global(a.lerp(b, 0.2)), 0.55 if big else 0.36, Color(col, 0.4), 0.2, -cam.global_basis.z)
	fx.thrust(to, a, b, r, Color(col, 0.55 if f == w.me else 0.85))
	fx.nature(f.def.id, to.to_global(a.lerp(b, 0.25 if f == w.me else 0.85)), f.look(), 10 if big else 5, 9)

## The swipe of a blow from above, or of a spin.
func swipe(f: Fighter, i: int, reach: float) -> void:
	var claws: bool = f.def.id in ["twisted_pine", "old_spruce", "birch", "frost_troll", "rowan"]
	var col: Color = SWING.get(f.def.id, Color(0.85, 1, 0.65))
	if f == w.me:
		fx.slash(cam, Vector3(0, -0.2, 0.05), 1.35, i, Color(col, 0.34 if i < 2 else 0.5), claws)
	elif bodies.has(f.slot):
		fx.slash(bodies[f.slot], Vector3.UP * float(f.def.height) * 0.62, reach * 0.85, i, Color(col, 0.75), claws, Vector3(f.pitch * 0.6, 0, 0))
