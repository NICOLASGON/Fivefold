extends Node3D
## Ray-swept projectile: checks the path it travels each physics frame, so it
## never tunnels through thin objects, and pushes rigid bodies it hits.

@export var impulse := 120.0
@export var damage := 1
@export var gravity_scale := 0.3
@export var lifetime := 3.0

var velocity := Vector3.ZERO
var shooter: CollisionObject3D
## Bodies the shot goes through (the shooter itself): teammates can be hit.
var exclude: Array[RID] = []
## Shot on another machine, shown here: hurts nobody (its shooter's machine
## tells who it hit), but still pushes the crates of the host.
var harmless := false


func _ready() -> void:
	add_to_group("projectiles")
	if exclude.is_empty() and shooter:
		exclude = [shooter.get_rid()]
	var sphere := SphereMesh.new()
	sphere.radius = 0.05
	sphere.height = 0.1
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.8, 0.3)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.7, 0.2)
	material.emission_energy_multiplier = 3.0
	var mesh := MeshInstance3D.new()
	mesh.mesh = sphere
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


func _physics_process(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return

	velocity.y -= 9.8 * gravity_scale * delta
	var from := global_position
	var to := from + velocity * delta

	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		var body = hit.collider
		if harmless and not body is RigidBody3D:
			queue_free()
			return
		var attacker: Node3D = shooter if is_instance_valid(shooter) else null
		if body.has_method("is_headshot"):
			# Soldier: a headshot kills instantly.
			var headshot: bool = body.is_headshot(hit.position, velocity.normalized())
			var enemy: bool = attacker != null and body.team != attacker.team
			var killed: bool = body.take_damage(damage, headshot, velocity.normalized(), attacker)
			if enemy and attacker.has_method("notify_hit"):
				attacker.notify_hit(headshot, killed)
		elif body.has_method("take_damage"):
			body.take_damage(damage, attacker)
		elif body is RigidBody3D and not body.freeze:
			body.apply_impulse(velocity.normalized() * impulse, hit.position - body.global_position)
		queue_free()
		return

	global_position = to
