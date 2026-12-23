extends RefCounted
## The three levels of picture quality, from the one for small computers to the
## full one (see `quality` in settings.gd). Only the picture changes: what can
## be seen, smoke included, stays the same for everyone.

const LEVELS := {
	"low": {
		"name": "Basse",
		"text": "Pour les petites configurations",
		"lines": 720,  # the 3D picture is drawn with that many lines at most...
		"scale": 0.75,  # ...and at most at that share of the screen, then enlarged
		"msaa": Viewport.MSAA_DISABLED,  # model of the menu
		"bounce": false,  # light that bounces off the walls
		"reflections": false,
		"contact": false,  # shadows in the corners
		"glow": false,
		"shadow_size": 1024,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		"shadow_mode": DirectionalLight3D.SHADOW_ORTHOGONAL,
		"shadow_distance": 50.0,
		"shadow_blur": 0.4,
		"sun_width": 0.0,
		"lamp_distance": 22.0,  # beyond, lamps don't light their wall any more
		"relief": 0.0,  # of the walls and floors
		"smoke_step": 0.6,
	},
	"medium": {
		"name": "Moyenne",
		"text": "Bon équilibre",
		"lines": 1080,
		"scale": 1.0,
		"msaa": Viewport.MSAA_2X,
		"bounce": false,
		"reflections": false,
		"contact": true,
		"glow": true,
		"shadow_size": 2048,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		"shadow_distance": 75.0,
		"shadow_blur": 0.8,
		"sun_width": 0.0,
		"lamp_distance": 45.0,
		"relief": 1.0,
		"smoke_step": 0.42,
	},
	"high": {
		"name": "Haute",
		"text": "Tous les effets, pour les ordinateurs puissants",
		"lines": 0,
		"scale": 1.0,
		"msaa": Viewport.MSAA_4X,
		"bounce": true,
		"reflections": true,
		"contact": true,
		"glow": true,
		"shadow_size": 4096,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		"shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
		"shadow_distance": 100.0,
		"shadow_blur": 1.2,
		"sun_width": 0.8,
		"lamp_distance": 0.0,
		"relief": 1.0,
		"smoke_step": 0.34,
	},
}


## The level to start with on this computer.
static func suggested() -> String:
	match RenderingServer.get_video_adapter_type():
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
			return "high"
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			# Those of Apple are in another class than the others.
			return "high" if RenderingServer.get_video_adapter_name().begins_with("Apple") else "low"
		RenderingDevice.DEVICE_TYPE_CPU:
			return "low"
	return "medium"


static func now() -> Dictionary:
	return LEVELS[Settings.quality]


## What holds for the whole game.
static func apply_shared() -> void:
	var about := now()
	RenderingServer.directional_shadow_atlas_set_size(about.shadow_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(about.shadow_filter)
	RenderingServer.positional_soft_shadow_filter_set_quality(about.shadow_filter)
	RenderingServer.global_shader_parameter_set(&"surface_relief", about.relief)
	RenderingServer.global_shader_parameter_set(&"smoke_step", about.smoke_step)


## How finely the 3D picture is drawn; texts and menus always have every pixel.
static func fit(view: Viewport, height: float) -> void:
	var about := now()
	var share: float = about.scale
	if about.lines > 0:
		share = minf(share, about.lines / maxf(height, 1.0))
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if share < 1.0 and Settings.quality != "low" else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = clampf(share, 0.25, 1.0)


## The light of a match.
static func apply_to_match(air: Environment, sun: DirectionalLight3D) -> void:
	var about := now()
	air.sdfgi_enabled = about.bounce
	# Without it the shade would be blue, and light enough to see better in it
	# than those who have everything on.
	air.ambient_light_energy = 0.7 if about.bounce else 0.44
	air.ambient_light_color = Color(0.5, 0.43, 0.36)
	air.ambient_light_sky_contribution = 1.0 if about.bounce else 0.45
	air.ssr_enabled = about.reflections
	air.ssao_enabled = about.contact
	air.glow_enabled = about.glow
	sun.light_angular_distance = about.sun_width
	sun.shadow_blur = about.shadow_blur
	sun.directional_shadow_mode = about.shadow_mode
	sun.directional_shadow_max_distance = about.shadow_distance


static func apply_to_lamps(level: Node) -> void:
	var far: float = now().lamp_distance
	for lamp: OmniLight3D in level.find_children("*", "OmniLight3D", true, false):
		lamp.distance_fade_enabled = far > 0.0
		lamp.distance_fade_begin = far
		lamp.distance_fade_length = 8.0
