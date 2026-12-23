extends Node3D
## What an explosion looks like: a flash, a ball of fire that cools down into
## dark smoke, the blast wave, embers, burning debris that trail smoke, dust
## driven along the floor, a scorch mark that stays, and the camera that shakes.
## Only for show: every machine of a network game makes its own.

const Smoke := preload("res://scripts/smoke.gd")
const FIRE := preload("res://shaders/explosion.gdshader")
const WAVE := preload("res://shaders/shockwave.gdshader")
const BOUNDS := 1.3  # as in the shader

## "radius" of the ball in metres; how long it "burns", and "lasts" as smoke;
## "wave": how far the blast wave is seen; "shake" of the camera close by, felt up to "felt" metres.
const GRENADE := {
	"radius": 2.7, "burns": 0.75, "lasts": 2.3, "light": 9.0, "wave": 7.0, "embers": 70, "debris": 5,
	"throw": 9.0, "dust": 44, "scorch": 4.2, "shake": 0.7, "felt": 18.0,
}
const BOMB := {
	"radius": 8.5, "burns": 1.9, "lasts": 5.0, "light": 24.0, "wave": 26.0, "embers": 220, "debris": 11,
	"throw": 19.0, "dust": 110, "scorch": 11.0, "shake": 1.0, "felt": 90.0,
}
## Scorch marks kept at once.
const MAX_MARKS := 14
const SHAKE_FADE := 1.5  # per second

static var _marks: Array[Node3D] = []
static var _mark_image: ImageTexture
static var _meshes := {}
static var _shaker: Node

var _about: Dictionary
var _age := 0.0
var _ball: MeshInstance3D
var _fire: ShaderMaterial
var _light: OmniLight3D
var _wave: MeshInstance3D
var _air: ShaderMaterial
var _debris: Array[Dictionary] = []


## Shakes the camera in use, without moving the aim: it only slides and leans.
class Shaker extends Node:
	var strength := 0.0
	var _camera: Camera3D
	var _time := 0.0

	func _process(delta: float) -> void:
		if strength <= 0.0:
			return
		var camera := get_viewport().get_camera_3d()
		if camera != _camera:
			_rest()
			_camera = camera
		strength = maxf(strength - delta * SHAKE_FADE * maxf(strength, 0.25), 0.0)
		if strength < 0.02 or camera == null:
			strength = 0.0
			_rest()
			return
		_time += delta
		var power := strength * strength
		camera.h_offset = 0.10 * power * sin(_time * 47.0) * cos(_time * 19.0)
		camera.v_offset = 0.13 * power * sin(_time * 41.0 + 1.0) * cos(_time * 23.0)
		camera.rotation.z = 0.035 * power * sin(_time * 33.0 + 2.0)

	func _rest() -> void:
		if is_instance_valid(_camera):
			_camera.h_offset = 0.0
			_camera.v_offset = 0.0
			_camera.rotation.z = 0.0

	func _exit_tree() -> void:
		_rest()


static func burst(parent: Node, at: Vector3, about: Dictionary) -> void:
	var fireball: Node3D = new()
	fireball._about = about
	parent.add_child(fireball)
	fireball.global_position = at
	fireball._go_off()


## Makes the textures and meshes ahead of the first explosion.
static func warm_up() -> void:
	Smoke.warm_up()
	_scorch_texture()
	for what: String in ["dust", "ember", "chunk"]:
		_mesh(what)


func _go_off() -> void:
	var ground := _ground()
	if not ground.is_empty():
		_scorch(ground)
		_blow_dust(ground.position)
	_light_fire()
	_push_air()
	_throw_embers()
	_throw_debris()
	_shake()
	_draw()


func _process(delta: float) -> void:
	_age += delta
	if _age >= _about.lasts:
		queue_free()
		return
	_draw()
	for piece in _debris:
		_fly(piece, delta)


## Everything that depends on how long ago it went off.
func _draw() -> void:
	var lived: float = _age / _about.lasts
	var burnt := clampf(_age / _about.burns, 0.0, 1.0)
	# Nearly full size at once, then it only swells and rises.
	var grown: float = 1.0 - 0.75 * exp(-_age * 11.0 / sqrt(_about.radius))
	var size: float = _about.radius * grown * (0.85 + 0.3 * sqrt(lived))
	_ball.position.y = _about.radius * (0.22 + 0.45 * lived)
	_ball.scale = Vector3(size, size * 0.92, size)
	_fire.set_shader_parameter("size", _ball.scale)
	_fire.set_shader_parameter("heat", pow(1.0 - burnt, 0.8))
	_fire.set_shader_parameter("thickness", 1.0 - smoothstep(0.35, 1.0, lived))
	_fire.set_shader_parameter("age", _age * 3.0 / sqrt(_about.radius))
	# A blinding instant, then the glow of the fire, which flickers.
	var flash := exp(-_age * 22.0)
	var glow := (1.0 - burnt) * (1.0 - burnt) * (0.85 + 0.15 * sin(_age * 60.0))
	_light.light_energy = _about.light * (2.2 * flash + glow)
	_light.light_color = Color(1.0, 0.55, 0.22).lerp(Color(1.0, 0.92, 0.75), flash)
	_light.visible = burnt < 1.0
	var spent: float = _age / (0.10 + 0.012 * _about.wave)
	_wave.visible = spent < 1.0
	_wave.scale = Vector3.ONE * _about.wave * maxf(1.0 - pow(1.0 - minf(spent, 1.0), 2.0), 0.02)
	_air.set_shader_parameter("strength", maxf(1.0 - spent, 0.0))


func _light_fire() -> void:
	_fire = ShaderMaterial.new()
	_fire.shader = FIRE
	_fire.set_shader_parameter("noise", Smoke._noise)
	_fire.set_shader_parameter("seed", Vector3(randf(), randf(), randf()))
	_fire.render_priority = 1  # over the bent air
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 2.0 * BOUNDS
	_ball = _show(box, _fire)
	_light = OmniLight3D.new()
	_light.omni_range = _about.radius * 4.5
	_light.omni_attenuation = 1.2
	_light.shadow_enabled = true  # the flash stops at the walls
	_light.position.y = 0.4
	add_child(_light)


func _push_air() -> void:
	_air = ShaderMaterial.new()
	_air.shader = WAVE
	_air.render_priority = -1
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	_wave = _show(sphere, _air)


func _show(mesh: Mesh, material: Material) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = material
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)
	return shown


# ------------------------------------------------------------ what flies off --

func _throw_embers() -> void:
	var embers := _particles("ember", _about.embers, 0.5 + 0.09 * _about.radius)
	embers.direction = Vector3.UP
	embers.spread = 88.0
	embers.gravity = Vector3(0, -9.8, 0)
	embers.initial_velocity_min = _about.throw * 0.6
	embers.initial_velocity_max = _about.throw * 2.4
	embers.damping_min = 1.0
	embers.damping_max = 9.0
	embers.scale_amount_min = 0.5
	embers.scale_amount_max = 1.0 + 0.04 * _about.radius
	embers.particle_flag_align_y = true
	embers.color_ramp = _fade([Color(1.0, 0.85, 0.5), Color(1.0, 0.45, 0.1), Color(0.6, 0.1, 0.02, 0.0)])
	embers.restart()


## Pieces that fly in an arc, on fire, leaving smoke behind them.
func _throw_debris() -> void:
	for i in int(_about.debris):
		var way := Vector3.RIGHT.rotated(Vector3.UP, (i + randf()) * TAU / _about.debris)
		var piece := _show(_mesh("chunk"), null)
		piece.scale = Vector3.ONE * randf_range(0.6, 1.3) * (0.75 + 0.05 * _about.radius)
		var trail := _particles("dust", 24 + int(3.0 * _about.radius), 1.0)
		trail.one_shot = false
		trail.explosiveness = 0.0
		trail.reparent(piece, false)
		trail.gravity = Vector3(0, 0.4, 0)
		trail.spread = 180.0
		trail.initial_velocity_max = 0.3
		trail.scale_amount_min = 0.25
		trail.scale_amount_max = 0.5 + 0.06 * _about.radius
		trail.scale_amount_curve = _swell(0.35)
		trail.color_ramp = _fade([Color(1.0, 0.55, 0.2, 0.8), Color(0.12, 0.115, 0.11, 0.7), Color(0.2, 0.19, 0.18, 0.0)])
		trail.restart()
		_debris.append({"piece": piece, "trail": trail,
			"velocity": (way * randf_range(0.35, 0.8) + Vector3.UP * randf_range(0.45, 0.9)) * _about.throw,
			"spin": Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))})


func _fly(piece: Dictionary, delta: float) -> void:
	var body: MeshInstance3D = piece.piece
	if not body.visible or not piece.trail.emitting:
		return
	piece.velocity += Vector3.DOWN * 13.0 * delta
	var step: Vector3 = piece.velocity * delta
	var query := PhysicsRayQueryParameters3D.create(body.global_position, body.global_position + step)
	query.exclude = _combatants()
	if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		body.global_position += step
		body.rotation += piece.spin * delta
	else:
		piece.trail.emitting = false  # it lies there until the smoke is gone


func _blow_dust(from: Vector3) -> void:
	var dust := _particles("dust", _about.dust, 0.9 + 0.1 * _about.radius)
	dust.global_position = from + Vector3.UP * 0.15
	dust.direction = Vector3.RIGHT
	dust.spread = 180.0
	dust.flatness = 0.94
	dust.gravity = Vector3(0, 0.25, 0)
	dust.initial_velocity_min = _about.radius * 1.6
	dust.initial_velocity_max = _about.radius * 3.4
	dust.damping_min = _about.radius * 2.2
	dust.damping_max = _about.radius * 3.0
	dust.scale_amount_min = _about.radius * 0.4
	dust.scale_amount_max = _about.radius * 0.85
	dust.angle_min = -180.0
	dust.angle_max = 180.0
	dust.scale_amount_curve = _swell(0.3)
	dust.color_ramp = _fade([Color(0.80, 0.73, 0.64, 0.5), Color(0.70, 0.66, 0.60, 0.3), Color(0.62, 0.6, 0.57, 0.0)])
	dust.restart()


func _particles(what: String, amount: int, lifetime: float) -> CPUParticles3D:
	var bits := CPUParticles3D.new()
	bits.emitting = false
	bits.one_shot = true
	bits.explosiveness = 1.0
	bits.amount = amount
	bits.lifetime = lifetime
	bits.lifetime_randomness = 0.5
	bits.mesh = _mesh(what)
	bits.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bits)
	return bits


static func _fade(colors: Array) -> Gradient:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	fade.colors = PackedColorArray(colors)
	return fade


static func _swell(from: float) -> Curve:
	var swell := Curve.new()
	swell.add_point(Vector2(0, from), 0.0, 2.0)
	swell.add_point(Vector2(1, 1.0))
	return swell


static func _mesh(what: String) -> Mesh:
	if _meshes.has(what):
		return _meshes[what]
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	var made: PrimitiveMesh
	match what:
		"dust":
			made = QuadMesh.new()
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.albedo_texture = _puff_texture()
			material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			material.billboard_keep_scale = true
			# No hard line where a puff meets the floor or a wall.
			material.proximity_fade_enabled = true
			material.proximity_fade_distance = 0.4
		"ember":
			made = BoxMesh.new()
			made.size = Vector3(0.016, 0.13, 0.016)
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = Color(4.0, 4.0, 4.0)
		_:
			made = BoxMesh.new()
			made.size = Vector3(0.11, 0.06, 0.08)
			material.albedo_color = Color(0.09, 0.085, 0.08)
			material.roughness = 0.9
	made.material = material
	_meshes[what] = made
	return made


## A round puff with a ragged edge.
static func _puff_texture() -> ImageTexture:
	var side := 64
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.05
	var image := Image.create(side, side, true, Image.FORMAT_RGBA8)
	for y in side:
		for x in side:
			var r := ((Vector2(x, y) + Vector2.ONE * 0.5) / side * 2.0 - Vector2.ONE).length()
			var ragged := 1.0 - r + noise.get_noise_2d(x, y) * 0.55 * (1.0 - r * 0.4)
			var alpha := smoothstep(0.02, 0.6, ragged) * (1.0 - smoothstep(0.8, 1.0, r))
			image.set_pixel(x, y, Color(1, 1, 1, alpha))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# --------------------------------------------------------- what it leaves --

## The floor under it, if it is close enough to be marked: {} in the air.
func _ground() -> Dictionary:
	var up := global_position + Vector3.UP * 0.2
	var query := PhysicsRayQueryParameters3D.create(up, up + Vector3.DOWN * (1.0 + _about.radius * 0.4))
	query.exclude = _combatants()
	return get_world_3d().direct_space_state.intersect_ray(query)


func _combatants() -> Array[RID]:
	var bodies: Array[RID] = []
	for body: CollisionObject3D in get_tree().get_nodes_in_group("combatants") + get_tree().get_nodes_in_group("grenades"):
		bodies.append(body.get_rid())
	return bodies


func _scorch(ground: Dictionary) -> void:
	if ground.collider is RigidBody3D:
		return  # a crate, soon somewhere else
	while _marks.size() >= MAX_MARKS:
		var oldest: Variant = _marks.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
	var mark := Decal.new()
	mark.add_to_group("holes")  # gone with them at the next round
	mark.texture_albedo = _scorch_texture()
	mark.size = Vector3(_about.scorch, 0.5, _about.scorch) * randf_range(0.9, 1.1)
	mark.normal_fade = 0.4
	mark.upper_fade = 0.01  # as dark as its texture right up to the edge
	mark.lower_fade = 0.01
	mark.distance_fade_enabled = true
	mark.distance_fade_begin = 60.0
	get_parent().add_child(mark)
	mark.global_position = ground.position
	mark.rotation.y = randf() * TAU
	_marks.append(mark)


static func _scorch_texture() -> ImageTexture:
	if _mark_image != null:
		return _mark_image
	var side := 256
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 1.0
	var image := Image.create(side, side, true, Image.FORMAT_RGBA8)
	for y in side:
		for x in side:
			var spot := (Vector2(x, y) + Vector2.ONE * 0.5) / side * 2.0 - Vector2.ONE
			var way := spot.normalized()
			var r := spot.length()
			# Streaks thrown outwards, over a black heart.
			var streaks := 0.5 + 0.5 * noise.get_noise_3d(way.x * 5.0, way.y * 5.0, r * 0.5)
			var grain := 0.5 + 0.5 * noise.get_noise_2d(spot.x * 9.0, spot.y * 9.0)
			var reach := lerpf(0.6, 1.25, streaks)
			var alpha := (1.0 - smoothstep(0.2, reach, r)) * lerpf(0.88, 1.0, grain) * (1.0 - smoothstep(0.85, 1.0, r))
			image.set_pixel(x, y, Color(0.025, 0.022, 0.02, alpha * 0.96))
	image.generate_mipmaps()
	_mark_image = ImageTexture.create_from_image(image)
	return _mark_image


func _shake() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var nearness: float = 1.0 - camera.global_position.distance_to(global_position) / _about.felt
	if nearness <= 0.0:
		return
	if not is_instance_valid(_shaker):
		_shaker = Shaker.new()
		get_parent().add_child(_shaker)
	_shaker.strength = maxf(_shaker.strength, _about.shake * sqrt(nearness))
