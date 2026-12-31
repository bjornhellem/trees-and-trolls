extends Node
## Rules tests, then bot matches for balance. Run through tests/run.sh.
var w: World
var a: Fighter
var b: Fighter
var bad := 0
var inputs := {}

func ok(what: String, good: bool) -> void:
	print(("ok    " if good else "FAIL  ") + what)
	if not good: bad += 1

class Puppet:
	var bits := 0
	var pitch := 0.0
	func command(_w, _dt): return [bits, yaw, pitch]
	var yaw := 0.0

## Two still fighters facing each other, `gap` metres apart, away from cover.
func arrange(ka: int, kb: int, gap: float, mode := 0) -> void:
	if w: w.free()
	w = World.new()
	w.mode = mode
	w.size = 2
	add_child(w)
	a = w.add_fighter(0, "A", ka)
	b = w.add_fighter(0, "B", kb)
	w.new_round()
	a.setup(ka); b.setup(kb)
	a.next_kind = ka; b.next_kind = kb
	if mode == 1: a.team = w.side(ka); b.team = w.side(kb)
	a.brain = Puppet.new(); b.brain = Puppet.new()
	a.spawn(Vector3(20, 0.05, gap / 2), 0); b.spawn(Vector3(20, 0.05, -gap / 2), PI)
	b.brain.yaw = PI
	w.set_phase(World.FIGHT, 120, "")

func lost(f: Fighter) -> float:
	return float(f.def.hp) - f.hp

func ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _ready() -> void:
	seed(int(Cfg.args.get("seed", 7)))
	if Cfg.args.has("part"): await balance()
	elif Cfg.args.has("maps"): await maps()
	else:
		await rules()
		await more_rules()
		await newcomers()
		await every_fighter()
	print("%d failed" % bad)
	get_tree().quit(1 if bad else 0)

func rules() -> void:
	arrange(0, 1, 2.6)
	a.brain.bits = Fighter.ATTACK
	await ticks(20)
	ok("troll punch does 12 damage", is_equal_approx(lost(b), 12))
	await ticks(70)
	ok("tapping runs the three-hit combo and launches", lost(b) >= 45.9 and b.global_position.z < -2.5)

	arrange(0, 1, 2.6)
	b.brain.bits = Fighter.BLOCK
	a.brain.bits = Fighter.ATTACK
	await ticks(20)
	ok("block stops 80 percent", is_equal_approx(lost(b), 2.4))
	b.brain.yaw = 0.0
	var before := b.hp
	await ticks(30)
	ok("block does not cover the back", before - b.hp >= 11.9)

	arrange(0, 1, 2.6)
	w.hurt(b, a, 10, Vector3.ZERO, {})
	b.dodge_t = 0.2
	w.hurt(b, a, 10, Vector3.ZERO, {})
	ok("a dodge avoids damage", is_equal_approx(lost(b), 10))
	b.dodge_t = 0.0
	b.blocking = true
	b.guard = 5
	w.hurt(b, a, 20, Vector3.ZERO, {})
	ok("a worn-down block breaks and stuns", b.stun > 1)

	arrange(1, 0, 14)
	a.brain.bits = Fighter.ATTACK
	await ticks(45)
	ok("birch shards hit from range", lost(b) > 0)

	arrange(1, 0, 20)
	var top := 0.0
	for i in 60:
		a.brain.bits = Fighter.JUMP if i in [10, 30] else 0
		await ticks(1)
		top = maxf(top, a.global_position.y)
	ok("birch jumps twice (%.1f m)" % top, top > 2.0)

	arrange(0, 0, 3, 1)
	a.brain.bits = Fighter.ATTACK
	await ticks(30)
	ok("no damage to your own team", lost(b) == 0)

	arrange(0, 1, 3)
	w.hurt(b, a, 999, Vector3.ZERO, {})
	await ticks(2)
	ok("last one standing wins the round", w.phase == World.ROUND_END and w.wins.get(a.team) == 1 and a.kills == 1)
	await ticks(230)
	ok("a new round starts with full health", w.phase == World.COUNTDOWN and b.alive and b.hp == float(b.def.hp))
	w.wins[a.team] = 2
	w.set_phase(World.FIGHT, 100, "")
	w.hurt(b, a, 999, Vector3.ZERO, {})
	await ticks(2)
	ok("three rounds win the match", w.phase == World.MATCH_END)

	arrange(0, 1, 20)
	w.hurt(a, null, 20, Vector3.ZERO, {})
	w.clock = 0
	await ticks(2)
	ok("when time runs out, most health left wins", w.wins.get(b.team) == 1)

	for n in range(1, 5):
		seed(n)
		w.free()
		w = World.new(); w.mode = 1; w.size = 4
		add_child(w)
		for i in n: w.add_fighter(100 + i, "P", 0)
		w.new_round()
		var c := [0, 0]
		for f in w.fighters.values(): c[f.team] += 1
		ok("%d troll players still get rivals (%d v %d)" % [n, c[0], c[1]], c[0] > 0 and c[1] > 0 and c[0] + c[1] == 4)

func spot(f: Fighter, p: Vector3) -> void:
	f.global_position = p
	f.prev_pos = p
	f.velocity = Vector3.ZERO

func more_rules() -> void:
	# Specials
	for k in Cfg.fighters.size():
		var foe := 1 if k == 0 else 0
		arrange(k, foe, 2.2)
		spot(a, a.global_position + Vector3.UP * 1.5)
		a.velocity.y = -5
		a.brain.bits = Fighter.ATTACK
		a.brain.pitch = -1.0
		await ticks(3)
		var falling := a.act == 6
		await ticks(20)
		var low := float(b.def.hp) - b.hp
		arrange(k, foe, 2.2)
		spot(a, a.global_position + Vector3.UP * 7)
		a.velocity.y = -5
		a.brain.bits = Fighter.ATTACK
		a.brain.pitch = -1.0
		await ticks(28)
		var high := float(b.def.hp) - b.hp
		ok("%s slams (%.0f, from high up %.0f)" % [a.def.name, low, high], falling and low > 5 and high > low * 1.2)
		arrange(k, foe, 5.5)
		a.brain.bits = Fighter.DODGE | Fighter.FWD | Fighter.ATTACK
		await ticks(1)
		a.brain.bits = Fighter.FWD | Fighter.ATTACK
		await ticks(17)
		ok("%s has a dash attack (%.0f)" % [a.def.name, float(b.def.hp) - b.hp], is_equal_approx(float(b.def.hp) - b.hp, a.def.rush.dmg))
	arrange(0, 1, 2.6)
	spot(a, a.global_position + Vector3.UP * 0.3)
	a.brain.bits = Fighter.ATTACK
	var slammed := false
	for i in 30:
		await ticks(1)
		slammed = slammed or a.act == 6
	ok("a small step down is no slam", not slammed and lost(b) > 11)
	arrange(0, 1, 2.6)
	await ticks(10)
	a.brain.bits = Fighter.JUMP
	await ticks(2)
	a.brain.bits = 0
	await ticks(18)
	a.brain.bits = Fighter.ATTACK          # pressed right at the top
	await ticks(25)
	ok("attack at the top of a jump becomes a slam", a.acts == 1 and lost(b) > 15)
	arrange(1, 0, 8)
	spot(a, a.global_position + Vector3.UP * 5)
	a.brain.bits = Fighter.ATTACK
	await ticks(25)
	ok("shooters looking ahead still shoot while falling", a.acts > 0 and a.act != 6)
	arrange(1, 0, 8)
	a.brain.bits = Fighter.DODGE | Fighter.BACK | Fighter.ATTACK
	await ticks(5)
	ok("dodging backwards is no dash attack", a.act != 7)

	await unique()
	# Twisted Pine
	arrange(5, 0, 5)
	a.brain.bits = Fighter.A1
	await ticks(20)
	a.brain.bits = 0
	b.brain.bits = Fighter.FWD
	await ticks(45)
	var at := b.global_position
	await ticks(30)
	ok("a root trap holds whoever walks into it", b.root > 0.3 and b.global_position.distance_to(at) < 0.3 and w.things.is_empty())
	arrange(5, 1, 10)
	a.brain.bits = Fighter.A2
	await ticks(20)
	a.brain.bits = 0
	b.brain.bits = Fighter.ATTACK
	await ticks(60)
	ok("a root wall stops shots", a.hp == float(a.def.hp) and w.things.size() == 1)
	await ticks(330)
	ok("and goes away", w.things.is_empty() and a.hp < float(a.def.hp))
	arrange(5, 0, 5)
	a.ult = 100
	a.brain.bits = Fighter.ULT
	await ticks(45)
	ok("tangle holds and hurts", b.root > 1 and lost(b) > 0)

func unique() -> void:
	# Mountain Troll
	arrange(0, 3, 9)
	a.brain.bits = Fighter.A1
	await ticks(60)
	ok("rolling boulder bowls over and has a cooldown", is_equal_approx(lost(b), 20) and b.global_position.z < -5 and a.cds[0] > 4)
	arrange(0, 3, 3.2)
	b.brain.bits = Fighter.BLOCK
	a.brain.bits = Fighter.A2
	await ticks(25)
	a.brain.bits = 0
	ok("grab lifts a rival, even a blocking one", b.held > 0 and a.carry > 0 and b.global_position.y > 2.5)
	await ticks(20)
	a.brain.bits = Fighter.ATTACK
	await ticks(2)
	a.brain.bits = 0
	ok("attack throws them", b.held == 0 and b.velocity.length() > 15)
	await ticks(90)
	ok("and they land again, hurt (%.0f)" % lost(b), b.grounded and lost(b) >= 8 and b.collision_layer == 2 and b.global_position.z < -8)
	arrange(0, 3, 3.2)
	a.brain.bits = Fighter.A2
	await ticks(25)
	a.brain.bits = 0
	a.brain.yaw = -PI / 2          # towards the wall
	await ticks(150)
	ok("thrown into a wall hurts more (%.0f)" % lost(b), is_equal_approx(lost(b), 24))
	arrange(0, 3, 3.2)
	a.brain.bits = Fighter.A2
	await ticks(25)
	w.hurt(a, b, 999, Vector3.ZERO, {})
	await ticks(3)
	ok("a fallen troll drops who it carried", b.held == 0 and b.held_by == -1)
	arrange(0, 1, 7)
	b.brain.bits = Fighter.ATTACK
	a.brain.bits = Fighter.A3
	await ticks(30)
	var hp := a.hp
	var n := b.acts
	await ticks(45)
	ok("roar stops attacks", b.fear > 0 and b.acts == n)
	await ticks(80)
	ok("but not for long", b.acts > n and hp > a.hp)
	arrange(0, 3, 5)
	a.ult = 100
	a.brain.bits = Fighter.ULT
	await ticks(40)
	ok("the mountain king is bigger", a.tall() > 4 and (a.shape.shape as CapsuleShape3D).height > 4 and a.eye().y > 3.5)
	a.brain.bits = Fighter.FWD
	await ticks(60)
	ok("and his steps hurt (%.1f, %.1f m, %s)" % [lost(b), a.global_position.distance_to(b.global_position), a.grounded], lost(b) >= 5)
	await ticks(440)
	ok("then he shrinks", a.giant == 0 and (a.shape.shape as CapsuleShape3D).height < 3.1)
	# Birch
	arrange(1, 3, 3)
	a.brain.bits = Fighter.A1
	await ticks(3)
	a.brain.bits = 0
	ok("shed bark hides you and leaves a decoy", a.veil > 1.5 and w.things.size() == 1)
	a.global_position.z += 8
	b.brain.bits = Fighter.ATTACK
	await ticks(25)
	ok("a hit decoy bursts", w.things.is_empty() and is_equal_approx(lost(b), 14))
	arrange(1, 3, 6)
	a.brain.bits = Fighter.A2
	var top := 0.0
	for i in 60:
		await ticks(1)
		top = maxf(top, b.global_position.y)
	ok("whirlwind lifts (%.1f m)" % top, top > 1.5 and is_equal_approx(lost(b), 8))
	arrange(1, 3, 6)
	a.brain.bits = Fighter.A3
	await ticks(25)
	var stuck := b.sap_t > 0
	a.brain.bits = Fighter.ATTACK
	await ticks(125)
	var shards := lost(b)
	a.brain.bits = 0
	await ticks(30)
	ok("sap bomb grows with each hit (%.0f)" % (lost(b) - shards), stuck and lost(b) - shards > 20 and b.sap_n == -1)
	arrange(1, 3, 8)
	a.ult = 100
	a.brain.bits = Fighter.ULT
	await ticks(30)
	a.brain.bits = Fighter.JUMP | Fighter.ATTACK
	await ticks(90)
	ok("golden autumn flies and shoots (%.1f m up)" % a.global_position.y, a.global_position.y > 4 and a.fly_t > 0 and a.acts > 6)
	a.brain.bits = 0
	await ticks(300)
	ok("and comes down", a.fly_t == 0 and a.grounded)
	# Forest Troll
	arrange(2, 3, 12)
	a.brain.bits = Fighter.ATTACK
	await ticks(35)
	ok("pine cones hit from range", lost(b) > 0)
	arrange(2, 3, 10)
	a.brain.yaw = -PI / 2 + 0.7            # off the wall, not straight at the rival
	a.brain.bits = Fighter.A1
	await ticks(2)
	a.brain.bits = 0
	await ticks(90)
	ok("skipping stone comes off the wall and hits (%.0f)" % lost(b), lost(b) >= 14)
	arrange(2, 3, 30)
	a.brain.yaw = -PI / 2 + 1.2
	a.brain.pitch = 0.12
	var from := a.global_position
	a.brain.bits = Fighter.A2
	await ticks(4)
	a.brain.bits = 0
	await ticks(30)
	ok("bramble vine pulls you along (%.0f m)" % from.distance_to(a.global_position), from.distance_to(a.global_position) > 5)
	arrange(2, 3, 9)
	a.brain.bits = Fighter.A3
	await ticks(12)
	a.brain.bits = Fighter.FWD
	top = 0.0
	for i in 60:
		await ticks(1)
		top = maxf(top, a.global_position.y)
	ok("mushroom bounces you up (%.1f m)" % top, top > 3)
	arrange(2, 3, 14)
	a.ult = 100
	a.brain.bits = Fighter.ULT
	await ticks(32)
	a.brain.bits = 0
	var pack := w.things.size()
	await ticks(170)
	ok("three wolves hunt (%.0f)" % lost(b), pack == 3 and lost(b) >= 15)
	b.brain.bits = Fighter.ATTACK
	for i in 300:
		b.brain.yaw += 0.05
		await ticks(1)
	ok("wolves can be beaten or give up", w.things.size() < 3)
	# Bridge Troll
	arrange(3, 0, 10)
	a.brain.bits = Fighter.A1
	await ticks(75)
	ok("fault line reaches far and throws up", is_equal_approx(lost(b), 17))
	arrange(3, 1, 10)
	a.hp = 100
	a.brain.bits = Fighter.A2
	await ticks(18)
	a.brain.bits = 0
	b.brain.bits = Fighter.ATTACK
	b.brain.yaw = 0.0
	await ticks(60)
	ok("toll: attacks cost health, and pay the troll", lost(b) >= 3 and is_equal_approx(a.hp - 100, lost(b)))
	arrange(3, 1, 10)
	a.brain.bits = Fighter.A3
	await ticks(9)
	b.brain.bits = Fighter.ATTACK
	await ticks(70)
	ok("mirror stone throws shots back", lost(a) == 0 and lost(b) > 0)
	arrange(3, 0, 2.8)
	a.brain.bits = Fighter.A3
	await ticks(9)
	b.brain.bits = Fighter.ATTACK
	await ticks(20)
	ok("and hurts who hits it", lost(b) > lost(a) and lost(a) > 0)
	arrange(3, 0, 9)
	a.ult = 100
	a.brain.bits = Fighter.ULT
	await ticks(24)
	a.brain.bits = Fighter.FWD
	w.hurt(a, b, 50, Vector3.ZERO, {})
	var safe := a.dig_t > 0 and lost(a) == 0
	await ticks(45)
	a.brain.bits = Fighter.ATTACK
	await ticks(3)
	ok("nobody can hit you underground, and you burst up", safe and is_equal_approx(lost(b), 36) and a.collision_layer == 2)
	# Old Spruce
	arrange(4, 0, 12)
	a.hp = 100
	a.brain.bits = Fighter.A1
	await ticks(200)
	ok("taking root heals 40 (%.0f)" % a.hp, absf(a.hp - 140) < 1.5)
	arrange(4, 0, 12)
	a.brain.bits = Fighter.A2
	await ticks(55)
	ok("long branch reels a rival in (%.1f m)" % a.global_position.distance_to(b.global_position), is_equal_approx(lost(b), 10) and a.global_position.distance_to(b.global_position) < 6)
	arrange(4, 0, 9)
	a.brain.bits = Fighter.A3
	await ticks(17)
	a.brain.bits = 0
	await ticks(120)
	ok("sapling shoots by itself", w.things.size() == 1 and lost(b) > 3)
	for id in w.things.keys(): Powers.strike(w, id, 99)
	ok("and can be cut down", w.things.is_empty())
	arrange(4, 0, 6)
	a.ult = 100
	a.brain.bits = Fighter.ULT
	await ticks(40)
	a.brain.bits = 0
	b.brain.yaw = 0.0
	b.brain.bits = Fighter.FWD
	await ticks(150)
	ok("nobody walks out of the ring of giants", Vector2(b.global_position.x - 20, b.global_position.z - 3).length() < 7.5 and lost(b) > 0)
	await ticks(300)
	ok("which goes away again", w.things.is_empty())

func newcomers() -> void:
	# Frost Troll
	arrange(6, 3, 5)
	a.brain.bits = Fighter.A1
	await ticks(3)
	a.brain.bits = 0
	var cold := false
	for i in 110:
		await ticks(1)
		cold = cold or b.ice > 0
	ok("frost breath freezes a rival solid (%.0f)" % lost(b), cold and lost(b) > 8)
	arrange(6, 3, 5)
	Powers.chill(w, b, 100)
	b.brain.bits = Fighter.FWD | Fighter.ATTACK
	await ticks(30)
	ok("who is frozen can do nothing", b.ice > 0 and b.acts == 0 and b.global_position.distance_to(Vector3(20, 0.05, -2.5)) < 0.3)
	w.hurt(b, a, 20, Vector3.ZERO, {})
	ok("a hard blow shatters the ice and hurts more", b.ice == 0 and is_equal_approx(lost(b), 36))
	Powers.chill(w, b, 100)
	ok("and the cold does not bite again at once", b.ice == 0)
	arrange(6, 3, 24)
	a.brain.yaw = PI
	a.brain.bits = Fighter.A2
	await ticks(8)
	a.brain.bits = Fighter.FWD
	await ticks(60)
	var fast := Vector2(a.velocity.x, a.velocity.z).length()
	var sheets := w.things.values().filter(func(g): return g.kind == "ice")
	ok("the ice slide is fast and leaves ice (%.1f m/s, %d)" % [fast, sheets.size()], fast > 10 and sheets.size() >= 5)
	spot(b, sheets[0].at + Vector3.UP * 0.05)
	ok("rivals slip on it, the Frost Troll does not", w.icy(b) and not w.icy(a))
	arrange(6, 3, 10)
	a.brain.bits = Fighter.A3
	await ticks(20)
	a.brain.bits = 0
	var early := lost(b)
	await ticks(50)
	ok("an icicle falls on a rival after a warning", early == 0 and is_equal_approx(lost(b), 20))
	arrange(6, 3, 10)
	a.brain.bits = Fighter.A3
	await ticks(20)
	a.brain.bits = 0
	b.brain.bits = Fighter.LEFT
	await ticks(50)
	ok("but you can walk away from it", lost(b) == 0)
	arrange(6, 3, 10)
	a.ult = 100
	a.brain.bits = Fighter.ULT
	await ticks(40)
	a.brain.bits = 0
	cold = false
	for i in 120:
		await ticks(1)
		cold = cold or b.ice > 0
	ok("an avalanche carries a rival off and freezes them (%.0f, %.0f m)" % [lost(b), absf(b.global_position.z + 5)], cold and is_equal_approx(lost(b), 24) and b.global_position.z < -8)
	await ticks(40)
	ok("and is gone afterwards", w.things.is_empty())
	# Rowan
	arrange(7, 3, 12)
	a.brain.bits = Fighter.ATTACK
	await ticks(60)
	ok("berries fly in a curve and hit (%.0f)" % lost(b), lost(b) >= 9)
	arrange(7, 3, 12)
	a.brain.bits = Fighter.A1
	await ticks(16)
	var flock := a.birds
	a.brain.bits = Fighter.ATTACK
	a.brain.pitch = 0.45            # the berries miss, the birds do not
	await ticks(200)
	ok("waxwings dive at a rival, one for each attack (%.0f)" % lost(b), flock == 5 and a.birds == 0 and is_equal_approx(lost(b), 30))
	arrange(7, 3, 12)
	a.hp = 60
	a.brain.bits = Fighter.A2
	await ticks(16)
	a.brain.bits = Fighter.FWD
	await ticks(40)
	ok("a berry bunch heals (%.0f)" % a.hp, a.hp > 70 and w.things.size() < 3)
	spot(b, w.things.values()[0].at)
	var left := w.things.size()
	await ticks(2)
	ok("and a rival can trample one", w.things.size() == left - 1 and lost(b) == 0)
	arrange(7, 0, 9)
	a.brain.bits = Fighter.A3
	await ticks(12)
	a.brain.bits = 0
	b.brain.bits = Fighter.FWD | Fighter.ATTACK
	var near := 99.0
	for i in 150:
		await ticks(1)
		near = minf(near, a.global_position.distance_to(b.global_position))
	ok("no rival gets into the rowan ring (%.1f m)" % near, near > 3.4 and lost(a) == 0 and lost(b) >= 6)
	arrange(7, 3, 12)
	a.ult = 100
	a.brain.bits = Fighter.ULT
	await ticks(36)
	a.brain.bits = 0
	await ticks(320)
	ok("lightning strikes again and again (%.0f)" % lost(b), lost(b) >= 60)
	arrange(7, 3, 12)
	a.ult = 100
	a.brain.bits = Fighter.ULT
	await ticks(36)
	a.brain.bits = 0
	b.brain.bits = Fighter.LEFT
	await ticks(100)
	ok("but it misses those who keep moving (%.0f)" % lost(b), lost(b) < 20)
	var copy := Fighter.new()
	w.add_child(copy)
	copy.world = w
	copy.setup(b.kind)
	b.chill = 40; b.ice = 1.0; b.skate_t = 2.0; b.birds = 3; b.birds_t = 4.0
	copy.unpack(b.pack(), 0, false)
	ok("the new powers are sent to the other players", b.pack().size() == Fighter.N and copy.chill == 40 and copy.ice == 1 and copy.skate_t == 2 and copy.birds == 3 and copy.birds_t == 4)
	copy.free()

## "Every fighter": each win brings the next one, until a side has won with them all.
func every_fighter() -> void:
	w.free()
	w = World.new()
	w.mode = 3
	add_child(w)
	a = w.add_fighter(100, "A", 5)
	b = w.add_fighter(101, "B", 5)
	a.camp = 0
	b.camp = 1
	w.new_match()
	var trolls := World.ranks(0)
	var trees := World.ranks(1)
	ok("there are four trolls and four trees", trolls.size() == 4 and trees.size() == 4)
	ok("both sides start with their first fighter", w.fighters.size() == 2 and a.kind == trolls[0] and b.kind == trees[0] and a.team != b.team)
	var fine := true
	for n in [[b, a], [a, b], [b, a], [b, a]]:       # a, b, a, a win
		var was := [a.kind, b.kind]
		w.set_phase(World.FIGHT, 100, "")
		w.hurt(n[0], n[1], 9999, Vector3.ZERO, {})
		await ticks(2)
		if w.phase == World.ROUND_END: w.new_round()
		fine = fine and (a.kind != was[0]) == (n[1] == a and w.phase != World.MATCH_END) and (b.kind != was[1]) == (n[1] == b)
	ok("the winner gets the next fighter, the loser keeps theirs", fine and a.kind == trolls[3] and b.kind == trees[1] and w.phase == World.COUNTDOWN)
	w.set_phase(World.FIGHT, 100, "")
	w.hurt(b, a, 9999, Vector3.ZERO, {})
	await ticks(2)
	ok("a win with every fighter wins the match", w.phase == World.MATCH_END and w.wins[0] == 4)
	w.new_match()
	ok("a new match starts from the first again", a.kind == trolls[0] and b.kind == trees[0])
	for n in range(1, 5):
		w.free()
		w = World.new()
		w.mode = 3
		add_child(w)
		for i in n: w.add_fighter(100 + i, "P", 0).camp = 1
		w.new_round()
		var c := [0, 0]
		for f in w.fighters.values(): c[f.team] += 1
		ok("%d on the side of the trees still get rivals (%d v %d)" % [n, c[0], c[1]], c[0] > 0 and c[1] > 0 and c[0] + c[1] <= 4)
	# The lobby
	Net.lobby = {mode = 3, size = 4, map = 1, playing = false, players = [[1, "Host", 0, 1]]}
	Net.picked(1, 6, 0)
	ok("the lobby keeps everybody's choice", Net.lobby.players[0] == [1, "Host", 6, 0] and Net.room() == 4)
	Net.lobby = {}

## Every map: safe starts, its hazard, and a real bot match.
func maps() -> void:
	var m := int(Cfg.args.maps)
	w = World.new()
	w.map = m
	w.size = 4
	add_child(w)
	var n: String = Arena.MAPS[m]
	for mode in 3:
		w.mode = mode
		for f in w.fighters.values(): w.remove(f)
		w.new_match()
		var starts := {}
		for f in w.fighters.values(): starts[f] = f.global_position
		await ticks(60)
		var good := true
		for f in starts:
			if f.global_position.distance_to(starts[f]) > 0.6 or not f.grounded: good = false
		ok("%s: safe starts, %s" % [n, Cfg.MODES[mode]], good)
	a = w.fighters.values()[0]
	b = w.fighters.values()[1]
	for f in w.fighters.values(): f.brain = Puppet.new()
	w.set_phase(World.FIGHT, 120, "")
	a.hp = 100.0
	match m:
		1, 6:
			w.emit("timber", [a.global_position, 0.0])
			await ticks(100)
			var before := a.hp
			await ticks(30)
			ok("a falling tree warns first, then hits", before == 100 and is_equal_approx(a.hp, 70))
			if m == 6: await night()
			else:
				a.brain.bits = Fighter.TORCH
				await ticks(1)
				ok("no torches by day, and everybody is seen", not a.torch and w.seen(a, b))
		2:
			spot(a, Vector3(30, 0, 0))
			w.hurt(a, b, 1, Vector3.ZERO, {})
			await ticks(80)
			ok("falling off costs 60 and puts you back", is_equal_approx(a.hp, 39) and a.global_position.y > -1 and a.grounded)
			spot(a, Vector3(30, 0, 0))
			await ticks(80)
			ok("a deadly fall counts for the last attacker", not a.alive and b.kills == 1)
		3:
			spot(a, Vector3(-4, -1.4, 0))
			await ticks(30)
			var x := a.global_position.x
			await ticks(400)
			ok("the river carries you over the falls", x > -3.5 and is_equal_approx(a.hp, 70) and a.global_position.y > -1)
		4:
			spot(a, Vector3(9, -0.7, 9))
			await ticks(70)
			ok("cold water hurts (%.0f left)" % a.hp, a.hp <= 94 and a.hp >= 88)
			spot(a, Vector3(0, 0.1, 0))
			await ticks(30)
			var dry := a.hp
			await ticks(60)
			ok("dry land is safe", a.hp == dry)
	w.mode = 0
	for f in w.fighters.values(): w.remove(f)
	var seen := {hit=0, dead=0, back=0, spawn=0, timber=0}
	w.happened.connect(func(t, _x): if seen.has(t): seen[t] += 1)
	w.new_match()
	var out := 0
	var edge := 60.0 if m == 2 else 34.0       # people do get thrown off the ridge
	var time := 0
	while seen.spawn < 6 and time < 60 * 300:
		await ticks(1)
		time += 1
		for f in w.fighters.values():
			if f.alive and (absf(f.global_position.x) > edge or absf(f.global_position.z) > edge or f.global_position.y > 20): out += 1
	ok("%s: bots finish five rounds, %.0f s each %s" % [n, time / 60.0 / 5, seen], seen.spawn >= 6 and seen.dead >= 12 and out == 0)
	ok("%s: bots do not keep falling (%d in 5 rounds)" % [n, seen.back], seen.back <= 15)

## Bot duels between every pair of fighters, shared between four processes. tests/table.py adds them up.
func night() -> void:
	for f in w.fighters.values(): w.hurt(f, null, 0, Vector3.ZERO, {}); f.act = 0; f.brain.bits = 0
	w.mode = 0
	for f in w.fighters.values(): f.team = f.slot
	if w.fighters.size() < 3:
		var c := w.add_fighter(2, "C", 0)
		c.setup(0)
		c.brain = Puppet.new()
		c.spawn(Vector3(-20, 0.05, -20), 0)
		c.team = 2
	var rest: Array = w.fighters.values().slice(2)
	for i in rest.size(): spot(rest[i], Vector3(-20, 0.05, -20 + i * 3)); rest[i].torch = false
	spot(a, Vector3(20, 0.05, 6)); spot(b, Vector3(20, 0.05, -6))
	a.torch = false; b.torch = true
	ok("a lit torch is seen from afar", w.seen(a, b))
	b.brain.bits = Fighter.TORCH
	await ticks(1)
	b.brain.bits = 0
	await ticks(2)
	ok("the torch key puts it out", not b.torch)
	ok("without a torch you are hidden at 12 metres", not w.seen(a, b))
	var copy := Fighter.new()
	b.torch = true
	w.add_child(copy)
	copy.world = w
	copy.setup(b.kind)
	copy.unpack(b.pack(), 0, false)
	ok("the torch is sent to the other players", copy.torch)
	copy.free()
	b.torch = false
	spot(rest[0], Vector3(20, 0.05, -10))
	rest[0].torch = true
	ok("somebody else's torch gives you away", w.seen(a, b))
	rest[0].torch = false
	spot(b, Vector3(20, 0.05, 3))
	ok("close by you are seen anyway", w.seen(a, b))

func balance() -> void:
	var pair := -1
	for x in Cfg.fighters.size():
		for y in range(x + 1, Cfg.fighters.size()):
			pair += 1
			if Cfg.args.has("only") and int(Cfg.args.only) not in [x, y]: continue
			if (x + y if Cfg.args.has("only") else pair) % 6 != int(Cfg.args.part): continue
			var score := [0, 0]
			var n := 0
			for g in int(Cfg.args.get("duels", 12)):
				arrange(x, y, 28)
				a.spawn(Vector3(0, 0.1, 14), 0); b.spawn(Vector3(0, 0.1, -14), PI)
				a.brain = Bot.new(a); b.brain = Bot.new(b)
				while w.phase == World.FIGHT:
					await ticks(1)
					n += 1
				score[0 if w.wins.has(a.team) else 1] += 1
			print("duels %d %d %d %d %d" % [x, y, score[0], score[1], n / 60])
