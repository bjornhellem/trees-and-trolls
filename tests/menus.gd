extends "res://tests/shots.gd"
## Pictures of every menu, in shots/menu_*.
func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var m: Node = load("res://main.tscn").instantiate()
	add_child(m)
	await wait(1.6)
	await snap("menu_title")
	Cfg.fighter = 4
	m.stage.set_fighter(4)
	m.stage.set_map(3)
	m.play()
	await wait(1.0)
	await snap("menu_play")
	m.together()
	await wait(0.6)
	await snap("menu_together")
	m.network_help()
	await wait(0.3)
	await snap("menu_network")
	m.options()
	await wait(0.3)
	await snap("menu_settings")
	Updater.found = {version = "9.9.9", size = 1, notes = "What is new is told here."}
	m.title()
	await wait(0.3)
	await snap("menu_news")
	m.update_page()
	await wait(0.3)
	await snap("menu_update")
	Updater.found = {}
	Cfg.map = 4
	m.begin(0, 4, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await wait(3.6)
	m.world.me.cds[1] = 6.0
	m.world.me.hp *= 0.6
	await wait(0.2)
	await snap("menu_hud")
	m.pause()
	await wait(0.3)
	await snap("menu_pause")
	get_tree().paused = false
	get_tree().quit()
