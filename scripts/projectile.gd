extends Node3D
## Ray-swept projectile: checks the path it travels each physics frame, so it
## never tunnels through thin objects, and pushes rigid bodies it hits.

@export var impulse := 120.0
@export var damage := 1
@export var gravity_scale := 0.3
@export var lifetime := 3.0

const Economy := preload("res://scripts/economy.gd")
## Heights of the hips and the waist of someone standing 1.8 m tall.
const HIPS := 0.88
const WAIST := 1.1

var velocity := Vector3.ZERO
var shooter: CollisionObject3D
## Bodies the shot goes through (the shooter itself): teammates can be hit.
var exclude: Array[RID] = []
## Shot on another machine, shown here: hurts nobody (its shooter's machine
## tells who it hit), but still pushes the crates of the host.
var harmless := false
## One of the pellets of a shotgun: hurts the same wherever it hits.
var pellet := false
## Share of the damage that goes through a vest.
var pierce := 0.5
## The weapon it was shot with (see player.gd), for the kill feed.
var weapon := ""


## Metres of crates and railings it can still go through, the share of its
## damage left after each one, and what is left of it now.
var through := 0.0
var after := 0.5
var share := 1.0


## Someone fires the weapon `kind` (`stats`: its line of player.gd's WEAPONS): one projectile, or
## all the pellets of a shotgun, spread around `shot_velocity`.
static func shoot(by: CollisionObject3D, kind: String, stats: Dictionary, from: Vector3,
		shot_velocity: Vector3, without_harm := false) -> void:
	var pellets: int = stats.get("pellets", 1)
	var cone: float = stats.get("cone", 0.0)
	var aim := Basis.looking_at(shot_velocity, Vector3.UP if absf(shot_velocity.normalized().y) < 0.99 else Vector3.RIGHT)
	for i in pellets:
		var projectile: Node3D = new()
		projectile.shooter = by
		projectile.weapon = kind
		projectile.damage = stats.damage
		projectile.pierce = stats.pierce
		projectile.through = stats.get("through", 0.0)
		projectile.after = stats.get("after", 0.5)
		projectile.gravity_scale = stats.gravity if by.human else 0.0
		projectile.harmless = without_harm
		projectile.velocity = shot_velocity
		if pellets > 1:
			projectile.pellet = true
			projectile.impulse /= pellets * 0.5
			var turn := randf() * TAU
			var away := sqrt(randf()) * cone
			projectile.velocity = shot_velocity.rotated(aim.x, sin(turn) * away).rotated(aim.y, cos(turn) * away)
		by.get_parent().add_child(projectile)
		projectile.global_position = from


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
		if _goes_through(body, hit.position):
			return
		if harmless and not body is RigidBody3D:
			queue_free()
			return
		var attacker: Node3D = shooter if is_instance_valid(shooter) else null
		if "hit_by" in body:
			body.hit_by = weapon
			body.hit_zone = _zone(body, hit.position)
			body.hit_share = share
		if body.has_method("is_headshot"):
			# Soldier: a headshot kills instantly.
			var headshot: bool = not pellet and body.is_headshot(hit.position, velocity.normalized())
			var enemy: bool = attacker != null and body.team != attacker.team
			var killed: bool = body.take_damage(damage, headshot, velocity.normalized(), attacker, pierce)
			if enemy and attacker.has_method("notify_hit"):
				attacker.notify_hit(headshot, killed)
		elif body.has_method("take_damage"):
			body.take_damage(damage, attacker, false, pierce)
		elif body is RigidBody3D and not body.freeze:
			body.apply_impulse(velocity.normalized() * impulse, hit.position - body.global_position)
		queue_free()
		return

	global_position = to


## Which part of the body a shot at `point` goes to: its height where it
## reaches the middle of the body.
func _zone(body: Node3D, point: Vector3) -> Economy.Zone:
	var height := point.y + velocity.normalized().y * 0.4 - body.global_position.y
	if body.get("crouched") == true:
		height *= 1.44
	if height < HIPS:
		return Economy.Zone.LEGS
	return Economy.Zone.BELLY if height < WAIST else Economy.Zone.CHEST


## Crates and railings only stop a strong shot when they are too thick: it
## comes out on the other side, weaker, and flies on.
func _goes_through(body: Object, point: Vector3) -> bool:
	if through <= 0.0 or not (body is RigidBody3D or body.has_meta("thin")) or body.is_in_group("grenades"):
		return false
	var ahead := velocity.normalized()
	# Looks back from the far side for where the shot would come out.
	var others := exclude.duplicate()
	var far := point + ahead * (through + 0.01)
	var out := {}
	for i in 6:
		var query := PhysicsRayQueryParameters3D.create(far, point + ahead * 0.001)
		query.exclude = others
		query.hit_from_inside = true
		out = get_world_3d().direct_space_state.intersect_ray(query)
		if out.is_empty() or out.collider == body:
			break
		others.append(out.rid)
	if out.is_empty() or out.collider != body or out.normal == Vector3.ZERO:
		return false  # the far side is still inside it: too thick
	through -= point.distance_to(out.position)
	share *= after
	exclude = exclude.duplicate()  # shared with nobody else
	exclude.append(body.get_rid())
	if body is RigidBody3D and not body.freeze:
		body.apply_impulse(ahead * impulse * 0.5, point - body.global_position)
	global_position = out.position - ahead * 0.01  # another crate may touch this one
	return true
