extends Node3D
## The cloud of a smoke grenade: grows in a second, hides what is behind it,
## then thins out. Shots go through. Nobody sees through it, AI soldiers
## included (see blocks()).

## The cloud is a flattened ball: this wide, and this high above its centre (low
## enough not to fill the upper floor too).
const RADIUS := 7.0
const HEIGHT := 3.8
const GROW := 1.2
const LASTS := 15.0
const FADE := 2.5
## Metres of cloud between two points beyond which they can't see each other.
const OPAQUE := 1.0
const PUFFS := 260
const PUFF_SIZE := 3.4

static var _puff: Texture2D

var _age := 0.0
var _material: StandardMaterial3D
var _cloud: MultiMeshInstance3D


## `at`: where the grenade lies.
static func spread(parent: Node, at: Vector3) -> void:
	var smoke: Node3D = new()
	parent.add_child(smoke)
	smoke.global_position = at + Vector3.UP * 1.3


## Whether a cloud hides `to` from `from`.
static func blocks(tree: SceneTree, from: Vector3, to: Vector3) -> bool:
	for smoke: Node3D in tree.get_nodes_in_group("smokes"):
		var radius: float = smoke.radius()
		if radius <= 0.0:
			continue
		# Seen from the cloud, stretched upwards so that it is a true ball.
		var a := _in_ball(smoke, from)
		var b := _in_ball(smoke, to)
		if Geometry3D.get_closest_point_to_segment(Vector3.ZERO, a, b).length() >= radius:
			continue
		var ends := Geometry3D.segment_intersects_sphere(a, b, Vector3.ZERO, radius)
		var enters := a if a.length() < radius or ends.is_empty() else ends[0]
		ends = Geometry3D.segment_intersects_sphere(b, a, Vector3.ZERO, radius)
		var leaves := b if b.length() < radius or ends.is_empty() else ends[0]
		# Back to real metres: the stretch keeps proportions along the line.
		if enters.distance_to(leaves) / maxf(a.distance_to(b), 0.001) * from.distance_to(to) > OPAQUE:
			return true
	return false


## How much the smoke around `point` fills the view: 0 outside, 1 well inside.
static func thickness_at(tree: SceneTree, point: Vector3) -> float:
	var most := 0.0
	for smoke: Node3D in tree.get_nodes_in_group("smokes"):
		most = maxf(most, clampf((smoke.radius() - _in_ball(smoke, point).length()) / 0.8, 0.0, 1.0) * smoke.density())
	return most


static func _in_ball(smoke: Node3D, point: Vector3) -> Vector3:
	return (point - smoke.global_position) * Vector3(1.0, RADIUS / HEIGHT, 1.0)


## What hides: nothing any more once it has half thinned out.
func radius() -> float:
	return RADIUS * _grown() if density() > 0.5 else 0.0


func density() -> float:
	return clampf((LASTS - _age) / FADE, 0.0, 1.0)


func _grown() -> float:
	return ease(clampf(_age / GROW, 0.0, 1.0), 0.4)


func _ready() -> void:
	add_to_group("smokes")
	if _puff == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		_puff = texture
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_material.billboard_keep_scale = true
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.albedo_texture = _puff
	_material.proximity_fade_enabled = true
	_material.proximity_fade_distance = 0.5
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * PUFF_SIZE
	quad.material = _material
	var puffs := MultiMesh.new()
	puffs.transform_format = MultiMesh.TRANSFORM_3D
	puffs.use_colors = true
	puffs.mesh = quad
	puffs.instance_count = PUFFS
	for i in PUFFS:
		# Evenly spread through the ball, a little denser near its surface.
		var height := 1.0 - 2.0 * (i + 0.5) / PUFFS
		var turn := i * 2.39996
		var out := Vector3(cos(turn) * sqrt(1.0 - height * height), height, sin(turn) * sqrt(1.0 - height * height))
		var at := out * pow(randf_range(0.05, 1.0), 0.4) * Vector3(RADIUS - 1.0, HEIGHT - 1.0, RADIUS - 1.0)
		puffs.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * randf_range(0.8, 1.15)), at))
		# Lighter above, as if lit by the sky.
		var tone := 0.5 + 0.2 * at.y / HEIGHT + randf_range(-0.07, 0.07)
		puffs.set_instance_color(i, Color(tone, tone * 1.02, tone * 1.05))
	_cloud = MultiMeshInstance3D.new()
	_cloud.multimesh = puffs
	_cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloud.scale = Vector3.ONE * 0.05
	add_child(_cloud)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= LASTS:
		queue_free()
		return
	_cloud.scale = Vector3.ONE * maxf(_grown(), 0.05)
	_cloud.rotation.y += delta * 0.05
	_material.albedo_color.a = density()
