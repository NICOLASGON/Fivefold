extends RefCounted
## What a shot does where it lands: a hole that stays, a puff of dust, sparks
## or splinters depending on what was hit, and the sound of it. Only for show:
## every machine of a network game makes its own.

const STONE := "stone"
const METAL := "metal"
const WOOD := "wood"
const ROBOT := "robot"

## Holes kept at once: the oldest goes when a new one comes.
const MAX_HOLES := 160
const HOLE_SIZE := {STONE: 0.15, METAL: 0.085, WOOD: 0.1}
## Farther than this from the camera, nothing flies off (too small to be seen).
const PUFF_RANGE := 60.0
## Milliseconds between two sounds of the same kind (bursts, several shooters).
const QUIET := 35

static var _holes: Array[Node3D] = []
static var _hole_quads := {}
static var _bits := {}
static var _last_sound := {}


## Makes the textures and meshes ahead of the first shot.
static func warm_up() -> void:
	for stuff: String in HOLE_SIZE:
		_hole_quad(stuff)
	for what: String in ["dust", "grit", "splinter", "spark"]:
		_bit(what)


## What a body hit by a shot is made of (see level.gd for the metal parts).
static func stuff_of(body: Object) -> String:
	if body.is_in_group("combatants") or body.has_method("take_damage"):
		return ROBOT
	if body.is_in_group("grenades") or body.has_meta("metal"):
		return METAL
	return WOOD if body is RigidBody3D else STONE


## A shot reaches `body` at `at`, or comes out of it there (`normal` points to
## the open air). `light`: one of many pellets, with less of everything.
static func land(body: Node3D, at: Vector3, normal: Vector3, light := false, silent := false) -> void:
	if normal.length_squared() < 0.5 or not body.is_inside_tree():
		return
	var stuff := stuff_of(body)
	if stuff == ROBOT and "camera" in body:
		return  # you: it would burst in your eyes
	if stuff != ROBOT and not body.is_in_group("grenades"):
		_make_hole(body, at, normal, stuff)
	var camera := body.get_viewport().get_camera_3d()
	if camera != null and camera.global_position.distance_to(at) < PUFF_RANGE:
		_burst(body.get_tree().current_scene, at, normal, stuff, light)
	if not silent and stuff != ROBOT:
		var now := Time.get_ticks_msec()
		if now - int(_last_sound.get(stuff, -1000)) >= QUIET:
			_last_sound[stuff] = now
			Sfx.play_at("impact_" + stuff, at, randf_range(0.85, 1.2), 45.0, 3.5)


# ----------------------------------------------------------------- holes --

static func _make_hole(body: Node3D, at: Vector3, normal: Vector3, stuff: String) -> void:
	while _holes.size() >= MAX_HOLES:
		var oldest: Variant = _holes.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
	var hole := MeshInstance3D.new()
	hole.mesh = _hole_quad(stuff)
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hole.add_to_group("holes")
	body.add_child(hole)  # it goes where the crate goes
	# The quad faces +Z: turned to the open air, and spun at random.
	var facing := Basis.looking_at(-normal, Vector3.UP if absf(normal.y) < 0.99 else Vector3.RIGHT)
	facing = facing.rotated(normal, randf() * TAU).scaled(Vector3.ONE * randf_range(0.8, 1.25))
	hole.global_transform = Transform3D(facing, at + normal * randf_range(0.003, 0.006))
	_holes.append(hole)


static func _hole_quad(stuff: String) -> QuadMesh:
	if _hole_quads.has(stuff):
		return _hole_quads[stuff]
	var material := StandardMaterial3D.new()
	material.albedo_texture = _hole_texture(stuff)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.35 if stuff == METAL else 0.95
	material.metallic = 0.6 if stuff == METAL else 0.0
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	material.distance_fade_min_distance = 70.0
	material.distance_fade_max_distance = 55.0
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * HOLE_SIZE[stuff]
	quad.material = material
	_hole_quads[stuff] = quad
	return quad


## A dark hole with a ragged edge, inside a ring of what broke off around it.
static func _hole_texture(stuff: String) -> ImageTexture:
	var side := 64
	var rim: Color = {STONE: Color(0.74, 0.72, 0.68), METAL: Color(0.8, 0.82, 0.85), WOOD: Color(0.78, 0.6, 0.38)}[stuff]
	var core: float = {STONE: 0.26, METAL: 0.42, WOOD: 0.36}[stuff]
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.9
	var image := Image.create(side, side, true, Image.FORMAT_RGBA8)
	for y in side:
		for x in side:
			var from_center := (Vector2(x, y) + Vector2.ONE * 0.5) / side * 2.0 - Vector2.ONE
			var way := from_center.normalized()
			var ragged := 1.0 + 0.45 * noise.get_noise_2d(way.x * 2.0, way.y * 2.0)
			var r := from_center.length() * ragged
			var grain := 0.5 + 0.5 * noise.get_noise_2d(x * 0.5, y * 0.5)
			var hole := 1.0 - smoothstep(core * 0.75, core, r)
			var chipped := 1.0 - smoothstep(core * 1.7, core * 2.3, r)
			var color := rim * lerpf(0.65, 1.0, grain)
			color = color.lerp(Color(0.03, 0.03, 0.035), hole)
			color.a = maxf(hole, chipped * 0.8)
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# ------------------------------------------------------------ what flies off --

static func _burst(scene: Node, at: Vector3, normal: Vector3, stuff: String, light: bool) -> void:
	if scene == null:
		return
	match stuff:
		STONE:
			_throw(scene, at, normal, "dust", 2 if light else 5)
			if not light:
				_throw(scene, at, normal, "grit", 5)
		WOOD:
			_throw(scene, at, normal, "splinter", 3 if light else 7)
		_:
			_throw(scene, at, normal, "spark", 3 if light else 9)


static func _throw(scene: Node, at: Vector3, normal: Vector3, what: String, amount: int) -> void:
	var bits := CPUParticles3D.new()
	bits.one_shot = true
	bits.emitting = false
	bits.explosiveness = 1.0
	bits.amount = amount
	bits.direction = normal
	bits.mesh = _bit(what)
	bits.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	match what:
		"dust":
			bits.lifetime = 0.7
			bits.spread = 35.0
			bits.gravity = Vector3(0, 0.3, 0)
			bits.initial_velocity_min = 0.4
			bits.initial_velocity_max = 1.8
			bits.damping_min = 2.0
			bits.damping_max = 3.0
			bits.scale_amount_min = 0.6
			bits.scale_amount_max = 1.3
			var swell := Curve.new()
			swell.max_value = 1.0
			swell.add_point(Vector2(0, 0.25))
			swell.add_point(Vector2(1, 1.0))
			bits.scale_amount_curve = swell
			fade.set_color(0, Color(0.7, 0.68, 0.64, 0.45))
			fade.set_color(1, Color(0.7, 0.68, 0.64, 0.0))
		"spark":
			bits.lifetime = 0.28
			bits.spread = 55.0
			bits.gravity = Vector3(0, -9.8, 0)
			bits.initial_velocity_min = 2.0
			bits.initial_velocity_max = 7.0
			bits.particle_flag_align_y = true
			fade.set_color(0, Color(1.0, 0.85, 0.5, 1.0))
			fade.set_color(1, Color(1.0, 0.4, 0.1, 0.0))
		_:  # grit and splinters fall
			bits.lifetime = 0.55
			bits.spread = 50.0
			bits.gravity = Vector3(0, -9.8, 0)
			bits.initial_velocity_min = 1.0
			bits.initial_velocity_max = 3.5
			bits.angle_min = -180.0
			bits.angle_max = 180.0
			bits.scale_amount_min = 0.5
			bits.particle_flag_align_y = true
			var tone := Color(0.6, 0.58, 0.55) if what == "grit" else Color(0.72, 0.54, 0.33)
			fade.set_color(0, tone)
			fade.set_color(1, Color(tone, 0.0))
	bits.color_ramp = fade
	scene.add_child(bits)
	bits.global_position = at + normal * 0.02
	bits.finished.connect(bits.queue_free)
	bits.restart()


static func _bit(what: String) -> Mesh:
	if _bits.has(what):
		return _bits[what]
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var made: PrimitiveMesh
	match what:
		"dust":
			made = QuadMesh.new()
			made.size = Vector2.ONE * 0.35
			var soft := GradientTexture2D.new()
			soft.fill = GradientTexture2D.FILL_RADIAL
			soft.fill_from = Vector2(0.5, 0.5)
			soft.fill_to = Vector2(1.0, 0.5)
			soft.gradient = Gradient.new()
			soft.gradient.set_color(0, Color.WHITE)
			soft.gradient.set_color(1, Color(1, 1, 1, 0))
			material.albedo_texture = soft
			material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			material.billboard_keep_scale = true
		"spark":
			made = BoxMesh.new()
			made.size = Vector3(0.004, 0.045, 0.004)
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = Color(1.6, 1.6, 1.6)
		"grit":
			made = BoxMesh.new()
			made.size = Vector3(0.02, 0.02, 0.015)
		_:
			made = BoxMesh.new()
			made.size = Vector3(0.012, 0.07, 0.008)
	made.material = material
	_bits[what] = made
	return made
