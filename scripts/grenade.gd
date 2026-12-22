extends RigidBody3D
## Frag grenade: thrown, it bounces off walls and floors and goes off FUSE
## seconds after it left the hand. A wall between it and someone shields
## them; teammates of the thrower are spared (not the thrower).

const Models := preload("res://scripts/models.gd")
const Explosion := preload("res://scripts/explosion.gd")

const FUSE := 2.2
const KILL_RADIUS := 2.2
const RADIUS := 7.0

var thrower: Node3D
var team := -1
var _left := FUSE


## Someone throws a grenade.
static func throw(by: Node3D, from: Vector3, velocity: Vector3) -> void:
	var grenade: RigidBody3D = new()
	grenade.thrower = by
	grenade.team = by.team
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
	add_child(Models.build_grenade())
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
	if _left <= 0.0:
		_explode()


func _on_floor() -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 0.09)
	query.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _explode() -> void:
	set_physics_process(false)
	var at := global_position
	Net.tell("grenade_exploded", [at])
	# The thrower may have died since: nobody gets the credit then.
	var by: Node3D = thrower if is_instance_valid(thrower) else null
	Explosion.blast(get_tree(), at, KILL_RADIUS, RADIUS, by, team, true)
	queue_free()
