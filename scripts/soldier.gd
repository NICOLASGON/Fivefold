extends CharacterBody3D
## AI soldier of either team. Moves on the navigation mesh towards an objective,
## spots opponents it has a clear line of sight to, reacts after a short delay
## and fires bursts with an error that grows with distance. Chases the last
## place it saw an opponent, and turns towards whoever shoots it.
## Set team, display_name, weapon, color and level before adding it to the tree.

signal died(victim: Node3D, attacker: Node3D, headshot: bool)
## Has something to say to its team (see RADIO in main.gd), about a place.
signal radio(who: Node3D, what: String, spot: Vector3)

const Models := preload("res://scripts/models.gd")
const Gait := preload("res://scripts/gait.gd")
const CorpseScript := preload("res://scripts/corpse.gd")
const Economy := preload("res://scripts/economy.gd")
const Smoke := preload("res://scripts/smoke.gd")
const Footsteps := preload("res://scripts/footsteps.gd")
const ProjectileScript := preload("res://scripts/projectile.gd")
const PlayerScript := preload("res://scripts/player.gd")
const GrenadeScript := preload("res://scripts/grenade.gd")
const FlagScript := preload("res://scripts/flag.gd")
const BombScript := preload("res://scripts/bomb.gd")
const Skills := preload("res://scripts/skills.gd")

const MAX_HEALTH := 100
const TRAIL := 0.008  # seconds its aim is late on a moving target, per metre (on average)
const SHOVE := 3.0  # m/s given to a crate in the way
const SPEED := 4.2
const SIGHT_RANGE := 60.0
const FOV_COS := 0.42  # ~130° field of view
const THINK_INTERVAL := 0.15
const MEMORY := 6.0  # seconds spent chasing the last place an opponent was seen
const EYE_HEIGHT := 1.6
const SHOTGUN_RANGE := 22.0
const HURT := 40  # health from which it calls for cover
## Grenades: the ones it bought (see economy.gd), thrown at opponents 9 to 30 m away (or where one
## was just seen, behind cover), flight time and arc picked to clear walls.
const GRENADE_RANGE := Vector2(9.0, 30.0)
const THROW_TIME := 0.45
var team := 1
## Place in the match (see main.gd), and not a player.
var slot := -1
var human := false
## How good it is: one of the LEVELS of skills.gd.
var skill: Dictionary = Skills.LEVELS[Skills.DEFAULT]
var display_name := "Soldat"
var weapon := "smg"
## Its money and what it bought (see economy.gd), kept by the game.
var purse := {"grenades": 0}
var color := Color(0.85, 0.15, 0.15)
var level: Node3D
## Soldier to stay close to (allies escorting the player), or null.
var escort: Node3D
## Capture the flag: this team's flag, the opponents' flag, and this soldier's
## job: "attack" (go and take their flag), "defend" (stay by ours) or "roam".
var own_flag: Node3D
var enemy_flag: Node3D
var role := "roam"
## Bomb mode: the bomb (null in capture the flag), and the site this soldier
## guards when its team defends.
var bomb: Node3D
var post := Vector3.ZERO
## Bomb mode: this soldier's job for the round (set by the game). Defenders:
## "anchor" lies in wait in cover by its site (post), watching the way in;
## "ambush" lies in wait in cover halfway along the attackers' way to its
## site, then falls back to it; "hunt" goes looking for the attackers.
## Attackers: "pack" moves with the bomb carrier, a few metres ahead of it;
## "flank" first goes round by the way to the other site; "hunt" goes looking
## for the defenders. Everyone answers a teammate's call (an opponent seen)
## when it is close enough.
var job := "pack"
## What a player of the team ordered (see obey): "follow", "hold", "go", or ""
## for its own role; who said it, and the place to hold.
var order := ""
var leader: Node3D
var order_spot := Vector3.ZERO
## Under orders, chases nobody farther than this from the player or the place.
const LEASH := 12.0
## The bomb on the floor this close comes before the orders.
const BOMB_CLOSE := 15.0
## What each team last learned about its opponents (any of its soldiers saw
## one): where, and when.
static var intel_spot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
static var intel_time: Array[float] = [-100.0, -100.0]
const INTEL_AGE := 7.0
## False during the freeze time at the start of a round.
var active := false
## Until when the opposing team has this soldier in sight (minimap).
var spotted_until := 0.0
var health := MAX_HEALTH
## The last weapon that hurt this soldier (for the kill feed).
var hit_by := ""
## Where that hit landed (see economy.gd) and the share of it left after going
## through cover: read by the next take_damage(), then back to normal.
var hit_zone := Economy.Zone.CHEST
var hit_share := 1.0
var size := 1.0

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _model: Node3D
var _material: StandardMaterial3D
var _muzzle: Marker3D
var _gun: Node3D
var _grenade_wait := randf_range(4.0, 10.0)
var _throw_left := 0.0
var _thrown := "grenade"
## Its own flash is about to go off there: looks away meanwhile (seconds left).
var _avert_left := 0.0
var _avert_from := Vector3.ZERO
## Dazzled by a flash: sees nothing, staggers.
var _blind_left := 0.0
## Stunned by a grenade: 1 at worst, back to 0 like the player.
var _dazed := 0.0
var _agent: NavigationAgent3D
var _target: Node3D
var _last_seen := Vector3.ZERO
var _last_seen_time := -100.0
var _reaction := 0.0
var _fire_cooldown := 0.0
var _burst_left := 0
var _ammo := 0
var _reload_left := 0.0
var _goal := Vector3.ZERO
var _goal_time := 0.0
var _think := 0.0
var _repath := 0.0
var _strafe := 1.0
var _strafe_time := 0.0
var _flash_time := 0.0
var _anim_time := 0.0
var _stuck_clock := 0.0
var _stuck_anchor := Vector3.ZERO
var _detour_time := 0.0
var _detour_side := 1.0
var _teammate_rids: Array[RID] = []
var _patrol_center := Vector3(INF, 0, INF)
## Bomb mode plan: where to lie in wait, what to watch from there, and the
## detour of a flank (INF: none).
var _plan_ready := false
var _hide := Vector3.INF
var _watch := Vector3.INF
var _via := Vector3.INF
var _round_clock := 0.0
var _footsteps := Footsteps.new()
## Footsteps of an opponent: where, and until when to look that way.
var _heard := Vector3.ZERO
var _heard_until := -100.0
## Where this soldier stands to hold a place.
var _station := Vector3.ZERO


func _ready() -> void:
	add_to_group("combatants")
	add_to_group("soldiers")
	_ammo = PlayerScript.WEAPONS[weapon].magazine

	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	collision.position.y = 0.9
	add_child(collision)

	_model = Models.build_enemy("grunt", 1.0, color)
	add_child(_model)
	_material = _model.get_meta("body_material")
	# The weapon (without the first-person hand), held against the chest: it
	# moves with the torso, and the arms reach for it (see _animate).
	var gun := Models.build_held_weapon(weapon, color)
	_model.get_meta("rig")["Torso"].add_child(gun)
	_gun = gun
	_muzzle = gun.get_node("Muzzle")

	_agent = NavigationAgent3D.new()
	_agent.radius = 0.4
	_agent.height = 1.8
	_agent.path_desired_distance = 0.6
	# The navigation mesh floats this high above the floor, a little more at the
	# foot of a ramp: without this, a point overhead would never count as reached.
	_agent.path_height_offset = 0.5
	_agent.target_desired_distance = 0.8
	add_child(_agent)
	_goal = global_position
	_strafe = [-1.0, 1.0].pick_random()


func is_alive() -> bool:
	return health > 0


## Where to aim to hit the body, and where the head is.
func aim_point() -> Vector3:
	return global_position + Vector3(0, 1.2, 0)


func head_point() -> Vector3:
	return global_position + Vector3(0, 1.68, 0)


## How far up or down it looks: at its opponent, or straight ahead.
func look_pitch() -> float:
	if not is_instance_valid(_target):
		return 0.0
	var to: Vector3 = _target.aim_point() - head_point()
	return atan2(to.y, Vector2(to.x, to.z).length())


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	if _flash_time > 0.0:
		_flash_time -= delta
		if _flash_time <= 0.0:
			_material.albedo_color = color
	velocity.x = 0.0
	velocity.z = 0.0
	if not active:
		move_and_slide()
		_animate(delta)
		return

	_round_clock += delta
	_grenade_wait -= delta
	_throw_left = maxf(_throw_left - delta, 0.0)
	_blind_left = maxf(_blind_left - delta, 0.0)
	_avert_left = maxf(_avert_left - delta, 0.0)
	_dazed = maxf(_dazed - delta / PlayerScript.DAZE_TIME, 0.0)
	_think -= delta
	if _think <= 0.0:
		_think = THINK_INTERVAL
		_perceive()
		_consider_grenade()
	_fire_cooldown = maxf(_fire_cooldown - delta, 0.0)
	_reaction = maxf(_reaction - delta, 0.0)
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_ammo = PlayerScript.WEAPONS[weapon].magazine

	# Planting or defusing: no moving, no shooting, until done or an opponent shows up.
	if bomb != null and _bomb_work(delta):
		move_and_slide()
		_animate(delta)
		_update_stuck(false, delta)
		return

	if _blind_left > 0.0:
		var stagger := global_basis.x * _strafe * SPEED * 0.35
		velocity.x = stagger.x
		velocity.z = stagger.z
		move_and_slide()
		_animate(delta)
		_update_stuck(false, delta)
		return

	var wants_to_move := false
	var yaw := rotation.y
	var now := _now()
	var mission := _on_a_mission()
	if is_instance_valid(_target) and _target.is_alive():
		if mission:
			# The flag comes before the fight: keeps going, shooting on the move
			# (a carrier at full speed, an attacker a little slower).
			_update_goal(delta)
			wants_to_move = _walk_to(_goal, delta, 1.0 if carries_flag() else 0.75, false)
		else:
			_combat_move(delta)
		_face(_target.global_position)
		_try_fire()
	elif not mission and now - _last_seen_time < MEMORY and not _on_leash():
		wants_to_move = _walk_to(_last_seen, delta, 1.0)
		if not wants_to_move:
			_last_seen_time = -100.0  # reached it, nobody here
	else:
		_update_goal(delta)
		var listening := now < _heard_until and not mission
		wants_to_move = _walk_to(_goal, delta, 1.0, not listening)
		if listening:
			_face(_heard)
		# Lying in wait: eyes on the way the opponents will come.
		elif not wants_to_move and _watch.is_finite():
			_face(_watch)
	if _avert_left > 0.0 and not is_instance_valid(_target):
		rotation.y = yaw
		_face(global_position * 2.0 - _avert_from)
	move_and_slide()
	_footsteps.advance(self, get_real_velocity(), is_on_floor(), delta)
	_animate(delta)
	_update_stuck(wants_to_move, delta)


# ----------------------------------------------------------------- senses ----

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Picks the nearest opponent in sight (clear line of sight, in the field of
## view or very close).
func _perceive() -> void:
	if _blind_left > 0.0:
		_target = null
		return
	var eye := global_position + Vector3(0, EYE_HEIGHT, 0)
	var forward := -global_basis.z
	var best: Node3D = null
	var best_distance := INF
	for other: Node3D in get_tree().get_nodes_in_group("combatants"):
		if other.team == team or not other.is_alive():
			continue
		var to_other: Vector3 = other.aim_point() - eye
		var distance := to_other.length()
		if distance > SIGHT_RANGE or distance > best_distance:
			continue
		var flat := Vector3(to_other.x, 0, to_other.z).normalized()
		if distance > 4.0 and forward.dot(flat) < FOV_COS and other != _target:
			continue
		if not _clear_line(eye, other):
			continue
		best = other
		best_distance = distance
	if best:
		if best != _target:
			# New target: it takes a moment to react (longer through a scope).
			_reaction = (randf_range(0.6, 0.95) if _has_scope() else randf_range(0.3, 0.6)) * skill.reaction
		if _now() - intel_time[team] > INTEL_AGE:
			radio.emit(self, "enemy", best.global_position)  # news to the others
		_target = best
		_last_seen = best.global_position
		_last_seen_time = _now()
		intel_spot[team] = best.global_position
		intel_time[team] = _now()
		if "spotted_until" in best:
			best.spotted_until = _now() + 1.5
	else:
		_target = null


## A flash went off in sight.
func blind(seconds: float) -> void:
	_blind_left = maxf(_blind_left, seconds)
	_target = null
	_strafe = [-1.0, 1.0].pick_random()


## A grenade went off close by (0 to 1): slow to react, shoots wide, hears no
## footsteps, and right next to it, staggers for a moment.
func daze(strength: float) -> void:
	if strength <= 0.0:
		return
	_dazed = maxf(_dazed, strength)
	_reaction = maxf(_reaction, 0.9 * strength)
	if strength > 0.6:
		blind(1.2 * strength)


## An opponent runs nearby (see footsteps.gd): turns towards the noise, more or
## less. Seeing them, and shooting, comes after.
func hear(from: Vector3) -> void:
	if _dazed > 0.3:
		return
	if _now() > _heard_until - 0.6:
		_heard = from + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
	_heard_until = _now() + 1.2


## A player of the team calls from there or points there: goes and has a look,
## unless it has better to do.
func called(spot: Vector3) -> void:
	if (is_instance_valid(_target) and _target.is_alive()) or _on_a_mission():
		return
	_last_seen = spot
	_last_seen_time = _now()


func _clear_line(eye: Vector3, other: Node3D) -> bool:
	if Smoke.blocks(get_tree(), eye, other.aim_point()):
		return false
	var query := PhysicsRayQueryParameters3D.create(eye, other.aim_point())
	query.exclude = [get_rid()] + _teammate_rids
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.collider == other


## Teammates' bodies, so shots and sight lines go through them.
func set_teammates(rids: Array[RID]) -> void:
	_teammate_rids = rids


# ----------------------------------------------------------------- motion ----

func _face(point: Vector3) -> void:
	var to := point - global_position
	to.y = 0.0
	if to.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 0.3)


## In a fight: strafe from side to side (snipers hold still), close in from far away.
func _combat_move(delta: float) -> void:
	if _has_scope():
		return
	var close := weapon == "shotgun"
	_strafe_time -= delta
	if _strafe_time <= 0.0:
		_strafe_time = randf_range(0.7, 1.5)
		_strafe = -_strafe if randf() < 0.7 else _strafe
	var to := _target.global_position - global_position
	to.y = 0.0
	var forward := to.normalized()
	var side := forward.cross(Vector3.UP) * _strafe
	var approach := (1.2 if close else 0.6) if to.length() > (7.0 if close else 22.0) else (-0.3 if to.length() < 5.0 else 0.0)
	var direction := (side + forward * approach).normalized()
	velocity.x = direction.x * _speed() * 0.55
	velocity.z = direction.z * _speed() * 0.55


## Heavy weapons slow down.
func _speed() -> float:
	return SPEED * PlayerScript.WEAPONS[weapon].get("pace", 1.0)


## Follows the navigation path to `point`. Returns false once there.
func _walk_to(point: Vector3, delta: float, speed_factor: float, face := true) -> bool:
	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.3
		_agent.target_position = point
	if global_position.distance_to(point) < 1.2 or _agent.is_navigation_finished():
		return false
	var to_next := _agent.get_next_path_position() - global_position
	to_next.y = 0.0
	if to_next.length() < 0.05:
		return false
	var direction := to_next.normalized()
	if _detour_time > 0.0:
		_detour_time -= delta
		direction = (direction + direction.cross(Vector3.UP) * _detour_side * 2.0).normalized()
	if face:
		_face(global_position + direction)
	velocity.x = direction.x * _speed() * speed_factor
	velocity.z = direction.z * _speed() * speed_factor
	return true


func carries_flag() -> bool:
	return enemy_flag != null and enemy_flag.carrier == self


func carries_bomb() -> bool:
	return bomb != null and bomb.state == BombScript.State.CARRIED and bomb.carrier == self


## Carrying their flag home, or an attacker on the way to take it; carrying
## the bomb to its site, or a defender running to the planted bomb: no
## stopping to fight, no chasing after opponents.
func _on_a_mission() -> bool:
	if bomb != null:
		return carries_bomb() or (team != bomb.attackers and bomb.state == BombScript.State.PLANTED)
	if carries_flag():
		return true
	if _under_orders():
		return false
	return role == "attack" and enemy_flag != null and enemy_flag.state != FlagScript.State.CARRIED


## Where the flags send this soldier, or null when they leave it free.
func _flag_objective() -> Variant:
	if own_flag == null or enemy_flag == null:
		return null
	# Carrying their flag: home, and wait there if ours is not back yet.
	if carries_flag():
		return own_flag.home
	var here := global_position
	# Our flag is gone: run to it, to kill its carrier or to send it home
	# (attackers only when it is close by).
	if not own_flag.is_home():
		var lost: Vector3 = own_flag.spot
		if role != "attack" or here.distance_to(lost) < 25.0:
			return lost
	if role == "attack":
		var wanted: Vector3 = enemy_flag.spot
		# A teammate has it: stay close to cover the way back.
		if enemy_flag.state == FlagScript.State.CARRIED and here.distance_to(wanted) < 5.0:
			return here
		return wanted
	return null


## The flags come first. Otherwise escorts stay near the soldier they follow,
## defenders patrol around their flag, and the others first push to the
## middle, then sweep random spots on the opponents' side.
func _update_goal(delta: float) -> void:
	_goal_time -= delta
	if _under_orders() and _ordered_goal():
		return
	if bomb != null and _bomb_goal():
		return
	var objective: Variant = _flag_objective()
	if objective != null:
		_goal = objective
		_goal_time = 0.0  # a fresh goal as soon as the flags leave us free
		return
	if escort and is_instance_valid(escort) and escort.is_alive():
		_stay_by(escort)
		return
	if role == "defend" and own_flag != null:
		if _goal_time <= 0.0:
			_goal_time = randf_range(3.0, 7.0)
			_goal = level.random_floor_point(own_flag.home, 0.0, 8.0) \
				+ Vector3(randf_range(-1.0, 1.0), 0, randf_range(-1.0, 1.0))
		return
	if _goal_time > 0.0 and global_position.distance_to(_goal) > 1.5:
		return
	_goal_time = randf_range(12.0, 20.0)
	var enemy_side := 1.0 if team == 1 else -1.0  # +z is the south (blue) side
	# Anywhere from a little on our side of the middle to the opponents' end.
	var own_margin: float = level.world_size().y * 0.1
	var candidates: Array = level.floor_points.filter(func(p: Vector3) -> bool:
		return p.z * enemy_side > -own_margin)
	_goal = candidates.pick_random() if not candidates.is_empty() else Vector3.ZERO
	_goal += Vector3(randf_range(-1.0, 1.0), 0, randf_range(-1.0, 1.0))


func _stay_by(someone: Node3D) -> void:
	if _goal_time > 0.0:
		return
	_goal_time = 1.0
	if global_position.distance_to(someone.global_position) > 5.0:
		var offset := Vector3(randf_range(-2.5, 2.5), 0, randf_range(1.5, 3.0))
		_goal = someone.global_position + someone.global_basis * offset
	else:
		_goal = global_position


# ----------------------------------------------------------------- orders ----

## An order from a player of the team: "follow" (stay by `by`), "hold" (guard
## the place `spot`), "go" (everyone on the objective of the mode), or "" (back
## to its own role, which the game has just given again).
func obey(what: String, by: Node3D, spot: Vector3) -> void:
	order = what
	leader = by
	order_spot = spot
	_goal_time = 0.0
	_watch = Vector3.INF
	_hide = Vector3.INF
	_via = Vector3.INF
	_plan_ready = false
	match what:
		"hold":
			_station = level.random_floor_point(spot, 0.0, 4.0) + Vector3(randf_range(-1.0, 1.0), 0, randf_range(-1.0, 1.0))
			if _station.distance_to(spot) > 6.0:
				_station = spot
		"go":
			escort = null
			role = "attack"
			if bomb != null:
				job = "pack" if team == bomb.attackers else "anchor"


## Told where to be, by someone who is still there to be followed.
func _under_orders() -> bool:
	return order == "hold" or (order == "follow" and is_instance_valid(leader) and leader.is_alive())


## The last opponent seen went too far from where the orders keep this soldier.
func _on_leash() -> bool:
	if not _under_orders():
		return false
	var place := order_spot if order == "hold" else leader.global_position
	return place.distance_to(_last_seen) > LEASH


## Where the orders send this soldier. Returns false when something comes
## first: bringing their flag home, or picking up the bomb close by.
func _ordered_goal() -> bool:
	if carries_flag():
		return false
	if bomb != null and team == bomb.attackers and bomb.state == BombScript.State.DROPPED \
			and _flat_distance(bomb.spot) < BOMB_CLOSE:
		return false
	_watch = Vector3.INF
	if order == "hold":
		var news: Variant = _news()
		# Eyes on the last opponent seen, or outwards, each on its side.
		_watch = news if news != null else _station + (_station - order_spot) * 5.0
		return _head_to(_station)
	if carries_bomb():
		# Led into a site: plants there.
		var site: int = bomb.site_at(leader.global_position)
		if site >= 0:
			bomb.target_site = site
			return _head_to(bomb.sites[site])
	_stay_by(leader)
	return true


## Bomb mode. The carrier takes the bomb to the site chosen for the round;
## anyone picks it up when it lies on the floor; once it is planted the
## attackers lie in wait around it and the defenders all run to it.
## Otherwise each soldier does its job (see `job`). Returns false to leave
## the soldier to its escort.
func _bomb_goal() -> bool:
	if not _plan_ready:
		_make_plan()
	var planted: bool = bomb.state == BombScript.State.PLANTED
	var news: Variant = _news()
	if team == bomb.attackers:
		if carries_bomb():
			_watch = Vector3.INF
			return _head_to(bomb.sites[bomb.target_site])
		if bomb.state == BombScript.State.DROPPED:
			_watch = Vector3.INF
			return _head_to(bomb.spot)
		if planted:
			if news != null and _flat_distance(news) < 25.0:
				return _answer(news)
			if not _hide.is_finite() or _hide.distance_to(bomb.spot) > 14.0:
				_watch = _approach(_centroid(level.north_spawns), bomb.spot, 14.0) + Vector3(0, 1.2, 0)
				_hide = _cover_spot(bomb.spot, 10.0, _watch)
			return _lie_in_wait()
		if _escorting():
			return false
		if news != null and _flat_distance(news) < 30.0:
			return _answer(news)
		# Late in the round, everyone goes for the site.
		if _round_clock > 70.0:
			return _move_with_carrier()
		match job:
			"flank":
				if _via.is_finite() and _flat_distance(_via) > 3.0 and _round_clock < 40.0:
					_watch = Vector3.INF
					return _head_to(_via)
				return _move_with_carrier()
			"hunt":
				return _hunt()
		return _move_with_carrier()
	if planted:
		_watch = Vector3.INF
		return _head_to(bomb.spot)
	if _escorting():
		return false
	match job:
		"anchor":
			if news != null and news.distance_to(post) < 25.0:
				return _answer(news)
			return _lie_in_wait()
		"ambush":
			if news != null and _flat_distance(news) < 30.0:
				return _answer(news)
			# Nobody came: back to the site.
			if _round_clock > 55.0:
				job = "anchor"
				_plan_ready = false
			return _lie_in_wait()
	if news != null:
		return _answer(news)
	return _hunt()


## Works out, once per round, where this soldier lies in wait (and what it
## watches from there) or the detour of its flank, from the navigation paths
## between the two start areas and the sites.
func _make_plan() -> void:
	_plan_ready = true
	var attackers_from := _centroid(level.south_spawns)
	match job:
		"anchor":
			_watch = _approach(attackers_from, post, 14.0) + Vector3(0, 1.2, 0)
			_hide = _cover_spot(post, 9.0, _watch)
		"ambush":
			var path := _path(attackers_from, post)
			var length := _path_length(path)
			var back := length * randf_range(0.4, 0.55)
			var choke := _along_from_end(path, back)
			_watch = _along_from_end(path, back + 12.0) + Vector3(0, 1.2, 0)
			_hide = _cover_spot(choke, 7.0, _watch)
		"flank":
			var path := _path(global_position, bomb.sites[1 - bomb.target_site])
			_via = _along_from_end(path, _path_length(path) * 0.4)


## Goes to its hiding place and waits there, watching.
func _lie_in_wait() -> bool:
	if not _hide.is_finite():
		return _patrol(post, 7.0)
	_goal = _hide
	_goal_time = 0.0
	return true


## Runs to where a teammate saw an opponent (keeps an eye on that place).
func _answer(news: Vector3) -> bool:
	_watch = Vector3.INF
	return _head_to(news)


## Moves along with the bomb carrier, a few metres ahead of it on its way to
## the site (to the nearest site when you carry it).
func _move_with_carrier() -> bool:
	var site: Vector3 = bomb.sites[bomb.target_site]
	var carrier: Node3D = bomb.carrier if bomb.state == BombScript.State.CARRIED else null
	if carrier == null or not is_instance_valid(carrier):
		return _patrol(site, 8.0)
	if carrier.human:  # a player: wherever they are heading
		site = bomb.sites[0] if carrier.global_position.distance_to(bomb.sites[0]) < carrier.global_position.distance_to(bomb.sites[1]) else bomb.sites[1]
	if _goal_time > 0.0 and _flat_distance(_goal) > 1.5:
		return true
	_goal_time = 1.2
	_watch = Vector3.INF
	var path := _path(carrier.global_position, site)
	_goal = _along_from_start(path, randf_range(5.0, 11.0)) + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
	return true


## Looks for the opponents: from one spot to another on their side of the
## map (closer to where they started than to where we did).
func _hunt() -> bool:
	_watch = Vector3.INF
	if _goal_time > 0.0 and _flat_distance(_goal) > 2.0:
		return true
	_goal_time = randf_range(8.0, 14.0)
	var defending: bool = team != bomb.attackers
	var theirs := _centroid(level.south_spawns if defending else level.north_spawns)
	var ours := _centroid(level.north_spawns if defending else level.south_spawns)
	var candidates: Array = level.floor_points.filter(func(p: Vector3) -> bool:
		return p.distance_to(theirs) < p.distance_to(ours) + 15.0 and p.distance_to(global_position) > 12.0)
	_goal = candidates.pick_random() if not candidates.is_empty() else theirs
	return true


## Where a teammate saw an opponent lately, or null.
func _news() -> Variant:
	if _now() - intel_time[team] > INTEL_AGE:
		return null
	return intel_spot[team]


func _flat_distance(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


static func _centroid(points: Array[Vector3]) -> Vector3:
	var sum := Vector3.ZERO
	for p in points:
		sum += p
	return sum / maxf(points.size(), 1)


func _path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)


static func _path_length(path: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


## The point `distance` metres back from the end of a path.
static func _along_from_end(path: PackedVector3Array, distance: float) -> Vector3:
	if path.is_empty():
		return Vector3.ZERO
	var left := distance
	for i in range(path.size() - 1, 0, -1):
		var step := path[i].distance_to(path[i - 1])
		if step >= left:
			return path[i].lerp(path[i - 1], left / step)
		left -= step
	return path[0]


## The point `distance` metres from the start of a path.
static func _along_from_start(path: PackedVector3Array, distance: float) -> Vector3:
	var reversed := path.duplicate()
	reversed.reverse()
	return _along_from_end(reversed, distance)


## The way into `target` from `from`: the point of the path that is
## `distance` metres before the target.
func _approach(from: Vector3, target: Vector3, distance: float) -> Vector3:
	return _along_from_end(_path(from, target), distance)


## A hiding place within `radius` of `center`: close to walls or blocks
## (cover), with a view of `watch`, not too close to it.
func _cover_spot(center: Vector3, radius: float, watch: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var candidates: Array = level.floor_points.filter(func(p: Vector3) -> bool:
		return Vector2(p.x - center.x, p.z - center.z).length() <= radius)
	candidates.shuffle()
	var best := center
	var best_score := -INF
	for p: Vector3 in candidates.slice(0, 24):
		var spot: Vector3 = p + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8))
		var waist := spot + Vector3(0, 1.0, 0)
		var cover := 0
		for k in 8:
			var dir := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0)
			var query := PhysicsRayQueryParameters3D.create(waist, waist + dir * 1.8)
			query.exclude = [get_rid()]
			if not space.intersect_ray(query).is_empty():
				cover += 1
		var eye := spot + Vector3(0, EYE_HEIGHT, 0)
		var view := PhysicsRayQueryParameters3D.create(eye, watch)
		view.exclude = [get_rid()]
		var sees := space.intersect_ray(view).is_empty()
		var score := minf(cover, 4) + (3.0 if sees else 0.0) + randf()
		if Vector2(spot.x - watch.x, spot.z - watch.z).length() < 6.0:
			score -= 3.0
		if score > best_score:
			best = spot
			best_score = score
	return best


func _escorting() -> bool:
	return escort != null and is_instance_valid(escort) and escort.is_alive()


func _head_to(point: Vector3) -> bool:
	_goal = point
	_goal_time = 0.0
	return true


## Walks from one random spot to another around `center`, waiting a few
## seconds at each.
func _patrol(center: Vector3, radius: float) -> bool:
	if _patrol_center.distance_to(center) > 1.0:
		_patrol_center = center
		_goal_time = 0.0
	if _goal_time <= 0.0:
		_goal_time = randf_range(3.0, 7.0)
		_goal = level.random_floor_point(center, 0.0, radius) + Vector3(randf_range(-1.0, 1.0), 0, randf_range(-1.0, 1.0))
	return true


## Plants the bomb it carries once well inside its site, or defuses the
## planted bomb it stands by, as long as no opponent is in sight. Returns
## true while busy with it.
func _bomb_work(delta: float) -> bool:
	if is_instance_valid(_target) and _target.is_alive():
		return false
	if carries_bomb():
		var center: Vector3 = bomb.sites[bomb.target_site]
		var off_center := Vector2(global_position.x - center.x, global_position.z - center.z).length()
		if off_center > 2.5 and not _agent.is_navigation_finished():
			return false
	elif team == bomb.attackers or bomb.state != BombScript.State.PLANTED:
		return false
	return bomb.work(self, delta)


func _update_stuck(wants_to_move: bool, delta: float) -> void:
	if not wants_to_move:
		_stuck_clock = 0.0
		_stuck_anchor = global_position
		return
	_stuck_clock += delta
	if _stuck_clock < 0.5:
		return
	var moved := Vector2(global_position.x - _stuck_anchor.x, global_position.z - _stuck_anchor.z).length()
	if moved < SPEED * _stuck_clock * 0.3:
		_detour_side = -_detour_side if _detour_time > 0.0 else [-1.0, 1.0].pick_random()
		_detour_time = 0.8
		_shove_crates()
	_stuck_clock = 0.0
	_stuck_anchor = global_position


## Held up by crates knocked out of their pile: shoulders them out of the way.
func _shove_crates() -> void:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var crate := hit.get_collider() as RigidBody3D
		if crate == null or crate.freeze or absf(hit.get_normal().y) > 0.7:
			continue
		var away := -hit.get_normal()
		away.y = 0.0
		crate.apply_central_impulse(away.normalized() * crate.mass * SHOVE)


func _animate(delta: float) -> void:
	if _model == null:
		return
	_anim_time += delta
	Gait.advance(_model, delta, global_basis.inverse() * get_real_velocity(), 0.0, not is_on_floor())
	var rig: Dictionary = _model.get_meta("rig")
	if _planting():
		_kneel_and_type(rig)
		return
	Models.hold_weapon(rig, _gun, weapon, 1.0 - _throw_left / THROW_TIME if _throw_left > 0.0 else -1.0)


func _planting() -> bool:
	return bomb != null and bomb.worker == self and carries_bomb()


## Planting: kneels and types on the bomb on its thigh.
func _kneel_and_type(rig: Dictionary) -> void:
	_gun.visible = false
	Models.kneel_and_type(rig, bomb.keypad_point(), global_basis.x, _anim_time)


## Every think: throws a grenade at an opponent in sight at a good distance
## (now and then), or where one was just seen and went out of sight: a flash,
## to come in after it, or a frag. Smoke hides the way to the
## objective, or cuts off the one just seen.
func _consider_grenade() -> void:
	if _blind_left > 0.0 or carries_bomb() or _planting():
		return
	var kind := "grenade" if purse.grenades > 0 else ""
	var ready := _grenade_wait <= 0.0
	var aim := Vector3.INF
	var smoked := _smoke_spot() if purse.get("smoke", 0) > 0 and _target == null else Vector3.INF
	if smoked.is_finite() and _flat_distance(smoked) < GRENADE_RANGE.y and randf() < 0.3:
		aim = smoked  # no wait: it opens the way
		kind = "smoke"
	elif is_instance_valid(_target) and _target.is_alive():
		if ready and randf() < 0.035 * skill.grenades:
			aim = _target.global_position
	elif ready and _now() - _last_seen_time < 3.0 and randf() < 0.3 * skill.grenades:
		aim = _last_seen
		if purse.get("flash", 0) > 0 and not _would_dazzle_ally(aim) and (kind == "" or randf() < 0.6):
			kind = "flash"
		if purse.get("smoke", 0) > 0 and (kind == "" or randf() < 0.35):
			kind = "smoke"  # cuts their line of fire
	if kind == "" or not aim.is_finite():
		return
	var distance := _flat_distance(aim)
	if distance < GRENADE_RANGE.x or distance > GRENADE_RANGE.y:
		return
	var from := global_position + Vector3(0, 1.8, 0) - global_basis.z * 0.3
	var velocity_out := _throw_velocity(from, aim + Vector3(0, 0.2, 0))
	if not velocity_out.is_finite():
		_grenade_wait = 2.0
		return
	purse[Economy.THROWN[kind]] -= 1
	_grenade_wait = 5.0 if kind != "grenade" else 8.0
	_throw_left = THROW_TIME
	_face(aim)
	if kind == "flash":
		_avert_left = GrenadeScript.FUSE.flash + 0.1
		_avert_from = aim
	Sfx.play_at("knife_swing", from)
	GrenadeScript.throw(self, from, velocity_out, kind)
	Net.send_shot(slot, PlayerScript.ORDER.find(kind), from, velocity_out)


## Whether a flash going off there would badly dazzle a teammate, the player included.
func _would_dazzle_ally(at: Vector3) -> bool:
	for other: Node3D in get_tree().get_nodes_in_group("combatants"):
		if other != self and other.team == team and other.is_alive() \
				and GrenadeScript.glare(get_tree(), at + Vector3.UP * 0.3, other.head_point(), -other.global_basis.z) > 0.35:
			return true
	return false


## Where smoke would help: over the site about to be planted on, or over the
## flag to take. INF if there is no such place, or if it is smoked already.
func _smoke_spot() -> Vector3:
	var spot := Vector3.INF
	if bomb != null:
		if team == bomb.attackers and bomb.state == BombScript.State.CARRIED:
			spot = bomb.sites[bomb.target_site]
	elif enemy_flag != null and role == "attack" and not carries_flag():
		spot = enemy_flag.home
	if not spot.is_finite():
		return spot
	for other: Node3D in get_tree().get_nodes_in_group("smokes") + get_tree().get_nodes_in_group("grenades"):
		if other.global_position.distance_to(spot) < 8.0 and other.get("kind") in [null, "smoke"]:
			return Vector3.INF
	return spot


## A throw that lands on `to`, over whatever is in the way: tries a low arc
## first, then higher ones. INF when no arc is clear.
func _throw_velocity(from: Vector3, to: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var g := Vector3(0, -gravity, 0)
	var exclude: Array[RID] = _teammate_rids.duplicate()
	exclude.append(get_rid())
	for flight: float in [0.8, 1.2, 1.7, 2.2]:
		var v := (to - from) / flight - g * flight * 0.5
		var clear := true
		var last := from
		for k in range(1, 9):
			var t := flight * k / 8.0
			var at := from + v * t + g * t * t * 0.5
			var query := PhysicsRayQueryParameters3D.create(last, at)
			query.exclude = exclude
			var hit := space.intersect_ray(query)
			# Hitting the opponent or the floor near the aim at the end is fine.
			if hit and (k < 7 or hit.position.distance_to(to) > 2.5) and not hit.collider.has_method("aim_point"):
				clear = false
				break
			last = at
		if clear:
			return v
	return Vector3.INF


# ---------------------------------------------------------------- weapons ----

func _has_scope() -> bool:
	return PlayerScript.WEAPONS[weapon].has("scope")


func _try_fire() -> void:
	if _reaction > 0.0 or _fire_cooldown > 0.0 or _reload_left > 0.0:
		return
	var stats: Dictionary = PlayerScript.WEAPONS[weapon]
	if _ammo <= 0:
		_reload_left = stats.reload
		return
	if weapon == "shotgun" and global_position.distance_to(_target.global_position) > SHOTGUN_RANGE:
		return  # too far: keeps closing in
	_ammo -= 1
	# Rhythm: bursts for the submachine gun and the rifles, paced shots for the others.
	match weapon:
		"smg":
			_burst_left -= 1
			if _burst_left <= 0:
				_burst_left = randi_range(3, 6)
				_fire_cooldown = randf_range(0.35, 0.7)
			else:
				_fire_cooldown = stats.interval
		"ak47", "m4":
			_burst_left -= 1
			if _burst_left <= 0:
				_burst_left = randi_range(2, 4)
				_fire_cooldown = randf_range(0.55, 0.95)
			else:
				_fire_cooldown = stats.interval
		"machinegun":
			_burst_left -= 1
			if _burst_left <= 0:
				_burst_left = randi_range(5, 9)
				_fire_cooldown = randf_range(0.5, 0.9)
			else:
				_fire_cooldown = stats.interval
		"shotgun":
			_fire_cooldown = randf_range(1.0, 1.4)
		"magnum":
			_fire_cooldown = randf_range(0.5, 0.85)
		"sniper":
			_fire_cooldown = randf_range(1.6, 2.4)
		"scout":
			_fire_cooldown = randf_range(1.4, 2.1)
		_:
			_fire_cooldown = randf_range(0.3, 0.55)
	if _fire_cooldown > stats.interval:
		_fire_cooldown = maxf(_fire_cooldown * skill.pause, stats.interval)

	var from := _muzzle.global_position
	var aim: Vector3 = _target.head_point() if randf() < skill.head else _target.aim_point()
	var distance := from.distance_to(aim)
	var error: float = (0.28 + 0.016 * distance) * skill.error
	var target_velocity: Vector3 = _target.get_real_velocity() if _target.has_method("get_real_velocity") else Vector3.ZERO
	if Vector2(target_velocity.x, target_velocity.z).length() > 2.0:
		error *= 1.5
	error *= 1.0 + 2.0 * _dazed
	# Its aim trails behind someone who moves, more so from far away.
	var trail: float = distance * TRAIL * 2.0 * randf() * skill.trail
	if _has_scope():
		error *= 0.35
		trail *= 0.35
	if Vector2(velocity.x, velocity.z).length() > 3.0:
		error *= 1.6  # shooting on the run
	aim += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * error * randf()
	aim -= target_velocity * trail
	# Friendly fire is on: hold fire while a teammate is in the line of fire.
	if _ally_in_line(from, aim):
		_ammo += 1
		_fire_cooldown = 0.25
		return

	var shot: Vector3 = (aim - from).normalized() * stats.speed
	ProjectileScript.shoot(self, weapon, stats, from, shot)
	Sfx.play_at(stats.sound, from)
	Net.send_shot(slot, PlayerScript.ORDER.find(weapon), from, shot)


## True if the first body between the muzzle and the aim point is a teammate
## (the player included).
func _ally_in_line(from: Vector3, aim: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, aim + (aim - from).normalized() * 0.5)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and "team" in hit.collider and hit.collider.team == team \
		and hit.collider != _target


# ----------------------------------------------------------------- damage ----

## Same rule as for the player's targets: a headshot kills, unless a helmet stops it.
func is_headshot(point: Vector3, direction: Vector3) -> bool:
	return hits_head(_model, global_position, point, direction)


## Whether a shot at `point`, flying in `direction`, goes through the head of
## `model`, whose feet are at `feet`.
static func hits_head(model: Node3D, feet: Vector3, point: Vector3, direction: Vector3) -> bool:
	var head := model.find_child("Head", true, false) as Node3D if model else null
	if head == null:
		return point.y - feet.y >= 1.45
	var bounds := AABB()
	var first := true
	for mesh: MeshInstance3D in head.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	if first:
		return false
	bounds = bounds.grow(0.04)
	return bounds.intersects_segment(point - direction * 0.2, point + direction * 1.2) != null \
		or bounds.has_point(point)


## Returns true if this hit killed the soldier.
func take_damage(amount: int, headshot := false, direction := Vector3.ZERO, attacker: Node3D = null, pierce := 0.5) -> bool:
	if health <= 0:
		return false
	var zone := hit_zone
	var share := hit_share
	hit_zone = Economy.Zone.CHEST
	hit_share = 1.0
	health -= Economy.hurt(purse, amount, headshot, pierce, zone, share)
	_material.albedo_color = Color.WHITE
	_flash_time = 0.08
	# Being shot by an opponent: look where it came from.
	if is_instance_valid(attacker) and attacker.team != team and _target == null:
		_last_seen = attacker.global_position
		_last_seen_time = _now()
		_face(attacker.global_position)
		rotation.y = atan2(-(attacker.global_position - global_position).x, -(attacker.global_position - global_position).z)
	if health <= 0:
		Sfx.play_at("headshot" if headshot else "enemy_death", global_position)
		died.emit(self, attacker, headshot)
		_leave_corpse(direction)
		queue_free()
		return true
	if health <= HURT and (carries_bomb() or carries_flag()):
		radio.emit(self, "cover", global_position)
	return false


## Picks up a main weapon from the ground.
func take_weapon(kind: String, in_magazine: int) -> void:
	weapon = kind
	_ammo = in_magazine
	_reload_left = 0.0
	_gun.free()
	_gun = Models.build_held_weapon(kind, color)
	_model.get_meta("rig")["Torso"].add_child(_gun)
	_muzzle = _gun.get_node("Muzzle")


## What is in its magazine (its reserve never runs out).
func magazine_left() -> int:
	return _ammo


func _leave_corpse(direction: Vector3) -> void:
	if _model == null or get_parent() == null:
		return
	_material.albedo_color = color.darkened(0.5)
	var corpse: Node3D = CorpseScript.new()
	corpse.who = "%d/%s" % [team, display_name]
	get_parent().add_child(corpse)
	corpse.global_position = global_position
	_model.reparent(corpse)
	corpse.setup(_model, direction)
	_model = null
