extends CharacterBody3D
## First-person controller: move, look, jump, and fight: knife (no ammo),
## pistols, shotgun, submachine gun, assault rifles, sniper (with a scope), frag grenades (thrown), and
## in bomb mode the bomb, held in both hands while you carry it (holding fire
## in a site plants it: you type the code on its keypad).

const ProjectileScript := preload("res://scripts/projectile.gd")
const CorpseScript := preload("res://scripts/corpse.gd")
const Footsteps := preload("res://scripts/footsteps.gd")
const GrenadeScript := preload("res://scripts/grenade.gd")
const Models := preload("res://scripts/models.gd")
const Gait := preload("res://scripts/gait.gd")
const Economy := preload("res://scripts/economy.gd")

signal health_changed(current: int, maximum: int)
signal died
## current < 0 means the weapon uses no ammo (knife).
signal ammo_changed(current: int, reserve: int, reloading: bool)
signal hit_landed(headshot: bool, killed: bool)
signal weapon_changed(kind: String)
signal scope_changed(scoped: bool)
## Vest, helmet or defuse kit changed.
signal gear_changed(armor: int, helmet: bool, kit: bool)
## The weapons you can take in hand changed (grenades, the bomb).
signal slots_changed(slots: Array[String])
## A shot, a slash or a throw left your hands (for the other players).
signal fired(kind: String, from: Vector3, velocity: Vector3)

## In the order of their keys ("slot"; a main weapon answers to 3 and 4). The
## main weapons, the magnum and the grenades only once bought (see economy.gd), the bomb only while you carry it.
const ORDER: Array[String] = ["knife", "pistol", "magnum", "shotgun", "smg", "ak47", "m4", "sniper", "scout", "machinegun",
	"grenade", "flash", "smoke", "bomb"]
## How they shoot (angles in radians): "spread" standing still, first shot;
## "run" is added at full speed; "bloom" is added by each shot of a burst, up to
## "bloom_max"; "pierce" is the share of the damage a vest lets through; "climb" and "drift" are the recoil (see _recoil);
## "pace" is how fast you move with it in hand (1 if not given), "through" how many metres of crate
## or railing a shot goes through, and "after" the share of the damage left then; "scope": aims through one;
## "bolt": seconds to work the bolt after each shot, the eye off the scope.
const WEAPONS := {
	"knife": {
		"name": "Couteau", "slot": 1, "melee": true, "damage": 55, "pierce": 0.85, "interval": 0.5, "range": 2.3,
		# Held upright: the handle and the blade make one vertical line.
		"rest": Vector3(0.24, -0.27, -0.42), "tilt": Vector3(0.25, 0.6, 0),
	},
	"pistol": {
		"name": "Pistolet", "slot": 2, "damage": 25, "pierce": 0.6, "interval": 0.15, "speed": 380.0, "gravity": 0.3,
		"magazine": 12, "reload": 1.5, "start": 48, "max": 96, "kick": 0.06, "sound": "shot",
		"spread": 0.002, "run": 0.025, "bloom": 0.006, "bloom_max": 0.03, "climb": 0.008,
		"rest": Vector3(0.25, -0.2, -0.45),
	},
	"magnum": {
		"name": "Magnum", "slot": 2, "damage": 50, "pierce": 0.75, "through": 1.1, "after": 0.5, "interval": 0.32, "speed": 450.0, "gravity": 0.2,
		"magazine": 7, "reload": 2.0, "start": 21, "max": 42, "kick": 0.11, "sound": "magnum",
		"spread": 0.003, "run": 0.045, "bloom": 0.016, "bloom_max": 0.05, "climb": 0.028, "rest": Vector3(0.25, -0.2, -0.45),
	},
	# Eight pellets in a cone: deadly close by, weak from far away.
	"shotgun": {
		"name": "Fusil à pompe", "the": "le fusil à pompe", "slot": 3, "damage": 14, "pierce": 0.5, "pellets": 8, "cone": 0.06,
		"pace": 0.92, "interval": 0.95, "speed": 400.0, "gravity": 0.2,
		"magazine": 8, "reload": 3.0, "start": 16, "max": 32, "kick": 0.15, "sound": "shotgun",
		"run": 0.02, "climb": 0.04, "rest": Vector3(0.24, -0.22, -0.44),
	},
	"ak47": {
		"name": "AK-47", "the": "l'AK-47", "slot": 3, "damage": 34, "pierce": 0.78, "pace": 0.88, "through": 1.5, "after": 0.65, "interval": 0.1, "speed": 715.0, "gravity": 0.1,
		"magazine": 30, "reload": 2.5, "start": 60, "max": 120, "kick": 0.045, "sound": "ak47",
		"spread": 0.004, "run": 0.07, "bloom": 0.0045, "bloom_max": 0.045, "climb": 0.011, "drift": 0.032,
		"rest": Vector3(0.24, -0.22, -0.44),
	},
	"m4": {
		"name": "M4", "the": "le M4", "slot": 3, "damage": 26, "pierce": 0.7, "pace": 0.92, "through": 1.3, "after": 0.55, "interval": 0.09, "speed": 880.0, "gravity": 0.1,
		"magazine": 30, "reload": 2.3, "start": 60, "max": 120, "kick": 0.03, "sound": "m4",
		"spread": 0.003, "run": 0.055, "bloom": 0.0032, "bloom_max": 0.032, "climb": 0.0075, "drift": 0.018,
		"rest": Vector3(0.24, -0.22, -0.44),
	},
	"smg": {
		"name": "Mitraillette", "the": "la mitraillette", "slot": 3, "damage": 15, "pierce": 0.6, "through": 0.4, "after": 0.4, "interval": 0.075, "speed": 400.0, "gravity": 0.2,
		"magazine": 30, "reload": 2.0, "start": 90, "max": 180, "kick": 0.025, "sound": "smg",
		"spread": 0.009, "run": 0.018, "bloom": 0.0018, "bloom_max": 0.022, "climb": 0.0045, "drift": 0.012,
		"rest": Vector3(0.22, -0.2, -0.4),
	},
	"sniper": {
		"name": "Sniper", "the": "le sniper", "slot": 3, "scope": true, "damage": 100, "pierce": 1.0, "pace": 0.84, "through": 2.5, "after": 0.8, "interval": 1.2, "bolt": 1.1, "speed": 900.0, "gravity": 0.0,
		"magazine": 5, "reload": 2.4, "start": 10, "max": 30, "kick": 0.14, "sound": "sniper",
		"spread": 0.06, "run": 0.12, "climb": 0.035, "rest": Vector3(0.26, -0.25, -0.5),
	},
	# Light and cheap, but it takes two shots in the body (never 100 damage, even in the belly).
	"scout": {
		"name": "Scout", "the": "le Scout", "slot": 3, "scope": true, "damage": 75, "pierce": 0.85, "through": 1.5, "after": 0.65, "interval": 1.1, "speed": 850.0, "gravity": 0.0,
		"magazine": 10, "reload": 2.0, "start": 20, "max": 60, "kick": 0.09, "sound": "scout",
		"spread": 0.045, "run": 0.08, "climb": 0.02, "rest": Vector3(0.25, -0.235, -0.47),
	},
	# To hold a passage: fire that lasts, slow to carry and to reload, best on one knee.
	"machinegun": {
		"name": "Mitrailleuse", "the": "la mitrailleuse", "slot": 3, "damage": 32, "pierce": 0.8, "pace": 0.76, "through": 1.8, "after": 0.65, "interval": 0.085, "speed": 800.0, "gravity": 0.1,
		"magazine": 100, "reload": 4.7, "start": 100, "max": 200, "kick": 0.035, "sound": "machinegun",
		"spread": 0.007, "run": 0.1, "bloom": 0.0035, "bloom_max": 0.045, "climb": 0.0085, "drift": 0.03,
		"rest": Vector3(0.25, -0.24, -0.44),
	},
	"grenade": {
		"name": "Grenade", "slot": 5, "throw": true, "interval": 0.8, "magazine": 2, "start": 0,
		"rest": Vector3(0.2, -0.2, -0.36),
	},
	"flash": {
		"name": "Flash", "slot": 5, "throw": true, "interval": 0.8, "magazine": 2, "start": 0,
		"rest": Vector3(0.2, -0.2, -0.36),
	},
	"smoke": {
		"name": "Fumigène", "slot": 5, "throw": true, "interval": 0.8, "magazine": 1, "start": 0,
		"rest": Vector3(0.2, -0.2, -0.36),
	},
	"bomb": {
		"name": "Bombe", "slot": 6, "bomb": true, "rest": Vector3(0.02, -0.25, -0.42), "tilt": Vector3(0.85, 0.0, 0.0),
	},
}
const THROW_SPEED := 18.0
const THROW_TIME := 0.35
## Pulling the pin of a grenade and drawing the arm back.
const PIN_TIME := 0.3
const DAZE_TIME := 6.0
## How far the aim wanders at worst (radians).
const DAZE_SWAY := 0.055
## The shot is seen through the scope for that long before the bolt is worked.
const BOLT_DELAY := 0.15
const SWITCH_TIME := 0.3
const SWING_TIME := 0.32
const SCOPE_FOV := 18.0
## Standing and kneeling: eye height, body height, and speed while kneeling.
const EYE_HEIGHT := 1.6
const CROUCH_EYE_HEIGHT := 1.05
const HEIGHT := 1.8
const CROUCH_HEIGHT := 1.25
const CROUCH_SPEED := 0.45
const CROUCH_SPREAD := 0.6
## Walking (key held, or stick half way): slower, steadier and silent.
const WALK_SPEED := 0.5
const JUMP_UNSTEADY := 1.5
## Shots after which the recoil stops climbing, and starts drifting sideways.
const CLIMB_SHOTS := 8.0
const DRIFT_AFTER := 5.0

@export var speed := 6.0
@export var jump_velocity := 5.0
@export var mouse_sensitivity := 0.0025
@export var gamepad_look_speed := 3.0
@export var max_health := 100

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var camera: Camera3D
var health: int
var team := 0
## Place in the match (see main.gd), and not an AI soldier.
var slot := 0
var human := true
var display_name := "Toi"
var color := Color(0.2, 0.45, 1.0)
## Down on one knee (crouch key held): lower, slower, steadier aim.
var crouched := false
## Who landed the killing blow (for the death message), or null.
var killed_by: Node3D
var killed_by_headshot := false
## The last weapon that hurt you (for the kill feed).
var hit_by := ""
## Where that hit landed (see economy.gd) and the share of it left after going
## through cover: read by the next take_damage(), then back to normal.
var hit_zone := Economy.Zone.CHEST
var hit_share := 1.0
## During the freeze time at the start of a round: can look around, not move or shoot.
var frozen := false
## Planting or defusing the bomb: same as frozen, for as long as it lasts.
var busy := false
## Network game: the pause menu is open while the game goes on. No moving or
## shooting, but you can still be hit.
var in_menu := false
## Bomb mode: you have the bomb (set by the game).
var carrying_bomb := false
## The pistol you have: "pistol", or the "magnum" once bought.
var sidearm := "pistol"
## Your vest (0 to 100), your helmet and your defuse kit.
var armor := 0
var helmet := false
var kit := false
## Host: your money and gear (see economy.gd).
var purse := {}
## The main weapon you bought or picked up, or "".
var main_weapon := ""
## Teammates' bodies (used for spotting and the spectator camera; shots hit them).
var teammate_rids: Array[RID] = []
var spotted_until := 0.0
var current := "pistol"
## Magazine and reserve of the weapon in hand (0 for the knife).
var ammo: int:
	get: return _ammo.get(current, 0)
	set(value): _ammo[current] = value
var reserve: int:
	get: return _reserve.get(current, 0)
	set(value): _reserve[current] = value
## Grenade in hand with its pin out: thrown when you let go of the trigger. Its
## fuse only starts then, so it can be held as long as you like.
var primed := false
var scoped := false
## Scope toggled on/off by the aim button (right click), sniper only.
var _scope_on := false

var _spawn_position: Vector3
var _fire_cooldown := 0.0
var _reload_left := 0.0
var _bolt_left := 0.0
var _switch_left := 0.0
var _swing_left := 0.0
var _kick := 0.0
## Shots of the burst going on; falls back to 0 once you let go.
var _heat := 0.0
## Stunned by a grenade: 1 at worst, back to 0 in DAZE_TIME seconds (the view:
## hud.gd, the ears: sfx.gd), and what it has added to the aim so far (pitch, yaw).
var dazed := 0.0
var _daze_time := 0.0
var _daze_sway := Vector2.ZERO
var _since_shot := 10.0
## How much your own movement spoils the aim: 0 still, 1 running, more in the air.
var _unsteady := 0.0
## What the recoil has added to the aim so far (pitch, yaw); taken back after the burst.
var _punch := Vector2.ZERO
var _footsteps := Footsteps.new()
var _ammo := {}
var _reserve := {}
var _views := {}  # kind -> view model
var _gun: Node3D
var _muzzle: Marker3D
## The weapon to go back to after the last grenade or the bomb.
var _previous := "pistol"
var _throw_left := 0.0
## How far the arm is drawn back with the pin out, 0 to 1.
var _wind := 0.0
var _out_of_grenades := false
## Typing on the bomb's keypad: the key under the finger and the time left on it.
var _finger: Node3D
var _keys: Array = []
## Your body, as everyone else sees it (your camera only sees its shadow),
## and the weapon it holds.
var _model: Node3D
var _held: Node3D
var _held_kind := ""
var _anim_time := 0.0
var _crouch := 0.0  # 0 standing, 1 kneeling
var _capsule: CapsuleShape3D
var _collision: CollisionShape3D
## Whether the body was last set up for your own eyes (shadow only).
var _own_view := -1
var _key := Vector3.ZERO
var _tap_left := 0.0
var _tap_time := 0.2


func _ready() -> void:
	add_to_group("combatants")
	_spawn_position = global_position
	health = max_health

	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.4
	_capsule.height = HEIGHT
	_collision = CollisionShape3D.new()
	_collision.shape = _capsule
	_collision.position.y = HEIGHT / 2.0
	add_child(_collision)

	camera = Camera3D.new()
	camera.position.y = EYE_HEIGHT
	camera.fov = Settings.fov
	camera.cull_mask &= ~Models.BODY_LAYER
	add_child(camera)
	camera.make_current()
	_build_body()

	# One view model per weapon (hand included), only the one in hand is shown.
	for kind: String in ORDER:
		var view := Models.build_weapon(kind, color)
		view.position = WEAPONS[kind].rest
		view.visible = false
		Models.set_layers(view, Models.VIEW_LAYER)
		camera.add_child(view)
		_views[kind] = view
		if WEAPONS[kind].has("magazine"):
			_ammo[kind] = 0
			_reserve[kind] = 0
	_strip_gear()
	_show_weapon(current)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The game stops, or the window is left: the trigger is no longer followed, so
## the pin goes back in rather than the grenade leaving by itself.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		primed = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Slower look while zoomed in, so aiming stays precise.
		_look(event.relative * mouse_sensitivity * Settings.mouse_sensitivity * camera.fov / Settings.fov)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		for key in range(1, 7):
			if event.is_action_pressed("weapon_%d" % key):
				_equip_slot(3 if key == 4 else key)
		if event.is_action_pressed("aim") and WEAPONS[current].has("scope"):
			_scope_on = not _scope_on and not is_reloading()
		if event.is_action_pressed("weapon_next"):
			_cycle(1)
		elif event.is_action_pressed("weapon_prev"):
			_cycle(-1)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	_update_crouch(delta)
	if Input.is_action_just_pressed("jump") and is_on_floor() and not frozen and not busy and not crouched and not in_menu:
		velocity.y = jump_velocity

	var input := Vector2.ZERO if frozen or busy or in_menu else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	var walking := Input.is_action_pressed("walk") or input.length() < 0.6
	var pace := CROUCH_SPEED if crouched else (WALK_SPEED if walking else 1.0)
	var move_speed: float = speed * WEAPONS[current].get("pace", 1.0) * minf(pace, 0.6 if scoped else 1.0)
	if direction:
		velocity.x = direction.x * move_speed
		velocity.z = direction.z * move_speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
	move_and_slide()
	_footsteps.advance(self, get_real_velocity(), is_on_floor(), delta, true)
	_update_aim(delta)
	_update_daze(delta)

	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if stick and not in_menu:
		_look(stick * gamepad_look_speed * Settings.stick_sensitivity * delta * camera.fov / Settings.fov)

	if Input.is_action_just_pressed("reload") and not in_menu:
		start_reload()
	var can_fire := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not frozen and not busy
	if primed:
		_hold_grenade(can_fire, delta)
	elif can_fire and Input.is_action_pressed("fire"):
		_try_fire()
	_update_scope(delta)
	_update_weapon(delta)
	_animate_body(delta)

	if global_position.y < -20.0:
		global_position = _spawn_position
		velocity = Vector3.ZERO


func _look(amount: Vector2) -> void:
	rotate_y(-amount.x)
	camera.rotate_x(amount.y if Settings.invert_y else -amount.y)
	camera.rotation.x = clampf(camera.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))


func is_alive() -> bool:
	return health > 0


func aim_point() -> Vector3:
	return global_position + Vector3(0, lerpf(1.2, 0.8, _crouch), 0)


func head_point() -> Vector3:
	return global_position + Vector3(0, camera.position.y, 0)


# --------------------------------------------------------------- kneeling --

## Kneels while the crouch key is held (and always while planting the bomb);
## stands back up only where there is room above the head.
func _update_crouch(delta: float) -> void:
	var wants := (Input.is_action_pressed("crouch") and not frozen and not in_menu) or busy
	if wants != crouched and (wants or _room_to_stand()):
		crouched = wants
		var height := CROUCH_HEIGHT if crouched else HEIGHT
		_capsule.height = height
		_collision.position.y = height / 2.0
	_crouch = move_toward(_crouch, 1.0 if crouched else 0.0, delta * 6.0)
	camera.position.y = lerpf(EYE_HEIGHT, CROUCH_EYE_HEIGHT, smoothstep(0.0, 1.0, _crouch))


func _room_to_stand() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var standing := CapsuleShape3D.new()
	standing.radius = 0.38
	standing.height = HEIGHT
	query.shape = standing
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0, HEIGHT / 2.0 + 0.02, 0))
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _stand_up() -> void:
	crouched = false
	_crouch = 0.0
	_capsule.height = HEIGHT
	_collision.position.y = HEIGHT / 2.0
	camera.position.y = EYE_HEIGHT


# ------------------------------------------------------------------- body --

## The same robot as the soldiers, in your team's colour.
func _build_body() -> void:
	_model = Models.build_enemy("grunt", 1.0, color)
	add_child(_model)
	_held = null
	_held_kind = ""
	_hold(current)


## The body takes this weapon in hand.
func _hold(kind: String) -> void:
	if _model == null or kind == _held_kind:
		return
	if _held:
		_held.free()
	_held = Models.build_held_weapon(kind, color)
	_model.get_meta("rig")["Torso"].add_child(_held)
	_held_kind = kind
	_own_view = -1


## Walks like the soldiers, leans with your aim, kneels when you do, and
## types on the bomb while you plant it.
func _animate_body(delta: float) -> void:
	if _model == null:
		return
	_anim_time += delta
	_show_body_to(camera.current)
	Gait.advance(_model, delta, global_basis.inverse() * get_real_velocity(), _crouch, not is_on_floor())
	var rig: Dictionary = _model.get_meta("rig")
	var bomb := _bomb_being_planted()
	if bomb:
		_held.visible = false
		Models.kneel_and_type(rig, bomb.keypad_point(), global_basis.x, _anim_time)
		return
	# The upper body follows where you look, up or down.
	# (The walk cycle resets the torso every frame but not the head's tilt:
	# the head is set outright, never added to, or it would keep turning.)
	var pitch := camera.rotation.x
	rig["Torso"].rotation.x += clampf(pitch * 0.35, -0.35, 0.3)
	var head: Node3D = rig["Head"]
	head.rotation.x = head.get_meta("rest_x", 0.0) + clampf(pitch * 0.5, -0.6, 0.5)
	var throw := 1.0 - _throw_left / THROW_TIME if _throw_left > 0.0 else (0.0 if primed else -1.0)
	Models.hold_weapon(rig, _held, _held_kind, throw)


## Through your own eyes the body only casts its shadow (parts that cast none
## are hidden from your camera); any other camera sees it whole.
func _show_body_to(own: bool) -> void:
	if int(own) == _own_view:
		return
	_own_view = int(own)
	for part: GeometryInstance3D in _model.find_children("*", "GeometryInstance3D", true, false):
		if not part.has_meta("cast"):
			part.set_meta("cast", part.cast_shadow)
		var cast: int = part.get_meta("cast")
		if own and cast != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			part.layers = 1
		else:
			part.cast_shadow = cast
			part.layers = Models.BODY_LAYER if own else 1


func _bomb_being_planted() -> Node3D:
	if not busy or not carrying_bomb:
		return null
	for bomb: Node3D in get_tree().get_nodes_in_group("bombs"):
		if bomb.worker == self:
			return bomb
	return null


## Killed: the body falls where you stood (now visible to your camera too),
## the way the shot came.
func _leave_corpse(attacker: Node3D) -> void:
	if _model == null or get_parent() == null:
		return
	var direction := Vector3.ZERO
	if is_instance_valid(attacker):
		direction = global_position - attacker.global_position
	_model.get_meta("body_material").albedo_color = color.darkened(0.5)
	_show_body_to(false)
	var corpse: Node3D = CorpseScript.new()
	corpse.who = "%d/%s" % [team, display_name]
	get_parent().add_child(corpse)
	corpse.global_position = global_position
	_model.reparent(corpse)
	corpse.setup(_model, direction)
	_model = null
	_held = null
	_held_kind = ""


## Your name, team and place in the match, for the round that starts.
func take_place(new_slot: int, new_team: int, new_name: String, new_color: Color) -> void:
	slot = new_slot
	team = new_team
	display_name = new_name
	if new_color == color:
		return
	color = new_color
	for kind: String in _views:
		Models.paint_weapon(_views[kind], color)
	if _model:
		_model.free()
		_build_body()


## Back in the fight for a new round, at `where`, facing `yaw`: full health, and
## what you had if you survived the last one. `fresh`: only knife and pistol.
func reset_for_round(where: Vector3, yaw: float, fresh: bool) -> void:
	global_position = where
	_spawn_position = where
	rotation.y = yaw
	camera.rotation.x = 0.0
	velocity = Vector3.ZERO
	_settle_aim()
	_clear_daze()
	_stand_up()
	if _model == null:
		_build_body()
	health = max_health
	killed_by = null
	killed_by_headshot = false
	if fresh:
		_strip_gear()
	_reload_left = 0.0
	_bolt_left = 0.0
	_scope_on = false
	_fire_cooldown = 0.0
	_throw_left = 0.0
	primed = false
	_wind = 0.0
	_out_of_grenades = false
	if not has(current) or (fresh and current != "pistol"):
		equip(_fallback())
	slots_changed.emit(slots())
	set_physics_process(true)
	set_process_unhandled_input(true)
	camera.make_current()
	_gun.visible = true
	health_changed.emit(health, max_health)
	_emit_ammo()


# ------------------------------------------------------------------ weapons --

func weapon_name(kind := current) -> String:
	return WEAPONS[kind].name


func is_melee() -> bool:
	return WEAPONS[current].get("melee", false)


## Whether that weapon can be taken in hand now.
func has(kind: String) -> bool:
	match kind:
		"grenade", "flash", "smoke":
			return _ammo.get(kind, 0) > 0
		"knife":
			return true
		"bomb":
			return carrying_bomb
	return kind == main_weapon or kind == sidearm


## The weapons that can be taken in hand now, in slot order.
func slots() -> Array[String]:
	return ORDER.filter(has)


## Bomb mode: you picked up the bomb, or no longer have it.
func set_carrying_bomb(carrying: bool) -> void:
	if carrying == carrying_bomb:
		return
	carrying_bomb = carrying
	if not carrying and current == "bomb":
		equip(_fallback())
	slots_changed.emit(slots())


## The weapon to take when the one in hand is gone.
func _fallback() -> String:
	if has(_previous):
		return _previous
	return main_weapon if main_weapon != "" else sidearm


## Down to the knife and the pistol.
func _strip_gear() -> void:
	main_weapon = ""
	sidearm = "pistol"
	_previous = "pistol"
	for kind: String in _ammo:
		_ammo[kind] = 0
		_reserve[kind] = 0
	set_gear(0, false, false)
	_ammo["pistol"] = WEAPONS["pistol"].magazine
	_reserve["pistol"] = WEAPONS["pistol"].start


## You bought this (an item of economy.gd). A main weapon replaces the one you
## had, and comes loaded.
func receive(item: String) -> void:
	match item:
		"grenade", "flash", "smoke":
			_ammo[item] += 1
			_out_of_grenades = false
		"vest", "helmet":
			set_gear(Economy.MAX_ARMOR, helmet or item == "helmet", kit)
		"kit":
			set_gear(armor, helmet, true)
		"ammo":
			for kind: String in [sidearm, main_weapon]:
				if kind != "":
					_reserve[kind] = WEAPONS[kind].max
		"magnum":
			sidearm = item
			_ammo[item] = WEAPONS[item].magazine
			_reserve[item] = WEAPONS[item].start
			if current != "bomb" and not primed:
				equip(item)
		_:
			take_weapon(item, WEAPONS[item].magazine, WEAPONS[item].start)
			return
	slots_changed.emit(slots())
	_emit_ammo()


## A main weapon, bought or picked up, in place of the one you had. It goes
## straight to your hands, unless they are on the bomb or a grenade without its pin.
func take_weapon(kind: String, in_magazine: int, in_reserve: int) -> void:
	if current == main_weapon:
		_reload_left = 0.0
	main_weapon = kind
	_ammo[kind] = in_magazine
	_reserve[kind] = in_reserve
	if current != "bomb" and not primed:
		equip(kind)
	slots_changed.emit(slots())
	_emit_ammo()


## You threw your main weapon away.
func lose_main_weapon() -> void:
	if main_weapon == "":
		return
	var in_hand := current == main_weapon
	_ammo[main_weapon] = 0
	_reserve[main_weapon] = 0
	main_weapon = ""
	if in_hand:
		equip(sidearm)
	slots_changed.emit(slots())


## What is left for your main weapon: magazine and reserve.
func main_ammo() -> Vector2i:
	return Vector2i(_ammo[main_weapon], _reserve[main_weapon]) if main_weapon != "" else Vector2i.ZERO


## Whether your reserves are at their maximum.
func has_full_reserves() -> bool:
	for kind: String in [sidearm, main_weapon]:
		if kind != "" and _reserve[kind] < WEAPONS[kind].max:
			return false
	return true


func grenade_count(kind := "grenade") -> int:
	return _ammo[kind]


func set_gear(new_armor: int, new_helmet: bool, new_kit: bool) -> void:
	armor = new_armor
	helmet = new_helmet
	kit = new_kit
	gear_changed.emit(armor, helmet, kit)


## Your weapon of that key; pressed again, the next one (the grenades share a key).
## Not with a grenade's pin out: it has to be thrown first.
func _equip_slot(wanted: int) -> void:
	if primed:
		return
	var kinds := slots().filter(func(kind: String) -> bool: return WEAPONS[kind].slot == wanted)
	if not kinds.is_empty():
		equip(kinds[(kinds.find(current) + 1) % kinds.size()])


## Next (or previous) weapon that can be taken in hand.
func _cycle(step: int) -> void:
	if primed:
		return
	var at := ORDER.find(current)
	for i in ORDER.size():
		at = (at + step + ORDER.size()) % ORDER.size()
		if has(ORDER[at]):
			equip(ORDER[at])
			return


func equip(kind: String) -> void:
	if kind == current or not has(kind) or health <= 0:
		return
	_reload_left = 0.0  # an interrupted reload keeps the ammo where it was
	_bolt_left = 0.0
	_scope_on = false
	_swing_left = 0.0
	_throw_left = 0.0
	primed = false
	_wind = 0.0
	if not WEAPONS[current].has("throw") and current != "bomb":
		_previous = current
	current = kind
	if _out_of_grenades:
		_out_of_grenades = false
		slots_changed.emit(slots())
	_show_weapon(kind)
	_hold(kind)
	_heat = 0.0
	_switch_left = SWITCH_TIME
	Sfx.play("switch")
	weapon_changed.emit(kind)
	_emit_ammo()


func _show_weapon(kind: String) -> void:
	for view_kind: String in _views:
		_views[view_kind].visible = view_kind == kind
	_gun = _views[kind]
	_muzzle = _gun.get_node("Muzzle")
	_finger = _gun.get_node_or_null("Finger")
	_keys = _gun.get_meta("keys", [])


func _emit_ammo() -> void:
	if is_melee() or current == "bomb":
		ammo_changed.emit(-1, -1, false)
	else:
		ammo_changed.emit(ammo, reserve, is_reloading())


func is_reloading() -> bool:
	return _reload_left > 0.0


func start_reload() -> void:
	if not WEAPONS[current].has("reload") or is_reloading() or ammo == WEAPONS[current].magazine or reserve == 0:
		return
	_reload_left = WEAPONS[current].reload
	_bolt_left = 0.0
	_scope_on = false  # reloading takes the eye off the scope
	ammo_changed.emit(ammo, reserve, true)
	Sfx.play("reload_out")


## A rifle with a scope zooms in on a first press of the aim button (right click) and
## back out on the next one. The bolt of the big sniper takes the eye off it after each
## shot; it comes back by itself, unless the button is pressed meanwhile.
func _update_scope(delta: float) -> void:
	var want: bool = WEAPONS[current].has("scope") and _scope_on \
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
		and not is_reloading() and not _working_bolt() and _switch_left <= 0.0 and health > 0
	if want != scoped:
		scoped = want
		scope_changed.emit(scoped)
	var target_fov := SCOPE_FOV if scoped else Settings.fov
	camera.fov = lerpf(camera.fov, target_fov, minf(delta * 18.0, 1.0))
	if absf(camera.fov - target_fov) < 0.2:
		camera.fov = target_fov
	# The rifle is out of view while looking through the scope.
	_gun.visible = camera.fov > 45.0


func _working_bolt() -> bool:
	return _bolt_left > 0.0 and _bolt_left < WEAPONS[current].get("bolt", 0.0) - BOLT_DELAY


func _update_weapon(delta: float) -> void:
	_fire_cooldown = maxf(_fire_cooldown - delta, 0.0)
	_switch_left = maxf(_switch_left - delta, 0.0)
	_swing_left = maxf(_swing_left - delta, 0.0)
	if is_reloading():
		_reload_left -= delta
		if _reload_left <= 0.0:
			_reload_left = 0.0
			var taken := mini(WEAPONS[current].magazine - ammo, reserve)
			ammo += taken
			reserve -= taken
			ammo_changed.emit(ammo, reserve, false)
			Sfx.play("reload_in")

	var offset := Vector3.ZERO
	var tilt := Vector3.ZERO
	# Grenade with its pin out: held up, arm drawn back.
	if not primed:
		_wind = move_toward(_wind, 0.0, delta / 0.12)
	if WEAPONS[current].has("throw"):
		var back := smoothstep(0.0, 1.0, _wind)
		offset += Vector3(0.03, 0.09, 0.07) * back
		tilt.x += 0.35 * back
		var pin: Node3D = _gun.get_node("Gun/Pin")
		pin.visible = _wind < 1.0 if primed else _throw_left <= 0.0
		pin.position = Vector3(-0.16, -0.02, 0.03) * (back if primed else 0.0)
	# Grenade: thrown overarm, the hand swings forward and comes back.
	if _throw_left > 0.0:
		_throw_left = maxf(_throw_left - delta, 0.0)
		var swing := sin((1.0 - _throw_left / THROW_TIME) * PI)
		offset += Vector3(-0.05 * swing, 0.12 * swing, -0.2 * swing)
		tilt.x += 0.9 * swing
		if _throw_left <= 0.0 and _out_of_grenades:
			_out_of_grenades = false
			equip(_fallback())
			slots_changed.emit(slots())
	if current == "bomb":
		_type_on_keypad(delta)
		if busy:
			offset += Vector3(0.0, 0.05, 0.06)
			tilt.x += 0.15
	# Reload: the weapon dips down and comes back up.
	if is_reloading():
		var progress: float = 1.0 - _reload_left / WEAPONS[current].reload
		tilt.x -= sin(progress * PI) * 0.9
	# Bolt: the rifle rolls over and is pulled back, then pushed home.
	if _bolt_left > 0.0:
		var work: float = WEAPONS[current].bolt - BOLT_DELAY
		var before := _bolt_left
		_bolt_left = maxf(_bolt_left - delta, 0.0)
		if before > work * 0.7 and _bolt_left <= work * 0.7:
			Sfx.play("reload_out", 1.15)
		elif before > work * 0.35 and _bolt_left <= work * 0.35:
			Sfx.play("reload_in", 1.15)
		var turn := sin(clampf(1.0 - _bolt_left / work, 0.0, 1.0) * PI)
		offset += Vector3(-0.02, -0.03, 0.09) * turn
		tilt += Vector3(0.1, 0.0, 0.32) * turn
	# Switching: the new weapon rises from below the screen.
	var draw := _switch_left / SWITCH_TIME
	offset.y -= draw * draw * 0.3
	tilt.x -= draw * 0.6
	# Knife slash: a quick cut from right to left with a forward thrust.
	if _swing_left > 0.0:
		var p := 1.0 - _swing_left / SWING_TIME
		var arc := sin(p * PI)
		offset += Vector3(lerpf(0.06, -0.2, p) * arc, 0.04 * arc, -0.16 * arc)
		tilt += Vector3(-0.35 * arc, lerpf(0.5, -0.7, p) * arc, lerpf(-0.6, 0.5, p) * arc)
	# Recoil recovery.
	_kick = lerpf(_kick, 0.0, minf(delta * 12.0, 1.0))
	offset.z += _kick
	tilt.x += _kick * 2.0
	_gun.position = WEAPONS[current].rest + offset
	_gun.rotation = WEAPONS[current].get("tilt", Vector3.ZERO) + tilt


## The right index finger hovers over the bomb's keypad, and while you plant
## it, presses one key after another.
func _type_on_keypad(delta: float) -> void:
	if _finger == null or _keys.is_empty():
		return
	if not busy:
		_finger.position = _finger.position.lerp(Vector3(0.07, 0.11, 0.07), minf(delta * 10.0, 1.0))
		_tap_left = 0.0
		return
	_tap_left -= delta
	if _tap_left <= 0.0:
		_tap_time = randf_range(0.14, 0.26)
		_tap_left = _tap_time
		_key = _keys.pick_random()
	var p := 1.0 - _tap_left / _tap_time
	# Moves over the key, presses it, lifts off.
	var lift := 0.035 * (1.0 - sin(clampf((p - 0.25) / 0.6, 0.0, 1.0) * PI))
	var over: Vector3 = _key + Vector3(0, 0.006 + lift, 0)
	_finger.position = _finger.position.lerp(over, minf(delta * 30.0, 1.0)) if p < 0.3 else over


func _try_fire() -> void:
	if _fire_cooldown > 0.0 or _switch_left > 0.0 or current == "bomb":
		return
	if WEAPONS[current].has("throw"):
		if ammo > 0:
			primed = true
			_wind = 0.0
			Sfx.play("pin")
		return
	if is_melee():
		_knife_attack()
		return
	if is_reloading():
		return
	var weapon: Dictionary = WEAPONS[current]
	if ammo <= 0:
		if reserve > 0:
			start_reload()
		else:
			_fire_cooldown = 0.4
			Sfx.play("empty")
		return
	_fire_cooldown = weapon.interval
	ammo -= 1
	ammo_changed.emit(ammo, reserve, false)
	_kick += weapon.kick
	_bolt_left = weapon.get("bolt", 0.0)
	Sfx.play(weapon.sound)

	var aim_basis := camera.global_basis
	var forward := -aim_basis.z
	var eye := camera.global_position
	var muzzle := _muzzle.global_position
	var target := _crosshair_target(aim_basis)
	# Through the scope (rifle hidden), or when the target is closer than the
	# muzzle (a long barrel can reach into an enemy at point-blank range), the
	# shot leaves from the eye so it still goes exactly where the crosshair is.
	if scoped or (target - eye).dot(forward) < (muzzle - eye).dot(forward) + 0.3:
		muzzle = eye + forward * 0.1
	var direction := (target - muzzle).normalized()
	var turn := randf() * TAU
	var away := sqrt(randf()) * current_spread()
	direction = direction.rotated(aim_basis.x, sin(turn) * away).rotated(aim_basis.y, cos(turn) * away).normalized()
	_heat += 1.0
	_since_shot = 0.0

	ProjectileScript.shoot(self, current, weapon, muzzle, direction * weapon.speed)
	fired.emit(current, muzzle, direction * weapon.speed)

	if ammo == 0:
		start_reload()


## Radius of the cone the next shot goes in: tight standing still, wide
## running or jumping, wider with every shot of a burst, tighter on one knee.
func current_spread() -> float:
	var weapon: Dictionary = WEAPONS[current]
	var spread: float = 0.0 if scoped else weapon.get("spread", 0.0)
	spread += minf(_heat * weapon.get("bloom", 0.0), weapon.get("bloom_max", 0.0))
	spread += _unsteady * weapon.get("run", 0.0)
	return spread * (CROUCH_SPREAD if crouched else 1.0)


## Steadies the aim, lets the burst cool down, and moves the view with the recoil.
func _update_aim(delta: float) -> void:
	var pace := Vector2(velocity.x, velocity.z).length()
	var wanted := clampf((pace - 1.0) / (speed - 1.0), 0.0, 1.0) if is_on_floor() else JUMP_UNSTEADY
	# Lost at once, found again in a moment: stop, then shoot.
	_unsteady = wanted if wanted > _unsteady else move_toward(_unsteady, wanted, delta * 7.0)
	_since_shot += delta
	if _since_shot > WEAPONS[current].get("interval", 0.0) + 0.05:
		_heat = move_toward(_heat, 0.0, delta * maxf(_heat * 8.0, 8.0))
	var step := (_recoil() - _punch) * minf(delta * 20.0, 1.0)
	var before := camera.rotation.x
	camera.rotation.x = clampf(before + step.x, deg_to_rad(-89.0), deg_to_rad(89.0))
	rotate_y(step.y)
	_punch += Vector2(camera.rotation.x - before, step.y)


## Where the burst has pulled the aim (pitch, yaw): straight up at first, then
## from side to side. Always the same way, so it can be learned.
func _recoil() -> Vector2:
	var weapon: Dictionary = WEAPONS[current]
	return Vector2(weapon.get("climb", 0.0) * minf(_heat, CLIMB_SHOTS),
		weapon.get("drift", 0.0) * sin(maxf(_heat - DRIFT_AFTER, 0.0) * 0.45))


## A grenade went off close by (0 to 1).
func daze(strength: float) -> void:
	if strength <= dazed:
		return
	dazed = strength
	Sfx.ring(strength)


func _clear_daze() -> void:
	dazed = 0.0
	_daze_sway = Vector2.ZERO
	Sfx.clear_ears()


## The aim wanders by itself, slowly, and ends up where it was.
func _update_daze(delta: float) -> void:
	if dazed <= 0.0:
		return
	dazed = maxf(dazed - delta / DAZE_TIME, 0.0)
	_daze_time += delta
	Sfx.muffle(smoothstep(0.0, 0.8, dazed))
	var reach := DAZE_SWAY * dazed * camera.fov / Settings.fov
	var wanted := Vector2(sin(_daze_time * 2.3) * 0.6, sin(_daze_time * 1.45)) * reach
	var step := (wanted - _daze_sway) * minf(delta * 6.0, 1.0) if dazed > 0.0 else -_daze_sway
	var before := camera.rotation.x
	camera.rotation.x = clampf(before + step.x, deg_to_rad(-89.0), deg_to_rad(89.0))
	rotate_y(step.y)
	_daze_sway += Vector2(camera.rotation.x - before, step.y)


func _exit_tree() -> void:
	_clear_daze()


func _settle_aim() -> void:
	_heat = 0.0
	_unsteady = 0.0
	_punch = Vector2.ZERO


## Pin out: the grenade stays in hand while the trigger is held, and leaves when
## it is released (after a quick click, once the arm is back). If you can no
## longer throw (menu, shop, bomb, end of the round), the pin goes back in.
func _hold_grenade(can_throw: bool, delta: float) -> void:
	if not can_throw:
		primed = false
		return
	_wind = minf(_wind + delta / PIN_TIME, 1.0)
	if _wind >= 1.0 and not Input.is_action_pressed("fire"):
		primed = false
		_throw_grenade()


## Throws a grenade where you look (a little upwards), taking some of your
## own speed with it. After the last one, back to the previous weapon.
func _throw_grenade() -> void:
	if ammo <= 0:
		return
	_fire_cooldown = WEAPONS[current].interval
	ammo -= 1
	_throw_left = THROW_TIME
	Sfx.play("knife_swing")
	var aim := camera.global_basis
	var from := camera.global_position - aim.z * 0.4 + aim.x * 0.1 - aim.y * 0.08
	var speed_out := -aim.z * THROW_SPEED + Vector3.UP * 2.0 + Vector3(velocity.x, 0, velocity.z) * 0.6
	# In someone else's game, the grenade flies on their machine.
	if Net.is_authority():
		GrenadeScript.throw(self, from, speed_out, current)
	fired.emit(current, from, speed_out)
	ammo_changed.emit(ammo, 0, false)
	_out_of_grenades = ammo == 0


## Knife: hits the enemy under the crosshair, or failing that the nearest one
## in a short cone in front (forgiving, as melee should be).
func _knife_attack() -> void:
	var weapon: Dictionary = WEAPONS["knife"]
	_fire_cooldown = weapon.interval
	_swing_left = SWING_TIME
	Sfx.play("knife_swing")

	var reach: float = weapon.range
	var forward := -camera.global_basis.z
	var from := camera.global_position
	fired.emit("knife", from, forward)
	var enemy: Node3D = null
	var headshot := false
	var query := PhysicsRayQueryParameters3D.create(from, from + forward * reach)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit and hit.collider.has_method("is_headshot"):
		enemy = hit.collider
		headshot = enemy.is_headshot(hit.position, forward)
	else:
		var best := INF
		for candidate: Node3D in get_tree().get_nodes_in_group("soldiers"):
			if candidate.team == team or not candidate.is_alive():
				continue
			var size: float = candidate.size
			var to_enemy: Vector3 = candidate.global_position + Vector3.UP * 0.9 * size - from
			var distance := to_enemy.length() - 0.4 * size
			if distance > reach or forward.angle_to(to_enemy) > 0.6:
				continue
			if distance < best:
				best = distance
				enemy = candidate
	if enemy == null:
		return
	var enemy_team: int = enemy.team
	enemy.hit_by = "knife"
	var killed: bool = enemy.take_damage(weapon.damage, headshot, forward, self, weapon.pierce)
	Sfx.play("knife_hit")
	if enemy_team != team:
		notify_hit(headshot, killed)


## The exact point under the crosshair (first thing the camera ray hits, or 300 m
## ahead). Shots fly from the muzzle to this point, so they land where the
## crosshair points even at close range.
func _crosshair_target(aim_basis: Basis) -> Vector3:
	var from := camera.global_position
	var to := from - aim_basis.z * 300.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if hit else to


## Called by our projectiles when they hit an enemy (drives the hit marker).
func notify_hit(headshot: bool, killed: bool) -> void:
	hit_landed.emit(headshot, killed)


func take_damage(amount: int, attacker: Node3D = null, headshot := false, pierce := 0.5) -> void:
	if health <= 0:
		return
	var zone := hit_zone
	var share := hit_share
	hit_zone = Economy.Zone.CHEST
	hit_share = 1.0
	var lost := Economy.hurt(purse, amount, headshot, pierce, zone, share)
	set_gear(purse.get("armor", 0), helmet, kit)
	set_health(maxi(health - lost, 0), attacker, headshot)


## Your health after a hit (in someone else's game, they decide it).
func set_health(value: int, attacker: Node3D = null, headshot := false) -> void:
	if health <= 0:
		return
	health = value
	if health == 0:
		killed_by = attacker
		killed_by_headshot = headshot
	health_changed.emit(health, max_health)
	Sfx.play("hurt")
	if health == 0:
		primed = false
		_clear_daze()
		_leave_corpse(attacker)
		set_physics_process(false)
		set_process_unhandled_input(false)
		_scope_on = false
		if scoped:
			scoped = false
			camera.fov = Settings.fov
			scope_changed.emit(false)
		died.emit()
