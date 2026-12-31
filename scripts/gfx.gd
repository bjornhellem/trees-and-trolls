class_name Gfx
extends RefCounted
## The graphics slider: what each level draws. Changes show at once, also in the middle of a game.
## Nothing here may change how far you see (fog, torches and night are the same for everyone).
const NAMES := ["Lowest", "Low", "Medium", "High", "Highest"]
# scale: how sharp the picture is. plants, air: how many. detail: how finely surfaces are painted.
const LEVELS := [
	{scale=0.5, msaa=0, shadow=0, reach=0.0, splits=1, plants=0.12, near=0.6, air=0.0, detail=0, ssao=false, glow=false, ssil=false, volume=false, torch=false},
	{scale=0.67, msaa=0, shadow=1024, reach=28.0, splits=1, plants=0.3, near=0.8, air=0.35, detail=0, ssao=false, glow=false, ssil=false, volume=false, torch=false},
	{scale=0.8, msaa=0, shadow=2048, reach=42.0, splits=2, plants=0.55, near=1.0, air=0.7, detail=1, ssao=false, glow=true, ssil=false, volume=false, torch=false},
	{scale=0.85, msaa=1, shadow=4096, reach=55.0, splits=2, plants=0.8, near=1.0, air=1.0, detail=2, ssao=true, glow=true, ssil=false, volume=false, torch=true},
	{scale=1.0, msaa=2, shadow=8192, reach=75.0, splits=4, plants=1.0, near=1.6, air=1.0, detail=3, ssao=true, glow=true, ssil=true, volume=true, torch=true}]

static func now() -> Dictionary:
	return LEVELS[Cfg.gfx]

## A first guess for this computer. The player can move the slider afterwards.
static func guess() -> int:
	var card := RenderingServer.get_video_adapter_name().to_lower()
	match RenderingServer.get_video_adapter_type():
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU: return 3
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU: return 3 if "apple" in card else 1
	return 3 if "apple" in card else 0

static func use(level: int, tree: SceneTree) -> void:
	Cfg.gfx = clampi(level, 0, LEVELS.size() - 1)
	if Cfg.headless(): return
	var o := now()
	var vp := tree.root
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if o.scale < 1 and Cfg.gfx > 0 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = o.scale
	vp.msaa_3d = o.msaa
	vp.fsr_sharpness = 0.3
	RenderingServer.directional_shadow_atlas_set_size(maxi(256, o.shadow), true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][Cfg.gfx])
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM if Cfg.gfx == 4 else RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50, 300)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_LOW, true, 0.5, 4, 50, 300)
	RenderingServer.global_shader_parameter_set("detail", o.detail)
	for n in tree.get_nodes_in_group("gfx"): fit(n)

static func pace() -> void:
	Engine.max_fps = Cfg.fps_max
	if Cfg.headless(): return
	# waiting for a 60 Hz screen would turn 40 into 30
	var hz := roundi(DisplayServer.screen_get_refresh_rate())
	var even := Cfg.fps_max >= hz or hz % Cfg.fps_max == 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if even else DisplayServer.VSYNC_DISABLED)

## Marks a node as something the slider changes, and sets it for the level we have.
static func mark(n: Node, what: String) -> void:
	n.set_meta("gfx", what)
	n.add_to_group("gfx")
	fit(n)

static func fit(n: Node) -> void:
	var o := now()
	match str(n.get_meta("gfx")):
		"sun":
			var s: DirectionalLight3D = n
			s.shadow_enabled = o.shadow > 0 and not n.has_meta("night")      # the dark is equally dark for all
			s.directional_shadow_max_distance = maxf(10, o.reach)
			s.directional_shadow_mode = {1: DirectionalLight3D.SHADOW_ORTHOGONAL, 2: DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, 4: DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS}[o.splits]
			s.directional_shadow_split_1 = 0.22 if o.splits == 2 else 0.1
		"env":
			var e: Environment = (n as WorldEnvironment).environment
			e.glow_enabled = o.glow
			e.ssao_enabled = o.ssao and not n.has_meta("night")
			e.ssil_enabled = o.ssil and not n.has_meta("night")
			e.volumetric_fog_enabled = o.volume and n.has_meta("beams")
		"plants":
			var m: MultiMeshInstance3D = n
			m.multimesh.visible_instance_count = ceili(m.multimesh.instance_count * o.plants)
			m.visibility_range_end = float(m.get_meta("far")) * o.near
		"air":
			var p: CPUParticles3D = n
			p.visible = o.air > 0
			if o.air > 0: p.amount = maxi(1, int(int(p.get_meta("many")) * o.air))
		"shaft": n.visible = o.glow and not (o.volume and n.has_meta("beams"))
		"tree": (n as MeshInstance3D).mesh = Scenery.needles(n.get_meta("kind"), Cfg.gfx > 1)
		"torch": (n as OmniLight3D).shadow_enabled = o.torch
