class_name Bot
extends RefCounted
## A simple opponent: walk to the nearest rival, keep the right distance, attack, sometimes block or dodge.
var f: Fighter
var target: Fighter = null
var think := 0.0
var strafe := 1
var guard_t := 0.0
var stuck := 0.0
var turn := 0.0
var err := Vector2.ZERO
var seen := -1
var charge := 0.0
var away := 0.0
var goal := Vector3.INF     # where to look for somebody in the dark
var mood := 0.0             # until we change our mind about the torch
var sneaky := false

func _init(fighter: Fighter) -> void:
	f = fighter

func command(w, dt: float) -> Array:
	var c := decide(w, dt)
	if Arena.dark(w.map):      # some of the time without a torch
		mood -= dt
		if mood <= 0:
			mood = randf_range(6, 14)
			sneaky = randf() < 0.45
		if f.torch == sneaky: c[0] |= Fighter.TORCH
	return c

## Nobody in sight: go where we last saw somebody, then wander.
func search(w, dt: float) -> Array:
	var to := goal - f.global_position
	if goal == Vector3.INF or Vector2(to.x, to.z).length() < 2.0:
		goal = Vector3(randf_range(-17, 17), 0, randf_range(-17, 17))
		to = goal - f.global_position
	var y := lerp_angle(f.yaw, atan2(-to.x, -to.z), minf(1, 5 * dt))
	stuck = stuck + dt if Vector2(f.velocity.x, f.velocity.z).length() < 1.0 else 0.0
	var bits := int(Fighter.FWD)
	if stuck > 0.4:
		stuck = 0.0
		turn = 0.8
		strafe = [-1, 1].pick_random()
		bits |= Fighter.JUMP
		if randf() < 0.3: goal = Vector3.INF
	if turn > 0: bits |= Fighter.LEFT if strafe < 0 else Fighter.RIGHT
	return [bits, y, 0.0]

func decide(w, dt: float) -> Array:
	think -= dt
	guard_t -= dt
	turn -= dt
	if think <= 0 or target == null or not is_instance_valid(target) or not target.alive:
		think = randf_range(0.4, 0.9)
		strafe = [-1, 0, 1].pick_random()
		err = Vector2(randfn(0, 0.045), randfn(0, 0.03)) * (2.0 if f.def.attack.kind == "shot" else 1.0)      # shooting is hard for people too
		target = null
		var best := INF
		for o in w.fighters.values():
			if w.hostile(f, o) and o.dig_t <= 0 and w.seen(f, o) and (o.global_position.distance_to(f.global_position) < 5 or not Arena.dark(w.map) or w.clear(f.eye(), o.middle())) and f.global_position.distance_to(o.global_position) < best:
				best = f.global_position.distance_to(o.global_position)
				target = o
	if target == null:
		return search(w, dt) if Arena.dark(w.map) else [0, f.yaw, 0.0]
	goal = target.global_position
	if f.dig_t > 0:        # chase underground, come up right below
		var there := target.global_position - f.global_position
		return [Fighter.FWD | (Fighter.ATTACK if Vector2(there.x, there.z).length() < 2.5 else 0), atan2(-there.x, -there.z), 0.0]
	var shooter: bool = f.def.attack.kind == "shot"
	var to := target.middle() - f.eye()
	if target.veil > 0:     # fooled by the decoy
		for g in w.things.values():
			if g.kind == "decoy" and g.slot == target.slot: to = g.at + Vector3.UP * 1.2 - f.eye()
	away -= dt
	if away > 0:            # hook away from a rival who is too close
		return [Fighter.A2 if away < 0.25 else 0, lerp_angle(f.yaw, atan2(to.x, to.z) + 0.5, 0.35), 0.25]
	var dist := to.length()
	var gap := dist - f.rad() - target.rad()
	if shooter:
		to += target.velocity * dist / float(f.def.attack.speed) * 0.7
	var y := lerp_angle(f.yaw, atan2(-to.x, -to.z) + err.x, minf(1, 9 * dt))
	var p := lerpf(f.pitch, atan2(to.y, Vector2(to.x, to.z).length()) + err.y, minf(1, 9 * dt))
	var facing := absf(angle_difference(f.yaw, atan2(-to.x, -to.z))) < 0.2
	var sees: bool = w.clear(f.eye(), target.middle())

	var bits := 0
	var near := 9.0 if shooter else 1.6
	var far := 17.0 if shooter else 1.6
	if gap > far or not sees: bits |= Fighter.FWD
	elif gap < near and shooter: bits |= Fighter.BACK
	if (shooter or gap < 6) and turn <= 0:
		bits |= Fighter.LEFT if strafe < 0 else (Fighter.RIGHT if strafe > 0 else 0)
	# Bumped into something: hop, then walk around it.
	var moving := Vector2(f.velocity.x, f.velocity.z).length()
	stuck = stuck + dt if bits & 15 and moving < 1.0 and f.stun <= 0 and gap > 2 else 0.0
	if stuck > 0.25:
		stuck = 0.0
		turn = 0.8
		strafe = [-1, 1].pick_random()
		bits |= Fighter.JUMP
	if turn > 0:
		bits = (bits & ~3) | (Fighter.LEFT if strafe < 0 else Fighter.RIGHT)

	# React to a windup once: maybe block, maybe dodge.
	if target.act != 0 and target.acts != seen and gap < (16.0 if target.act > 1 else 4.0):
		seen = target.acts
		var r := randf()
		if r < 0.3: guard_t = 0.5
		elif r < 0.45: bits |= Fighter.DODGE | (Fighter.LEFT if strafe < 0 else Fighter.RIGHT)
	if guard_t > 0 and f.guard > 25:
		return [careful(w, bits, y) | Fighter.BLOCK, y, p]
	if not facing or not sees or target.armor_t > 0.1:      # do not hit a mirror
		return [careful(w, bits, y), y, p]
	# Now and then: charge in with a dash attack, or jump and slam.
	charge -= dt
	if not shooter and f.act == 0 and f.stun <= 0 and randf() < 0.7 * dt:
		if gap > 2.5 and gap < 6 and f.dodge_cd <= 0:
			bits = Fighter.FWD | Fighter.DODGE
			charge = 0.25
		elif gap < 3.5 and f.grounded: bits |= Fighter.JUMP
	if charge > 0: return [careful(w, bits | Fighter.ATTACK, y), y, p]
	if f.ult >= 100 and gap < {"cage": 5.0, "giant": 9.0, "zone": 5.0, "avalanche": 12.0}.get(f.def.abilities[3].kind, 16.0): bits |= Fighter.ULT
	for i in 3:
		var d: Dictionary = f.def.abilities[i]
		if f.cds[i] > 0 or randf() > 2.0 * dt:
			continue
		var good := false
		match str(d.kind):
			"shot": good = gap > 3 and gap < 22
			"hook":
				if gap < 4:
					away = 0.45
			"roll": good = gap > 3 and gap < 18
			"grab": good = gap < float(d.range) * 0.85
			"decoy": good = gap < 8 and f.hp < float(f.def.hp) * 0.9
			"twister": good = gap > 2 and gap < 15
			"shroom": good = gap < 9
			"fault": good = gap < 12 and target.grounded
			"toll": good = gap < 13
			"reel": good = gap > 4 and gap < 13
			"sapling": good = gap < 12
			"heal": good = f.hp < float(f.def.hp) * 0.6 and (gap > 5 or f.hp < float(f.def.hp) * 0.35)
			"armor": good = gap < 3 or (target.def.attack.kind == "shot" and gap < 18)
			"zone": good = gap < float(d.r) * 0.7
			"breath": good = gap < 5
			"skate": good = gap > 5
			"icicle": good = gap < 15 and (target.ice > 0 or randf() < 0.5)
			"flock": good = gap < 18
			"berries": good = f.hp < float(f.def.hp) * 0.75
			"ward": good = gap < 2.5
			"trap": good = gap < 8
			"wall": good = gap > 6 and gap < 14 and target.def.attack.kind == "shot" and randf() < 0.15
			_: good = gap < float(d.get("range", 4)) * 0.85
		if good: bits |= Fighter.A1 << i
	if gap < (28.0 if shooter else float(f.def.attack.range) * 0.9): bits |= Fighter.ATTACK
	return [careful(w, bits, y), y, p]

## Do not walk or dodge over an edge.
func careful(w, bits: int, y: float) -> int:
	if not w.arena.get("pit", false) or bits & 15 == 0:
		return bits
	var dir := Vector3(int(bits & Fighter.RIGHT != 0) - int(bits & Fighter.LEFT != 0), 0, int(bits & Fighter.BACK != 0) - int(bits & Fighter.FWD != 0))
	dir = (Basis(Vector3.UP, y) * dir).normalized()
	var at := f.global_position + dir * (4.5 if bits & Fighter.DODGE else 2.0) + Vector3.UP
	if w.clear(at, at + Vector3.DOWN * 4.0):
		strafe = -strafe if strafe else 1
		return bits & ~(15 | Fighter.DODGE | Fighter.JUMP)
	return bits
