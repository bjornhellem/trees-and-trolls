class_name Dummy
extends RefCounted
## The training partner. It faces you and does what you picked.
const DOES := ["Stands still", "Blocks", "Attacks", "Walks", "Fights back"]
var f: Fighter
var bot: Bot
var does := 0
var home := Vector3.ZERO
var t := 0.0
var calm := 9.0          # seconds since the last hit

func _init(fighter: Fighter) -> void:
	f = fighter
	bot = Bot.new(f)

func command(w, dt: float) -> Array:
	t += dt
	calm += dt
	if does == 4:
		return bot.command(w, dt)
	if w.me == null or not w.me.alive:
		return [0, f.yaw, 0.0]
	var to: Vector3 = w.me.middle() - f.eye()
	var y := lerp_angle(f.yaw, atan2(-to.x, -to.z), minf(1, 8 * dt))
	var p := atan2(to.y, Vector2(to.x, to.z).length())
	var gap := Vector2(to.x, to.z).length() - float(f.def.radius) - float(w.me.def.radius)
	match does:
		1: return [Fighter.BLOCK, y, p]
		2:     # one combo, then a pause to answer in
			var bits := Fighter.ATTACK if fmod(t, 3.2) < 1.5 else 0
			if f.def.attack.kind == "melee":
				if gap > float(f.def.attack.range) * 0.8: bits = Fighter.FWD
			elif gap > 16: bits = Fighter.FWD
			return [bits, y, p]
		3: return [Fighter.LEFT if fmod(t, 5.0) < 2.5 else Fighter.RIGHT, PI, 0.0]
	var back := home - f.global_position
	back.y = 0
	if calm > 2.0 and back.length() > 0.7:      # knocked away: walk back
		return [Fighter.FWD, atan2(-back.x, -back.z), 0.0]
	return [0, y, p]
