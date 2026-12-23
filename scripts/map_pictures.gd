extends Node
## Takes a picture of each map from above, one after the other, for the cards
## of the menus. They are kept for as long as the game runs.

const LevelModel := preload("res://scripts/level_model.gd")
const SIZE := Vector2i(512, 400)
## Frames before the picture is taken: the texture of the walls is made in the
## background meanwhile.
const FRAMES := 24

## Map id -> Texture2D: blue team's end on the left, like the model on the start screen.
static var taken := {}


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for map: String in LevelModel.MAPS:
		if not taken.has(map):
			await _take(map)
			if not is_inside_tree():
				return
	queue_free()


func _take(map: String) -> void:
	var view := SubViewport.new()
	view.size = SIZE
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var model := LevelModel.new()
	model.map = map
	view.add_child(model)
	var sun := LevelModel.sun()
	sun.directional_shadow_max_distance = 300.0
	view.add_child(sun)
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color(0.55, 0.5, 0.46)
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.86, 0.92, 1.0)
	air.ambient_light_energy = 0.75
	air.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	air.tonemap_exposure = 1.15
	var camera := Camera3D.new()
	camera.environment = air
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	# Fills the picture: a little of the sides is cut off.
	var extent := LevelModel.shown_size(map)
	camera.size = minf(extent.x, extent.y * SIZE.y / SIZE.x)
	camera.far = 200.0
	camera.position = Vector3(0, 100, 0)
	camera.basis = Basis(Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0))
	view.add_child(camera)
	for i in FRAMES:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var image := view.get_texture().get_image()
	if image and not image.is_empty():
		image.generate_mipmaps()
		taken[map] = ImageTexture.create_from_image(image)
	view.queue_free()
