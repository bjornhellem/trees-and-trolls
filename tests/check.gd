extends Node
## Runs inside a real game started with --check=host or --check=client, for tests/run.sh.
var t := 0.0
var world: World = null
var start := Vector3.INF
var moved := 0.0
var worst := 0.0
var hits := 0
var rounds := 0
var humans := 0
var torches := {}
var flips := 0         # torches of others that we saw go out or on

func aim() -> float:
	for f in world.fighters.values():
		if world.me and world.hostile(world.me, f):
			var to: Vector3 = f.global_position - world.me.global_position
			return atan2(-to.x, -to.z)
	return 0.0

func _physics_process(dt: float) -> void:
	t += dt
	if world: humans = maxi(humans, world.human_count())
	if world == null and get_parent().world:
		world = get_parent().world
		world.sampler = func(): return [Fighter.FWD | Fighter.ATTACK | (Fighter.JUMP if int(t * 2) % 5 == 0 else 0) | (Fighter.TORCH if Engine.get_physics_frames() % 90 == 0 else 0), aim(), 0.0]
		world.happened.connect(func(type, _a):
			if type == "hit": hits += 1
			if type == "spawn": rounds += 1; start = Vector3.INF)
	if world and Arena.dark(world.map):
		for f in world.fighters.values():
			if f == world.me or f.brain: continue
			if torches.get(f.slot, f.torch) != f.torch: flips += 1
			torches[f.slot] = f.torch
	if world and world.me and world.me.alive and world.phase == World.FIGHT:
		if start == Vector3.INF: start = world.me.global_position
		moved = maxf(moved, start.distance_to(world.me.global_position))
		worst = maxf(worst, world.slip.length())
	if t > float(Cfg.args.get("time", 14)):
		var ok := humans == int(Cfg.args.get("expect", 2)) and moved > 2.0 and hits > 0 and (flips > 1 or not (world and Arena.dark(world.map)))
		print("%s %s: humans=%d fighters=%d moved=%.1f hits=%d rounds=%d worst_correction=%.2f torches=%d" % ["PASS" if ok else "FAIL", Cfg.args.check, humans, world.fighters.size() if world else 0, moved, hits, rounds, worst, flips])
		get_tree().quit(0 if ok else 1)
