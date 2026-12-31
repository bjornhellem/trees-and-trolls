class_name Powers
extends RefCounted
## The abilities that belong to one fighter only. World calls in here; the host decides, clients only
## run move(), which is the same everywhere.

## An ability went off (host only).
static func fire(w: World, f: Fighter, d: Dictionary, a: int) -> void:
	var fwd := Basis(Vector3.UP, f.yaw) * Vector3.FORWARD
	var here := w.ground(f.global_position)
	match str(d.kind):
		"roll": w.add_thing("roll", f, a, w.ground(f.global_position + fwd * (f.rad() + 0.8)), f.yaw, d.r, d.time)
		"twister": w.add_thing("twister", f, a, w.ground(f.global_position + fwd * 1.5), f.yaw, d.r, d.time)
		"decoy": w.add_thing("decoy", f, a, here, f.yaw, 0.6, d.time, 1.0)
		"shroom": w.add_thing("shroom", f, a, w.ground(f.global_position + fwd * 2.6), f.yaw, d.r, d.time)
		"sapling":
			var mine := w.things.keys().filter(func(t): return w.things[t].kind == "sapling" and w.things[t].slot == f.slot and w.things[t].t < 90)
			if mine.size() >= 2: w.emit("gone", [mine[0]])
			w.add_thing("sapling", f, a, w.ground(f.global_position + fwd * 1.8), f.yaw, 0.5, d.time, d.hp)
		"wolves":
			for i in int(d.count):
				var side := Basis(Vector3.UP, f.yaw) * Vector3((i - 1) * 1.6, 0, -1.5)
				w.add_thing("wolf", f, a, w.ground(f.global_position + side), f.yaw, 0.5, d.time, d.hp)
		"cage":
			w.add_thing("cage", f, a, here, f.yaw, d.r, d.time)
			for v in w.fighters.values():
				if w.hostile(f, v):
					var gap := Vector2(v.global_position.x - here.x, v.global_position.z - here.z).length()
					if absf(gap - float(d.r)) < 1.6:      # standing where a tree comes up: knocked inside
						w.hurt(v, f, d.dmg, (here - v.global_position).normalized() * 11 + Vector3.UP * 4, {thing=true, stun=0.3}, Vector3.INF, false)
			var seed_: Dictionary = f.def.abilities[2]
			for i in 3:
				w.add_thing("sapling", f, 4, w.ground(here + Vector3(0, 0, 4.5).rotated(Vector3.UP, f.yaw + PI + (i - 1) * 2.1)), f.yaw, 0.5, d.time, seed_.hp)
		"grab":
			for v in w.in_front(f, d.range, d.arc):
				if v.held > 0 or v.dig_t > 0 or v.dodge_t > 0 or v.giant > 0: continue
				w.hurt(v, f, d.dmg, Vector3.ZERO, {thing=true})
				if v.alive:
					drop(w, v)
					v.held = 1.6
					v.held_by = f.slot
					v.act = 0
					v.set_solid()
					f.carry = 1.6
					w.emit("grab", [f.slot, v.slot])
				break
		"toll":
			var best := near(w, f, d.range, d.arc)
			if best:
				best.toll_t = d.time
				best.toll_by = f.slot
				best.toll_pay = d.pay
				w.emit("toll", [best.slot])
		"reel":
			var v := near(w, f, d.range, d.arc)
			if v:
				w.hurt(v, f, d.dmg, Vector3.ZERO, {stun=0.4, thing=true})
				var to := f.global_position - v.global_position
				v.velocity = Vector3(to.x, 0, to.z).normalized() * clampf((to.length() - f.rad() - v.rad()) * 3.4, 3, 30) + Vector3.UP * 3.5
				v.grounded = false
				w.emit("vine", [f.slot, v.slot, Vector3.ZERO])
			else:
				w.emit("vine", [f.slot, -1, f.eye() + f.look() * float(d.range)])
		"hook":
			if f.hook_t > 0: w.emit("vine", [f.slot, -1, f.eye() + f.velocity * f.hook_t])
		"avalanche": w.add_thing("avalanche", f, a, w.ground(f.global_position + fwd * 1.5), f.yaw, d.r, d.time)
		"ward": w.add_thing("ward", f, a, here, f.yaw, d.r, d.time)
		"berries":
			for i in 3:
				w.add_thing("bunch", f, a, w.ground(f.global_position + fwd.rotated(Vector3.UP, (i - 1) * 1.1) * 2.6), f.yaw + i, 0.6, d.time)
		"icicle":
			var v := near(w, f, d.range, d.arc)
			var at: Vector3 = v.global_position if v else Vector3.INF
			if v == null:
				var q := w.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(f.eye(), f.eye() + f.look() * float(d.range), 1))
				at = q.position if q else f.global_position + f.look() * Vector3(1, 0, 1) * float(d.range) * 0.6
			aim(w, f, d, w.ground(at), "icicle")
		"thunder": w.storms.append({f=f, d=d, n=int(d.count), t=0.0})
		"fault": w.faults.append({f=f, d=d, at=here, dir=fwd, n=int(d.count), t=0.0, done={}})

## The rival closest to where we look.
static func near(w: World, f: Fighter, reach: float, arc: float) -> Fighter:
	var best: Fighter = null
	var angle := deg_to_rad(arc)
	for v in w.fighters.values():
		if not w.hostile(f, v) or v.dig_t > 0 or v.dodge_t > 0: continue
		var to: Vector3 = v.middle() - f.eye()
		if to.length() < reach + v.rad() and f.look().angle_to(to) < angle and w.clear(f.eye(), v.middle()):
			angle = f.look().angle_to(to)
			best = v
	return best

## The cold creeps into somebody; at 100 they freeze solid.
static func chill(w: World, v: Fighter, much: float) -> void:
	if v.ice > 0 or v.chill < 0 or v.giant > 0 or not v.alive: return
	v.chill += much
	if v.chill < 100: return
	v.chill = -70.0
	v.ice = 1.5
	v.act = 0
	v.storm_t = 0.0
	v.blocking = false
	w.emit("freeze", [v.slot])

## Something will come down here in a moment: a mark on the ground gives people time to get away.
static func aim(w: World, f: Fighter, d: Dictionary, at: Vector3, what: String) -> void:
	w.strikes.append({f=f, d=d, at=at, t=float(d.wait), what=what})
	w.emit("aimed", [at, what, float(d.r), float(d.wait)])

static func run_strikes(w: World) -> void:
	for r in w.storms.duplicate():
		r.t -= Fighter.TICK
		if r.t > 0: continue
		r.t = r.d.every
		r.n -= 1
		if r.n < 0 or not is_instance_valid(r.f) or not r.f.alive:
			w.storms.erase(r)
			continue
		for v in w.fighters.values():
			if w.hostile(r.f, v): aim(w, r.f, r.d, w.ground(v.global_position), "bolt")
	for r in w.strikes.duplicate():
		r.t -= Fighter.TICK
		if r.t > 0: continue
		w.strikes.erase(r)
		w.emit("strike", [r.at, r.what, float(r.d.r)])
		if not is_instance_valid(r.f): continue
		for v in w.fighters.values():
			var to: Vector3 = v.global_position - r.at
			if w.hostile(r.f, v) and Vector2(to.x, to.z).length() < float(r.d.r) + v.rad() * 0.5 and (r.what == "bolt" or absf(to.y) < 3):
				w.hurt(v, r.f, r.d.dmg, Vector3(to.x, 0, to.z).normalized() * 3 + Vector3.UP * 4, {stun=0.25, thing=true, chill=r.d.get("chill", 0)}, r.at, r.d.has("cd"))

## A waxwing leaves the flock and dives at a rival.
static func send_bird(w: World, f: Fighter) -> void:
	for d in f.def.abilities:
		if d.kind != "flock": continue
		var v := near(w, f, d.range, d.arc)
		if v == null: return
		f.birds -= 1
		var at := f.eye() + Basis(Vector3.UP, f.yaw) * Vector3(1.2 if int(f.birds) % 2 else -1.2, 0.5, 0)
		w.launch(f, d, d, at, ((v.middle() - at).normalized() + Vector3.UP * 0.35).normalized() * float(d.speed), 0.0, v.slot)

## Whoever was carrying v lets go.
static func drop(w: World, v: Fighter) -> void:
	var by: Fighter = w.fighters.get(v.held_by)
	if by: by.carry = 0.0
	v.held = 0.0
	v.held_by = -1
	v.set_solid()

## Every tick for every living fighter (host only).
static func tick(w: World, f: Fighter) -> void:
	if f.held > 0 or f.held_by >= 0:
		var by: Fighter = w.fighters.get(f.held_by)
		if by == null or not by.alive or by.stun > 0:
			drop(w, f)
		else:
			# Up in front, where the carrier can see them; straight overhead when a wall is in the way.
			var front := by.global_position + Vector3.UP * by.tall() * 0.9 + Basis(Vector3.UP, by.yaw) * Vector3(0, 0, -1.7)
			f.global_position = front if w.clear(by.eye(), front + (front - by.eye()).normalized() * 1.2) else by.global_position + Vector3.UP * (by.tall() + 0.25)
			f.velocity = Vector3.ZERO
			var asked := by.carry < 1.3 and by.pressed & Fighter.ATTACK
			if asked or f.held <= Fighter.TICK or by.carry <= Fighter.TICK:
				var crash: float = by.def.abilities[1].get("crash", 14)
				drop(w, f)
				by.wait = 0.4
				var way := by.look()
				way.y = clampf(way.y, -0.5, 0.5)
				f.velocity = way.normalized() * 21 + Vector3.UP * 4.5
				f.stun = 0.6
				f.grounded = false
				f.thrown = 1.1
				f.thrown_by = by.slot
				f.last_by = by.slot
				f.last_t = 6.0
				f.crash = crash
				w.emit("throw", [by.slot, f.slot])
	elif f.thrown > 0:
		f.thrown -= Fighter.TICK
		var by: Fighter = w.fighters.get(f.thrown_by)
		var hit := f.is_on_wall()
		for v in w.fighters.values():
			if by and v != f and w.hostile(by, v) and v.middle().distance_to(f.middle()) < v.rad() + f.rad() + 0.4:
				w.hurt(v, by, f.crash, f.velocity * 0.5 + Vector3.UP * 3, {stun=0.4, thing=true})
				hit = true
		if hit:
			f.thrown = 0.0
			w.hurt(f, by, f.crash, Vector3.ZERO, {stun=0.5, thing=true})
			w.emit("boom", [f.middle(), "crash"])
		elif f.grounded and f.thrown < 0.9:
			f.thrown = 0.0
	# Breathing frost, and sliding on ice.
	if f.storm_t > 0 and w.tick % 6 == 0:
		for d in f.def.abilities:
			if d.kind != "breath": continue
			for v in w.in_front(f, d.range, d.arc): w.hurt(v, f, d.dmg, Vector3.ZERO, d)
	if f.skate_t > 0 and f.grounded and w.tick % 10 == 0:
		w.add_thing("ice", f, 3, w.ground(f.global_position), f.yaw, f.info(3).r, f.info(3).stay)
	# A sap bomb bursts.
	if f.sap_n >= 0 and f.sap_t <= 0:
		var by: Fighter = w.fighters.get(f.sap_by)
		var d: Dictionary = f.sap_d
		var size := f.sap_n
		f.sap_n = -1
		w.emit("boom", [f.middle(), "sap"])
		w.hurt(f, by, float(d.burst) + float(d.grow) * size, Vector3.UP * (3 + size), {stun=0.25, thing=true})
	# Coming up from below.
	if f.dug and f.dig_t <= 0:
		f.dug = false
		var d := f.info(5)
		w.emit("boom", [w.ground(f.global_position), "dig"])
		for v in w.fighters.values():
			var to: Vector3 = v.global_position - f.global_position
			if w.hostile(f, v) and Vector2(to.x, to.z).length() < float(d.range) + v.rad() and absf(to.y) < 3:
				to.y = 0
				w.hurt(v, f, d.dmg, to.normalized() * 6 + Vector3.UP * 11, {stun=0.5, thing=true}, Vector3.INF, false)
	# A giant's steps.
	if f.giant > 0 and f.grounded and f.pressed & 15:
		f.stomp -= Fighter.TICK
		if f.stomp <= 0:
			f.stomp = 0.5
			var d := f.info(5)
			w.emit("stomp", [f.slot])
			for v in w.fighters.values():
				var to: Vector3 = v.global_position - f.global_position
				if w.hostile(f, v) and Vector2(to.x, to.z).length() < float(d.range) + v.rad() and absf(to.y) < 1.5:
					w.hurt(v, f, d.dmg, Vector3.UP * 5, {thing=true}, Vector3.INF, false)

## Fault lines: one spike after another (host only).
static func run_faults(w: World) -> void:
	for r in w.faults.duplicate():
		r.t -= Fighter.TICK
		if r.t > 0: continue
		r.t = r.d.every
		r.n -= 1
		var next: Vector3 = r.at + r.dir * 1.6
		var land := w.ground(next)
		if r.n < 0 or not is_instance_valid(r.f) or absf(land.y - r.at.y) > 1.6 or not w.clear(r.at + Vector3.UP * 1.7, next + Vector3.UP * 1.7):
			w.faults.erase(r)
			continue
		r.at = land
		w.emit("spike", [land])
		for v in w.fighters.values():
			if w.hostile(r.f, v) and not r.done.has(v.slot) and Vector2(v.global_position.x - land.x, v.global_position.z - land.z).length() < 1.2 + v.rad() and absf(v.global_position.y - land.y) < 1.8:
				r.done[v.slot] = true
				w.hurt(v, r.f, r.d.dmg, Vector3.UP * 10 + r.dir * 2, {stun=0.35, thing=true})

## Boulders and whirlwinds travel the same way on every computer.
static func move(w: World, g: Dictionary) -> bool:
	var dir := Basis(Vector3.UP, g.yaw) * Vector3.FORWARD
	var up := Vector3.UP * maxf(0.9, float(g.r))
	var next: Vector3 = g.at + dir * float(g.speed) * Fighter.TICK
	if g.kind != "avalanche" and not w.clear(g.at + up, next + up + dir * float(g.r)):
		return false
	var land := w.ground(next)
	if land.y < next.y - 0.05:      # rolls down and falls, but does not climb walls
		g.drop = minf(14, g.get("drop", 0.0) + 20 * Fighter.TICK)
		next.y = maxf(land.y, next.y - g.drop * Fighter.TICK) if land != next else next.y - g.drop * Fighter.TICK
	else:
		g.drop = 0.0
		next.y = land.y
	g.at = next
	return next.y > float(w.arena.low)

## Every tick for one thing on the ground (host only).
static func run(w: World, id: int, g: Dictionary) -> void:
	var owner: Fighter = w.fighters.get(g.slot)
	match str(g.kind):
		"roll":
			for v in w.fighters.values():
				if v.alive and v.team != g.team and not g.done.has(v.slot) and v.middle().distance_to(g.at + Vector3.UP * g.r) < g.r + v.rad() + 0.5:
					g.done[v.slot] = true
					w.hurt(v, owner, g.d.dmg, Basis(Vector3.UP, g.yaw) * Vector3(0, 0, -11) + Vector3.UP * 6, {stun=0.4, thing=true})
		"twister":
			for v in w.fighters.values():
				var to: Vector3 = g.at - v.global_position
				if not v.alive or v.team == g.team or v.dig_t > 0 or v.giant > 0 or Vector2(to.x, to.z).length() > g.r + v.rad() or absf(to.y) > 5: continue
				if not g.done.has(v.slot):
					g.done[v.slot] = true
					w.hurt(v, owner, g.d.dmg, Vector3.ZERO, {thing=true})
				if v.dodge_t <= 0 and v.root <= 0:
					var carry := Basis(Vector3.UP, g.yaw) * Vector3.FORWARD * float(g.speed) + Vector3(to.x, 0, to.z) * 3
					v.velocity = Vector3(carry.x, 5.0 if -to.y < 3 else 0.0, carry.z)
					v.grounded = false
		"avalanche":
			for v in w.fighters.values():
				var to: Vector3 = Basis(Vector3.UP, g.yaw).inverse() * (v.global_position - g.at)
				if not v.alive or v.team == g.team or v.dig_t > 0 or v.giant > 0 or absf(to.x) > float(g.r) + v.rad() or absf(to.z) > 1.8 or to.y < -2 or to.y > 2.5: continue
				if not g.done.has(v.slot):
					g.done[v.slot] = true
					w.hurt(v, owner, g.d.dmg, Vector3.ZERO, {thing=true}, g.at, g.charge)
				if v.dodge_t <= 0 and v.ice <= 0 and v.chill >= 0:
					var way := Basis(Vector3.UP, g.yaw) * Vector3.FORWARD * float(g.speed)
					v.velocity = Vector3(way.x, maxf(v.velocity.y, 1.0), way.z)
					v.grounded = false
					chill(w, v, 140 * Fighter.TICK)
		"ward":
			for v in w.fighters.values():
				var to: Vector3 = v.global_position - g.at
				if not v.alive or v.team == g.team or v.dig_t > 0 or v.held > 0 or absf(to.y) > 4 or Vector2(to.x, to.z).length() > float(g.r) + v.rad(): continue
				var out := Vector3(to.x, 0, to.z).normalized() if Vector2(to.x, to.z).length() > 0.1 else Basis(Vector3.UP, g.yaw) * Vector3.FORWARD
				if not g.done.has(v.slot):
					g.done[v.slot] = true
					w.hurt(v, owner, g.d.dmg, Vector3.ZERO, {thing=true}, g.at, g.charge)
				v.dash_t = 0.0
				v.hook_t = 0.0
				v.velocity = Vector3(out.x * 9, v.velocity.y, out.z * 9)
		"bunch":
			for v in w.fighters.values():
				if not v.alive or v.dig_t > 0 or v.global_position.distance_to(g.at) > 0.75 + v.rad(): continue
				var friend: bool = v.team == g.team
				if friend and v.hp >= float(v.def.hp): continue
				if friend: v.hp = minf(v.def.hp, v.hp + float(g.d.heal))
				w.emit("eat", [g.at, v.slot, friend])
				g.t = 0.0
				break
		"shroom":
			for v in w.fighters.values():
				if v.alive and v.team != g.team and g.t < g.done.get(v.slot, 99.0) - 0.8 and v.global_position.distance_to(g.at) < g.r + v.rad() + 0.3:
					g.done[v.slot] = g.t
					w.hurt(v, owner, g.d.dmg, Vector3.ZERO, {thing=true})
		"sapling":
			if g.beat > 0: return
			var d: Dictionary = g.d
			var from: Vector3 = g.at + Vector3.UP * 1.1
			g.beat = d.every
			var best := closest(w, g, from, d.range, true)
			if best and owner:
				var to := best.middle() - from
				w.launch(owner, d, d, from, (to + best.velocity * to.length() / float(d.speed) * 0.6).normalized() * float(d.speed), 0.0)
		"wolf":
			var prey := closest(w, g, g.at + Vector3.UP * 0.6, 60, false)
			g.turn = maxf(0, g.get("turn", 0.0) - Fighter.TICK)
			if prey:
				var to: Vector3 = prey.global_position - g.at
				to.y = 0
				if to.length() < prey.rad() + 1.0:
					if g.beat <= 0:
						g.beat = 0.8
						if absf(prey.global_position.y - g.at.y) < 2.0:
							w.hurt(prey, owner, g.d.dmg, Vector3.ZERO, {thing=true}, g.at, false)
							w.emit("bite", [id])
				else:
					var y := atan2(-to.x, -to.z)
					if g.turn > 0: y += g.side
					var dir := Basis(Vector3.UP, y) * Vector3.FORWARD
					var next: Vector3 = g.at + dir * 8.5 * Fighter.TICK
					var land := w.ground(next)
					if not w.clear(g.at + Vector3.UP * 0.8, g.at + Vector3.UP * 0.8 + dir * 1.0) or land == next and absf(next.y) > 0.01:
						if g.turn <= 0: g.side = [-1.2, 1.2].pick_random()
						else: g.side = -g.side * 1.3
						g.turn = 0.5
					else:
						g.at = Vector3(next.x, lerpf(g.at.y, land.y, 0.3), next.z)
					g.yaw = y
			if w.tick % 6 == id % 6:
				w.emit("move", [id, g.at, g.yaw])

static func closest(w: World, g: Dictionary, from: Vector3, reach: float, sight: bool) -> Fighter:
	var best: Fighter = null
	for v in w.fighters.values():
		if not v.alive or v.team == g.team or v.veil > 0 or v.dig_t > 0: continue
		var gap := from.distance_to(v.middle())
		if gap < reach and (not sight or w.clear(from, v.middle())):
			reach = gap
			best = v
	return best

## Wolves, saplings and decoys can be hit.
static func strike(w: World, id: int, dmg: float) -> void:
	var g: Dictionary = w.things[id]
	g.hp -= dmg
	if g.hp > 0:
		w.emit("chip", [id])
		return
	if g.kind == "decoy":
		var owner: Fighter = w.fighters.get(g.slot)
		w.emit("boom", [g.at + Vector3.UP, "decoy"])
		for v in w.fighters.values():
			var to: Vector3 = v.global_position - g.at
			if v.alive and v.team != g.team and to.length() < float(g.d.range) + v.rad():
				to.y = 0
				w.hurt(v, owner, g.d.dmg, to.normalized() * 9 + Vector3.UP * 4, {stun=0.3, thing=true})
	w.emit("gone", [id])
