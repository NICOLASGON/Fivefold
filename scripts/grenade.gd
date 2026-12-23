extends RigidBody3D
## A thrown grenade: it bounces off walls and floors and goes off some seconds
## after it left the hand. "grenade" explodes, "flash" blinds those who see it,
## "smoke" waits to lie still, then spreads a cloud. A wall between it and someone shields
## them; teammates of the thrower are spared (not the thrower).

const Models := preload("res://scripts/models.gd")
const WeaponBody := preload("res://scripts/weapon_body.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Smoke := preload("res://scripts/smoke.gd")

const FUSE := {"grenade": 2.2, "flash": 1.6, "smoke": 1.6}
## The flash blinds up to this far.
const FLASH_RANGE := 26.0
const KILL_RADIUS := 2.2
const RADIUS := 7.0

var thrower: Node3D
var team := -1
var kind := "grenade"
var _left := 0.0


## Someone throws a grenade.
static func throw(by: Node3D, from: Vector3, velocity: Vector3, thrown := "grenade") -> void:
	var grenade: RigidBody3D = new()
	grenade.thrower = by
	grenade.team = by.team
	grenade.kind = thrown
	grenade._left = FUSE[thrown]
	by.get_parent().add_child(grenade)
	grenade.global_position = from
	grenade.linear_velocity = velocity
	grenade.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))


func _ready() -> void:
	add_to_group("grenades")
	mass = 0.4
	continuous_cd = true
	# A ball would roll on forever: it slows down like a lumpy grenade does.
	linear_damp = 0.4
	angular_damp = 6.0
	var bounce := PhysicsMaterial.new()
	bounce.bounce = 0.3
	bounce.friction = 1.0
	bounce.rough = true
	physics_material_override = bounce
	var shape := SphereShape3D.new()
	shape.radius = 0.06
	var collision := CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)
	var body := Models.build_grenade(kind)
	WeaponBody.part_pin(body.get_child(0), kind).hide()  # left behind
	add_child(body)
	if is_instance_valid(thrower):
		add_collision_exception_with(thrower)
	# Clinks when it lands.
	contact_monitor = true
	max_contacts_reported = 1
	body_entered.connect(func(_body: Node) -> void:
		if linear_velocity.length() > 2.0:
			Sfx.play_at("grenade_bounce", global_position, randf_range(0.9, 1.15)))


func _physics_process(delta: float) -> void:
	_left -= delta
	# Rolling on the floor: friction brakes it.
	if get_contact_count() > 0 or _on_floor():
		linear_velocity = linear_velocity.move_toward(Vector3(0, linear_velocity.y, 0), 7.0 * delta)
	if _left <= 0.0 and (kind != "smoke" or linear_velocity.length() < 0.6 or _left < -3.0):
		_explode()


func _on_floor() -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 0.09)
	query.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _explode() -> void:
	set_physics_process(false)
	var at := global_position
	if kind == "flash":
		Net.tell("flash_popped", [at + Vector3.UP * 0.15, team, thrower.slot if is_instance_valid(thrower) else -1])
		queue_free()
		return
	if kind == "smoke":
		Net.tell("smoke_popped", [at])
		queue_free()
		return
	Net.tell("grenade_exploded", [at])
	# The thrower may have died since: nobody gets the credit then.
	var by: Node3D = thrower if is_instance_valid(thrower) else null
	Explosion.blast(get_tree(), at, KILL_RADIUS, RADIUS, by, team, true)
	queue_free()


## How much a flash going off at `at` dazzles someone whose eyes are at `eye`,
## looking `forward`: 0 (not at all) to 1. A wall or the smoke protects them,
## and so does turning away.
static func glare(tree: SceneTree, at: Vector3, eye: Vector3, forward: Vector3) -> float:
	var distance := eye.distance_to(at)
	if distance >= FLASH_RANGE or Smoke.blocks(tree, eye, at):
		return 0.0
	var query := PhysicsRayQueryParameters3D.create(eye, at)
	var bodies: Array[RID] = []
	for body: CollisionObject3D in tree.get_nodes_in_group("combatants") + tree.get_nodes_in_group("grenades"):
		bodies.append(body.get_rid())
	query.exclude = bodies
	if not tree.root.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return 0.0
	var facing := forward.dot((at - eye).normalized())
	var seen := lerpf(0.2, 1.0, smoothstep(-0.2, 0.6, facing))
	return clampf(1.25 * (1.0 - distance / FLASH_RANGE), 0.0, 1.0) * seen
