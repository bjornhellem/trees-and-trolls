extends Node
## Menus, and starting and leaving games.
var world: World = null
var view: View = null
var layer := CanvasLayer.new()
var panel: Control = null
var status: Label = null
var list: VBoxContainer = null
var stage: Stage = null
var fps: Label

func _ready() -> void:
	add_child(layer)
	fps = label(self, "", 17, Color(0.8, 1, 0.7))
	fps.add_theme_constant_override("outline_size", 6)
	fps.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	var top := CanvasLayer.new()          # above every menu
	top.layer = 20
	add_child(top)
	fps.reparent(top, false)
	fps.position = Vector2(12, 6)
	fps.process_mode = PROCESS_MODE_ALWAYS
	var beat := Timer.new()
	beat.wait_time = 0.5
	beat.autostart = true
	beat.process_mode = PROCESS_MODE_ALWAYS
	beat.timeout.connect(show_fps)
	add_child(beat)
	show_fps()
	if Updater.finishing():
		label(box("Trees and Trolls"), "Putting the new version in place...", 24)
		Updater.finish()
		return
	if Cfg.args.has("update-test"):       # tests: update at once, whatever version this is
		await Updater.check()
		await Updater.install()
		return
	Net.joined.connect(func(info): begin(info.mode, info.size, false, false, info.map))
	Net.failed.connect(func(why): leave(why))
	Net.lost.connect(func(why): leave(why))
	if Cfg.args.has("net-test"):          # tests: what the network looks like from inside the game
		print("net-test: blocked=%s, joining=%s" % [Net.blocked(), Net.blocked(str(Cfg.args["net-test"]))])
		print("net-test: found=%s" % [await Net.find_games()])
		get_tree().quit()
		return
	if Cfg.args.has("host"):
		host()
	elif Cfg.args.has("join"):
		Net.join(Cfg.args.join)
	elif Cfg.args.has("training"):
		begin(0, 2, true, true)
	elif Cfg.args.has("practice"):
		begin(Cfg.mode, Cfg.size, true)
	else:
		title()
	if Cfg.args.has("check"):
		add_child(load("res://tests/check.gd").new())

func show_fps() -> void:
	fps.visible = Cfg.fps_show
	fps.text = "%d FPS" % Engine.get_frames_per_second()

func begin(mode: int, size: int, server: bool, training := false, map := -1) -> void:
	clear_panel()
	if stage: stage.free()
	stage = null
	world = World.new()
	world.mode = mode
	world.size = size
	world.training = training
	world.random_map = server and Cfg.map == 0
	world.map = map if map >= 0 else (Cfg.map if Cfg.map > 0 else randi_range(1, 4))
	add_child(world)
	if not Cfg.headless():
		view = View.new(world)
		add_child(view)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if server:
		world.start()

func host() -> void:
	if Net.host() != OK:
		title("Could not host: another game is already using port %d." % Net.port)
		return
	begin(Cfg.mode, Cfg.size, true)

func leave(why := "") -> void:
	Net.close()
	for n in [view, world]:
		if n:
			n.queue_free()
	view = null
	world = null
	title(why)

func _unhandled_input(e: InputEvent) -> void:
	if world and view and ((e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and e.pressed and (e.button_index == JOY_BUTTON_START or (panel and e.button_index == JOY_BUTTON_B)))):
		if panel: resume()
		else: pause()

## Controllers need something selected before they can move around a menu.
func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton: Cfg.pad = true
	elif e is InputEventKey or e is InputEventMouseButton: Cfg.pad = false
	if panel and e is InputEventJoypadButton and e.pressed and get_viewport().gui_get_focus_owner() == null:
		focus_first()
		get_viewport().set_input_as_handled()

func focus_first() -> void:
	if panel:
		for b in panel.find_children("*", "Button", true, false):
			b.grab_focus()
			return

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and view and panel == null and not Cfg.args.has("check"):
		pause()

# --- building menus --------------------------------------------------------
func clear_panel() -> void:
	if panel:
		panel.queue_free()
	panel = null
	status = null

## A menu in the middle of the screen, on a wooden board.
func box(title_text: String, dim := Color(0.01, 0.03, 0.02, 0.5)) -> VBoxContainer:
	var bg := sheet(dim)
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(mid)
	var v := board(mid, 800)
	heading(v, title_text, 52).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return v

func sheet(dim: Color) -> Control:
	clear_panel()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bg := ColorRect.new()
	bg.color = dim
	bg.theme = Ui.theme()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	panel = bg
	return bg

func board(to: Node, wide: float) -> VBoxContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size.x = wide
	to.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	return v

func heading(to: Node, t: String, px: int) -> Label:
	var l := label(to, t, px, Ui.GOLD)
	l.add_theme_font_override("font", Ui.title_font())
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.02, 0.9))
	l.add_theme_constant_override("outline_size", int(px / 5.0))
	return l

## A page of the main menu: buttons to the left, the fighter in the forest, and who they are to the right.
func page(title_text: String, px: int) -> VBoxContainer:
	if stage == null and not Cfg.headless():
		stage = Stage.new()
		add_child(stage)
	var bg := sheet(Color(0, 0, 0, 0))
	bg.add_child(Ui.shade(Vector2(0, 0), Vector2(0.6, 0), 0.82))
	bg.add_child(Ui.shade(Vector2(1, 0), Vector2(0.6, 0), 0.5))
	var left := VBoxContainer.new()
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = 70
	left.offset_right = 590
	left.offset_top = 40
	left.offset_bottom = -40
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 12)
	bg.add_child(left)
	heading(left, title_text, px)
	var right := VBoxContainer.new()
	right.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	right.offset_left = -500
	right.offset_right = -50
	right.offset_top = 40
	right.offset_bottom = -40
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	bg.add_child(right)
	about(board(right, 450))
	return left

## Choose a fighter, and read about them.
func about(v: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 5)
	var show := func():
		for c in words.get_children(): c.queue_free()
		var d: Dictionary = Cfg.fighters[Cfg.fighter]
		heading(words, d.name, 38)
		label(words, "%d health.  %s.  %s." % [int(d.hp), d.strength, d.weakness], 16, Ui.PALE)
		for i in 4:
			var h := HBoxContainer.new()
			words.add_child(h)
			var col := Color(1, 0.7, 0.35) if i == 3 else Color(0.72, 0.88, 0.55)
			label(h, (Hud.PAD if Cfg.pad else Hud.KEYS)[i], 20, col).custom_minimum_size.x = 34
			heading(h, d.abilities[i].name, 23).add_theme_color_override("font_color", col)
			label(words, str(d.abilities[i].text).left(1).to_upper() + str(d.abilities[i].text).substr(1) + ".", 16, Ui.PALE)
	var g := ButtonGroup.new()
	for i in Cfg.fighters.size():
		var b := button(grid, Cfg.fighters[i].name, func():
			Cfg.fighter = i
			show.call()
			if stage: stage.set_fighter(i))
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = i == Cfg.fighter
	v.add_child(words)
	words.custom_minimum_size.y = 430      # the board keeps its size
	show.call()

func label(to: Node, t: String, px := 18, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if to is VBoxContainer else TextServer.AUTOWRAP_OFF
	to.add_child(l)
	return l

func button(to: Node, t: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = t
	if not Ui.wordy(t): b.add_theme_font_override("font", ThemeDB.fallback_font)
	b.add_theme_font_size_override("font_size", 20)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func(): Sfx.play("click", null, -4); f.call())
	to.add_child(b)
	return b

func row(to: Node, name_text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	to.add_child(h)
	if name_text != "":
		label(h, name_text, 20).custom_minimum_size.x = 105 if to.get_parent().custom_minimum_size.x < 600 else 165
	return h

func choices(to: Node, name_text: String, names: Array, now: int, f: Callable, columns := 0) -> void:
	var h: Container = row(to, name_text)
	if names.size() > 5 or columns:
		var grid := GridContainer.new()
		grid.columns = columns if columns else 3
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 10)
		h.add_child(grid)
		h = grid
	var g := ButtonGroup.new()
	for i in names.size():
		var b := button(h, str(names[i]), func(): f.call(i))
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = i == now

func fighter_picker(to: Node, changed: Callable) -> void:
	var about: Array[Label] = []
	var show := func():
		var d: Dictionary = Cfg.fighters[Cfg.fighter]
		var lines := ["%d health.  %s.  %s." % [int(d.hp), d.strength, d.weakness]]
		for i in 4: lines.append("%s  %s: %s." % [Hud.KEYS[i], d.abilities[i].name, d.abilities[i].text])
		about[0].text = "\n".join(lines)
	choices(to, "Fighter", Cfg.fighters.map(func(d): return d.name), Cfg.fighter, func(i):
		Cfg.fighter = i
		show.call()
		changed.call())
	about.append(label(to, "", 16, Color(0.8, 0.88, 0.8)))
	show.call()

func title(why := "") -> void:
	var v := page("Trees and Trolls", 74)
	big_button(v, "Play alone", play)
	big_button(v, "Play together", together)
	big_button(v, "Training ground", func(): Cfg.save(); begin(0, 2, true, true))
	big_button(v, "Settings and controls", options)
	if Updater.possible() and Cfg.news and not Updater.checked and not Cfg.headless():
		Updater.check()
	var fresh := func(): return "Update to version %s" % Updater.found.version if not Updater.found.is_empty() else ""
	var up := button(v, fresh.call(), update_page)
	up.custom_minimum_size.y = 50
	up.add_theme_stylebox_override("normal", Ui.plank(Color(0.36, 0.23, 0.08), Color(1, 0.82, 0.35)))
	up.visible = up.text != ""
	on_update(up, func(): up.text = fresh.call(); up.visible = up.text != "")
	big_button(v, "Quit", func(): Cfg.save(); get_tree().quit())
	status = label(v, why if why else (Updater.said if Cfg.args.has("updated") and not Updater.checked else ""), 18, Color(1, 0.8, 0.5))
	label(v, "Version " + Updater.version(), 14, Color(0.7, 0.75, 0.7))
	if Cfg.pad: focus_first.call_deferred()

## Calls f whenever the updater has news, for as long as n is shown.
func on_update(n: Node, f: Callable) -> void:
	Updater.changed.connect(f)
	n.tree_exiting.connect(func(): if Updater.changed.is_connected(f): Updater.changed.disconnect(f))

## Looks for a new version, and installs it when asked.
func update_page(back_to_game := false) -> void:
	var v := box("Update")
	var words := label(v, "", 20)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var notes := label(v, "", 16, Ui.PALE)
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.custom_minimum_size.y = 26
	v.add_child(bar)
	var go := button(v, "Download and restart", Updater.install)
	var stop := button(v, "Stop", Updater.cancel)
	var again := button(v, "Look again", Updater.check)
	button(v, "Open the web page", func(): OS.shell_open(Updater.PAGE))
	var back := button(v, "Back", func(): options(back_to_game))
	var show := func():
		words.text = Updater.said if Updater.possible() else "This copy runs from the source code. Get new versions with git, or download the game from the web page."
		var ready_: bool = not Updater.found.is_empty() and not Updater.busy
		notes.text = Updater.found.get("notes", "")
		notes.visible = notes.text != ""
		go.visible = ready_
		again.visible = Updater.possible() and not ready_ and not Updater.busy
		bar.visible = Updater.progress() >= 0
		stop.visible = bar.visible
		back.disabled = Updater.busy
	on_update(v, show)
	var tick := Timer.new()
	tick.wait_time = 0.2
	tick.autostart = true
	tick.timeout.connect(func():
		var p: float = Updater.progress()
		if bar.visible != (p >= 0): show.call()
		bar.value = p)
	v.add_child(tick)
	show.call()
	if Updater.possible() and Updater.found.is_empty() and not Updater.busy: Updater.check()
	if Cfg.pad: focus_first.call_deferred()

func big_button(to: Node, t: String, f: Callable) -> void:
	var b := button(to, t, f)
	b.add_theme_font_size_override("font_size", 30)
	b.custom_minimum_size.y = 62

func match_choices(v: VBoxContainer) -> void:
	choices(v, "Mode", Cfg.MODES, Cfg.mode, func(i): Cfg.mode = i)
	choices(v, "Fighters", ["2", "3", "4"], Cfg.size - 2, func(i): Cfg.size = i + 2)
	choices(v, "Map", Arena.PICK.map(func(m): return Arena.MAPS[m]), Arena.PICK.find(Cfg.map), func(i):
		Cfg.map = Arena.PICK[i]
		if stage: stage.set_map(Cfg.map), 2)
	label(v, "Bots fill the empty places. A duel is always two.", 16, Ui.PALE)

func play() -> void:
	var v := page("Play alone", 58)
	match_choices(board(v, 520))
	big_button(v, "Start the fight", func(): Cfg.save(); begin(Cfg.mode, Cfg.size, true))
	button(v, "Back", func(): Cfg.save(); title())
	if Cfg.pad: focus_first.call_deferred()

## Playing on a local network.
func together() -> void:
	var v := page("Play together", 50)
	var a := board(v, 520)
	var h := row(a, "Your name")
	var n := LineEdit.new()
	n.text = Cfg.player_name
	n.max_length = 16
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.text_changed.connect(func(t): Cfg.player_name = Cfg.clean(t, 16))
	h.add_child(n)
	match_choices(a)
	button(a, "Host a game on this network", func(): Cfg.save(); if not no_network(): host())
	var b := board(v, 520)
	button(b, "Find games on this network", search)
	var roll := ScrollContainer.new()       # many games must not push the page apart
	roll.custom_minimum_size.y = 84
	b.add_child(roll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll.add_child(list)
	h = row(b, "")
	var ip := LineEdit.new()
	ip.placeholder_text = "or the host's IP address"
	ip.text = Cfg.last_ip
	ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ip)
	button(h, "Join", func(): connect_to(ip.text)).size_flags_horizontal = Control.SIZE_SHRINK_END
	status = label(b, "", 16, Color(1, 0.8, 0.5))
	button(v, "Back", func(): Cfg.save(); title())
	if Cfg.pad: focus_first.call_deferred()

## Tells the player when macOS does not let the game use the local network.
func no_network(address := "") -> bool:
	if not Net.blocked(address): return false
	network_help()
	return true

func network_help() -> void:
	var v := box("macOS is blocking the network")
	label(v, "The game may not use your local network yet. If macOS asks, choose Allow. Otherwise open the settings, find Local Network under Privacy & Security, and turn on Trees and Trolls. If it is already on, turn it off and on again. Then quit the game and open it again.", 20)
	button(v, "Open the settings", func(): OS.shell_open("x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork"))
	button(v, "Back", together)
	if Cfg.pad: focus_first.call_deferred()

func connect_to(address: String) -> void:
	Cfg.last_ip = address.strip_edges()
	Cfg.save()
	Net.close()
	if not address.strip_edges().begins_with("127.") and no_network(address): return
	status.text = "Connecting..." if Net.join(address) == OK else "That address does not look right. Example: 192.168.1.20"

func search() -> void:
	if no_network(): return
	status.text = "Looking for games..."
	var games: Array[Dictionary] = await Net.find_games()
	if status == null:
		return
	for c in list.get_children():
		c.queue_free()
	status.text = "" if games.size() else "No games found. Check that both computers are on the same network, or type the host's IP address."
	for g in games:
		button(list, "%s:  %s, %d of %d players" % [g.name, Cfg.MODES[g.mode], g.players, 2 if g.mode == 2 else Cfg.MAX_PLAYERS], func(): connect_to(g.address))

func pause() -> void:
	view.set_locked(false)
	var v := box("Paused" if not Net.online else "Menu")
	get_tree().paused = not Net.online
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	process_mode = Node.PROCESS_MODE_ALWAYS
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	view.process_mode = Node.PROCESS_MODE_PAUSABLE
	fighter_picker(v, func():
		Cfg.save()
		if world.training:
			world.me.next_kind = Cfg.fighter
			world.reset_training()
			return
		if Net.is_server(): world.choose(Net.my_id(), Cfg.fighter)
		else: Net.pick.rpc_id(1, Cfg.fighter))
	if world.training:
		choices(v, "Dummy is", Cfg.fighters.map(func(d): return d.name), world.dummy.kind, func(i): world.dummy.next_kind = i; world.reset_training())
		choices(v, "Dummy", Dummy.DOES, world.dummy.brain.does, func(i): world.dummy.brain.does = i)
		choices(v, "Cooldowns", ["Off", "On"], 0 if world.free_cast else 1, func(i): world.free_cast = i == 0)
	else:
		label(v, "A new fighter joins from the next round.", 16, Color(0.7, 0.75, 0.7))
	if Net.online and Net.is_server():
		var ips := Array(IP.get_local_addresses()).filter(func(i): return i.count(".") == 3 and not i.begins_with("127.") and not i.begins_with("169.254."))
		label(v, "Others can join at: " + ", ".join(ips), 17, Color(0.8, 0.88, 0.8))
	button(v, "Back to the fight", resume)
	if Cfg.pad: focus_first.call_deferred()
	button(v, "Settings and controls", func(): options(true))
	button(v, "Leave game", func(): get_tree().paused = false; Cfg.save(); leave())

func resume() -> void:
	get_tree().paused = false
	Cfg.save()
	clear_panel()
	view.set_locked(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func options(back_to_game := false) -> void:
	var v := box("Settings and controls")
	settings(v)
	button(v, "Update the game (this is version %s)" % Updater.version(), func(): Cfg.save(); update_page(back_to_game))
	button(v, "Back", func(): Cfg.save(); (pause if back_to_game else title).call())
	if Cfg.pad: focus_first.call_deferred()

func slider(to: Node, name_text: String, lo: float, hi: float, now: float, f: Callable) -> void:
	var h := row(to, name_text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = now
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	var n := label(h, "", 18)
	n.custom_minimum_size.x = 60
	var show := func(x): n.text = "Off" if x <= 0 else "%d%%" % roundi(x * 100)
	show.call(now)
	s.value_changed.connect(func(x): f.call(x); show.call(x))

func settings(v: Node) -> void:
	var h := row(v, "Graphics")
	var s := HSlider.new()
	s.max_value = Gfx.LEVELS.size() - 1
	s.value = Cfg.gfx
	s.tick_count = Gfx.LEVELS.size()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	var n := label(h, Gfx.NAMES[Cfg.gfx], 18)
	n.custom_minimum_size.x = 80
	s.value_changed.connect(func(x):
		Gfx.use(int(x), get_tree())
		n.text = Gfx.NAMES[Cfg.gfx])
	choices(v, "Frame limit", ["40 FPS", "60 FPS", "120 FPS"], [40, 60, 120].find(Cfg.fps_max), func(i): Cfg.fps_max = [40, 60, 120][i]; Gfx.pace())
	slider(v, "Volume", 0, 1, Cfg.volume, func(x): Cfg.volume = x; Sfx.volume(); Sfx.play("click"))
	slider(v, "Camera shake", 0, 1, Cfg.shake, func(x): Cfg.shake = x)
	slider(v, "Head movement", 0, 1, Cfg.sway, func(x): Cfg.sway = x)
	slider(v, "Mouse speed", 0.1, 4, Cfg.sens, func(x): Cfg.sens = x)
	slider(v, "Stick speed", 0.2, 3, Cfg.stick, func(x): Cfg.stick = x)
	for o in [["Controller rumble", Cfg.rumble, func(on): Cfg.rumble = on], ["Show FPS (frames per second)", Cfg.fps_show, func(on): Cfg.fps_show = on; show_fps()], ["Look for updates when the game starts", Cfg.news, func(on): Cfg.news = on]]:
		var r := CheckButton.new()
		r.text = o[0]
		r.button_pressed = o[1]
		r.add_theme_font_size_override("font_size", 20)
		r.toggled.connect(o[2])
		v.add_child(r)
	var c := Color(0.8, 0.88, 0.8)
	label(v, "Keyboard: WASD move, Space jump, Shift dodge, left mouse attack, right mouse block, Q E R abilities, F ultimate, T torch, Esc menu.", 16, c)
	label(v, "Controller: left stick move, right stick look, A jump, B dodge, RT attack, LT block, X Y RB abilities, LB ultimate, D-pad up torch, Start menu.", 16, c)
	label(v, "Specials: attack while falling for a ground slam, harder from higher up (shooters must look down). Attack while dodging forward for a dash attack.", 16, Color(1, 0.88, 0.6))
