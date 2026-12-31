class_name Stage
extends Node3D
## What is behind the main menu: a map, with the chosen fighter standing in it.
## Where the fighter stands on each map, and which way the camera looks.
const PLACE := {1: [Vector3(0, 0, 15.4), 0.0], 2: [Vector3(9.5, 0, 8.0), 0.5], 3: [Vector3(-3, 0, 11.0), 0.95], 4: [Vector3(0, 0, 14.0), 0.0], 6: [Vector3(0, 0, 15.4), 0.0]}
var cam := Camera3D.new()
var arena := {}
var map := -1
var f: Fighter
var body: Body
var time := 0.0
var show_off := 2.5
var yaw := 0.0

func _ready() -> void:
	add_child(cam)
	cam.fov = 48
	cam.current = true
	set_map(Cfg.map)
	set_fighter(Cfg.fighter)

func set_map(m: int) -> void:
	if m < 1: m = maxi(1, map)          # "Random" keeps what is there
	if m == map: return
	map = m
	if arena.has("root"): arena.root.free()
	arena = Arena.build(self, m)
	yaw = PLACE[m][1]
	place()

func set_fighter(k: int) -> void:
	if f:
		f.free()
		body.free()
	f = Fighter.new()
	add_child(f)
	f.setup(k)
	f.process_mode = Node.PROCESS_MODE_DISABLED
	f.alive = true
	f.grounded = true
	body = Body.new()
	add_child(body)
	body.build(f)
	body.tag.text = ""
	show_off = 0.25
	place()

func place() -> void:
	if f == null: return
	f.global_position = PLACE[map][0]
	f.yaw = yaw + PI + 0.12
	f.torch = Arena.dark(map)

func _process(dt: float) -> void:
	time += dt
	show_off -= dt
	if show_off < 0:                    # shows off a little now and then
		show_off = randf_range(4, 8)
		body.release(1, randi() % 3)
	body.update(dt, f.global_position, Color.WHITE)
	body.tag.visible = false
	var tall := float(f.def.height)
	var turn := Basis(Vector3.UP, yaw + 0.05 * sin(time * 0.21))
	cam.global_position = f.global_position + turn * Vector3(0.0, tall * 0.62 + 0.05 * sin(time * 0.5), 3.1 + tall * 1.1)
	cam.look_at(f.global_position + Vector3.UP * tall * 0.55)
