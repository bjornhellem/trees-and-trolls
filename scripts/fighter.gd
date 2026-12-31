class_name Fighter
extends CharacterBody3D
## One fighter. step() runs one tick from one command. The host runs it for everyone; a client
## runs it for its own fighter too, so movement responds at once (world.fire does nothing there).
enum { FWD = 1, BACK = 2, LEFT = 4, RIGHT = 8, JUMP = 16, BLOCK = 32, DODGE = 64, ATTACK = 128, A1 = 256, A2 = 512, A3 = 1024, ULT = 2048, TORCH = 4096 }
const GRAVITY := 22.0
const DODGE_TIME := 0.28
const DODGE_SPEED := 14.0
const TICK := 1.0 / 60.0
const N := 50            # floats per fighter in a snapshot

var world
var slot := 0
var peer := 0            # 0 is a bot
var pname := ""
var kind := 0
var next_kind := 0
var team := 0
var camp := 0             # the side somebody chose for "Every fighter": 0 trolls, 1 trees
var def: Dictionary
var kills := 0
var brain = null

# Everything below is sent in snapshots.
var alive := false
var hp := 0.0
var guard := 100.0
var ult := 0.0
var yaw := 0.0
var pitch := 0.0
var grounded := false
var jumps := 0
var blocking := false
var dodge_t := 0.0
var dodge_cd := 0.0
var stun := 0.0
var slow := 0.0
var cds: Array[float] = [0.0, 0.0, 0.0]
var act := 0             # 1 attack, 2-4 abilities, 5 ultimate, 6 ground slam, 7 dash attack
var act_t := 0.0
var wait := 0.0          # pause before the next action
var combo := 0
var combo_t := 0.0
var dash_t := 0.0
var storm_t := 0.0       # breathing frost
var root := 0.0          # held in place, but still able to fight
var armor_t := 0.0
var heal_t := 0.0
var fear := 0.0          # cannot attack or block
var held := 0.0          # lifted up by a rival
var held_by := -1
var carry := 0.0         # holding a rival up
var giant := 0.0
var veil := 0.0          # hard to see
var sap_t := 0.0
var fly_t := 0.0
var hook_t := 0.0
var toll_t := 0.0
var dig_t := 0.0
var torch := false       # lit, on maps that are dark
var chill := 0.0         # 100 is frozen; below 0 the cold does not bite for a while
var ice := 0.0           # frozen solid
var skate_t := 0.0
var birds := 0.0         # waxwings around us
var birds_t := 0.0
var acts := 0            # counts finished actions, so views can animate them

# Host: commands waiting to run. Drawing: last two positions.
var queue: Array = []
var last_seq := 0
var idle_ticks := 0
var prev_pos := Vector3.ZERO
var shape: CollisionShape3D
var last_by := -1   # who gets the credit for a fall
var last_t := 0.0
var cold := 0.0
var pressed := 0
var thrown := 0.0
var thrown_by := -1
var crash := 0.0
var sap_n := -1          # shards landed since the sap bomb stuck, -1 is no bomb
var sap_by := -1
var sap_d := {}
var toll_by := -1
var toll_pay := 0.0
var dug := false
var stomp := 0.0
var grown := false

func setup(k: int) -> void:
	kind = k
	def = Cfg.fighters[k]
	if shape == null:
		shape = CollisionShape3D.new()
		add_child(shape)
	var c := CapsuleShape3D.new()
	c.radius = def.radius
	c.height = def.height
	shape.shape = c
	shape.position.y = def.height / 2.0
	floor_max_angle = deg_to_rad(50)
	floor_snap_length = 0.3

func spawn(p: Vector3, y: float) -> void:
	alive = true
	hp = def.hp
	guard = 100.0
	yaw = y
	pitch = 0.0
	velocity = Vector3.ZERO
	dodge_t = 0.0; dodge_cd = 0.0; stun = 0.0; slow = 0.0; act = 0; act_t = 0.0
	wait = 0.0; combo = 0; combo_t = 0.0; dash_t = 0.0; storm_t = 0.0
	root = 0.0; armor_t = 0.0; heal_t = 0.0; last_by = -1
	fear = 0.0; held = 0.0; held_by = -1; carry = 0.0; giant = 0.0; veil = 0.0; sap_t = 0.0; sap_n = -1; fly_t = 0.0
	hook_t = 0.0; toll_t = 0.0; dig_t = 0.0; dug = false; thrown = 0.0
	chill = 0.0; ice = 0.0; skate_t = 0.0; birds = 0.0; birds_t = 0.0
	torch = world != null and Arena.dark(world.map)
	resize()
	cds = [0.0, 0.0, 0.0]
	blocking = false
	global_position = p
	prev_pos = p
	set_solid()

func set_solid() -> void:
	var here := alive and dig_t <= 0 and held <= 0
	collision_layer = 2 if here else 0
	collision_mask = 3 if here else 1

## Giants are bigger in every way.
func bulk() -> float:
	return 1.5 if giant > 0 else 1.0

func rad() -> float:
	return float(def.radius) * bulk()

func tall() -> float:
	return float(def.height) * bulk()

func resize() -> void:
	grown = giant > 0
	var c: CapsuleShape3D = shape.shape
	c.radius = rad()
	c.height = tall()
	shape.position.y = tall() / 2.0

func eye() -> Vector3:
	return global_position + Vector3.UP * float(def.eye) * bulk()

func middle() -> Vector3:
	return global_position + Vector3.UP * (0.3 if dig_t > 0 else tall() * 0.55)

func look() -> Vector3:
	return Basis.from_euler(Vector3(pitch, yaw, 0)) * Vector3.FORWARD

func info(a: int) -> Dictionary:
	match a:
		1: return def.attack
		6: return def.slam
		7: return def.rush
	return def.abilities[a - 2]

## The torch gives light: not while hidden or underground.
func shines() -> bool:
	return torch and alive and veil <= 0 and dig_t <= 0

func big() -> bool:
	return float(def.radius) > 0.7

func step(bits: int, y: float, p: float, dt: float) -> void:
	yaw = y
	pitch = clampf(p, -1.5, 1.5)
	pressed = bits
	if not alive:
		return
	if bits & TORCH and world and Arena.dark(world.map):
		torch = not torch
	dodge_t = maxf(0, dodge_t - dt); dodge_cd = maxf(0, dodge_cd - dt)
	stun = maxf(0, stun - dt); slow = maxf(0, slow - dt); wait = maxf(0, wait - dt)
	dash_t = maxf(0, dash_t - dt); storm_t = maxf(0, storm_t - dt)
	root = maxf(0, root - dt); armor_t = maxf(0, armor_t - dt); heal_t = maxf(0, heal_t - dt)
	fear = maxf(0, fear - dt); held = maxf(0, held - dt); carry = maxf(0, carry - dt); giant = maxf(0, giant - dt)
	veil = maxf(0, veil - dt); sap_t = maxf(0, sap_t - dt); toll_t = maxf(0, toll_t - dt)
	fly_t = maxf(0, fly_t - dt); ice = maxf(0, ice - dt); skate_t = maxf(0, skate_t - dt); birds_t = maxf(0, birds_t - dt)
	chill = move_toward(chill, 0, (9 if chill > 0 else 14) * dt)
	if birds_t <= 0: birds = 0.0
	if dig_t > 0:
		dig_t = maxf(0, dig_t - dt)
		if bits & ATTACK and dig_t < 2.4:      # come up early
			dig_t = 0.0
		if dig_t <= 0:
			set_solid()
			velocity.y = 9.0
			grounded = false
			wait = 0.3
	if grown != (giant > 0):
		resize()
	for i in 3:
		cds[i] = maxf(0, cds[i] - dt)
	if held > 0:
		act = 0
		blocking = false
		velocity = Vector3.ZERO
		grounded = false
		return
	if fear > 0:
		bits &= ~(ATTACK | BLOCK | A1 | A2 | A3 | ULT)
		act = 0 if act != 6 else act
	if carry > 0 or dig_t > 0:
		bits &= ~(ATTACK | BLOCK | A1 | A2 | A3 | ULT | (DODGE | JUMP if dig_t > 0 else 0))
	if combo_t > 0:
		combo_t -= dt
		if combo_t <= 0:
			combo = 0
	if stun > 0 or ice > 0:
		bits = 0
		skate_t = 0.0
		act = 0
		storm_t = 0.0
		heal_t = 0.0
		hook_t = 0.0
		fly_t = minf(fly_t, 0.0) if stun > 0.5 else fly_t
	if root > 0 or heal_t > 0:
		bits &= ~(FWD | BACK | LEFT | RIGHT | JUMP | DODGE)
	if act == 6:
		bits = 0
	blocking = bits & BLOCK != 0 and act == 0 and storm_t <= 0 and dodge_t <= 0 and dash_t <= 0
	if not blocking:
		guard = minf(100, guard + 16 * dt)

	var dir := Vector3(int(bits & RIGHT != 0) - int(bits & LEFT != 0), 0, int(bits & BACK != 0) - int(bits & FWD != 0))
	dir = (Basis(Vector3.UP, yaw) * dir).normalized()
	if bits & DODGE and dodge_cd <= 0 and dash_t <= 0:
		var d := dir if dir != Vector3.ZERO else Basis(Vector3.UP, yaw) * Vector3.BACK
		dodge_t = DODGE_TIME
		dodge_cd = def.dodge_cd
		act = 0
		velocity.x = d.x * DODGE_SPEED
		velocity.z = d.z * DODGE_SPEED
	elif dodge_t <= 0 and dash_t <= 0:
		var top: float = def.speed
		if dig_t > 0: top = 12.0
		if carry > 0: top *= 0.8
		if skate_t > 0: top = 12.5
		if blocking: top *= 0.45
		if bits & BACK: top *= 0.75       # nobody outruns a charge while walking backwards
		if slow > 0: top *= 0.5
		if act == 1 and def.attack.has("lunge"): top = maxf(top, float(def.attack.lunge) * (0.6 if slow > 0 else 1.0)) if bits & FWD else top
		elif act != 0 or storm_t > 0: top *= 0.7
		var flat := Vector3(velocity.x, 0, velocity.z)
		if world: top *= Arena.wade(world.map, global_position)
		var want := dir * top
		if world: want += Arena.current(world.map, global_position)
		# Faster than walking means we were launched: slide instead of stopping at once.
		var rate := (22.0 if grounded else 6.0) if flat.length() > top + 1.0 or stun > 0 else push_rate(bits, dir)
		if grounded and world and world.icy(self): rate *= 0.14
		flat = flat.move_toward(want, rate * dt)
		velocity.x = flat.x
		velocity.z = flat.z
	if grounded:
		jumps = 0
	if bits & JUMP and jumps < int(def.jumps) and (grounded or int(def.jumps) > 1):
		velocity.y = def.jump
		jumps += 1
		grounded = false
	elif not grounded and jumps == 0:
		jumps = 1
	if fly_t > 0:            # go where you look; jump rises
		var way := Vector3(int(bits & RIGHT != 0) - int(bits & LEFT != 0), 0, int(bits & BACK != 0) - int(bits & FWD != 0))
		way = Basis.from_euler(Vector3(pitch, yaw, 0)) * way
		if bits & JUMP: way.y += 1.0
		if global_position.y > 9: way.y = minf(way.y, -0.2)
		velocity.y = move_toward(velocity.y, clampf(way.y, -1, 1) * 9.0 + (1.5 if grounded else 0.0), 40 * dt)
	elif hook_t > 0:
		hook_t = maxf(0, hook_t - dt)
		if hook_t <= 0 or (is_on_wall() and hook_t < 0.9 * dash_t + 1):
			hook_t = 0.0
			dash_t = 0.0
			velocity = velocity * 0.35 + Vector3.UP * 5
	else:
		velocity.y -= GRAVITY * dt
	if act == 6:
		velocity = Vector3(velocity.x * 0.9, -24, velocity.z * 0.9)
	var fall := velocity.y
	var flying := not grounded
	move_and_slide()
	grounded = is_on_floor()
	if world and world.bouncy(self):
		velocity.y = 14.0
		grounded = false
		jumps = 1
		return
	if grounded and flying and fall < -5 and dodge_t <= 0 and dash_t <= 0:
		velocity.x *= float(def.land)       # the legs take the landing, then you pick up speed again
		velocity.z *= float(def.land)

	# Specials on the attack button: falling is a ground slam, dodging or dashing forward is a dash attack.
	if bits & ATTACK and fly_t <= 0 and act == 0 and wait <= 0 and stun <= 0 and storm_t <= 0:
		var ahead := Vector3(velocity.x, 0, velocity.z).normalized().dot(Basis(Vector3.UP, yaw) * Vector3.FORWARD)
		if (dodge_t > 0 or dash_t > 0) and ahead > 0.6 and root <= 0:
			act = 7
			act_t = def.rush.windup
			dodge_t = 0.0
			hook_t = 0.0
			dash_t = act_t + 0.05
			velocity = Basis(Vector3.UP, yaw) * Vector3.FORWARD * float(def.rush.speed)
		elif not grounded and velocity.y < -4 and dodge_t <= 0 and dash_t <= 0 and (def.attack.kind == "melee" or pitch < -0.7):
			act = 6         # shooters look down to slam, so they can still shoot in the air
			act_t = 0.0
	if act == 6:
		act_t += dt
		if grounded or act_t > 2.0:
			finish(dir)
		return
	if act == 0 and not blocking and wait <= 0 and stun <= 0 and storm_t <= 0 and dodge_t <= 0:
		var a := 0
		if bits & ULT and ult >= 100: a = 5
		elif bits & A1 and cds[0] <= 0: a = 2
		elif bits & A2 and cds[1] <= 0: a = 3
		elif bits & A3 and cds[2] <= 0: a = 4
		elif bits & ATTACK and not (def.attack.kind == "melee" and not grounded and velocity.y <= 1 and velocity.y >= -4):
			a = 1           # near the top of a jump, wait a moment: it becomes a slam
		if a:
			act = a
			act_t = info(a).windup
			veil = 0.0      # attacking gives you away
	if act != 0:
		act_t -= dt
		if act_t <= 0:
			finish(dir)

## How fast we may change speed: heavy fighters need longer to get going and to stop.
func push_rate(bits: int, dir: Vector3) -> float:
	if act == 1 and bits & FWD and def.attack.has("lunge"):
		return 70.0
	if not grounded:
		return def.air
	return def.brake if dir == Vector3.ZERO else def.accel

func finish(dir: Vector3) -> void:
	var a := act
	var d := info(a)
	act = 0
	acts += 1
	if a == 1:
		wait = float(d.gap) * (0.45 if fly_t > 0 else 1.0)
		var i := combo
		combo = (combo + 1) % (d.combo as Array).size()
		combo_t = 0.9
		if combo == 0:
			wait += 0.25
		world.fire(self, a, i)
		return
	wait = 0.25
	if a >= 6:
		wait = 0.45
		dash_t = 0.0
		# The longer the fall, the harder the slam.
		world.fire(self, a, int(100 * minf(1.8, 0.8 + act_t * 2.0)) if a == 6 else 100)
		return
	if a == 5:
		ult = 0.0
	else:
		cds[a - 2] = d.cd
	if d.kind == "dash":
		var v := dir if dir != Vector3.ZERO else Basis(Vector3.UP, yaw) * Vector3.FORWARD
		dash_t = d.time
		velocity = v * float(d.speed) + Vector3.UP * 2.0
	elif d.kind == "hook":
		var to: Vector3 = world.hook_point(self, d.range)
		if to == Vector3.INF:
			cds[a - 2] = 0.8             # nothing to hold on to
		else:
			to -= middle()
			hook_t = to.length() / float(d.speed)
			dash_t = hook_t
			velocity = to.normalized() * float(d.speed)
			grounded = false
			jumps = 1
	elif d.kind == "giant":
		giant = d.time
		resize()
	elif d.kind == "decoy":
		veil = d.veil
	elif d.kind == "fly":
		fly_t = d.time
		velocity.y = 7.0
		grounded = false
	elif d.kind == "dig":
		dig_t = d.time
		dug = true
		set_solid()
	elif d.kind == "breath":
		storm_t = d.time
	elif d.kind == "skate":
		skate_t = d.time
	elif d.kind == "flock":
		birds = d.count
		birds_t = d.time
	elif d.kind == "armor":
		armor_t = d.time
	elif d.kind == "heal":
		heal_t = d.time
	world.fire(self, a, 0)

func pack() -> PackedFloat32Array:
	var q := global_position
	var v := velocity
	return PackedFloat32Array([slot, float(alive), q.x, q.y, q.z, v.x, v.y, v.z, yaw, pitch, hp, guard, ult, float(grounded), jumps,
		float(blocking), dodge_t, dodge_cd, stun, slow, cds[0], cds[1], cds[2], act, act_t, wait, combo + combo_t / 10.0, dash_t, storm_t, acts, root, armor_t, heal_t,
		fear, held, held_by, carry, giant, veil, sap_t, fly_t, hook_t, toll_t, dig_t, float(torch), chill, ice, skate_t, birds, birds_t])

func unpack(a: PackedFloat32Array, o: int, own: bool) -> void:
	var was := alive
	alive = a[o + 1] > 0.5
	if was != alive:
		set_solid()
	global_position = Vector3(a[o + 2], a[o + 3], a[o + 4])
	velocity = Vector3(a[o + 5], a[o + 6], a[o + 7])
	if not own:
		yaw = a[o + 8]
		pitch = a[o + 9]
	hp = a[o + 10]; guard = a[o + 11]; ult = a[o + 12]
	grounded = a[o + 13] > 0.5
	jumps = int(a[o + 14])
	blocking = a[o + 15] > 0.5
	dodge_t = a[o + 16]; dodge_cd = a[o + 17]; stun = a[o + 18]; slow = a[o + 19]
	cds = [a[o + 20], a[o + 21], a[o + 22]]
	act = int(a[o + 23]); act_t = a[o + 24]; wait = a[o + 25]
	combo = int(a[o + 26]); combo_t = (a[o + 26] - combo) * 10.0
	dash_t = a[o + 27]; storm_t = a[o + 28]; acts = int(a[o + 29])
	root = a[o + 30]; armor_t = a[o + 31]; heal_t = a[o + 32]
	var solid := dig_t > 0 or held > 0
	fear = a[o + 33]; held = a[o + 34]; held_by = int(a[o + 35]); carry = a[o + 36]; giant = a[o + 37]; veil = a[o + 38]
	sap_t = a[o + 39]; fly_t = a[o + 40]; hook_t = a[o + 41]; toll_t = a[o + 42]; dig_t = a[o + 43]
	torch = a[o + 44] > 0.5
	chill = a[o + 45]; ice = a[o + 46]; skate_t = a[o + 47]; birds = a[o + 48]; birds_t = a[o + 49]
	if solid != (dig_t > 0 or held > 0):
		set_solid()
	if grown != (giant > 0):
		resize()
