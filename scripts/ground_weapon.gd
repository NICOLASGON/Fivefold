extends Node3D
## A main weapon lying on the ground, dropped by someone who died or took
## another one. It falls from the hands, lies on its side and waits in a thin
## amber ring. It only shows: who picks it up is up to main.gd (on the host).
## Set id, kind, ammo, reserve and spot before adding it to the tree.

const Models := preload("res://scripts/models.gd")

## How close you must be: to walk over it, and to swap with it (use key).
const TOUCH := 1.2
const REACH := 2.0
const REACH_HEIGHT := 1.5
const FALL_TIME := 0.4
## Someone just gone from here doesn't take it back at once.
const SETTLE := 0.6
const AMBER := Color(1.0, 0.69, 0.13)

var id := 0
var kind := "smg"
var ammo := 0
var reserve := 0
## Where it lies on the floor.
var spot := Vector3.ZERO
## Where it falls from.
var from := Vector3.ZERO
var yaw := 0.0
var age := 0.0
## Host: slot of the one who threw it away: walking on it doesn't take it back
## before they have stepped away (-1: nobody).
var thrown_by := -1

var _model: Node3D
var _lying := Basis.IDENTITY
var _rest_height := 0.0


func _ready() -> void:
	add_to_group("ground_weapons")
	global_position = spot
	_lying = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI / 2.0)
	_model = Models.build_held_weapon(kind)
	add_child(_model)
	# Raised so that its lowest point, once lying, touches the floor.
	var lowest := 0.0
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var to_model := _model.global_transform.affine_inverse() * mesh.global_transform
		for i in 8:
			lowest = minf(lowest, (_lying * (to_model * mesh.get_aabb().get_endpoint(i))).y)
	_rest_height = 0.005 - lowest

	var shape := TorusMesh.new()
	shape.inner_radius = 0.43
	shape.outer_radius = 0.46
	var glow := StandardMaterial3D.new()
	glow.albedo_color = AMBER
	glow.emission_enabled = true
	glow.emission = AMBER
	glow.emission_energy_multiplier = 1.2
	var ring := MeshInstance3D.new()
	ring.mesh = shape
	ring.material_override = glow
	ring.scale.y = 0.3
	ring.position.y = 0.01
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_place(0.0)


func _process(delta: float) -> void:
	var falling := age < FALL_TIME
	age += delta
	if falling:
		_place(clampf(age / FALL_TIME, 0.0, 1.0))


func _place(p: float) -> void:
	var start := from - spot
	var at := start.lerp(Vector3(0, _rest_height, 0), p)
	at.y = lerpf(start.y, _rest_height, p * p)
	_model.transform = Transform3D(Basis(Vector3.UP, yaw).slerp(_lying, p), at)


func within(where: Vector3, distance: float) -> bool:
	return Vector2(where.x - spot.x, where.z - spot.z).length() < distance and absf(where.y - spot.y) < REACH_HEIGHT
