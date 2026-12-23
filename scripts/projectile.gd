extends Node3D
## Ray-swept projectile: checks the path it travels each physics frame, so it
## never tunnels through thin objects, and pushes rigid bodies it hits.

@export var impulse := 120.0
@export var damage := 1
@export var gravity_scale := 0.3
@export var lifetime := 3.0

const Economy := preload("res://scripts/economy.gd")
const Impacts := preload("res://scripts/impacts.gd")
## Heights of the hips and the waist of someone standing 1.8 m tall.
const HIPS := 0.88
const WAIST := 1.1

const STREAK := 9.0  # metres of light behind a shot
const MUZZLE_GAP := 0.6
## Heard whistling by when it passes this close to the camera, unless it was
## shot from right there (yours, or those of the teammate you watch).
const WHISTLE := 2.5
const WHISTLE_FROM := 4.0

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
var _flown := 0.0  # metres
var _streak: MeshInstance3D
## The first pellet speaks for the others: no sound from this one.
var _silent := false
var _whistled := false


## Someone fires the weapon `kind` (`stats`: its line of player.gd's WEAPONS): one projectile, or
## all the pellets of a shotgun, spread around `shot_velocity`.
static func shoot(by: CollisionObject3D, kind: String, stats: Dictionary, from: Vector3,
		shot_velocity: Vector3, without_harm := false) -> void:
	by.set_meta("shot_at", Time.get_ticks_msec())  # for those who watch through their eyes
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
			projectile._silent = i > 0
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
	_streak = MeshInstance3D.new()
	var line := BoxMesh.new()
	line.size = Vector3(0.012, 0.012, 1.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.8, 0.4, 0.55)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = Color(1.0, 0.7, 0.2)
	material.emission_energy_multiplier = 1.2
	_streak.mesh = line
	_streak.material_override = material
	_streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streak.visible = false
	add_child(_streak)


## Too fast to be seen as a dot: a line of light behind it, never longer than
## the way it has come, so that it doesn't start behind the muzzle.
func _draw_streak() -> void:
	var length := minf(_flown - MUZZLE_GAP, STREAK)
	_streak.visible = length > 0.0
	if not _streak.visible:
		return
	var ahead := velocity.normalized()
	_streak.global_basis = Basis.looking_at(ahead, Vector3.UP if absf(ahead.y) < 0.99 else Vector3.RIGHT).scaled_local(Vector3(1, 1, length))
	_streak.global_position = global_position - ahead * length / 2.0


## Reached something: the line stays up to there for a moment, or short shots
## would never be seen.
func _stop(at: Vector3) -> void:
	set_physics_process(false)
	_flown += global_position.distance_to(at)
	global_position = at
	_draw_streak()
	get_tree().create_timer(0.04).timeout.connect(queue_free)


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
		_whistle(from, hit.position)
		Impacts.land(body, hit.position, hit.normal, pellet, _silent)
		if _goes_through(body, hit.position):
			return
		if harmless and not body is RigidBody3D:
			_stop(hit.position)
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
		_stop(hit.position)
		return

	_whistle(from, to)
	_flown += from.distance_to(to)
	global_position = to
	_draw_streak()


## On its way from `from` to `to`: the crack of a near miss.
func _whistle(from: Vector3, to: Vector3) -> void:
	if _whistled or _silent:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var ear := camera.global_position
	var nearest := Geometry3D.get_closest_point_to_segment(ear, from, to)
	# At either end, it is not passing by: it is still coming, or it has hit.
	if nearest.distance_to(ear) > WHISTLE or nearest.is_equal_approx(to) \
			or _flown + from.distance_to(nearest) < WHISTLE_FROM:
		return
	_whistled = true
	Sfx.play_at("whistle", nearest, randf_range(0.85, 1.2), 20.0, 3.0)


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
	_flown += global_position.distance_to(out.position)
	share *= after
	exclude = exclude.duplicate()  # shared with nobody else
	exclude.append(body.get_rid())
	if body is RigidBody3D and not body.freeze:
		body.apply_impulse(ahead * impulse * 0.5, point - body.global_position)
	Impacts.land(body, out.position, out.normal, pellet, true)
	global_position = out.position - ahead * 0.01  # another crate may touch this one
	return true
