class_name World
extends Node3D
## The match: fighters, hits, projectiles, rounds, and keeping clients in step with the host.
signal happened(type: String, a: Array)
enum { COUNTDOWN, FIGHT, ROUND_END, MATCH_END }
const WINS := 3
const ROUND_TIME := 120.0
const DT := 1.0 / 60.0

var training := false
var map := 0             # 0 grey test map, 1-4 nature, 5 training ground
var random_map := false
var arena := {}          # what Arena.build made
var things := {}         # id -> zones, traps and root walls
var faults: Array = []
var strikes: Array = []  # icicles and lightning on their way down
var storms: Array = []
var timber: Array = []   # trees about to fall, in the deep forest
var timber_t := 8.0
var dummy: Fighter = null
var free_cast := true      # training: no cooldowns
var down_t := 0.0
var mode := 0
var size := 4
var fighters := {}       # slot -> Fighter
var phase := COUNTDOWN
var clock := 3.0
var wins := {}           # team -> rounds won
var message := ""
var shots := {}          # id -> Dictionary
var shot_id := 0
var rains: Array = []
var tick := 0
var spawns: Array[Vector3] = []
var sampler := Callable()   # returns [bits, yaw, pitch] for the local player
var me: Fighter = null
# client only
var seq := 0
var pending: Array = []
var snaps: Array = []
var play_tick := 0.0
var fresh := false
var replaying := false
var slip := Vector3.ZERO    # hides small corrections from the host

func _ready() -> void:
	if training: map = 5
	load_map(map)
	Net.world = self
	set_physics_process(true)

func _exit_tree() -> void:
	if Net.world == self:
		Net.world = null

func load_map(m: int) -> void:
	map = m
	if arena.has("root"): arena.root.free()
	arena = Arena.build(self, m)
	spawns.assign(arena.spawns)

# --- players ---------------------------------------------------------------
func start(local := true) -> void:
	if Net.online: seat()
	elif local: add_fighter(1, Cfg.player_name, Cfg.fighter).camp = Cfg.camp
	if training:
		dummy = add_fighter(0, "Dummy", 1 if me.next_kind == 0 else 0)
		dummy.brain = Dummy.new(dummy)
		reset_training()
		return
	new_match()

func human_count() -> int:
	return fighters.values().filter(func(f): return f.peer != 0).size()

func by_peer(id: int) -> Fighter:
	for f in fighters.values():
		if f.peer == id:
			return f
	return null

func free_slot() -> int:
	for i in Cfg.MAX_PLAYERS:
		if not fighters.has(i):
			return i
	return -1

func add_fighter(peer: int, pname: String, kind: int, at := -1) -> Fighter:
	var f := Fighter.new()
	f.world = self
	f.slot = at if at >= 0 else free_slot()
	f.peer = peer
	f.pname = pname
	f.next_kind = clampi(kind, 0, Cfg.fighters.size() - 1)
	f.setup(f.next_kind)
	f.collision_layer = 0
	fighters[f.slot] = f
	add_child(f)
	if peer == 0:
		f.brain = Bot.new(f)
	elif peer == Net.my_id():
		me = f
	return f

func remove(f: Fighter) -> void:
	fighters.erase(f.slot)
	if me == f:
		me = null
	f.queue_free()

## Everybody in the lobby who is not in the fight yet comes in now.
func seat() -> void:
	for p in Net.lobby.players:
		if by_peer(p[0]): continue
		if free_slot() < 0:
			var bots := fighters.values().filter(func(f): return f.peer == 0)
			if bots.is_empty(): return
			remove(bots[0])
		var f := add_fighter(p[0], p[1], p[2])
		f.camp = p[3]
		if f.peer > 1: Net.welcome.rpc_id(f.peer, {mode=mode, size=size, map=map})

func drop_player(id: int) -> void:
	var f := by_peer(id)
	if f:
		remove(f)
		send_roster()

func choose(id: int, kind: int, camp := 0) -> void:
	var f := by_peer(id)
	if f:
		if Net.online: f.camp = clampi(camp, 0, 1)
		f.next_kind = clampi(kind, 0, Cfg.fighters.size() - 1)

func side(k: int) -> int:
	return 0 if Cfg.fighters[k].side == "troll" else 1

func hostile(a: Fighter, b: Fighter) -> bool:
	return a != b and b.alive and a.team != b.team

# --- training ground -------------------------------------------------------
func reset_training() -> void:
	clear_field()
	var places := []
	for x in [[me, Vector3(0, 0.1, 6), 0.0], [dummy, Vector3.ZERO, PI]]:
		var f: Fighter = x[0]
		f.setup(f.next_kind)
		f.team = 10 + f.slot
		f.spawn(x[1], x[2])
		places.append([f.slot, x[1], x[2]])
	dummy.brain.home = Vector3.ZERO
	down_t = 0.0
	send_roster()
	emit("spawn", places)
	set_phase(FIGHT, 60.0, "")

func training_tick() -> void:
	if free_cast and me.alive:
		me.cds = [0.0, 0.0, 0.0]
		me.ult = 100.0
	if dummy.alive and dummy.brain.calm > 2.0:
		dummy.hp = dummy.def.hp
		dummy.guard = 100.0
	if not me.alive or not dummy.alive:
		down_t += DT
		if down_t > 1.5:
			reset_training()

# --- rounds ----------------------------------------------------------------
func clear_field() -> void:
	for s in shots.keys():
		emit("pop", [s, Vector3.ZERO, false])
	for t in things.keys():
		emit("gone", [t])
	rains.clear()
	faults.clear()
	strikes.clear()
	storms.clear()
	timber.clear()
	timber_t = 8.0

func new_match() -> void:
	wins = {}
	if random_map:
		emit("map", [range(1, 5).filter(func(m): return m != map).pick_random()])
	for f in fighters.values():
		f.kills = 0
		f.ult = 0.0
	new_round()

func new_round() -> void:
	clear_field()
	if Net.online: seat()
	fill_with_bots()
	var order := spawns.duplicate()
	if not sides():
		order.shuffle()
	var used := [0, 0]
	var places := []
	var i := 0
	for f in fighters.values():
		f.setup(rank(f.camp) if mode == 3 else f.next_kind)
		f.team = f.camp if mode == 3 else side(f.kind) if mode == 1 else 10 + f.slot
		var p: Vector3
		if sides():         # the two sides start at opposite ends
			p = Vector3([-2.5, 2.5, -7.5, 7.5][used[f.team] % 4], 0.1, arena.side if f.team == 0 else -arena.side)
			used[f.team] += 1
		elif fighters.size() == 2:
			p = Vector3(0, 0.1, minf(14, arena.side) * (1 if i == 0 else -1))
		else:
			p = order[i]
		i += 1
		f.spawn(p, atan2(p.x, p.z))
		f.queue.clear()
		places.append([f.slot, p, f.yaw])
	send_roster()
	emit("spawn", places)
	set_phase(COUNTDOWN, 3.0, "")

## Trolls on one side and trees on the other.
func sides() -> bool:
	return mode in [1, 3]

## "Every fighter": all the trolls, or all the trees, in the order they are played.
static func ranks(s: int) -> Array:
	return range(Cfg.fighters.size()).filter(func(k): return Cfg.fighters[k].side == ("troll" if s == 0 else "tree"))

## Who a side plays now: every win brings the next one.
func rank(s: int) -> int:
	var all := ranks(s)
	return all[mini(wins.get(s, 0), all.size() - 1)]

## Rounds to win the match.
func goal() -> int:
	return ranks(0).size() if mode == 3 else WINS

func fill_with_bots() -> void:
	var total := 2 if mode == 2 else size
	var humans := fighters.values().filter(func(f): return f.peer != 0)
	var camps := [0, 0]
	if mode == 3:           # as many on each side
		for f in humans: camps[f.camp] += 1
		if camps.max() >= Cfg.MAX_PLAYERS:
			humans.back().camp = 1 - humans.back().camp
			camps = [1, 3] if camps[0] == 0 else [3, 1]
		total = mini(Cfg.MAX_PLAYERS, 2 * maxi(1, camps.max()))
	var bots := fighters.values().filter(func(f): return f.peer == 0)
	while bots.size() > maxi(0, total - humans.size()):
		remove(bots.pop_back())
	while bots.size() < total - humans.size():
		bots.append(add_fighter(0, "", randi() % Cfg.fighters.size()))
	if mode == 1:
		var n := [0, 0]
		for f in humans: n[side(f.next_kind)] += 1
		if n[0] + n[1] > 0 and mini(n[0], n[1]) == 0 and bots.is_empty():
			if fighters.size() < Cfg.MAX_PLAYERS:
				bots.append(add_fighter(0, "", 0))
			else:
				var s: Fighter = humans.back()
				n[side(s.next_kind)] -= 1
				s.next_kind = kind_for(0 if n[0] == 0 else 1)
				n[side(s.next_kind)] += 1
		for b in bots:
			var s := 0 if n[0] <= n[1] else 1
			b.next_kind = kind_for(s)
			n[s] += 1
	if mode == 3:
		for b in bots:
			b.camp = 0 if camps[0] <= camps[1] else 1
			camps[b.camp] += 1
			b.next_kind = rank(b.camp)
	for b in bots:
		b.pname = "%s (bot %d)" % [Cfg.fighters[b.next_kind].name, b.slot + 1]

func kind_for(s: int) -> int:
	return range(Cfg.fighters.size()).filter(func(k): return side(k) == s).pick_random()

func set_phase(p: int, t: float, msg: String) -> void:
	phase = p
	clock = t
	message = msg
	emit("phase", [p, t, msg])

func team_name(t: int) -> String:
	if sides():
		return "Trolls" if t == 0 else "Trees"
	return fighters[t - 10].pname if fighters.has(t - 10) else "?"

func check_round() -> void:
	var health := {}
	for f in fighters.values():
		if f.alive:
			health[f.team] = health.get(f.team, 0.0) + f.hp / float(f.def.hp)
	if health.size() > 1 and clock > 0:
		return
	var best := -1
	for t in health:
		if best < 0 or health[t] > health[best]:
			best = t
	if best < 0:
		set_phase(ROUND_END, 3.5, "Nobody is left standing")
		return
	var who: String = Cfg.fighters[rank(best)].name if mode == 3 else ""
	wins[best] = wins.get(best, 0) + 1
	send_roster()
	if wins[best] >= goal():
		set_phase(MATCH_END, 7.0, ("%s have won with every fighter!" if mode == 3 else "%s won the match!") % team_name(best))
	elif mode == 3:
		set_phase(ROUND_END, 4.5, "%s won with %s. Next: %s" % [team_name(best), who, Cfg.fighters[rank(best)].name])
	else:
		set_phase(ROUND_END, 3.5, "%s won the round" % team_name(best))

# --- every tick ------------------------------------------------------------
func _physics_process(_d: float) -> void:
	for f in fighters.values():
		f.prev_pos = f.global_position
	if not training: clock = maxf(0, clock - DT)
	if Net.is_server():
		host_tick()
	else:
		client_tick()
	for id in things.keys():
		var g: Dictionary = things[id]
		if g.speed > 0 and not Powers.move(self, g) and Net.is_server():
			emit("boom", [g.at + Vector3.UP * g.r, g.kind])
			emit("gone", [id])
	move_shots()

func run(f: Fighter, bits: int, y: float, p: float) -> void:
	f.step(bits if phase == FIGHT else bits & Fighter.TORCH, y, p, DT)

func host_tick() -> void:
	tick += 1
	for f in fighters.values():
		if f == me:
			var c: Array = sampler.call() if sampler.is_valid() else [0, f.yaw, f.pitch]
			run(f, c[0], c[1], c[2])
		elif f.brain:
			var c: Array = f.brain.command(self, DT)
			run(f, c[0], c[1], c[2])
		elif f.queue.is_empty():
			f.idle_ticks += 1
			if f.idle_ticks > 15:      # a lost connection should not hang in the air
				run(f, 0, f.yaw, f.pitch)
		else:
			f.idle_ticks = 0
			for n in (2 if f.queue.size() > 3 else 1):
				var c: Array = f.queue.pop_front()
				f.last_seq = c[0]
				run(f, c[1], c[2], c[3])
		if f.alive:
			Powers.tick(self, f)
			surroundings(f)
	run_things()
	Powers.run_faults(self)
	Powers.run_strikes(self)
	if map in [1, 6] and phase == FIGHT: run_timber()
	rains = rains.filter(func(r): return is_instance_valid(r.f) and not r.f.is_queued_for_deletion())
	for r in rains.duplicate():
		r.t -= DT
		if r.t <= 0:
			r.t = r.d.every
			r.n -= 1
			var off := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * float(r.d.area)
			launch(r.f, r.d, r.d, r.at + Vector3(off.x, 16, off.y), Vector3(0, -22, 0), 10.0)
			if r.n <= 0:
				rains.erase(r)
	match phase:
		COUNTDOWN: if clock <= 0: set_phase(FIGHT, ROUND_TIME, "")
		FIGHT:
			if training: training_tick()
			else: check_round()
		ROUND_END: if clock <= 0: new_round()
		MATCH_END:
			if clock <= 0:
				if Net.online: Net.match_over()      # everybody goes back to the lobby
				else: new_match()
	if Net.online and tick % 2 == 0:
		var data := PackedFloat32Array([tick, 0, clock])
		for f in fighters.values():
			data.append_array(f.pack())
		for f in fighters.values():
			if f.peer > 1 and f.peer in multiplayer.get_peers():
				data[1] = f.last_seq
				Net.snap.rpc_id(f.peer, data)

# --- hitting things (host only) --------------------------------------------
func clear(a: Vector3, b: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()

## In the dark you only see who carries a torch, stands near one, is close to you, or is attacking.
func seen(by: Fighter, o: Fighter) -> bool:
	if not Arena.dark(map) or by == null or by.team == o.team: return true
	var far := by.global_position.distance_to(o.global_position)
	if far < 4.5 or o.shines() or (o.act != 0 and far < 14): return true
	return fighters.values().any(func(f): return f.shines() and f.global_position.distance_to(o.global_position) < 7.0)

## Mushrooms throw anyone who comes down on them. The same on every computer.
func bouncy(f: Fighter) -> bool:
	if f.velocity.y > 1 or f.dig_t > 0: return false
	for g in things.values():
		if g.kind == "shroom" and f.global_position.distance_to(g.at) < g.r + 0.5: return true
	return false

## Ice that a rival left behind: no grip. The same on every computer.
func icy(f: Fighter) -> bool:
	for g in things.values():
		if g.kind == "ice" and absf(f.global_position.y - g.at.y) < 1.0 and Vector2(f.global_position.x - g.at.x, f.global_position.z - g.at.z).length() < g.r:
			var by: Fighter = fighters.get(g.slot)
			if by and by.team != f.team: return true
	return false

func hook_point(f: Fighter, reach: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(f.eye(), f.eye() + f.look() * reach, 3)
	q.exclude = [f.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position - f.look() * (f.rad() + 0.3) if hit else Vector3.INF

func fire(f: Fighter, a: int, i: int) -> void:
	if not Net.is_server():
		# Our own swing shows and sounds at once; the host decides what it hits.
		if f == me and not replaying: happened.emit("act", [f.slot, a, i])
		return
	var d := f.info(a)
	var hit: Dictionary = d.combo[i] if a == 1 else d
	emit("act", [f.slot, a, i])
	if f.toll_t > 0:
		var pay := f.toll_pay * (2.0 if a != 1 else (0.5 if f.def.attack.kind == "shot" else 1.0))
		var who: Fighter = fighters.get(f.toll_by)
		hurt(f, who, pay, Vector3.ZERO, {thing=true, toll=true}, Vector3.INF, false)
		if who and who.alive: who.hp = minf(who.def.hp, who.hp + pay)
		if not f.alive: return
	if a == 1 and f.birds > 0: Powers.send_bird(self, f)
	match str(d.kind):
		"melee", "rush", "burst", "hurl", "slam":
			var hits := in_front(f, d.range, d.arc)
			if d.kind == "hurl":
				hits = hits.slice(0, 1)
			for t in things.keys():
				if things.has(t) and things[t].hp > 0 and things[t].team != f.team:
					var away: Vector3 = things[t].at - f.global_position
					if Vector2(away.x, away.z).length() < float(d.range) + f.rad() + 0.5 and absf(away.y) < 3 and rad_to_deg((Basis(Vector3.UP, f.yaw) * Vector3.FORWARD).angle_to(Vector3(away.x, 0.001, away.z))) < float(d.arc):
						Powers.strike(self, t, hit.dmg)
			for v in hits:
				var way: Vector3 = v.global_position - f.global_position
				way.y = 0
				way = way.normalized()
				var push := way * float(hit.knock) + Vector3.UP * absf(float(hit.knock)) * 0.35
				if d.kind == "hurl":
					push = Vector3(f.look().x, 0, f.look().z).normalized() * float(hit.knock) + Vector3.UP * 9.0
				hurt(v, f, float(hit.dmg) * (i / 100.0 if d.kind == "slam" else 1.0), push, hit)
		"zone": add_thing("zone", f, a, ground(f.global_position), f.yaw, d.r, d.time)
		"trap":
			var old := things.keys().filter(func(t): return things[t].kind == "trap" and things[t].slot == f.slot)
			if old.size() >= 3: emit("gone", [old[0]])
			add_thing("trap", f, a, ground(f.global_position + Basis(Vector3.UP, f.yaw) * Vector3(0, 0, -1.5)), f.yaw, d.r, d.time)
		"wall": add_thing("wall", f, a, ground(f.global_position + Basis(Vector3.UP, f.yaw) * Vector3(0, 0, -3.5)), f.yaw, 3.0, d.time)
		"shot":
			var n := int(hit.get("count", 1))
			for k in n:
				shoot(f, d, hit, (k - (n - 1) / 2.0) * deg_to_rad(float(hit.get("spread", 0))))
		"rain":
			var from := f.eye()
			var to := from + f.look() * 30.0
			var q := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
			var at: Vector3 = q.position if q else to
			at.y = maxf(0, at.y)
			rains.append({f=f, d=d, at=at, t=0.3, n=int(d.count)})
			emit("mark", [at, float(d.area)])
		_: Powers.fire(self, f, d, a)

# --- things on the ground: zones, traps, walls -----------------------------
func ground(p: Vector3) -> Vector3:
	var q := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 6, 1))
	return q.position if q else p

func add_thing(what: String, f: Fighter, a: int, at: Vector3, y: float, r: float, time: float, hp := 0.0) -> void:
	shot_id += 1
	emit("thing", [shot_id, what, f.slot, at, y, r, time])
	things[shot_id].d = f.info(a)
	things[shot_id].team = f.team
	things[shot_id].charge = a != 5
	things[shot_id].hp = hp

func run_things() -> void:
	for id in things.keys():
		var g: Dictionary = things[id]
		g.t -= DT
		g.beat -= DT
		if g.kind not in ["zone", "trap", "wall"]:
			Powers.run(self, id, g)
		elif g.kind != "wall" and g.beat <= 0:
			g.beat = 0.5 if g.kind == "zone" else 0.05
			for v in fighters.values():
				var to: Vector3 = v.global_position - g.at
				if not v.alive or v.team == g.team or absf(to.y) > 2.5 or Vector2(to.x, to.z).length() > g.r + v.rad() * 0.5:
					continue
				var fx := {slow=g.d.get("slow", 0), thing=true}
				if g.d.has("root") and not g.done.has(v.slot):
					fx.root = g.d.root
				g.done[v.slot] = true
				hurt(v, fighters.get(g.slot), g.d.dmg, Vector3.ZERO, fx, g.at, g.charge)
				if g.kind == "trap":
					g.t = 0.0
					break
		if g.t <= 0:
			emit("gone", [id])

# --- the map itself: cold water, long falls, falling trees ------------------
func surroundings(f: Fighter) -> void:
	f.last_t -= DT
	if f.heal_t > 0:
		for d in f.def.abilities:
			if d.kind == "heal": f.hp = minf(f.def.hp, f.hp + float(d.heal) / float(d.time) * DT)
	if map == 4 and Arena.wade(map, f.global_position) < 1:
		f.cold -= DT
		if f.cold <= 0:
			f.cold = 0.5
			hurt(f, fighters.get(f.last_by) if f.last_t > 0 else null, 3, Vector3.ZERO, {thing=true, cold=true}, Vector3.INF, false)
	else:
		f.cold = minf(f.cold, 0.5)
	if f.global_position.y < float(arena.low):
		hurt(f, fighters.get(f.last_by) if f.last_t > 0 else null, arena.fall, Vector3.ZERO, {thing=true, cold=true}, Vector3.INF, false)
		if f.alive:        # climb back up somewhere else
			var free := spawns.duplicate()
			free.sort_custom(func(a, b): return crowd(a) > crowd(b))
			f.global_position = free[0]
			f.prev_pos = free[0]
			f.velocity = Vector3.ZERO
			f.stun = 0.0
			f.act = 0
			emit("back", [f.slot])

func crowd(p: Vector3) -> float:
	var best := 99.0
	for f in fighters.values():
		if f.alive: best = minf(best, p.distance_to(f.global_position))
	return best

func run_timber() -> void:
	timber_t -= DT
	if timber_t <= 0:
		timber_t = randf_range(9, 13)
		var who: Array = fighters.values().filter(func(f): return f.alive)
		if who.size():
			var at: Vector3 = who.pick_random().global_position + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
			at.y = 0
			emit("timber", [at, randf() * TAU])
	for r in timber.duplicate():
		r.t -= DT
		if r.t <= 0:
			timber.erase(r)
			for v in fighters.values():
				var to: Vector3 = Basis(Vector3.UP, r.yaw).inverse() * (v.global_position - r.at)
				if v.alive and absf(to.x) < 1.2 + v.rad() and absf(to.z) < 8 and to.y < 3:
					hurt(v, null, 30, Basis(Vector3.UP, r.yaw) * Vector3(signf(to.x) * 9, 5, 0), {stun=0.5, thing=true})

func in_front(f: Fighter, reach: float, arc: float) -> Array:
	var out := []
	for v in fighters.values():
		if not hostile(f, v):
			continue
		var to: Vector3 = v.global_position - f.global_position
		var flat := Vector3(to.x, 0, to.z)
		if flat.length() - f.rad() - v.rad() > reach or to.y > f.tall() + 0.8 or to.y < -v.tall() - 0.5:
			continue
		var fwd := Basis(Vector3.UP, f.yaw) * Vector3.FORWARD
		if flat.length() > 0.1 and rad_to_deg(fwd.angle_to(flat)) > arc:
			continue
		if clear(f.eye(), v.middle()) or clear(f.middle(), v.middle()):
			out.append(v)
	out.sort_custom(func(a, b): return f.global_position.distance_squared_to(a.global_position) < f.global_position.distance_squared_to(b.global_position))
	return out

func shoot(f: Fighter, d: Dictionary, hit: Dictionary, side_angle := 0.0) -> void:
	var dir := f.look()
	dir = (dir.rotated(Vector3.UP, side_angle) + Vector3.UP * float(d.get("lift", 0))).normalized()
	launch(f, d, hit, f.eye() + Vector3.DOWN * 0.1, dir * float(d.speed), float(d.get("grav", 0)))

func launch(f: Fighter, d: Dictionary, hit: Dictionary, at: Vector3, vel: Vector3, grav: float, home := -1) -> void:
	shot_id += 1
	emit("shot", [shot_id, f.slot, str(d.shape), at, vel, grav, float(d.r), home])
	shots[shot_id].hit = hit
	shots[shot_id].charge = d.has("cd") or d.has("combo")   # ultimates do not recharge themselves
	shots[shot_id].team = f.team

func move_shots() -> void:
	for id in shots.keys():
		var s: Dictionary = shots[id]
		s.life -= DT
		s.vel.y -= s.grav * DT
		var prey: Fighter = fighters.get(s.home)
		if prey and prey.alive and prey.dig_t <= 0:      # birds follow
			var speed: float = (s.vel as Vector3).length()
			s.vel = (s.vel as Vector3).move_toward((prey.middle() - s.pos).normalized() * speed, 70 * DT).normalized() * speed
		var a: Vector3 = s.pos
		var b: Vector3 = a + s.vel * DT
		s.last = a
		s.pos = b
		if not Net.is_server():
			if s.life <= -0.5:
				on_event("pop", [id, b, false])
			continue
		var q := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))
		if q:
			b = q.position
		var victim: Fighter = null
		var best := INF
		for v in fighters.values():
			if not v.alive or v.slot == s.owner or v.team == s.team or v.dig_t > 0 or v.slot == s.get("skip", -1):
				continue
			var lo: Vector3 = v.global_position + Vector3.UP * v.rad()
			var hi: Vector3 = v.global_position + Vector3.UP * (v.tall() - v.rad())
			var c := Geometry3D.get_closest_points_between_segments(a, b, lo, hi)
			if c[0].distance_to(c[1]) < s.r + v.rad() and a.distance_to(c[0]) < best and v.dodge_t <= 0:
				best = a.distance_to(c[0])
				victim = v
		var thing := -1
		if victim == null:
			for t in things.keys():
				var g: Dictionary = things[t]
				if g.hp > 0 and g.team != s.team:
					var mid: Vector3 = g.at + Vector3.UP * (1.0 if g.kind != "wolf" else 0.5)
					if Geometry3D.get_closest_point_to_segment(mid, a, b).distance_to(mid) < s.r + (0.95 if g.kind == "decoy" else 0.65): thing = t
		if thing >= 0:
			emit("pop", [id, b, true])
			Powers.strike(self, thing, s.hit.dmg)
			continue
		if victim and victim.armor_t > 0:       # mirror stone
			var home: Fighter = fighters.get(s.owner)
			var back: Vector3 = (home.middle() - a).normalized() if home else -(s.vel as Vector3).normalized()
			emit("pop", [id, b, true])
			launch(victim, {shape=s.shape, r=s.r, cd=0}, s.hit, a, back * maxf(28, (s.vel as Vector3).length()), 0.0)
			emit("mirror", [victim.slot])
			continue
		if (victim or q) and int(s.get("bounce", s.hit.get("bounce", 0))) > 0:
			s.bounce = int(s.get("bounce", s.hit.bounce)) - 1
			var speed: float = (s.vel as Vector3).length()
			var way: Vector3 = s.vel
			s.life = 2.0
			if victim:
				hurt(victim, fighters.get(s.owner), s.hit.dmg, way.normalized() * float(s.hit.knock), s.hit, a, s.charge)
				s.skip = victim.slot
				var next: Fighter = null
				var reach := 16.0
				for v in fighters.values():
					if v.alive and v != victim and v.team != s.team and v.dig_t <= 0 and a.distance_to(v.middle()) < reach and clear(a, v.middle()):
						reach = a.distance_to(v.middle())
						next = v
				way = (next.middle() - a).normalized() if next else way.bounce(Vector3(way.x, 0, way.z).normalized() if Vector2(way.x, way.z).length() > 0.1 else Vector3.UP)
				b = a
			else:
				way = way.bounce(q.normal)
				s.skip = -1
				b += q.normal * 0.1
				# Off a wall it bends a little towards the nearest rival.
				var reach := 18.0
				var aim := Vector3.ZERO
				for v in fighters.values():
					if v.alive and v.team != s.team and v.slot != s.owner and b.distance_to(v.middle()) < reach and clear(b, v.middle()):
						reach = b.distance_to(v.middle())
						aim = (v.middle() - b).normalized()
				if aim != Vector3.ZERO: way = way.normalized() + aim * 1.2
			emit("bend", [id, b, way.normalized() * speed])
			continue
		if victim:
			if s.hit.has("stick") and victim.dodge_t <= 0 and not (victim.blocking):
				victim.sap_t = s.hit.stick
				victim.sap_n = 0
				victim.sap_by = s.owner
				victim.sap_d = s.hit
			var push: Vector3 = Vector3(s.vel.x, 0, s.vel.z).normalized() * float(s.hit.knock) + Vector3.UP * float(s.hit.knock) * 0.3
			hurt(victim, fighters.get(s.owner), s.hit.dmg, push, s.hit, a, s.charge)
		if (victim or q) and s.hit.has("splash"):
			for v in fighters.values():
				var out: Vector3 = v.middle() - b
				if v != victim and v.alive and v.team != s.team and out.length() < float(s.hit.splash) + v.rad():
					out.y = 0
					hurt(v, fighters.get(s.owner), s.hit.dmg * 0.7, out.normalized() * float(s.hit.knock) + Vector3.UP * 3, s.hit, b, s.charge)
		if victim or q or s.life <= 0:
			emit("pop", [id, b, true])

## Every bit of damage goes through here.
func hurt(v: Fighter, by: Fighter, dmg: float, push: Vector3, fx: Dictionary, from := Vector3.INF, charge := true) -> void:
	if not v.alive or phase != FIGHT:
		return
	if by and by != v and not fx.has("thing") and by.team != v.team:
		v.last_by = by.slot
		v.last_t = 6.0
	if v.dig_t > 0 and not fx.has("cold"):
		return
	if v.dodge_t > 0 and not fx.has("cold") and (by or fx.has("thing")):
		emit("dodge", [v.slot])
		return
	if from == Vector3.INF:
		from = by.global_position if by else v.global_position
	var to := from - v.global_position
	to.y = 0
	var facing := (Basis(Vector3.UP, v.yaw) * Vector3.FORWARD).dot(to.normalized()) > 0.3
	var blocked: bool = by != null and v.blocking and facing and not fx.has("thing")
	if by and by.giant > 0 and not fx.has("thing"):
		dmg *= 1.35
		push *= 1.3
	if v.giant > 0 and not fx.has("cold"):
		dmg *= 0.8
		push *= 0.2
	if v.armor_t > 0 and not fx.has("cold"):
		if by and from == by.global_position and not fx.has("thing"):       # a blow from close by hurts the one who struck
			hurt(by, v, dmg * 0.6, (by.global_position - v.global_position).normalized() * 9 + Vector3.UP * 3, {thing=true, stun=0.3})
			emit("mirror", [v.slot])
		dmg *= 0.35
		push *= 0.2
	if v.sap_t > 0 and by and by.slot == v.sap_by and not fx.has("thing") and not fx.has("stick"):
		v.sap_n = mini(8, v.sap_n + 1)
	if v.ice > 0 and dmg >= 8 and not fx.has("cold"):
		dmg *= 1.8
		v.ice = 0.0
		emit("shatter", [v.slot])
	if blocked:
		v.guard -= dmg * 1.6 * float(v.def.get("guard", 1.0))
		dmg *= 0.2
		push *= 0.3
		if v.guard <= 0:
			v.guard = 40.0
			v.stun = 1.2
			v.blocking = false
			emit("break", [v.slot])
	else:
		v.stun = maxf(v.stun, float(fx.get("stun", 0)))
		v.slow = maxf(v.slow, float(fx.get("slow", 0)))
		if fx.has("chill"): Powers.chill(self, v, fx.chill)
		if fx.has("fear"):
			v.fear = maxf(v.fear, fx.fear)
			v.storm_t = 0.0
			if v.carry > 0:
				for o in fighters.values():
					if o.held_by == v.slot: Powers.drop(self, o)
		v.root = maxf(v.root, float(fx.get("root", 0)))
		if fx.has("root"):
			v.velocity = Vector3.ZERO
			push = Vector3.ZERO
	v.velocity += push * float(v.def.knock_taken) * (0.4 if v.root > 0 or v.heal_t > 0 else 1.0)
	if push.y > 2:
		v.grounded = false
	dmg = minf(dmg, v.hp)
	v.hp -= dmg
	v.ult = minf(100, v.ult + dmg * 0.35)
	if by and charge:
		by.ult = minf(100, by.ult + dmg * 0.6)
	if v == dummy: dummy.brain.calm = 0.0
	emit("hit", [v.slot, by.slot if by else -1, dmg, from, blocked])
	if v.hp <= 0.01:
		v.hp = 0.0
		v.alive = false
		if v.held > 0: Powers.drop(self, v)
		v.carry = 0.0
		v.giant = 0.0
		v.dig_t = 0.0
		v.act = 0
		v.set_solid()
		if by:
			by.kills += 1
		emit("dead", [v.slot, by.slot if by else -1])
		send_roster()

# --- telling everyone ------------------------------------------------------
func emit(type: String, a: Array) -> void:
	on_event(type, a)
	if Net.online:
		for f in fighters.values():
			if f.peer > 1 and f.peer in multiplayer.get_peers():
				Net.ev.rpc_id(f.peer, type, a)

func send_roster() -> void:
	var list := []
	for f in fighters.values():
		list.append([f.slot, f.peer, f.pname, f.kind, f.team, f.kills])
	emit("roster", [list, wins])

## Runs on the host and on every client.
func on_event(type: String, a: Array) -> void:
	match type:
		"act":
			if not Net.is_server() and me and a[0] == me.slot:
				return
		"shot":
			shots[a[0]] = {owner=a[1], shape=a[2], pos=a[3], last=a[3], vel=a[4], grav=a[5], r=a[6], home=a[7], life=3.0}
		"pop":
			happened.emit(type, a)
			shots.erase(a[0])
			return
		"map":
			load_map(a[0])
		"thing":
			things[a[0]] = {kind=a[1], slot=a[2], at=a[3], yaw=a[4], r=a[5], t=a[6], beat=0.0, done={}, hp=0.0, speed={"roll": 15.0, "twister": 9.0, "avalanche": 11.0}.get(a[1], 0.0)}
			if a[1] == "wall":
				things[a[0]].body = Arena.solid(self, a[3] + Vector3.UP * 1.4, Vector3(6, 3, 0.8), Basis(Vector3.UP, a[4]))
			if a[1] == "cage":
				things[a[0]].ring = Arena.palisade(self, a[3], a[5])
		"move":
			if not Net.is_server() and things.has(a[0]):
				things[a[0]].at = a[1]
				things[a[0]].yaw = a[2]
		"bend":
			if shots.has(a[0]):
				shots[a[0]].pos = a[1]
				shots[a[0]].last = a[1]
				shots[a[0]].vel = a[2]
		"gone":
			happened.emit(type, a)
			if things.has(a[0]) and things[a[0]].has("body"): things[a[0]].body.queue_free()
			if things.has(a[0]) and things[a[0]].has("ring"):
				for b in things[a[0]].ring: b.queue_free()
			things.erase(a[0])
			return
		"timber":
			if Net.is_server(): timber.append({at=a[0], yaw=a[1], t=2.0})
		"roster":
			if not Net.is_server():
				read_roster(a)
		"phase":
			phase = a[0]
			clock = a[1]
			message = a[2]
		"spawn":
			if not Net.is_server():
				pending.clear()
				snaps.clear()
				for p in a:
					if fighters.has(p[0]):
						fighters[p[0]].spawn(p[1], p[2])
	happened.emit(type, a)

# --- client side -----------------------------------------------------------
func read_roster(a: Array) -> void:
	wins = a[1]
	var seen := {}
	for r in a[0]:
		seen[r[0]] = true
		var f: Fighter = fighters.get(r[0])
		if f and f.peer != r[1]:
			remove(f)
			f = null
		if f == null:
			f = add_fighter(r[1], r[2], r[3], r[0])
			f.brain = null
		if f.kind != r[3]:
			f.setup(r[3])
		f.pname = r[2]
		f.team = r[4]
		f.kills = r[5]
	for s in fighters.keys():
		if not seen.has(s):
			remove(fighters[s])

func receive_cmds(id: int, list: PackedFloat32Array) -> void:
	var f := by_peer(id)
	if f == null or list.size() % 4 != 0 or list.size() > 64:
		return
	var newest: int = f.queue.back()[0] if not f.queue.is_empty() else f.last_seq
	for i in range(0, list.size(), 4):
		if is_finite(list[i + 2]) and is_finite(list[i + 3]) and int(list[i]) > newest and f.queue.size() < 12:
			newest = int(list[i])
			f.queue.append([newest, int(list[i + 1]), list[i + 2], list[i + 3]])

func on_snapshot(data: PackedFloat32Array) -> void:
	snaps.append(data)
	if snaps.size() > 12:
		snaps.pop_front()
	fresh = true

func client_tick() -> void:
	if not snaps.is_empty():
		var newest: PackedFloat32Array = snaps.back()
		play_tick += 1.0
		var want := newest[0] - 5.0
		play_tick = want if absf(want - play_tick) > 15 else lerpf(play_tick, want, 0.05)
		show_others()
		if fresh:
			fresh = false
			clock = newest[2]
			correct(newest)
	slip = slip.lerp(Vector3.ZERO, 0.2)
	if me == null:
		return
	var c: Array = sampler.call() if sampler.is_valid() else [0, me.yaw, me.pitch]
	seq += 1
	pending.append([seq, c[0], c[1], c[2]])
	if pending.size() > 90:
		pending.pop_front()
	run(me, c[0], c[1], c[2])
	# Send the last few again, so one lost packet does not matter.
	var out := PackedFloat32Array()
	for k in pending.slice(-4):
		out.append_array(PackedFloat32Array(k))
	Net.cmds.rpc_id(1, out)

func correct(s: PackedFloat32Array) -> void:
	if me == null:
		return
	for o in range(3, s.size(), Fighter.N):
		if int(s[o]) != me.slot:
			continue
		var y := me.yaw
		var p := me.pitch
		var was := me.global_position
		me.unpack(s, o, true)
		while not pending.is_empty() and pending[0][0] <= int(s[1]):
			pending.pop_front()
		replaying = true
		for c in pending:
			run(me, c[1], c[2], c[3])
		replaying = false
		me.yaw = y
		me.pitch = p
		var gap := was - me.global_position
		me.prev_pos -= gap
		slip = slip + gap if gap.length() < 2.0 else Vector3.ZERO

func show_others() -> void:
	var a: PackedFloat32Array = snaps[0]
	var b: PackedFloat32Array = snaps[0]
	for s in snaps:
		b = s
		if s[0] >= play_tick:
			break
		a = s
	var t := clampf((play_tick - a[0]) / maxf(1, b[0] - a[0]), 0, 1)
	for o in range(3, b.size(), Fighter.N):
		var f: Fighter = fighters.get(int(b[o]))
		if f == null or f == me:
			continue
		f.unpack(b, o, false)
		if o < a.size() and a[o] == b[o]:
			f.global_position = Vector3(a[o + 2], a[o + 3], a[o + 4]).lerp(Vector3(b[o + 2], b[o + 3], b[o + 4]), t)
			f.yaw = lerp_angle(a[o + 8], b[o + 8], t)
			f.pitch = lerpf(a[o + 9], b[o + 9], t)
