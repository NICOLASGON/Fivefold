extends AnimatableBody3D
## Someone played on another machine: on the host, the other players; on a
## client, everyone but yourself (players and AI soldiers). It follows the
## positions received from the network, a moment late so that it moves
## smoothly between two of them. To the rest of the game it is a combatant
## like the others (same functions as soldier.gd).
## Set slot, team, display_name and color before adding it to the tree.

signal died(victim: Node3D, attacker: Node3D, headshot: bool)

const Models := preload("res://scripts/models.gd")
const Gait := preload("res://scripts/gait.gd")
const CorpseScript := preload("res://scripts/corpse.gd")
const Economy := preload("res://scripts/economy.gd")
const Footsteps := preload("res://scripts/footsteps.gd")
const PlayerScript := preload("res://scripts/player.gd")
const SoldierScript := preload("res://scripts/soldier.gd")

const MAX_HEALTH := 100
## How far behind the received positions it is shown (seconds).
const DELAY := 0.07
## Farther than this between two positions, it jumps instead of sliding.
const JUMP := 4.0

enum { CROUCHED = 1, SPOTTED = 2, USING = 4, PRIMED = 8 }

var slot := -1
## Host: the player's peer id (0 for an AI soldier shown on a client).
var peer := 0
var human := false
## Host: positions sent before this life began are ignored.
var life := 0
var team := 1
var display_name := ""
var color := Color.WHITE
var health := MAX_HEALTH
## The last weapon that hurt them (for the kill feed).
var hit_by := ""
## Where that hit landed (see economy.gd) and the share of it left after going
## through cover: read by the next take_damage(), then back to normal.
var hit_zone := Economy.Zone.CHEST
var hit_share := 1.0
var size := 1.0
var active := false
var spotted_until := 0.0
var bomb: Node3D
var current := "pistol"
var crouched := false
var pitch := 0.0
## Host: this player holds the use key (or fires with the bomb in hand).
var using := false
## Host: shots reported and not yet matched with a hit (damage -> count).
var shots := {}
## Host: magazine and reserve of this player's main weapon, as they last said.
var main_ammo := Vector2i.ZERO
## Host: this player's money and gear (see economy.gd).
var purse := {}

var _model: Node3D
var _material: StandardMaterial3D
var _held: Node3D
var _held_kind := ""
var _capsule: CapsuleShape3D
var _collision: CollisionShape3D
var _crouch := 0.0
var _anim_time := 0.0
var _throw_left := 0.0
## Holds a grenade with its pin out (see player.gd).
var primed := false
var _footsteps := Footsteps.new()
var _flash_left := 0.0
var _velocity := Vector3.ZERO
## Received positions, oldest first: [time, position, yaw, pitch].
var _path: Array[Array] = []


func _ready() -> void:
	add_to_group("combatants")
	add_to_group("soldiers")
	sync_to_physics = false
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.4
	_capsule.height = PlayerScript.HEIGHT
	_collision = CollisionShape3D.new()
	_collision.shape = _capsule
	_collision.position.y = PlayerScript.HEIGHT / 2.0
	add_child(_collision)
	_model = Models.build_enemy("grunt", 1.0, color)
	add_child(_model)
	_material = _model.get_meta("body_material")
	_hold(current)
	if team == SoldierScript.viewer_team:
		add_child(SoldierScript.name_tag(display_name, team))


func is_alive() -> bool:
	return health > 0


func aim_point() -> Vector3:
	return global_position + Vector3(0, lerpf(1.2, 0.8, _crouch), 0)


func head_point() -> Vector3:
	return global_position + Vector3(0, lerpf(1.68, 1.15, _crouch), 0)


func get_real_velocity() -> Vector3:
	return _velocity


# ----------------------------------------------------------------- motion ----

## A position received from the network, at `time` on this machine's clock.
func follow(time: float, at: Vector3, yaw: float, new_pitch: float, flags: int, weapon: int) -> void:
	if not _path.is_empty() and time <= _path.back()[0]:
		return
	_path.append([time, at, yaw, clampf(new_pitch, -PI / 2.0, PI / 2.0)])
	if _path.size() > 40:
		_path.pop_front()
	_set_crouched(flags & CROUCHED != 0)
	using = flags & USING != 0
	primed = flags & PRIMED != 0
	if weapon >= 0 and weapon < PlayerScript.ORDER.size():
		current = PlayerScript.ORDER[weapon]
		_hold(current)


func _physics_process(delta: float) -> void:
	var before := global_position
	_advance()
	var moved := (global_position - before) / delta
	_velocity = _velocity.lerp(moved, 0.4) if before.distance_to(global_position) < JUMP else Vector3.ZERO
	# No floor to feel here: anything but a jump or a fall counts as ground.
	_footsteps.advance(self, _velocity, absf(_velocity.y) < 3.5, delta)
	_animate(delta)


func _advance() -> void:
	if _path.is_empty():
		return
	var time := Net.now() - DELAY
	while _path.size() >= 2 and _path[1][0] <= time:
		_path.pop_front()
	var from: Array = _path[0]
	if from[0] > time:
		return  # not there yet: stays where it is
	var at: Vector3 = from[1]
	var yaw: float = from[2]
	pitch = from[3]
	if _path.size() >= 2:
		var to: Array = _path[1]
		var share: float = (time - from[0]) / (to[0] - from[0])
		if at.distance_to(to[1]) < JUMP:
			at = at.lerp(to[1], share)
		yaw = lerp_angle(yaw, to[2], share)
		pitch = lerpf(pitch, to[3], share)
	global_position = at
	rotation.y = yaw


func _set_crouched(wanted: bool) -> void:
	if wanted == crouched:
		return
	crouched = wanted
	var height := PlayerScript.CROUCH_HEIGHT if crouched else PlayerScript.HEIGHT
	_capsule.height = height
	_collision.position.y = height / 2.0


# ------------------------------------------------------------------- body ----

func _hold(kind: String) -> void:
	if _model == null or kind == _held_kind:
		return
	if _held:
		_held.free()
	_held = Models.build_held_weapon(kind, color)
	_model.get_meta("rig")["Torso"].add_child(_held)
	_held_kind = kind


## Same moves as the player's own body (see player.gd).
func _animate(delta: float) -> void:
	if _model == null:
		return
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_material.albedo_color = color
	_throw_left = maxf(_throw_left - delta, 0.0)
	_anim_time += delta
	_crouch = move_toward(_crouch, 1.0 if crouched else 0.0, delta * 6.0)
	# In the air: going up or down faster than any ramp makes you.
	var airborne := absf(_velocity.y) > 1.2 + 0.8 * Vector2(_velocity.x, _velocity.z).length()
	Gait.advance(_model, delta, global_basis.inverse() * _velocity, _crouch, airborne)
	var rig: Dictionary = _model.get_meta("rig")
	if is_instance_valid(bomb) and bomb.worker == self and bomb.carrier == self:
		_held.visible = false
		Models.kneel_and_type(rig, bomb.keypad_point(), global_basis.x, _anim_time)
		return
	# AI soldiers stand straight, as on the host.
	if human:
		rig["Torso"].rotation.x += clampf(pitch * 0.35, -0.35, 0.3)
		var head: Node3D = rig["Head"]
		head.rotation.x = head.get_meta("rest_x", 0.0) + clampf(pitch * 0.5, -0.6, 0.5)
	var throw := 1.0 - _throw_left / PlayerScript.THROW_TIME if _throw_left > 0.0 else (0.0 if primed else -1.0)
	Models.hold_weapon(rig, _held, _held_kind, throw)


func show_throw() -> void:
	_throw_left = PlayerScript.THROW_TIME


# ----------------------------------------------------------------- damage ----

func is_headshot(point: Vector3, direction: Vector3) -> bool:
	return SoldierScript.hits_head(_model, global_position, point, direction)


## On the host, takes the damage. On a client only your own shots get here:
## the host is told, and decides. Returns true if this hit kills.
func take_damage(amount: int, headshot := false, direction := Vector3.ZERO, attacker: Node3D = null, pierce := 0.5) -> bool:
	if health <= 0:
		return false
	var zone := hit_zone
	var share := hit_share
	hit_zone = Economy.Zone.CHEST
	hit_share = 1.0
	_material.albedo_color = Color.WHITE
	_flash_left = 0.08
	if not Net.is_authority():
		Net.send_hit(slot, amount, headshot, direction, zone, share)
		return (headshot and share >= 1.0) or amount * Economy.ZONE_DAMAGE[zone] * share >= health
	# AI soldiers don't one-shot players, on this machine or another.
	if headshot and is_instance_valid(attacker) and not attacker.human:
		headshot = false
	health = maxi(health - Economy.hurt(purse, amount, headshot, pierce, zone, share), 0)
	if health > 0:
		Net.send_health(peer, health, purse.get("armor", 0))
		return false
	died.emit(self, attacker, headshot)
	fall(direction, headshot)
	return true


## Host: a grenade this player threw hurt an opponent.
func notify_hit(headshot: bool, killed: bool) -> void:
	Net.send_hit_marker(peer, headshot, killed)


## Dead: leaves its body on the ground.
func fall(direction: Vector3, headshot: bool) -> void:
	health = 0
	Sfx.play_at("headshot" if headshot else "enemy_death", global_position)
	if _model and get_parent():
		_material.albedo_color = color.darkened(0.5)
		var corpse: Node3D = CorpseScript.new()
		corpse.who = "%d/%s" % [team, display_name]
		get_parent().add_child(corpse)
		corpse.global_position = global_position
		_model.reparent(corpse)
		corpse.setup(_model, direction)
		_model = null
		_held = null
	queue_free()
