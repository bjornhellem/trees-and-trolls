extends Node
## Plays sounds, in the world or flat, and rumbles the controller.
const LIMIT := 32
var bank := {}
var live := 0
var missing := {}
var off := false

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	off = Cfg.headless()
	for f in ResourceLoader.list_directory("res://sounds"):
		if f.ends_with(".wav"):
			bank[f.get_basename()] = load("res://sounds/" + f)
	volume()

func volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, Cfg.volume)))
	AudioServer.set_bus_mute(0, Cfg.volume <= 0.0)

## `at` is a place in the world, or null for sounds that belong to the player.
func play(n: String, at = null, db := 0.0, pitch := 1.0) -> void:
	if not bank.has(n):
		if not missing.has(n): push_error("No sound called " + n)
		missing[n] = true
		return
	if off or live >= LIMIT:
		return
	var p: Node
	if at == null:
		p = AudioStreamPlayer.new()
	else:
		p = AudioStreamPlayer3D.new()
		p.unit_size = 9
		p.max_distance = 80
		p.max_db = 3
		p.panning_strength = 1.5
		p.attenuation_filter_cutoff_hz = 20500
	p.stream = bank[n]
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	add_child(p)
	if at != null:
		p.global_position = at
	live += 1
	p.finished.connect(func(): live -= 1; p.queue_free())
	p.play()

func rumble(weak: float, strong: float, time: float) -> void:
	if Cfg.rumble and Cfg.pad and not off:
		for d in Input.get_connected_joypads():
			Input.start_joy_vibration(d, weak, strong, time)
