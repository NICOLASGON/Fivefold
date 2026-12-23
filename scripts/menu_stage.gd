extends TextureRect
## Behind the start screen and the lobby: a bright studio with the map picked
## on a plinth, like a scale model, between a blue and a red soldier. It is the
## real map, with its materials and its lamps, at its real size (its surfaces
## are painted by the metre): the studio around it is what is enlarged. All
## this is in a world of its own, so nothing is built in the real one until the
## match starts. Follows the pointer a little.

const Kit := preload("res://scripts/menu_kit.gd")
const Graphics := preload("res://scripts/graphics.gd")
const Models := preload("res://scripts/models.gd")
const Level := preload("res://scripts/level.gd")
const LevelModel := preload("res://scripts/level_model.gd")

const PLINTH_HEIGHT := 0.62
const PLINTH_DEPTH := 2.5
## Free edge of the plinth around the model.
const EDGE := 0.09
## Longest side of the model, in metres of the studio.
const MODEL_LENGTH := 2.75
## The lights of the studio leave the map to its own sun.
const STUDIO_LAYER := 1
const PLASTER := Color(0.3, 0.33, 0.37)

var map := "":
	set(value):
		if map != value:
			map = value
			if _view:
				_build_model()
var mode := "ctf":
	set(value):
		if mode != value:
			mode = value
			if _view:
				_mark_objectives()
## In the middle of the screen (lobby) or towards the right, clear of the text.
var centred := false

var _view: SubViewport
var _camera: Camera3D
var _studio: Node3D  # turned, to have the south of the map on the left
var _set: Node3D  # what is enlarged in it
var _air: Environment
var _key: DirectionalLight3D
var _sun: DirectionalLight3D
var _enlarged := 1.0  # metres of the map per metre of the studio
var _model: LevelModel
var _marks: Node3D
var _plinth: MeshInstance3D
var _soldiers: Array[Dictionary] = []  # {body, gun, kind}
var _time := 0.0
var _look := Vector2.ZERO
var _shift := -1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.positional_shadow_atlas_size = 0
	add_child(_view)
	texture = _view.get_texture()
	get_viewport().size_changed.connect(_fit)
	Settings.quality_changed.connect(_fit)
	visibility_changed.connect(func() -> void:
		_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED)
	_studio = Node3D.new()
	_studio.rotation.y = PI / 2.0
	_view.add_child(_studio)
	_light()
	_build_set()
	_fit()
	if map != "":
		_build_model()


## As many pixels as the screen has, or fewer (see graphics.gd).
func _fit() -> void:
	_view.size = Vector2i(get_viewport_rect().size * get_viewport().get_screen_transform().get_scale()).maxi(8)
	Graphics.fit(_view, _view.size.y)
	_view.msaa_3d = Graphics.now().msaa
	_air.ssao_enabled = Graphics.now().contact


func _light() -> void:
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Kit.GROUND
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.86, 0.92, 1.0)
	air.ambient_light_energy = 0.75
	air.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	air.ssao_intensity = 2.4
	# The floor fades into the background: no horizon.
	air.fog_enabled = true
	air.fog_mode = Environment.FOG_MODE_DEPTH
	air.fog_light_color = Kit.GROUND
	air.fog_sun_scatter = 0.0
	air.fog_sky_affect = 0.0
	air.fog_density = 1.0
	_air = air
	_camera = Camera3D.new()
	_camera.fov = 27.0
	_camera.environment = air
	_studio.add_child(_camera)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48, -38, 0)
	key.light_color = Color(1.0, 0.975, 0.94)
	key.light_energy = 1.0
	key.shadow_enabled = true
	key.shadow_blur = 1.6
	key.light_cull_mask = STUDIO_LAYER
	_key = key
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_studio.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 150, 0)
	rim.light_energy = 1.1
	rim.light_cull_mask = STUDIO_LAYER
	_studio.add_child(rim)
	_sun = LevelModel.sun()
	_view.add_child(_sun)


func _build_set() -> void:
	_set = Node3D.new()
	_studio.add_child(_set)
	_block(_set, Vector3(0, -0.05, 0), Vector3(60, 0.1, 60), Kit.GROUND)
	_plinth = _block(_set, Vector3(0, PLINTH_HEIGHT / 2.0, 0), Vector3(MODEL_LENGTH, PLINTH_HEIGHT, PLINTH_DEPTH), PLASTER)
	for team in 2:
		var side := -1.0 if team == 0 else 1.0
		var body := Models.build_enemy("grunt", 1.0, Kit.HudCanvas.TEAM[team])
		_set.add_child(body)
		body.position = Vector3(side * 1.86, 0, -0.3)
		# Towards the other one, but turned to the camera.
		body.rotation.y = side * 2.2
		var kind: String = ["m4", "ak47"][team]
		var gun := Models.build_held_weapon(kind, Kit.HudCanvas.TEAM[team])
		body.get_meta("rig")["Torso"].add_child(gun)
		_soldiers.append({"body": body, "gun": gun, "kind": kind})


func _block(parent: Node, at: Vector3, extent: Vector3, color: Color) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = extent
	made.mesh = box
	made.material_override = _matte(color)
	made.position = at
	parent.add_child(made)
	return made


func _matte(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	material.metallic_specular = 0.2
	return material


# ------------------------------------------------------------------- model --

## The new map is in place at once: raised through the plinth, its floor would
## stay hidden under its top until the end.
func _build_model() -> void:
	if _model:
		_model.queue_free()
	_marks = null
	_model = LevelModel.new()
	_model.map = map if Level.MAPS.has(map) else Level.DEFAULT_MAP
	var extent := LevelModel.shown_size(_model.map)
	_enlarged = maxf(extent.y / MODEL_LENGTH, extent.x / (PLINTH_DEPTH - 2.0 * EDGE))
	_view.add_child(_model)
	_mark_objectives()

	# The ground of the map is at the height 0, level with the top of the plinth.
	_set.scale = Vector3.ONE * _enlarged
	_set.position.y = -PLINTH_HEIGHT * _enlarged
	(_plinth.mesh as BoxMesh).size = Vector3(extent.y / _enlarged + 2.0 * EDGE, PLINTH_HEIGHT - 0.012, extent.x / _enlarged + 2.0 * EDGE)
	_camera.near = 0.5 * _enlarged
	_camera.far = 40.0 * _enlarged
	_air.fog_depth_begin = 13.0 * _enlarged
	_air.fog_depth_end = 21.0 * _enlarged
	_air.ssao_radius = 0.1 * _enlarged
	for light: DirectionalLight3D in [_key, _sun]:
		light.directional_shadow_max_distance = 16.0 * _enlarged


## What the mode is played around: both flags, or both bomb sites.
func _mark_objectives() -> void:
	if _model == null:
		return
	if _marks:
		_marks.queue_free()
	_marks = Node3D.new()
	_model.add_child(_marks)
	if mode == "ctf":
		for team in 2:
			_flag(_model.flag_bases[team], Kit.HudCanvas.TEAM[team])
	else:
		for i in _model.bomb_sites.size():
			_site(_model.bomb_sites[i], ["A", "B"][i])


func _flag(at: Vector3, color: Color) -> void:
	_block(_marks, at + Vector3(0, 7, 0), Vector3(0.7, 14, 0.7), Kit.DARK)
	# Along the map's south-north line, which runs across the screen.
	_block(_marks, at + Vector3(0, 11, -4.2), Vector3(0.5, 5.4, 8), color)


func _site(at: Vector3, letter: String) -> void:
	_block(_marks, at + Vector3(0, 5, 0), Vector3(0.7, 10, 0.7), Kit.DARK)
	var sign := Label3D.new()
	sign.text = letter
	sign.font = Kit.display()
	sign.font_size = 160
	sign.pixel_size = 0.045
	sign.modulate = Color.WHITE
	sign.outline_modulate = Kit.DARK
	sign.outline_size = 70
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = at + Vector3(0, 13, 0)
	_marks.add_child(sign)


# ------------------------------------------------------------------ motion --

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	for i in _soldiers.size():
		var soldier := _soldiers[i]
		Models.animate_enemy(soldier.body, _time + i * 1.7, 0.0)
		Models.hold_weapon(soldier.body.get_meta("rig"), soldier.gun, soldier.kind)
	var screen := get_viewport_rect().size
	var pointer := (get_viewport().get_mouse_position() / screen - Vector2(0.5, 0.5)).clampf(-0.5, 0.5)
	_look = _look.lerp(pointer, 1.0 - exp(-delta * 4.0))
	var to := 0.0 if centred else 1.0
	_shift = to if _shift < 0.0 else lerpf(_shift, to, 1.0 - exp(-delta * 7.0))
	var target := Vector3(0, 0.72, 0)
	# In the lobby, further back: the soldiers fit between the two lists.
	var around := Vector3(_look.x * 0.9, 4.9 - _look.y * 0.5, 6.9) * lerpf(1.38, 1.0, _shift)
	# On a screen less wide than 16:9 too.
	around *= maxf(screen.y / screen.x * 16.0 / 9.0, 1.0)
	var from := (target + around - Vector3(0, PLINTH_HEIGHT, 0)) * _enlarged
	_camera.transform = Transform3D(Basis.looking_at(-around), from)
	_camera.h_offset = -0.9 * _shift * _enlarged
	_camera.v_offset = lerpf(-0.12, -0.42, _shift) * _enlarged
