class_name Controls
extends RefCounted
## Turns keyboard, mouse and controller into one command per tick. Quick taps are remembered
## for a moment, so pressing slightly too early still works.
const KEEP := {Fighter.JUMP: 0.12, Fighter.DODGE: 0.2, Fighter.ATTACK: 0.22, Fighter.A1: 0.25, Fighter.A2: 0.25, Fighter.A3: 0.25, Fighter.ULT: 0.25, Fighter.TORCH: 0.2}
const KEYS := {KEY_SPACE: Fighter.JUMP, KEY_SHIFT: Fighter.DODGE, KEY_Q: Fighter.A1, KEY_E: Fighter.A2, KEY_R: Fighter.A3, KEY_F: Fighter.ULT, KEY_T: Fighter.TORCH}
const WALK := {KEY_W: Fighter.FWD, KEY_S: Fighter.BACK, KEY_A: Fighter.LEFT, KEY_D: Fighter.RIGHT}
const BUTTONS := {JOY_BUTTON_A: Fighter.JUMP, JOY_BUTTON_B: Fighter.DODGE, JOY_BUTTON_X: Fighter.A1, JOY_BUTTON_Y: Fighter.A2,
	JOY_BUTTON_RIGHT_SHOULDER: Fighter.A3, JOY_BUTTON_LEFT_SHOULDER: Fighter.ULT, JOY_BUTTON_DPAD_UP: Fighter.TORCH}
var yaw := 0.0
var pitch := 0.0
var early := {}          # bit -> seconds left
var held := {}           # keys and mouse buttons that are down
var axes := {}

func tap(bit: int) -> void:
	early[bit] = KEEP[bit]

func clear() -> void:
	early.clear()
	held.clear()
	axes.clear()

func event(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			yaw = wrapf(yaw - e.relative.x * 0.0025 * Cfg.sens, -PI, PI)
			pitch = clampf(pitch - e.relative.y * 0.0025 * Cfg.sens, -1.5, 1.5)
	elif e is InputEventKey:
		if e.echo: return
		Cfg.pad = false
		held[e.physical_keycode] = e.pressed
		if e.pressed and KEYS.has(e.physical_keycode): tap(KEYS[e.physical_keycode])
	elif e is InputEventMouseButton:
		Cfg.pad = false
		held["m%d" % e.button_index] = e.pressed
		if e.pressed and e.button_index == MOUSE_BUTTON_LEFT: tap(Fighter.ATTACK)
	elif e is InputEventJoypadButton:
		Cfg.pad = true
		if e.pressed and BUTTONS.has(e.button_index): tap(BUTTONS[e.button_index])
	elif e is InputEventJoypadMotion:
		var before: float = axes.get(e.axis, 0.0)
		axes[e.axis] = e.axis_value
		if absf(e.axis_value) > 0.4: Cfg.pad = true
		if e.axis == JOY_AXIS_TRIGGER_RIGHT and before < 0.4 and e.axis_value >= 0.4: tap(Fighter.ATTACK)

## Turning with the right stick: gentle near the middle, slower while a rival is in the sights.
func turn(dt: float, on_target: bool) -> void:
	var v := Vector2(axes.get(JOY_AXIS_RIGHT_X, 0.0), axes.get(JOY_AXIS_RIGHT_Y, 0.0))
	var n := clampf((v.length() - 0.15) / 0.8, 0, 1)
	if n <= 0:
		return
	v = v.normalized() * n * n * Cfg.stick * dt * (0.55 if on_target else 1.0)
	yaw = wrapf(yaw - v.x * 4.2, -PI, PI)
	pitch = clampf(pitch - v.y * 2.8, -1.5, 1.5)

func command(f: Fighter, dt: float) -> Array:
	var bits := 0
	for k in WALK:
		if held.get(k, false): bits |= WALK[k]
	var x: float = axes.get(JOY_AXIS_LEFT_X, 0.0)
	var y: float = axes.get(JOY_AXIS_LEFT_Y, 0.0)
	if Vector2(x, y).length() > 0.3:      # eight directions
		var a := Vector2(x, y).normalized()
		if a.x > 0.38: bits |= Fighter.RIGHT
		if a.x < -0.38: bits |= Fighter.LEFT
		if a.y > 0.38: bits |= Fighter.BACK
		if a.y < -0.38: bits |= Fighter.FWD
	if held.get("m1", false) or axes.get(JOY_AXIS_TRIGGER_RIGHT, 0.0) > 0.4: bits |= Fighter.ATTACK
	if held.get("m2", false) or axes.get(JOY_AXIS_TRIGGER_LEFT, 0.0) > 0.4: bits |= Fighter.BLOCK
	for b in early.keys():
		var now := true
		if f and b == Fighter.JUMP:
			now = f.grounded or f.jumps < int(f.def.jumps)
		elif f and b == Fighter.DODGE:
			now = f.dodge_cd <= 0 and f.stun <= 0
		if now:
			bits |= b
		early[b] -= dt
		var used: bool = b in [Fighter.JUMP, Fighter.DODGE, Fighter.TORCH] and now
		if used or early[b] <= 0 or (f and f.act != 0 and b not in [Fighter.JUMP, Fighter.DODGE]):
			early.erase(b)
	return [bits, yaw, pitch]
