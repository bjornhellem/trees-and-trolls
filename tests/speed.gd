extends Node
## How fast it draws when four fighters use everything all the time. Prints the average and the slowest frames.
func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var w := World.new()
	w.map = int(OS.get_environment("MAP")) if OS.has_environment("MAP") else 1
	w.size = 4
	add_child(w)
	var v := View.new(w)
	add_child(v)
	w.start()
	w.set_phase(World.FIGHT, 90, "")
	await get_tree().create_timer(1.0).timeout
	for what in OS.get_environment("OFF").split(",", false):       # leave something out, to see what it costs
		if what == "msaa": get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		if what == "size": get_viewport().scaling_3d_scale = 0.75
		if what == "bodies":
			for b in v.bodies.values(): b.process_mode = Node.PROCESS_MODE_DISABLED; b.scale = Vector3.ONE * 0.001
		for n in w.find_children("*", "", true, false):
			if n is WorldEnvironment and what == "ssao": n.environment.ssao_enabled = false
			if n is WorldEnvironment and what == "glow": n.environment.glow_enabled = false
			if n is DirectionalLight3D and what == "shadow": n.shadow_enabled = false
			if n is GeometryInstance3D and n.material_override is ShaderMaterial and n.material_override.shader.resource_path.get_file() == what + ".gdshader": n.visible = false
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var chip := 0.0
	var cpu := 0.0
	var own := 0.0
	var times := []
	var seen := []
	w.happened.connect(func(type, a): seen.append(type + (" " + str(w.fighters[a[0]].def.id) + str(a[1]) if type == "act" and w.fighters.has(a[0]) else (" " + str(a[1]) if type == "thing" else ""))))
	var left := float(OS.get_environment("TIME")) if OS.has_environment("TIME") else 20.0
	while left > 0:
		for f in w.fighters.values():
			if OS.has_environment("CALM"):
				f.hp = float(f.def.hp)
				if f.brain: f.brain = load("res://tests/suite.gd").Puppet.new()
				continue
			f.ult = 100
			f.hp = float(f.def.hp)
			if f != w.me: f.next_kind = (f.slot + int(left / 2.5)) % 6
			for i in 3: f.cds[i] = minf(f.cds[i], 0.6)
		var t := Time.get_ticks_usec()
		await get_tree().process_frame
		var d := (Time.get_ticks_usec() - t) / 1000.0
		times.append(d)
		chip += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		own += Performance.get_monitor(Performance.TIME_PROCESS) * 1000
		if (d > 45 or times.size() % 150 == 0) and OS.has_environment("SLOW"): print("%.0f ms at %.1f s: script %.0f physics %.0f, compiled %d %d %d %d, nodes %d, draws %d, tris %dk  %s" % [d, 20 - left, Performance.get_monitor(Performance.TIME_PROCESS) * 1000, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000, Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, seen])
		seen.clear()
		left -= d / 1000.0
	var sum := 0.0
	for t in times: sum += t
	times.sort()
	print("average %.1f ms (%d fps), slowest 1%% %.1f ms, slowest frame %.1f ms, %d effects now" % [sum / times.size(), 1000 * times.size() / sum, times[int(times.size() * 0.99)], times[-1], v.fx.get_child_count()])
	print("graphics chip %.1f ms, processor: drawing %.1f ms, game %.1f ms" % [chip / times.size(), cpu / times.size(), own / times.size()])
	get_tree().quit()
