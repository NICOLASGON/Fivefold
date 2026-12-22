extends CharacterBody3D
## First-person controller: move, look, jump, and fight: knife (no ammo),
## pistol, submachine gun, sniper (with a scope), frag grenades (thrown), and
## in bomb mode the bomb, held in both hands while you carry it (holding fire
## in a site plants it: you type the code on its keypad).

const ProjectileScript := preload("res://scripts/projectile.gd")
const CorpseScript := preload("res://scripts/corpse.gd")
const GrenadeScript := preload("res://scripts/grenade.gd")
const Models := preload("res://scripts/models.gd")

signal health_changed(current: int, maximum: int)
signal died
## current < 0 means the weapon uses no ammo (knife).
signal ammo_changed(current: int, reserve: int, reloading: bool)
signal hit_landed(headshot: bool, killed: bool)
signal weapon_changed(kind: String)
signal scope_changed(scoped: bool)
## The weapons you can take in hand changed (grenades, the bomb).
signal slots_changed(slots: Array[String])
## A shot, a slash or a throw left your hands (for the other players).
signal fired(kind: String, from: Vector3, velocity: Vector3)

## Slot order (keys 1 to 6). Grenades only while you have some left, the
## bomb only while you carry it.
const ORDER: Array[String] = ["knife", "pistol", "smg", "sniper", "grenade", "bomb"]
const WEAPONS := {
	"knife": {
		"name": "Couteau", "melee": true, "damage": 55, "interval": 0.5, "range": 2.3,
		# Held upright: the handle and the blade make one vertical line.
		"rest": Vector3(0.24, -0.27, -0.42), "tilt": Vector3(0.25, 0.6, 0),
	},
	"pistol": {
		"name": "Pistolet", "damage": 25, "interval": 0.15, "speed": 60.0, "gravity": 0.3,
		"magazine": 12, "reload": 1.5, "start": 48, "max": 96, "kick": 0.06, "sound": "shot",
		"rest": Vector3(0.25, -0.2, -0.45),
	},
	"smg": {
		"name": "Mitraillette", "damage": 15, "interval": 0.075, "speed": 70.0, "gravity": 0.2,
		"magazine": 30, "reload": 2.0, "start": 90, "max": 180, "kick": 0.025, "sound": "smg",
		"spread": 0.016, "always_spread": true, "climb": 0.003, "rest": Vector3(0.22, -0.2, -0.4),
	},
	"sniper": {
		"name": "Sniper", "damage": 100, "interval": 1.2, "speed": 320.0, "gravity": 0.0,
		"magazine": 5, "reload": 2.4, "start": 10, "max": 30, "kick": 0.14, "sound": "sniper",
		"spread": 0.06, "rest": Vector3(0.26, -0.25, -0.5),
	},
	"grenade": {
		"name": "Grenade", "throw": true, "interval": 0.8, "magazine": 2, "start": 0,
		"rest": Vector3(0.2, -0.2, -0.36),
	},
	"bomb": {
		"name": "Bombe", "bomb": true, "rest": Vector3(0.02, -0.25, -0.42), "tilt": Vector3(0.85, 0.0, 0.0),
	},
}
const THROW_SPEED := 18.0
const THROW_TIME := 0.35
const SWITCH_TIME := 0.3
const SWING_TIME := 0.32
const SCOPE_FOV := 18.0
const NORMAL_FOV := 90.0
## Standing and kneeling: eye height, body height, and speed while kneeling.
const EYE_HEIGHT := 1.6
const CROUCH_EYE_HEIGHT := 1.05
const HEIGHT := 1.8
const CROUCH_HEIGHT := 1.25
const CROUCH_SPEED := 0.45
const CROUCH_SPREAD := 0.6
## Walking speed of the soldiers, to pace the body's stride the same way.
const STRIDE_SPEED := 4.2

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
## During the freeze time at the start of a round: can look around, not move or shoot.
var frozen := false
## Planting or defusing the bomb: same as frozen, for as long as it lasts.
var busy := false
## Network game: the pause menu is open while the game goes on. No moving or
## shooting, but you can still be hit.
var in_menu := false
## Bomb mode: you have the bomb (set by the game).
var carrying_bomb := false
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
var scoped := false
## Scope toggled on/off by the aim button (right click), sniper only.
var _scope_on := false

var _spawn_position: Vector3
var _fire_cooldown := 0.0
var _reload_left := 0.0
var _switch_left := 0.0
var _swing_left := 0.0
var _kick := 0.0
var _ammo := {}
var _reserve := {}
var _views := {}  # kind -> view model
var _gun: Node3D
var _muzzle: Marker3D
## The weapon to go back to after the last grenade or the bomb.
var _previous := "pistol"
var _throw_left := 0.0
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
	camera.fov = NORMAL_FOV
	camera.cull_mask &= ~Models.BODY_LAYER
	add_child(camera)
	camera.make_current()
	_build_body()

	# One view model per weapon (hand included), only the one in hand is shown.
	for kind: String in ORDER:
		var view := Models.build_weapon(kind)
		view.position = WEAPONS[kind].rest
		view.visible = false
		Models.set_layers(view, Models.VIEW_LAYER)
		camera.add_child(view)
		_views[kind] = view
		if WEAPONS[kind].has("magazine"):
			_ammo[kind] = WEAPONS[kind].magazine
			_reserve[kind] = WEAPONS[kind].start
	_show_weapon(current)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Slower look while zoomed in, so aiming stays precise.
		_look(event.relative * mouse_sensitivity * camera.fov / NORMAL_FOV)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		for slot in ORDER.size():
			if event.is_action_pressed("weapon_%d" % (slot + 1)):
				equip(ORDER[slot])
		if event.is_action_pressed("aim") and current == "sniper":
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
	var move_speed := speed * (0.6 if scoped else 1.0) * (CROUCH_SPEED if crouched else 1.0)
	if direction:
		velocity.x = direction.x * move_speed
		velocity.z = direction.z * move_speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, move_speed)
		velocity.z = move_toward(velocity.z, 0.0, move_speed)
	move_and_slide()

	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if stick and not in_menu:
		_look(stick * gamepad_look_speed * delta * camera.fov / NORMAL_FOV)

	if Input.is_action_just_pressed("reload") and not in_menu:
		start_reload()
	if Input.is_action_pressed("fire") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not frozen and not busy:
		_try_fire()
	_update_scope(delta)
	_update_weapon(delta)
	_animate_body(delta)

	if global_position.y < -20.0:
		global_position = _spawn_position
		velocity = Vector3.ZERO


func _look(amount: Vector2) -> void:
	rotate_y(-amount.x)
	camera.rotate_x(-amount.y)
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
	_held = Models.build_held_weapon(kind)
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
	var move_ratio := clampf(Vector2(velocity.x, velocity.z).length() / STRIDE_SPEED, 0.0, 1.0)
	Models.animate_enemy(_model, _anim_time, move_ratio)
	var rig: Dictionary = _model.get_meta("rig")
	var bomb := _bomb_being_planted()
	if bomb:
		_held.visible = false
		Models.kneel_and_type(rig, bomb.keypad_point(), global_basis.x, _anim_time)
		return
	if _crouch > 0.0:
		Models.kneel(rig, _crouch, move_ratio, _anim_time)
	# The upper body follows where you look, up or down.
	# (The walk cycle resets the torso every frame but not the head's tilt:
	# the head is set outright, never added to, or it would keep turning.)
	var pitch := camera.rotation.x
	rig["Torso"].rotation.x += clampf(pitch * 0.35, -0.35, 0.3)
	var head: Node3D = rig["Head"]
	head.rotation.x = head.get_meta("rest_x", 0.0) + clampf(pitch * 0.5, -0.6, 0.5)
	var throw := 1.0 - _throw_left / THROW_TIME if _throw_left > 0.0 else -1.0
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
	if _model:
		_model.free()
		_build_body()


## Back in the fight for a new round: full health and ammo, at `where`, facing `yaw`.
func reset_for_round(where: Vector3, yaw: float) -> void:
	global_position = where
	_spawn_position = where
	rotation.y = yaw
	camera.rotation.x = 0.0
	velocity = Vector3.ZERO
	_stand_up()
	if _model == null:
		_build_body()
	health = max_health
	killed_by = null
	killed_by_headshot = false
	for kind: String in _ammo:
		_ammo[kind] = WEAPONS[kind].magazine
		_reserve[kind] = WEAPONS[kind].start
	_reload_left = 0.0
	_scope_on = false
	_fire_cooldown = 0.0
	_throw_left = 0.0
	_out_of_grenades = false
	if not has(current):
		equip(_previous)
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
		"grenade":
			return _ammo.get("grenade", 0) > 0
		"bomb":
			return carrying_bomb
	return WEAPONS.has(kind)


## The weapons that can be taken in hand now, in slot order.
func slots() -> Array[String]:
	return ORDER.filter(has)


## Bomb mode: you picked up the bomb, or no longer have it.
func set_carrying_bomb(carrying: bool) -> void:
	if carrying == carrying_bomb:
		return
	carrying_bomb = carrying
	if not carrying and current == "bomb":
		equip(_previous)
	slots_changed.emit(slots())


## Next (or previous) weapon that can be taken in hand.
func _cycle(step: int) -> void:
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
	_scope_on = false
	_swing_left = 0.0
	_throw_left = 0.0
	if current != "grenade" and current != "bomb":
		_previous = current
	current = kind
	_show_weapon(kind)
	_hold(kind)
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
	_scope_on = false  # reloading takes the eye off the scope
	ammo_changed.emit(ammo, reserve, true)
	Sfx.play("reload_out")


## The sniper zooms in on a first press of the aim button (right click) and
## back out on the next one.
func _update_scope(delta: float) -> void:
	var want := current == "sniper" and _scope_on \
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
		and not is_reloading() and _switch_left <= 0.0 and health > 0
	if want != scoped:
		scoped = want
		scope_changed.emit(scoped)
	var target_fov := SCOPE_FOV if scoped else NORMAL_FOV
	camera.fov = lerpf(camera.fov, target_fov, minf(delta * 18.0, 1.0))
	if absf(camera.fov - target_fov) < 0.2:
		camera.fov = target_fov
	# The rifle is out of view while looking through the scope.
	_gun.visible = camera.fov > 45.0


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
	# Grenade: thrown overarm, the hand swings forward and comes back.
	if _throw_left > 0.0:
		_throw_left = maxf(_throw_left - delta, 0.0)
		var swing := sin((1.0 - _throw_left / THROW_TIME) * PI)
		offset += Vector3(-0.05 * swing, 0.12 * swing, -0.2 * swing)
		tilt.x += 0.9 * swing
		if _throw_left <= 0.0 and _out_of_grenades:
			_out_of_grenades = false
			equip(_previous)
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
	if current == "grenade":
		_throw_grenade()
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
	# Firing a sniper without the scope is inaccurate.
	var spread: float = weapon.get("spread", 0.0) * (CROUCH_SPREAD if crouched else 1.0)
	if spread > 0.0 and (not scoped or weapon.get("always_spread", false)):
		direction = direction.rotated(aim_basis.x, randf_range(-spread, spread))
		direction = direction.rotated(aim_basis.y, randf_range(-spread, spread)).normalized()

	var projectile: Node3D = ProjectileScript.new()
	projectile.shooter = self
	projectile.damage = weapon.damage
	projectile.gravity_scale = weapon.gravity
	projectile.velocity = direction * weapon.speed
	get_parent().add_child(projectile)
	projectile.global_position = muzzle
	fired.emit(current, muzzle, projectile.velocity)

	if current == "sniper":
		camera.rotation.x = minf(camera.rotation.x + 0.035, deg_to_rad(89.0))  # muzzle climb
	elif weapon.has("climb"):
		# Sustained fire slowly pulls the aim up and a little sideways.
		camera.rotation.x = minf(camera.rotation.x + weapon.climb, deg_to_rad(89.0))
		rotate_y(randf_range(-0.5, 0.5) * weapon.climb)
	if ammo == 0:
		start_reload()


## Throws a grenade where you look (a little upwards), taking some of your
## own speed with it. After the last one, back to the previous weapon.
func _throw_grenade() -> void:
	if ammo <= 0:
		return
	_fire_cooldown = WEAPONS["grenade"].interval
	ammo -= 1
	_throw_left = THROW_TIME
	Sfx.play("knife_swing")
	var aim := camera.global_basis
	var from := camera.global_position - aim.z * 0.4 + aim.x * 0.1 - aim.y * 0.08
	var speed_out := -aim.z * THROW_SPEED + Vector3.UP * 2.0 + Vector3(velocity.x, 0, velocity.z) * 0.6
	# In someone else's game, the grenade flies on their machine.
	if Net.is_authority():
		GrenadeScript.throw(self, from, speed_out)
	fired.emit("grenade", from, speed_out)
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
	var killed: bool = enemy.take_damage(weapon.damage, headshot, forward, self)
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


func take_damage(amount: int, attacker: Node3D = null, headshot := false) -> void:
	set_health(0 if headshot else maxi(health - amount, 0), attacker, headshot)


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
		_leave_corpse(attacker)
		set_physics_process(false)
		set_process_unhandled_input(false)
		_scope_on = false
		if scoped:
			scoped = false
			camera.fov = NORMAL_FOV
			scope_changed.emit(false)
		died.emit()
