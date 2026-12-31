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
	Cfg.mode = 3
	m.play()
	await wait(0.4)
	await snap("menu_ranks")
	Net.online = true
	Net.lobby = {mode = 3, size = 4, map = 1, playing = false, players = [[1, "Player", 6, 0], [7, "Guest", 7, 1], [8, "Sixteen letters!", 3, 1], [9, "Another guest", 5, 0]]}
	m.lobby_page()
	await wait(0.4)
	await snap("menu_lobby")
	Net.lobby.mode = 0
	Cfg.mode = 0
	m.lobby_page()
	await wait(0.4)
	await snap("menu_lobby2")
	Net.lobby = {}
	Net.online = false
	Cfg.mode = 0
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
