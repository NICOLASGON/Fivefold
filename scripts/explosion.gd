extends RefCounted
## Explosions shared by the bomb and the grenades: what they look like (see
## fireball.gd), and who they hurt.

const Fireball := preload("res://scripts/fireball.gd")


## Fire, smoke and all that flies off, from `at`: the bomb's, or a grenade's.
static func fireball(parent: Node, at: Vector3, bomb := true) -> void:
	Fireball.burst(parent, at, Fireball.BOMB if bomb else Fireball.GRENADE)


## The burst of a flash grenade: white, and gone at once.
static func glint(parent: Node, at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(0.9, 0.95, 1.0)
	light.light_energy = 30.0
	light.omni_range = 24.0
	parent.add_child(light)
	light.global_position = at + Vector3.UP * 0.3
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1, 1, 1, 0.95)
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	ball.material_override = material
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light.add_child(ball)
	var tween := light.create_tween().set_parallel()
	tween.tween_property(light, "light_energy", 0.0, 0.35)
	tween.tween_property(ball, "scale", Vector3.ONE * 2.5, 0.2)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.3)
	tween.chain().tween_callback(light.queue_free)


## How much a grenade going off at `at` stuns someone whose head is at `head`: 1
## up to STUN_NEAR metres, down to 0 at STUN_FAR, much less behind a wall.
## Teammates of the thrower feel it as well, even though it doesn't hurt them.
const STUN_NEAR := 3.0
const STUN_FAR := 12.0
static func stun(tree: SceneTree, at: Vector3, head: Vector3) -> float:
	var strength := clampf((STUN_FAR - head.distance_to(at)) / (STUN_FAR - STUN_NEAR), 0.0, 1.0)
	if strength <= 0.0:
		return 0.0
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.2, head)
	var bodies: Array[RID] = []
	for body: CollisionObject3D in tree.get_nodes_in_group("combatants") + tree.get_nodes_in_group("grenades"):
		bodies.append(body.get_rid())
	query.exclude = bodies
	if not tree.root.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		strength *= 0.35
	return strength if strength > 0.08 else 0.0


## Everyone alive within `radius` of `at` is hurt, less the farther away, and
## killed within `kill_radius`. The `attacker` gets the credit. Those of
## `spare_team` (if not -1) are spared, the attacker excepted. With
## `walls_shield`, a wall between the blast and someone protects them.
## `weapon`: what went off, for the kill feed.
static func blast(tree: SceneTree, at: Vector3, kill_radius: float, radius: float, attacker: Node3D = null,
		spare_team := -1, walls_shield := false, weapon := "grenade") -> void:
	var bodies: Array[RID] = []
	var victims: Array[Node3D] = []
	for body: Node3D in tree.get_nodes_in_group("combatants"):
		bodies.append(body.get_rid())
		if is_instance_valid(body) and not body.is_queued_for_deletion() and body.is_alive():
			victims.append(body)
	var space := tree.root.get_world_3d().direct_space_state
	for body in victims:
		if spare_team >= 0 and body.team == spare_team and body != attacker:
			continue
		var target: Vector3 = body.aim_point()
		var distance := target.distance_to(at)
		if distance > radius:
			continue
		if walls_shield:
			var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.2, target)
			query.exclude = bodies
			if not space.intersect_ray(query).is_empty():
				continue
		var damage := 1000 if distance <= kill_radius \
			else int(100.0 * (1.0 - (distance - kill_radius) / (radius - kill_radius)))
		if damage <= 0:
			continue
		var killed := false
		body.hit_by = weapon
		if "camera" in body:
			body.take_damage(damage, attacker)
			killed = not body.is_alive()
		else:
			var direction := (body.global_position - at)
			direction.y = 0.0
			killed = body.take_damage(damage, false, direction.normalized(), attacker)
		if is_instance_valid(attacker) and attacker != body and attacker.has_method("notify_hit") \
				and body.team != attacker.team:
			attacker.notify_hit(false, killed)
