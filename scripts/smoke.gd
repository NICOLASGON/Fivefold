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
const SHADER := preload("res://shaders/smoke.gdshader")
const BOUNDS := 1.25  # as in the shader: the billows stick out a little

static var _noise: NoiseTexture3D

var _age := 0.0
var _material: ShaderMaterial
var _cloud: MeshInstance3D


## Computes the billows, in the background: call it before the first grenade.
static func warm_up() -> void:
	if _noise != null:
		return
	var billows := FastNoiseLite.new()
	billows.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	billows.frequency = 0.045
	billows.fractal_octaves = 4
	_noise = NoiseTexture3D.new()
	_noise.width = 64
	_noise.height = 64
	_noise.depth = 64
	_noise.seamless = true
	_noise.noise = billows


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
	warm_up()
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("noise", _noise)
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 2.0 * BOUNDS
	box.material = _material
	_cloud = MeshInstance3D.new()
	_cloud.mesh = box
	_cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cloud)
	_draw_cloud()


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= LASTS:
		queue_free()
		return
	_draw_cloud()


func _draw_cloud() -> void:
	var size := Vector3(RADIUS, HEIGHT, RADIUS) * maxf(_grown(), 0.05)
	_cloud.scale = size
	_material.set_shader_parameter("size", size)
	_material.set_shader_parameter("thickness", density())
	_material.set_shader_parameter("age", _age)
