class_name Body
extends Node3D
## The fighters' bodies: sculpted models (tools/sculpt.cpp) with joints, moved from here.
## Also small helpers for simple shapes, used by the effects.
enum {ROOT, TORSO, HEAD, JAW, ARML, ARMR, FOREL, FORER, LEGL, LEGR, SHINL, SHINR, TAIL}
const PARENT := [-1, ROOT, TORSO, HEAD, TORSO, TORSO, ARML, ARMR, ROOT, ROOT, LEGL, LEGR, TORSO]
const STYLE := {"mountain_troll": 0, "birch": 1, "forest_troll": 0, "bridge_troll": 3, "old_spruce": 2, "twisted_pine": 2, "frost_troll": 0, "rowan": 2}
const SKIN := {"mountain_troll": Color(0.46, 0.45, 0.4), "birch": Color(0.88, 0.87, 0.82), "forest_troll": Color(0.42, 0.47, 0.3),
	"bridge_troll": Color(0.36, 0.42, 0.48), "old_spruce": Color(0.33, 0.25, 0.19), "twisted_pine": Color(0.52, 0.34, 0.23), "frost_troll": Color(0.44, 0.58, 0.66), "rowan": Color(0.55, 0.52, 0.47)}
var f: Fighter
var bones: Skeleton3D
var arms: Array[Vector3] = [Vector3(0, 0.2, 0), Vector3(0, 0.2, 0)]     # shoulder forward, elbow, shoulder out
var lean := Vector3.ZERO     # how the torso is turned
var paint: ShaderMaterial
var mouth := 0.0             # 0 shut, 1 wide open
var blink := 2.0
var life := randf() * 9      # breathing
var tag: Label3D
var shield: MeshInstance3D
var flash := 0.0
var swing := 0.0
signal happened(what: String, at: Vector3)
var did := 1
var did_i := 0
var hold := 0.0
var stop := Vector3.INF
var lag := Vector3.ZERO
var squash := 0.0
var act_was := 0
var dodge_was := 0.0
var jumps_was := 0
var ground_was := true
var fall := 0.0
var size := 1.0
var ghost_was := 0.0
var drift := Vector3.ZERO    # our speed a moment ago; the difference is how hard we push
var running := false
var stride := 0.0
var own := false
var known := true            # false: somewhere in the dark, so no name above the head
var torch: Torch = null

static func part(to: Node3D, mesh: Mesh, at: Vector3, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = at
	m.rotation_degrees = rot
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.9
	m.material_override = mat
	to.add_child(m)
	return m

static func ball(r: float, tall := 1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2 * tall
	s.radial_segments = 16
	s.rings = 8
	return s

static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

static func rod(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 10
	return c

static func paint_of(style: int, arm := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/fighter.gdshader")
	m.set_shader_parameter("style", style)
	m.set_shader_parameter("arm", arm)
	m.set_shader_parameter("grain", preload("res://textures/grain.res"))
	return m

static func skin(id: String, arm := false) -> ShaderMaterial:
	return paint_of(STYLE[id], arm)

## A sculpted model with its joints: a skeleton with the mesh as its first child.
static func jointed(file: String, mat: Material) -> Skeleton3D:
	var mesh: Mesh = load("res://models/%s.res" % file)
	var rest: PackedVector3Array = mesh.get_meta("rest")
	var sk := Skeleton3D.new()
	for i in rest.size():
		sk.add_bone(str(i))
		if i > 0: sk.set_bone_parent(i, PARENT[i])
		sk.set_bone_rest(i, Transform3D(Basis(), rest[i] - (rest[PARENT[i]] if i > 0 else Vector3.ZERO)))
	sk.reset_bone_poses()
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.skin = sk.create_skin_from_rest_transforms()
	m.material_override = mat
	m.layers = 2             # stains and cracks stay on the ground
	sk.add_child(m)
	m.skeleton = NodePath("..")
	return sk

func build(fighter: Fighter) -> void:
	f = fighter
	var id: String = f.def.id
	paint = skin(id)
	bones = jointed(id, paint)
	add_child(bones)
	tag = Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position.y = float(f.def.height) + 0.9
	tag.pixel_size = 0.007
	tag.outline_size = 10
	add_child(tag)
	var smooth := ball(float(f.def.radius) + 0.45, 1.5)
	smooth.radial_segments = 48
	smooth.rings = 24
	shield = part(self, smooth, Vector3(0, float(f.def.height) * 0.5, 0), Color(0.6, 0.85, 1, 0.14))
	shield.material_override = Fx.shader("shield", Color(0.6, 0.85, 1))
	shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield.visible = false

## The torch, made the first time it is lit.
func light_up(on: bool) -> void:
	if on and torch == null:
		torch = Torch.new(f.def.side == "tree", true)
		torch.scale = Vector3.ONE * (1.25 if f.big() else 1.0)
		add_child(torch)
		hold_torch()
	if torch: torch.visible = on

func hold_torch() -> void:
	var elbow := bones.get_bone_global_pose(FOREL)
	var arm: Vector3 = bones.get_bone_rest(FOREL).origin          # from shoulder to elbow; the forearm is about as long
	torch.position = elbow * (arm * 0.95 + Vector3(0, 0, -0.1))
	torch.basis = Basis.from_euler(Vector3(-0.25, 0, 0.12)).scaled(torch.scale)

## The world says an action went off: show it.
func release(a: int, i: int) -> void:
	swing = 1.0
	did = a
	did_i = i

## Arm angles for getting ready (go = false) and for the blow itself (go = true). s is -1 left, 1 right.
func pose(a: int, i: int, s: int, go: bool) -> Vector3:
	var d := f.info(a)
	match str(d.kind):
		"melee":
			if i == 2: return Vector3(0.7, 0, -0.25 * s) if go else Vector3(2.9, 0, -0.2 * s)
			if s == (-1 if i == 0 else 1): return Vector3(1.75, 0, -0.35 * s) if go else Vector3(-0.9, 0, 0.5 * s)
			return Vector3(0.9, 0, -0.3 * s)
		"shot":
			if d.shape == "boulder": return Vector3(1.1, 0, 0) if go else Vector3(3.0, 0, 0.1 * s)
			if a == 1 and i < 2 and s != (-1 if i == 0 else 1): return Vector3(0.5, 0, 0.1 * s)
			return Vector3(1.7, 0, 0) if go else Vector3(0.7, 0, 0.5 * s)
		"breath": return Vector3(1.5, 0, 0.35 * s) if go else Vector3(0.3, 0, 1.0 * s)
		"twister", "toll", "hook", "fault", "avalanche", "berries": return Vector3(1.6, 0, 0.1 * s) if go else Vector3(0.6, 0, 0.7 * s)
		"giant", "ward": return Vector3(0.6, 0, 1.3 * s)
		"flock", "thunder", "icicle": return Vector3(3.0, 0, 0.35 * s) if go else Vector3(2.4, 0, 0.9 * s)
		"grab", "reel": return Vector3(2.7, 0, 0) if go else Vector3(1.4, 0, 0.45 * s)
		"burst":
			if float(d.arc) > 100: return Vector3(1.5, 0, 1.3 * s) if go else Vector3(1.5, 0, -0.9 * s)
			return Vector3(0.3, 0, 1.3 * s) if go else Vector3(1.2, 0, -0.6 * s)
		"dash", "leap", "skate": return Vector3(-1.2, 0, 0.3 * s)
		"rush": return Vector3(1.6, 0, -0.5 * s) if go else Vector3(-1.0, 0, 0.3 * s)
	return Vector3(0.7, 0, -0.2 * s) if go else Vector3(2.9, 0, 0.3 * s)

func update(dt: float, at: Vector3, colour: Color) -> void:
	visible = f.alive and not own
	var real := dt
	# Hit pause: hold still and shiver, then catch up with where the fighter really is.
	if hold > 0:
		hold -= dt
		if stop == Vector3.INF: stop = global_position
		global_position = stop + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.05
		lag = stop - at
		dt *= 0.05
	else:
		stop = Vector3.INF
		lag = lag.lerp(Vector3.ZERO, minf(1, 16 * dt)) if lag.length() < 4 else Vector3.ZERO
		global_position = at + lag
	rotation.y = f.yaw
	var troll: bool = f.def.side == "troll"
	var big := f.big() or f.giant > 0
	size = lerpf(size, f.bulk(), minf(1, 5 * real))
	if f.dig_t > 0: visible = false
	var ghost := 0.93 if f.veil > 0 else 0.0
	if ghost != ghost_was:
		ghost_was = ghost
		for m in find_children("*", "MeshInstance3D", true, false):
			m.transparency = ghost
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if ghost > 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	tag.visible = f.veil <= 0 and known
	light_up(f.shines())
	if torch: torch.burn(dt, f.shines())
	paint.set_shader_parameter("eyes", 1.0 if known else 0.06)
	if f.alive:
		cues(troll, big)
	swing = maxf(0, swing - dt * 3.6)
	flash = maxf(0, flash - dt * 6)
	squash = lerpf(squash, 0.0, minf(1, 10 * dt))
	scale = Vector3(1 + squash * 0.5, 1 - squash, 1 + squash * 0.5) * size
	paint.set_shader_parameter("flash", flash)
	var pace := Vector2(f.velocity.x, f.velocity.z).length()
	var flat := Vector3(f.velocity.x, 0, f.velocity.z)
	drift = drift.lerp(flat, minf(1, 7 * dt))
	var push := (Basis(Vector3.UP, f.yaw).inverse() * (flat - drift)).limit_length(7)
	var fast := pace > float(f.def.speed) * (0.55 if running else 0.75)
	if fast != running and f.alive and f.grounded and f.dodge_t <= 0:
		running = fast
		happened.emit("scuff", at)
	var walks := f.alive and f.grounded and f.dodge_t <= 0 and pace > 1.0
	var before := stride
	if f.skate_t > 0 or f.ice > 0: walks = false
	if walks: stride += pace * dt * (1.5 if big else 2.0)
	if walks and floori(before / PI) != floori(stride / PI):
		Sfx.play("step_troll" if big else "step_tree", at, (-9.0 if own else -2.0) if big else (-15.0 if own else -8.0))
		happened.emit("step", at)
	paint.set_shader_parameter("cold", 0.85 if f.ice > 0 else clampf(f.chill / 100.0, 0, 1) * 0.45)
	if f.ice <= 0: limbs(real, pace, push)      # frozen in the middle of a movement
	shield.visible = f.blocking or f.armor_t > 0
	shield.material_override.set_shader_parameter("color", Color(0.8, 0.95, 1) if f.armor_t > 0 else Color(0.5, 0.8, 1, 0.8))
	shield.material_override.set_shader_parameter("hit", flash)
	tag.text = "%s\n%d" % [f.pname, ceili(f.hp)]
	tag.modulate = colour

func turn(bone: int, x: float, y := 0.0, z := 0.0) -> void:
	bones.set_bone_pose_rotation(bone, Quaternion.from_euler(Vector3(x, y, z)))

## Every joint, every frame.
func limbs(dt: float, pace: float, push: Vector3) -> void:
	life += dt
	var go := swing > 0.15
	var amount := minf(1, pace / 3) if f.grounded and f.skate_t <= 0 else 0.0
	var walk := sin(stride) * amount
	var limp := f.stun > 0 or f.held > 0
	for i in 2:
		var s := -1 if i == 0 else 1
		# legs: the knee bends while the foot swings forward, and both tuck up in the air
		var bend := 0.12 + 0.95 * maxf(0, cos(stride) * s) * amount + squash * 2.2
		var hip := walk * s * 0.7 + squash * 1.1 + 0.05
		if not f.grounded:
			hip = 0.75 if s > 0 else 0.1
			bend = 1.1 if s > 0 else 0.7
		if f.dodge_t > 0: hip = 0.5 * s; bend = 0.8
		if f.skate_t > 0 and f.grounded: hip = 0.35 + 0.45 * sin(life * 4) * s; bend = 0.55
		if limp and not f.grounded: hip = 0.3 * sin(life * 9 + i * 2); bend = 0.6
		var k := minf(1, 18 * dt)
		var hip_was := bones.get_bone_pose_rotation(LEGL + i).get_euler().x
		var knee_was := bones.get_bone_pose_rotation(SHINL + i).get_euler().x
		turn(LEGL + i, lerpf(hip_was, hip, k))
		turn(SHINL + i, lerpf(knee_was, -bend, k))
		# arms: shoulder forward, elbow, shoulder out
		var goal := Vector3(-walk * s * 0.55, 0.3 + 0.35 * amount, 0.05 * s + 0.03 * sin(life * 1.7) * s)
		if not f.grounded: goal = Vector3(-0.3, 0.6, 0.55 * s)
		if go:
			goal = pose(did, did_i, s, true)
			goal.y = 0.12
		if f.act != 0:
			goal = pose(f.act, f.combo, s, false)
			goal.y = 1.25 if goal.x < 2 else 0.6
		if s < 0 and torch and torch.visible and not go and f.act == 0: goal = Vector3(0.75, 0.95, -0.3)
		if f.blocking: goal = Vector3(1.0, 1.5, -0.35 * s)
		if f.carry > 0: goal = Vector3(2.0, 0.25, 0.05 * s)
		if f.fly_t > 0 and f.act == 0 and not go: goal = Vector3(0.2, 0.2, 1.4 * s + sin(life * 14) * 0.2 * s)
		if f.skate_t > 0 and f.act == 0 and not go: goal = Vector3(-0.5 + 0.4 * sin(life * 4) * s, 0.4, 0.8 * s)
		if f.storm_t > 0: goal = Vector3(1.5, 0.3, 0.35 * s)
		if f.fear > 0: goal = Vector3(1.7 + randf() * 0.1, 1.7, -0.4 * s)
		if limp: goal = Vector3(-0.3 + 0.3 * sin(life * 13 + i), 0.5, 0.8 * s)
		arms[i] = arms[i].lerp(goal, minf(1, (40 if swing > 0.6 else 24) * dt))
		turn(ARML + i, arms[i].x, 0, arms[i].z)
		turn(FOREL + i, arms[i].y)
	var want := Vector3(push.z * 0.055, 0, -push.x * 0.05)
	if f.act == 6: want.x -= 0.5
	elif f.dodge_t > 0 or f.dash_t > 0 or f.skate_t > 0: want.x -= 0.4
	elif f.stun > 0: want.x += 0.28 + 0.1 * sin(f.stun * 25)
	elif f.act != 0: want.x += 0.16
	elif swing > 0.4: want.x -= 0.22
	else: want.x -= 0.1 * amount
	# the whole back turns with a punch
	if f.act == 1 and f.combo < 2: want.y = 0.5 if f.combo == 0 else -0.5
	elif go and did == 1 and did_i < 2: want.y = -0.55 if did_i == 0 else 0.55
	else: want.y = cos(stride) * 0.1 * amount
	lean = lean.lerp(want, minf(1, 16 * dt))
	turn(TORSO, lean.x + 0.012 * sin(life * 1.7), lean.y, lean.z)
	bones.set_bone_pose_position(TORSO, bones.get_bone_rest(TORSO).origin + Vector3.UP * (absf(sin(stride)) * 0.06 * amount + 0.012 * sin(life * 1.7) - squash * 0.3))
	turn(HEAD, clampf(f.pitch, -0.7, 0.7) * 0.7 - lean.x * 0.8, -lean.y * 0.85, -lean.z * 0.6 + (0.25 * sin(life * 22) if f.fear > 0 or f.stun > 0 else 0.03 * sin(life * 0.9)))
	# mouth, eyes and tail
	var open := 0.0
	if f.storm_t > 0 or f.act > 1 or f.stun > 0 or f.held > 0 or f.fear > 0: open = 1.0
	elif go: open = 1.0 if did > 1 else 0.6
	elif f.act == 1: open = 0.25
	mouth = lerpf(mouth, open, minf(1, 16 * dt))
	turn(JAW, -0.2 * mouth)
	blink -= dt
	if blink < -0.12: blink = randf_range(1.5, 5)
	paint.set_shader_parameter("blink", 1.0 if blink < 0 or f.stun > 0.2 else 0.0)
	if torch: hold_torch()
	turn(TAIL, 0.15 * sin(life * 1.3) + 0.3 * amount, 0.45 * sin(life * 2.1) + 0.4 * walk)

## Sounds that follow from what the fighter is doing. Rivals can be heard getting ready to hit.
func cues(troll: bool, big: bool) -> void:
	var at := f.middle()
	if f.act != 0 and act_was == 0 and (troll or f.act > 1) and str(f.info(f.act).kind) not in ["dash", "slam", "hook", "decoy"]:
		Sfx.play("grunt" if troll else "creak", at, -12.0 if own else (0.0 if f.act > 1 else -5.0), 1.0 if f.act == 1 else 0.8)
	if f.dodge_t > dodge_was + 0.05:
		Sfx.play("dodge", at, -4)
		happened.emit("puff", f.global_position)
	if f.jumps > jumps_was and f.velocity.y > 2:
		Sfx.play("jump", at, -5, 0.75 if big else 1.15)
		happened.emit("jump", f.global_position)
	if f.grounded and not ground_was:
		if fall < -4:
			Sfx.play("land_heavy" if big else "land", at, clampf(-fall - 9, -4, 3), clampf(1.25 + fall * 0.03, 0.7, 1.1))
			squash = clampf(-fall * 0.03, 0.12, 0.34)
			happened.emit("land", f.global_position)
	fall = f.velocity.y if not f.grounded else 0.0
	act_was = f.act
	dodge_was = f.dodge_t
	jumps_was = f.jumps
	ground_was = f.grounded
