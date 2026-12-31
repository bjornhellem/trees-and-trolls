class_name Hud
extends Control
## Health, abilities, warnings and scores, drawn directly.
const KEYS := ["Q", "E", "R", "F"]
const PAD := ["X", "Y", "RB", "LB"]
var w: World
var v: View
var hurts: Array = []     # [where from, time left, strength]
var marks: Array = []     # damage numbers
var feed: Array = []
var hit_t := 0.0
var big := ""
var big_t := 0.0
var hint := 0.0
var font: Font

func _ready() -> void:
	font = ThemeDB.fallback_font

func _process(dt: float) -> void:
	hit_t -= dt
	big_t -= dt
	hint -= dt
	for l in [hurts, marks, feed]:
		for x in l.duplicate():
			x[1] -= dt
			if x[1] <= 0:
				l.erase(x)

func hit(a: Array) -> void:
	if w.me == null:
		return
	if a[1] == w.me.slot:
		hit_t = 0.15
		var t: Fighter = w.fighters.get(a[0])
		if t:
			marks.append([t.middle() + Vector3(randf_range(-0.4, 0.4), 0.7, 0), 0.8, str(roundi(a[2])), a[4]])
	if a[0] == w.me.slot:
		hurts.append([a[3], 0.8, clampf(a[2] / 20.0, 0.3, 1)])

func dead(a: Array) -> void:
	var n := func(s): return w.fighters[s].pname if w.fighters.has(s) else "The wild"
	feed.append(["%s  felled  %s" % [n.call(a[1]), n.call(a[0])], 5.0])

func note(slot: int, text: String) -> void:
	if w.me and slot == w.me.slot:
		big = text
		big_t = 0.9

func text(at: Vector2, s: String, px: int, col := Color.WHITE, centre := true) -> void:
	var use := Ui.title_font() if px >= 26 and Ui.wordy(s) else font      # numbers and key letters stay plain
	var x := at.x - use.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / 2 if centre else at.x
	draw_string_outline(use, Vector2(x, at.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6 if px < 40 else 12, Color(0, 0, 0, 0.7 * col.a))
	draw_string(use, Vector2(x, at.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

func bar(r: Rect2, k: float, col: Color) -> void:
	draw_style_box(Ui.round_(Color(0.13, 0.09, 0.055, 0.92), Color(0.5, 0.37, 0.22), 7), r.grow(5))
	var w_ := r.size.x * clampf(k, 0, 1)
	if w_ > 2:
		draw_style_box(Ui.round_(col, col.darkened(0.25), 4), Rect2(r.position, Vector2(w_, r.size.y)))
		draw_rect(Rect2(r.position + Vector2(3, 2), Vector2(maxf(0, w_ - 6), r.size.y * 0.25)), Color(1, 1, 1, 0.16))

func edge(world_at: Vector3, col: Color, px: float) -> void:
	var to := world_at - v.cam.global_position
	var ang := angle_difference(v.pad.yaw, atan2(-to.x, -to.z))
	draw_arc(size / 2, size.y * 0.36, -PI / 2 - ang - 0.22, -PI / 2 - ang + 0.22, 16, col, px, true)

## Rivals getting ready to hit us from outside our view.
func behind(me: Fighter) -> Array:
	var out := []
	for f in w.fighters.values():
		var reach := 5.0 if f.def.attack.kind == "melee" and f.act == 1 else 22.0
		if f.act != 0 and str(f.info(f.act).kind) not in ["heal", "armor", "trap", "wall", "decoy", "hook", "shroom", "sapling", "giant", "fly", "skate", "flock", "berries", "ward"] and w.hostile(me, f) and f.global_position.distance_to(me.global_position) < reach:
			var to: Vector3 = f.global_position - me.global_position
			if absf(angle_difference(v.pad.yaw, atan2(-to.x, -to.z))) > 0.85:
				out.append(f)
	return out

func _draw() -> void:
	var me := w.me
	var c := size / 2
	if me and me.alive:
		draw_circle(c, 2.5, Color.WHITE)
		if hit_t > 0:
			for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				draw_line(c + d * 7, c + d * 14, Color(1, 0.85, 0.4), 3)
		var worst := 0.0
		for h in hurts:
			worst = maxf(worst, h[1] * h[2])
			edge(h[0], Color(1, 0.15, 0.1, minf(1, h[1] * 1.5)), 6 + 12 * h[2])
		# Warn about attacks from outside the view.
		if w.phase == World.FIGHT:
			for f in behind(me):
				edge(f.global_position, Color(1, 0.8, 0.2, 0.85), 7)
		if worst > 0:        # the edges of the view colour with blood or sap
			var col := Color(0.6, 0.02, 0.02) if me.def.side == "troll" else Color(0.85, 0.5, 0.05)
			for i in 7:
				draw_rect(Rect2(Vector2.ZERO, size).grow(-7.0 - i * 14), Color(col, worst * 0.6 * (1 - i / 7.0)), false, 14)
		var y := size.y - 60
		var full := float(me.def.hp)
		bar(Rect2(40, y, 320, 24), me.hp / full, Color(0.75, 0.2, 0.15) if me.def.side == "troll" else Color(0.9, 0.62, 0.15))
		text(Vector2(200, y + 19), "%d / %d" % [ceili(me.hp), int(full)], 18)
		bar(Rect2(40, y - 20, 320, 7), me.guard / 100, Color(0.6, 0.85, 1))
		text(Vector2(40, y - 34), me.def.name, 26, Color.WHITE, false)
		var state := ""
		if me.ice > 0: state = "Frozen solid"
		elif me.held > 0: state = "Held up"
		elif me.fear > 0: state = "Frightened: you cannot attack"
		elif me.root > 0: state = "Held by roots"
		elif me.stun > 0: state = "Stunned"
		elif me.slow > 0: state = "Slowed"
		elif w.icy(me): state = "Slipping on ice"
		elif me.chill > 25: state = "Getting cold: %d%%" % int(me.chill)
		elif Arena.wade(w.map, me.global_position) < 1: state = "Freezing" if w.map == 4 else "In the river"
		if state: text(c + Vector2(0, 130), state, 22, Color(1, 0.8, 0.3))
		var extra := []
		if me.carry > 0: extra.append("Attack to throw")
		if me.sap_t > 0: extra.append("Sap bomb! %.1f" % me.sap_t)
		if me.toll_t > 0: extra.append("Attacks cost you health %.0f" % ceilf(me.toll_t))
		if me.armor_t > 0: extra.append("Mirror stone %.0f" % ceilf(me.armor_t))
		if me.veil > 0: extra.append("Hidden %.1f" % me.veil)
		if me.giant > 0: extra.append("Giant %.0f" % ceilf(me.giant))
		if me.fly_t > 0: extra.append("Flying %.0f" % ceilf(me.fly_t))
		if me.skate_t > 0: extra.append("Sliding %.1f" % me.skate_t)
		if me.birds > 0: extra.append("%d waxwings: attack to send one" % int(me.birds))
		if me.dig_t > 0: extra.append("Underground %.1f: attack to burst up" % me.dig_t)
		for i in extra.size(): text(c + Vector2(0, 160 + i * 26), extra[i], 20, Color(0.85, 0.92, 1))
		for i in 4:
			var r := Rect2(size.x - 4 * 130 - 20 + i * 130, size.y - 96, 118, 66)
			var d: Dictionary = me.def.abilities[i]
			var left: float = me.cds[i] if i < 3 else 0.0
			var part := left / float(d.cd) if i < 3 else 1.0 - me.ult / 100.0
			var ready := part <= 0
			draw_style_box(Ui.plank(Color(0.27, 0.185, 0.115), Color(0.45, 0.34, 0.2)) if not ready else (Ui.plank(Color(0.36, 0.23, 0.08), Color(1, 0.82, 0.35)) if i == 3 else Ui.plank(Color(0.2, 0.31, 0.15), Color(0.72, 0.9, 0.5))), r)
			if part > 0: draw_style_box(Ui.round_(Color(0, 0, 0, 0.5), Color(0, 0, 0, 0), 8), Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4, maxf(8, (r.size.y - 4) * part))))
			text(r.position + Vector2(59, 28), (PAD[i] if Cfg.pad else KEYS[i]) if ready else ("%.0f" % ceilf(left) if i < 3 else "%d%%" % int(me.ult)), 24, Color.WHITE if ready else Color(0.7, 0.7, 0.7))
			text(r.position + Vector2(59, 54), d.name, 15 if (d.name as String).length() < 15 else 13)
		text(Vector2(size.x - 280, size.y - 108), "Dodge ready" if me.dodge_cd <= 0 else "Dodge %.1f" % me.dodge_cd, 16, Color.WHITE if me.dodge_cd <= 0 else Color(0.7, 0.7, 0.7))
		if Arena.dark(w.map):
			text(Vector2(size.x - 280, size.y - 134), "%s  Torch: %s" % ["D-pad up" if Cfg.pad else "T", "lit, everyone sees you" if me.torch else "out, you are hard to see"], 16, Color(1, 0.8, 0.45) if me.torch else Color(0.6, 0.72, 0.95))
	elif w.phase == World.FIGHT and not w.training:
		text(Vector2(c.x, size.y - 60), "Watching %s. You fight again next round." % (v.watch.pname if v.watch else "the fight"), 22)
	for m in marks:
		if not v.cam.is_position_behind(m[0]):
			text(v.cam.unproject_position(m[0]) - Vector2(0, (0.8 - m[1]) * 60), m[2], 24, Color(0.7, 0.85, 1, m[1] * 1.2) if m[3] else Color(1, 0.9, 0.5, m[1] * 1.2))
	for i in feed.size():
		text(Vector2(40, 50 + i * 26), feed[i][0], 18, Color.WHITE, false)
	if w.training:
		var lines := ["1  You: %s" % (me.def.name if me else ""), "2  Dummy: %s" % w.dummy.def.name, "3  Dummy: %s" % Dummy.DOES[w.dummy.brain.does],
			"4  Cooldowns: %s" % ("off" if w.free_cast else "on"), "5  Start over"]
		for i in lines.size():
			text(Vector2(size.x - 300, 50 + i * 28), lines[i], 18, Color.WHITE, false)
		var t: Dictionary = v.tally
		if t.hits:
			text(Vector2(c.x, 50), "%d damage in %d %s" % [roundi(t.total), t.hits, "hit" if t.hits == 1 else "hits"], 28, Color(1, 0.85, 0.4))
			text(Vector2(c.x, 78), "last hit %d,  %d per second" % [roundi(t.last), roundi(t.total / maxf(1, t.at - t.first))], 18)
		if me and me.alive:
			text(Vector2(c.x, 104 if t.hits else 50), "%.1f m to the dummy" % me.global_position.distance_to(w.dummy.global_position), 16, Color(0.85, 0.9, 0.85))
		if big_t > 0:
			text(Vector2(c.x, c.y + 90), big, 28)
		return
	if hint > 0 and w.map in [1, 2, 3, 4, 6]:
		text(Vector2(c.x, c.y + 60), Arena.MAPS[w.map], 34, Color(1, 0.95, 0.8, minf(1, hint)))
		text(Vector2(c.x, c.y + 92), Arena.HINTS[w.map], 20, Color(1, 1, 1, minf(1, hint)))
	# Scores
	var rows := []
	if w.sides():
		rows = [["Trolls", 0], ["Trees", 1]]
		if w.mode == 3:       # who each side plays now
			for r in rows: r[0] = "%s: %s" % [r[0], Cfg.fighters[w.rank(r[1])].name]
	else:
		for f in w.fighters.values():
			rows.append([f.pname, f.team])
	for i in rows.size():
		var mine: bool = me != null and rows[i][1] == me.team
		text(Vector2(size.x - (330 if w.mode != 3 else 370), 45 + i * 26), "%s  %s" % ["●".repeat(w.wins.get(rows[i][1], 0)) + "○".repeat(w.goal() - w.wins.get(rows[i][1], 0)), rows[i][0]], 18, View.FRIEND if mine else Color.WHITE, false)
	if w.phase == World.FIGHT:
		text(Vector2(c.x, 48), "%d:%02d" % [int(w.clock) / 60, int(w.clock) % 60], 28)
		if w.clock > World.ROUND_TIME - 0.8:
			text(Vector2(c.x, c.y - 90), "FIGHT!", 72, Color(1, 0.85, 0.4))
	elif w.phase == World.COUNTDOWN:
		text(Vector2(c.x, c.y - 90), str(ceili(w.clock)), 90)
	else:
		text(Vector2(c.x, c.y - 110), w.message, 48, Color(1, 0.85, 0.4))
	if big_t > 0:
		text(Vector2(c.x, c.y + 90), big, 28)
