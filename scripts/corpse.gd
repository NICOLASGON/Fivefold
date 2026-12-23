extends Node3D
## A dead enemy: takes over the enemy's model, falls to the ground (accelerating,
## with a small bounce) and stays there, flat on its back or on its front,
## pressed a little into the floor, arms, legs and head dropped onto it. Its
## weapon slips out of its hands and
## drops flat on the floor beside it. No collision, so it never blocks shots
## or movement. A soldier leaves one body at a time: when it dies again, the
## body of its previous death sinks away.

const Economy := preload("res://scripts/economy.gd")

const FALL_TIME := 0.5
const BOUNCE_TIME := 0.25
const BOUNCE_ANGLE := 0.12  # radians the body springs back up after hitting the ground
## How deep the body, then its limbs, press into the floor (metres).
const BODY_SINK := 0.07
const LIMB_SINK := 0.03
## Limbs that drop onto the floor once the body lies down, with the furthest
## they can swing at the hip, shoulder or neck (radians).
const LIMBS := {"LeftLeg": 1.0, "RightLeg": 1.0, "LeftArm": 1.3, "RightArm": 1.3, "Head": 0.7}
const WEAPON_FALL_TIME := 0.45
const WEAPON_BOUNCE_TIME := 0.2
const WEAPON_BOUNCE := 0.06  # metres the weapon hops back up after hitting the ground
const WEAPON_CLEARANCE := 0.65  # metres between the weapon and the middle of the body

## Whose body this is (team and name): set it before adding the corpse to the tree.
var who := ""

var _model: Node3D
var _rest_basis := Basis.IDENTITY
var _axis := Vector3.RIGHT
var _lift := 0.2
var _time := 0.0
var _joints: Array[Node3D] = []
var _joint_start: Array[Quaternion] = []
var _joint_end: Array[Quaternion] = []
## Turn about the vertical made while falling, to land flat on the back or the front.
var _twist := 0.0
var _rig: Node3D
var _rig_start_y := 0.0
var _sinking := false
var _weapon: Node3D
var _weapon_from := Transform3D.IDENTITY
var _weapon_to := Transform3D.IDENTITY


## `model` is the enemy's model, already moved under this node (which sits at the
## enemy's feet, unrotated). `fall_direction`: the body falls that way.
func setup(model: Node3D, fall_direction: Vector3) -> void:
	_model = model
	_rest_basis = model.transform.basis
	# Its lights go out.
	if model.has_meta("glow_material"):
		model.get_meta("glow_material").emission_energy_multiplier = 0.05
	var flat := Vector3(fall_direction.x, 0.0, fall_direction.z)
	if flat.length() < 0.01:
		flat = _rest_basis.z  # backwards
	flat = flat.normalized()
	# The weapon leaves the body first: it falls on its own, and the body is
	# measured without it.
	var weapon := model.find_child("Weapon", true, false) as Node3D
	if weapon and Economy.is_main(weapon.get_meta("kind", "")):
		weapon.free()  # on the ground for others to take: see ground_weapon.gd
	elif weapon:
		_drop_weapon(weapon, flat)
	# Rotating about this axis tips the top of the body towards `flat`.
	_axis = flat.cross(Vector3.DOWN).normalized()
	# A body lying on an edge looks stiff: it turns as it falls, by a quarter
	# turn at most, to land flat on its back (shot from the front) or its front.
	var on_back := (_rest_basis.inverse() * flat).z >= 0.0
	var down_side := Vector3.BACK if on_back else Vector3.FORWARD  # in the model's space
	_twist = (_rest_basis * down_side).normalized().signed_angle_to(flat, Vector3.UP)
	# Every joint leaves the pose it died in (a leg forward, a bent knee) for
	# a straight, limp one.
	var index := {}
	if model.has_meta("rig"):
		var rig: Dictionary = model.get_meta("rig")
		for joint_name: String in rig:
			var joint := rig[joint_name] as Node3D
			if joint == null or joint == model:
				continue
			index[joint_name] = _joints.size()
			_joints.append(joint)
			_joint_start.append(joint.quaternion)
			_joint_end.append(Quaternion.IDENTITY)
		var root_rig := rig.get("Rig") as Node3D
		if root_rig:
			_rig = root_rig
			_rig_start_y = root_rig.position.y
	# Measured in its final pose: the side underneath rests on the floor,
	# pressed a little into it.
	var start := model.transform
	_apply_pose(1.0)
	_lift = _depth_towards(down_side) - BODY_SINK
	model.transform = _lying(1.0)
	# Then each limb drops from its joint until it lies on the floor too,
	# a little apart from the body.
	var floor_height := global_position.y - LIMB_SINK
	for limb: String in LIMBS:
		if not index.has(limb):
			continue
		var joint: Node3D = _joints[index[limb]]
		var apart := 0.0
		if limb != "Head":
			var side := -1.0 if limb.begins_with("Left") else 1.0
			apart = side * (randf_range(0.15, 0.5) if limb.ends_with("Arm") else randf_range(0.03, 0.14))
		var swing := _swing_to_floor(joint, apart, -1.0 if on_back else 1.0, LIMBS[limb], floor_height)
		_joint_end[index[limb]] = Quaternion.from_euler(Vector3(swing, 0.0, apart))
	model.transform = start
	_apply_pose(0.0)


## The body `fallen` of the way down (0 upright, 1 lying).
func _lying(fallen: float) -> Transform3D:
	var angle := PI / 2.0 * fallen
	var turn := Basis(Vector3.UP, _twist * clampf(fallen, 0.0, 1.0))
	return Transform3D(Basis(_axis, angle) * turn * _rest_basis, Vector3(0.0, _lift * sin(angle), 0.0))


## How far `joint` has to swing about its hinge (towards the floor: `way`,
## up to `limit`) for the limb to touch `floor_height`. Call with the body lying.
func _swing_to_floor(joint: Node3D, apart: float, way: float, limit: float, floor_height: float) -> float:
	var parts: Array[MeshInstance3D] = []
	for mesh_instance: MeshInstance3D in joint.find_children("*", "MeshInstance3D", true, false):
		if mesh_instance.mesh:
			parts.append(mesh_instance)
	var lowest := func(swing: float) -> float:
		joint.rotation = Vector3(way * swing, 0.0, apart)
		var low := INF
		for part in parts:
			var placed := part.global_transform
			# World height of a vertex: one dot product.
			var row := Vector3(placed.basis.x.y, placed.basis.y.y, placed.basis.z.y)
			var points := _vertices_of(part.mesh)
			for i in range(0, points.size(), 5):
				low = minf(low, row.dot(points[i]) + placed.origin.y)
		return low
	if parts.is_empty() or lowest.call(0.0) <= floor_height:
		return 0.0
	if lowest.call(limit) > floor_height:
		return way * limit
	var above := 0.0
	var below := limit
	for step in 6:
		var middle := (above + below) / 2.0
		if lowest.call(middle) > floor_height:
			above = middle
		else:
			below = middle
	return way * below


## Lets go of the weapon: from the hands it drops to the floor beside the
## body (so the body doesn't land on it), turning to lie flat on its side
## instead of pointing wherever the body's fall would take it.
func _drop_weapon(weapon: Node3D, flat: Vector3) -> void:
	weapon.reparent(self)  # keeps its place in the world
	_weapon = weapon
	_weapon_from = weapon.transform
	# It ends up more or less along the body, clear of where the body lands:
	# at least WEAPON_CLEARANCE to the side of the line the body falls on.
	var yaw: float = atan2(-flat.x, -flat.z) + randf_range(-0.5, 0.5) + [0.0, PI].pick_random()
	var side: float = [-1.0, 1.0].pick_random()
	var lying := (Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, side * PI / 2.0)).scaled(_weapon_from.basis.get_scale())
	var landing := _weapon_from.origin + flat * 0.1
	var across := flat.cross(Vector3.UP)
	var aside := landing.dot(across)
	var clear := (1.0 if aside >= 0.0 else -1.0) * maxf(absf(aside), WEAPON_CLEARANCE)
	landing += across * (clear - aside)
	landing.y = _floor_below(to_global(landing)) - global_position.y
	# Raised so that its lowest point, once lying, just touches the floor.
	var lowest := 0.0
	for mesh_instance: MeshInstance3D in weapon.find_children("*", "MeshInstance3D", true, false):
		if mesh_instance.mesh == null:
			continue
		var to_weapon := weapon.global_transform.affine_inverse() * mesh_instance.global_transform
		var box := mesh_instance.mesh.get_aabb()
		for i in 8:
			lowest = minf(lowest, (lying * (to_weapon * box.get_endpoint(i))).y)
	landing.y += 0.005 - lowest
	_weapon_to = Transform3D(lying, landing)


## Height of the floor under `point` (bodies of the living don't count).
func _floor_below(point: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(point, point + Vector3.DOWN * 10.0)
	var bodies: Array[RID] = []
	for body: Node3D in get_tree().get_nodes_in_group("combatants"):
		bodies.append(body.get_rid())
	query.exclude = bodies
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else global_position.y


func _move_weapon() -> void:
	if _weapon == null:
		return
	var p := clampf(_time / WEAPON_FALL_TIME, 0.0, 1.0)
	var at := _weapon_from.origin.lerp(_weapon_to.origin, p)
	at.y = lerpf(_weapon_from.origin.y, _weapon_to.origin.y, p * p)  # gravity-like acceleration
	if _time > WEAPON_FALL_TIME:
		var b := clampf((_time - WEAPON_FALL_TIME) / WEAPON_BOUNCE_TIME, 0.0, 1.0)
		at.y += sin(b * PI) * WEAPON_BOUNCE
	var turn := _weapon_from.basis.orthonormalized().slerp(_weapon_to.basis.orthonormalized(), p)
	_weapon.transform = Transform3D(turn.scaled(_weapon_to.basis.get_scale()), at)


func _apply_pose(weight: float) -> void:
	for i in _joints.size():
		_joints[i].quaternion = _joint_start[i].slerp(_joint_end[i], weight)
	if _rig:
		_rig.position.y = lerpf(_rig_start_y, 0.0, weight)


## How far the model sticks out from its feet towards `local_direction` (in
## its own space): once lying down, that side touches the floor, so the body
## is raised by this much.
## Uses the real vertices (bounding boxes of rounded parts stick out far beyond
## the surface, which made bodies hover); sampled for speed, vertices cached per mesh.
func _depth_towards(local_direction: Vector3) -> float:
	var depth := 0.05
	for mesh_instance: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if mesh_instance.mesh == null:
			continue
		var to_model := _model.global_transform.affine_inverse() * mesh_instance.global_transform
		# Direction in the mesh's own space: one dot product per vertex.
		var axis := to_model.basis.transposed() * local_direction
		var offset := to_model.origin.dot(local_direction)
		for vertex in _vertices_of(mesh_instance.mesh):
			depth = maxf(depth, vertex.dot(axis) + offset)
	return depth


static var _vertex_cache: Dictionary = {}


static func _vertices_of(mesh: Mesh) -> PackedVector3Array:
	if _vertex_cache.has(mesh):
		return _vertex_cache[mesh]
	var points := PackedVector3Array()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var step := maxi(1, vertices.size() / 200)
		for i in range(0, vertices.size(), step):
			points.append(vertices[i])
	_vertex_cache[mesh] = points
	return points


func _ready() -> void:
	# Only the body of this soldier's latest death stays.
	for corpse in get_tree().get_nodes_in_group("corpses"):
		if corpse.who == who:
			corpse.sink()
	add_to_group("corpses")


func _process(delta: float) -> void:
	if _sinking or _model == null:
		return
	_time += delta
	_move_weapon()
	var angle: float
	if _time < FALL_TIME:
		var p := _time / FALL_TIME
		angle = PI / 2.0 * p * p  # gravity-like acceleration
	elif _time < FALL_TIME + BOUNCE_TIME:
		var b := (_time - FALL_TIME) / BOUNCE_TIME
		angle = PI / 2.0 - sin(b * PI) * BOUNCE_ANGLE
	else:
		angle = PI / 2.0
		set_process(false)

	_model.transform = _lying(angle / (PI / 2.0))
	# The body goes limp as it falls.
	var limp := clampf(_time / FALL_TIME, 0.0, 1.0)
	_apply_pose(limp * (2.0 - limp))


## Slowly sinks into the floor, then is removed.
func sink() -> void:
	if _sinking:
		return
	_sinking = true
	remove_from_group("corpses")
	var tween := create_tween()
	tween.tween_property(self, "position:y", position.y - 1.0, 2.0)
	tween.tween_callback(queue_free)
