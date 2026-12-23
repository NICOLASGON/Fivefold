extends RefCounted
## Procedural stylised models sculpted from rounded primitives. Only the
## soldiers' body ("grunt") is made of files, modelled in Blender: see
## soldier_body.gd.
##
## Usage:
##   const Models := preload("res://scripts/models.gd")
##   var gun := Models.build_weapon()
##   var model := Models.build_enemy("grunt", 1.0, Color.RED)
##   Models.animate_enemy(model, time, move_ratio)
##
## Conventions: -Z is forward, +Y is up, enemy feet are at y = 0.
##
## Every part is a sphere, a lathed (rounded-rim) cylinder, a torus or a
## rounded box: there is no hard edge. Parts are first laid out as many small
## meshes, then the static parts of each pivot are merged into one mesh per
## material, so the node count stays low. Enemy kinds are sculpted once and
## then duplicated (see warm_up()).

const SoldierBody := preload("res://scripts/soldier_body.gd")

const ENEMY_KINDS: Array[String] = ["grunt", "runner", "brute"]

## Render layers: what you carry on your back (and the parts of your body that
## cast no shadow) is drawn by every camera but yours; your view models only
## by yours.
const BODY_LAYER := 1 << 18  # hidden from your camera
const VIEW_LAYER := 1 << 19

## How each weapon is held, in the torso's space (its pivot is at the waist):
## where the weapon's origin (top of its grip) sits, and where the left hand
## takes it, relative to that origin (none: the left arm hangs free).
const HOLD := {
	"knife": {"at": Vector3(0.2, 0.13, -0.34)},
	"grenade": {"at": Vector3(0.2, 0.2, -0.32)},
	"flash": {"at": Vector3(0.2, 0.2, -0.32)},
	"smoke": {"at": Vector3(0.2, 0.2, -0.32)},
	"pistol": {"at": Vector3(0.06, 0.28, -0.38), "support": Vector3(-0.03, -0.08, 0.02)},
	"magnum": {"at": Vector3(0.06, 0.28, -0.38), "support": Vector3(-0.03, -0.08, 0.02)},
	"shotgun": {"at": Vector3(0.08, 0.3, -0.16), "support": Vector3(0.0, -0.01, -0.36)},
	"ak47": {"at": Vector3(0.08, 0.3, -0.16), "support": Vector3(0.0, 0.0, -0.32)},
	"m4": {"at": Vector3(0.08, 0.3, -0.16), "support": Vector3(0.0, 0.02, -0.32)},
	"smg": {"at": Vector3(0.08, 0.28, -0.24), "support": Vector3(0.0, -0.035, -0.17)},
	"sniper": {"at": Vector3(0.08, 0.3, -0.16), "support": Vector3(0.0, -0.02, -0.3)},
	"bomb": {"at": Vector3(0.12, 0.26, -0.34), "support": Vector3(-0.22, 0.0, 0.0)},
}

## Arm lengths of the robot: shoulder to elbow, elbow to the middle of the hand.
const UPPER_ARM := 0.3
const FOREARM := 0.345

const _DARK := Color(0.12, 0.13, 0.16)
const _STEEL := Color(0.55, 0.58, 0.63)

## One sculpted template per enemy kind:
## {"scene": PackedScene, "body": StandardMaterial3D, "glow": StandardMaterial3D
## (lights in the team's colour, for the grunt), "anim": Dictionary}.
static var _templates: Dictionary = {}
## Tessellation multiplier (raised for the weapon, which is seen up close).
static var _detail := 1.35


# ---------------------------------------------------------------- weapon ----

## First-person view model held in a gloved right hand: "pistol" (compact
## energy blaster), or any other weapon of player.gd. Points along -Z, origin at the top of
## the grip. Contains a Marker3D named "Muzzle" at the barrel (or blade) tip.
## No shadows, no collision.
static func build_weapon(kind := "pistol") -> Node3D:
	var root := Node3D.new()
	root.name = "Weapon"
	_detail = 1.8
	match kind:
		"knife":
			_build_knife(root)
		"sniper":
			_build_sniper(root)
		"smg":
			_build_smg(root)
		"magnum":
			_build_magnum(root)
		"shotgun":
			_build_shotgun(root)
		"ak47":
			_build_ak47(root)
		"m4":
			_build_m4(root)
		"grenade", "flash", "smoke":
			_build_grenade_in_hand(root, kind)
		"bomb":
			_build_bomb_in_hands(root)
		_:
			_build_pistol(root)
	_merge(root)
	_detail = 1.35
	for mesh_instance: MeshInstance3D in _mesh_instances(root):
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


static func _build_pistol(root: Node3D) -> void:

	var dark := _flat(Color(0.13, 0.14, 0.17), 0.45, 0.45)
	var steel := _flat(Color(0.55, 0.58, 0.63), 0.35, 0.6)
	var energy := _glow(Color(0.25, 0.9, 1.0), 2.5)

	var gun := Node3D.new()
	gun.name = "Gun"
	root.add_child(gun)
	var axis := 0.062  # height of the barrel axis

	# Frame and slide.
	_pan(gun, dark, Vector3(0, 0.02, -0.095), Vector3(0.05, 0.062, 0.25), Vector3.ZERO, 0.02)
	_pan(gun, steel, Vector3(0, 0.068, -0.11), Vector3(0.054, 0.052, 0.3), Vector3.ZERO, 0.022)
	_ball(gun, dark, Vector3(0, 0.068, 0.04), Vector3(0.017, 0.017, 0.009))
	# Rear serrations and front vent cuts (dark strips wrapping the slide).
	for k in 4:
		_pan(gun, dark, Vector3(0, 0.07, 0.022 - 0.013 * k), Vector3(0.057, 0.034, 0.006))
	for k in 3:
		_pan(gun, dark, Vector3(0, 0.072, -0.165 - 0.03 * k), Vector3(0.057, 0.012, 0.02), Vector3(25, 0, 0))
	# Top rail with a glowing charge strip, and the sights.
	_pan(gun, dark, Vector3(0, 0.094, -0.12), Vector3(0.018, 0.008, 0.17))
	_pan(gun, energy, Vector3(0, 0.098, -0.12), Vector3(0.008, 0.006, 0.13))
	_pan(gun, dark, Vector3(-0.015, 0.099, 0.022), Vector3(0.009, 0.016, 0.016))
	_pan(gun, dark, Vector3(0.015, 0.099, 0.022), Vector3(0.009, 0.016, 0.016))
	_pan(gun, dark, Vector3(0, 0.099, -0.245), Vector3(0.007, 0.016, 0.018))
	# Barrel with a glowing band, cooling rings and the muzzle ring.
	_rod(gun, dark, Vector3(0, axis, -0.24), Vector3(0, axis, -0.375), 0.019, 0.019, 16, Vector3.ONE, 0.005)
	_ring(gun, energy, Vector3(0, axis, -0.298), 0.02, 0.006, Vector3.BACK)
	_ring(gun, steel, Vector3(0, axis, -0.32), 0.021, 0.005, Vector3.BACK)
	_ring(gun, steel, Vector3(0, axis, -0.338), 0.021, 0.005, Vector3.BACK)
	_ring(gun, steel, Vector3(0, axis, -0.367), 0.021, 0.01, Vector3.BACK)
	_ball(gun, energy, Vector3(0, axis, -0.372), Vector3.ONE * 0.012)
	# Under-barrel emitter with its strut and lens.
	_rod(gun, steel, Vector3(0, 0.006, -0.12), Vector3(0, 0.006, -0.255), 0.018, 0.016, 12, Vector3.ONE, 0.006)
	_pan(gun, dark, Vector3(0, 0.03, -0.228), Vector3(0.022, 0.036, 0.04))
	_ball(gun, energy, Vector3(0, 0.006, -0.255), Vector3.ONE * 0.01)
	# Energy cell through the frame, with two clamps.
	_rod(gun, energy, Vector3(0, 0.022, -0.045), Vector3(0, 0.022, -0.155), 0.02, 0.02, 12, Vector3(1.6, 1, 1))
	_ring(gun, steel, Vector3(0, 0.022, -0.065), 0.02, 0.005, Vector3.BACK, Vector3(1.6, 1, 1))
	_ring(gun, steel, Vector3(0, 0.022, -0.135), 0.02, 0.005, Vector3.BACK, Vector3(1.6, 1, 1))
	# Frame bolts.
	for side: float in [-1.0, 1.0]:
		_ball(gun, steel, Vector3(0.025 * side, 0.022, -0.2), Vector3.ONE * 0.005, 8)
		_ball(gun, steel, Vector3(0.025 * side, 0.03, 0.012), Vector3.ONE * 0.005, 8)
	# Curved grip with grooves and a base plate.
	_rod(gun, dark, Vector3(0, 0.0, 0.012), Vector3(0, -0.125, 0.043), 0.028, 0.026, 14, Vector3(0.8, 1, 1.2))
	for k in 3:
		var groove_y := -0.035 - 0.022 * k
		_pan(gun, steel, Vector3(0, groove_y, 0.012 - groove_y * 0.25), Vector3(0.049, 0.007, 0.032), Vector3(-14, 0, 0))
	_pan(gun, steel, Vector3(0, -0.128, 0.045), Vector3(0.046, 0.014, 0.072), Vector3(-14, 0, 0))
	# Trigger guard (flattened torus) and trigger.
	_ring(gun, dark, Vector3(0, -0.02, -0.05), 0.024, 0.004, Vector3.RIGHT, Vector3(1.4, 1.8, 1.0))
	_rod(gun, steel, Vector3(0, -0.01, -0.048), Vector3(0, -0.036, -0.042), 0.0045, 0.004, 8)

	_build_hand(root, false)

	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, axis, -0.385)
	root.add_child(muzzle)


## Gloved right hand closed around a grip that runs from the origin down to
## (0, -0.125, 0.043), with the forearm going back towards the player.
static func _build_hand(root: Node3D, index_wrapped: bool) -> void:
	var glove := _flat(Color(0.27, 0.31, 0.37), 0.8)
	var seam := _flat(Color(0.14, 0.16, 0.2), 0.8)
	var pad := _flat(Color(0.95, 0.45, 0.1), 0.6)
	var sleeve := _flat(Color(0.2, 0.25, 0.31), 0.9)
	var hand := Node3D.new()
	hand.name = "Hand"
	root.add_child(hand)
	_ball(hand, glove, Vector3(0.008, -0.062, 0.058), Vector3(0.04, 0.054, 0.034), 14, Vector3(-14, 0, 0))
	_ball(hand, glove, Vector3(0.033, -0.058, 0.022), Vector3(0.018, 0.046, 0.046), 12, Vector3(-14, 0, 0))
	# Three fingers wrapped around the front of the grip: knuckle, proximal
	# segment on the right, middle segment across the front, tip on the left.
	for k in range(-1 if index_wrapped else 0, 3):
		var y := -0.04 - 0.027 * k
		var grip_z := 0.012 - y * 0.25
		var front_z := grip_z - 0.04
		var knuckle := Vector3(0.036, y, grip_z + 0.022)
		var right_joint := Vector3(0.032, y, front_z)
		var left_joint := Vector3(-0.031, y, front_z)
		_ball(hand, glove, knuckle, Vector3.ONE * 0.015, 8)
		_rod(hand, glove, knuckle, right_joint, 0.0125, 0.0125, 8)
		_ball(hand, glove, right_joint, Vector3.ONE * 0.0135, 8)
		_rod(hand, glove, right_joint, left_joint, 0.0125, 0.012, 8)
		_ball(hand, glove, left_joint, Vector3.ONE * 0.013, 8)
		_rod(hand, glove, left_joint, Vector3(-0.031, y, grip_z - 0.002), 0.012, 0.011, 8)
		_ring(hand, seam, (right_joint + left_joint) * 0.5, 0.0125, 0.002, Vector3.RIGHT)
	# Index finger resting along the frame, towards the trigger (or wrapped
	# around the handle with the other fingers).
	if index_wrapped:
		_place_thumb_and_wrist(hand, glove, seam, pad, sleeve)
		return
	var index_knuckle := Vector3(0.036, -0.014, 0.03)
	var index_joint := Vector3(0.034, -0.004, -0.03)
	_ball(hand, glove, index_knuckle, Vector3.ONE * 0.015, 8)
	_rod(hand, glove, index_knuckle, index_joint, 0.0125, 0.012, 8)
	_ball(hand, glove, index_joint, Vector3.ONE * 0.013, 8)
	_rod(hand, glove, index_joint, Vector3(0.031, -0.002, -0.08), 0.012, 0.0105, 8)
	_place_thumb_and_wrist(hand, glove, seam, pad, sleeve)


static func _place_thumb_and_wrist(hand: Node3D, glove: Material, seam: Material, pad: Material,
		sleeve: Material) -> void:
	# Thumb along the left side of the frame.
	var thumb_base := Vector3(-0.024, -0.024, 0.052)
	var thumb_joint := Vector3(-0.034, -0.002, 0.008)
	_ball(hand, glove, thumb_base, Vector3.ONE * 0.021, 10)
	_rod(hand, glove, thumb_base, thumb_joint, 0.015, 0.0135, 8)
	_ball(hand, glove, thumb_joint, Vector3.ONE * 0.0145, 8)
	_rod(hand, glove, thumb_joint, Vector3(-0.033, 0.004, -0.036), 0.0135, 0.0115, 8)
	# Knuckle guard and back-of-hand pad.
	_rod(hand, pad, Vector3(0.05, -0.036, 0.034), Vector3(0.05, -0.098, 0.05), 0.008, 0.008, 8)
	_ball(hand, pad, Vector3(0.012, -0.052, 0.09), Vector3(0.026, 0.03, 0.008), 12, Vector3(-14, 0, 0))
	# Wrist, cuff and forearm going down-right towards the player's body.
	var arm_dir := Vector3(0.28, -0.5, 0.82).normalized()
	var wrist := Vector3(0.012, -0.085, 0.085)
	_ball(hand, glove, wrist, Vector3.ONE * 0.04, 14)
	_ring(hand, pad, wrist + arm_dir * 0.05, 0.041, 0.011, arm_dir)
	_rod(hand, sleeve, wrist + arm_dir * 0.03, wrist + arm_dir * 0.42, 0.04, 0.06, 16)
	_ring(hand, seam, wrist + arm_dir * 0.14, 0.0455, 0.004, arm_dir)
	_ring(hand, seam, wrist + arm_dir * 0.24, 0.0505, 0.004, arm_dir)


## Grenade lying in the gloved fist, its lever and pin on top.
static func _build_grenade_in_hand(root: Node3D, kind: String) -> void:
	var holder := Node3D.new()
	holder.name = "Gun"
	root.add_child(holder)
	_grenade_body(holder, Vector3(0, -0.035, -0.01), kind)
	_build_hand(root, true)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0.0, -0.06)
	root.add_child(muzzle)


## A thrown grenade on its own, centred on its origin.
static func build_grenade(kind := "grenade") -> Node3D:
	var root := Node3D.new()
	root.name = "Grenade"
	_detail = 1.0
	_grenade_body(root, Vector3(0, -0.01, 0), kind)
	_merge(root)
	_detail = 1.35
	return root


## What the shop shows of a "vest", a "helmet" (with the vest) or a "kit",
## facing +X.
static func build_gear(kind: String) -> Node3D:
	var root := Node3D.new()
	var cloth := _flat(Color(0.2, 0.27, 0.36), 0.85)
	var pouch := _flat(Color(0.13, 0.17, 0.23), 0.8)
	var steel := _flat(_STEEL, 0.35, 0.6)
	var accent := _flat(Color(0.95, 0.45, 0.1), 0.6)
	if kind == "kit":
		_pan(root, pouch, Vector3(0, 0, 0), Vector3(0.05, 0.2, 0.34), Vector3.ZERO, 0.02)
		for z: float in [-0.1, 0.1]:
			_pan(root, accent, Vector3(0.027, 0, z), Vector3(0.006, 0.2, 0.025))
		# Pliers across the pouch.
		for side: float in [-1.0, 1.0]:
			_rod(root, accent, Vector3(0.05, -0.12, 0.05 * side), Vector3(0.05, 0.03, 0.012 * side), 0.012, 0.01, 10)
			_rod(root, steel, Vector3(0.05, 0.03, 0.012 * side), Vector3(0.05, 0.14, -0.008 * side), 0.014, 0.005, 10)
		_ball(root, steel, Vector3(0.056, 0.035, 0), Vector3(0.01, 0.018, 0.018))
		return root
	_pan(root, cloth, Vector3.ZERO, Vector3(0.12, 0.42, 0.4), Vector3.ZERO, 0.05)
	for side: float in [-1.0, 1.0]:
		_pan(root, cloth, Vector3(0, 0.24, 0.13 * side), Vector3(0.1, 0.16, 0.08), Vector3(12 * side, 0, 0), 0.03)
	for k in 3:
		_pan(root, pouch, Vector3(0.07, -0.1, -0.12 + 0.12 * k), Vector3(0.05, 0.13, 0.1), Vector3.ZERO, 0.015)
	_pan(root, accent, Vector3(0.063, 0.09, 0), Vector3(0.01, 0.03, 0.26))
	if kind == "helmet":
		var at := Vector3(0, -0.02, 0.52)
		_ball(root, cloth, at, Vector3(0.2, 0.2, 0.2), 20)
		_pan(root, pouch, at + Vector3(0.1, -0.09, 0), Vector3(0.22, 0.14, 0.34), Vector3.ZERO, 0.05)
		_pan(root, accent, at + Vector3(0.18, 0.05, 0), Vector3(0.05, 0.02, 0.2))
	return root


## Ribbed olive body (frag), or a can: pale with holes (flash), grey with a
## green band (smoke). Steel fuse on top, lever down the side and the pin's ring.
static func _grenade_body(parent: Node3D, at: Vector3, kind := "grenade") -> void:
	var shell := _flat(Color(0.3, 0.36, 0.22), 0.7, 0.1)
	var dark := _flat(_DARK, 0.55, 0.3)
	var steel := _flat(_STEEL, 0.35, 0.6)
	if kind == "grenade":
		_ball(parent, shell, at, Vector3(0.043, 0.052, 0.043), 16)
		for k in 3:
			var y := -0.026 + 0.026 * k
			var r := 0.043 * sqrt(maxf(1.0 - pow(y / 0.052, 2.0), 0.0)) + 0.001
			_ring(parent, dark, at + Vector3(0, y, 0), r, 0.0035, Vector3.UP)
	else:
		var flash := kind == "flash"
		var can := _flat(Color(0.72, 0.76, 0.8) if flash else Color(0.32, 0.35, 0.37), 0.45, 0.4)
		var band := _glow(Color(0.5, 0.8, 1.0), 1.2) if flash else _flat(Color(0.35, 0.75, 0.4), 0.6)
		_rod(parent, can, at + Vector3(0, -0.056, 0), at + Vector3(0, 0.05, 0), 0.034, 0.034, 18, Vector3.ONE, 0.008)
		_rod(parent, band, at + Vector3(0, 0.012, 0), at + Vector3(0, 0.026, 0), 0.0352, 0.0352, 18, Vector3.ONE, 0.002)
		if flash:
			for k in 6:
				var turn := TAU * k / 6.0
				_ball(parent, dark, at + Vector3(cos(turn) * 0.033, -0.022, sin(turn) * 0.033), Vector3(0.007, 0.012, 0.007), 8)
	_rod(parent, steel, at + Vector3(0, 0.044, 0), at + Vector3(0, 0.072, 0), 0.016, 0.014, 12)
	_pan(parent, steel, at + Vector3(0.026, 0.03, 0), Vector3(0.007, 0.064, 0.018), Vector3(0, 0, -14))
	_ring(parent, steel, at + Vector3(-0.024, 0.066, 0), 0.012, 0.0025, Vector3.BACK)


## The bomb held in both hands, keypad up: three charges taped together, a
## control box with a red display and a 3 x 4 keypad, and wires. The right
## hand ("Finger", its index tip at the node's origin) types on the keys,
## whose positions are in the root's "keys" meta.
static func _build_bomb_in_hands(root: Node3D) -> void:
	var tan := _flat(Color(0.62, 0.5, 0.32), 0.85)
	var tape := _flat(Color(0.08, 0.08, 0.09), 0.6)
	var dark := _flat(_DARK, 0.5, 0.35)
	var key := _flat(Color(0.7, 0.72, 0.74), 0.4, 0.3)
	var display := _glow(Color(1.0, 0.18, 0.1), 2.2)
	var red := _flat(Color(0.75, 0.1, 0.08), 0.6)
	var blue := _flat(Color(0.1, 0.25, 0.75), 0.6)
	var glove := _flat(Color(0.27, 0.31, 0.37), 0.8)
	var sleeve := _flat(Color(0.2, 0.25, 0.31), 0.9)
	var device := Node3D.new()
	device.name = "Gun"
	root.add_child(device)
	for z: float in [-0.07, 0.0, 0.07]:
		_rod(device, tan, Vector3(-0.14, 0, z), Vector3(0.14, 0, z), 0.034, 0.034, 14, Vector3.ONE, 0.008)
	for x: float in [-0.09, 0.09]:
		_pan(device, tape, Vector3(x, 0, 0), Vector3(0.03, 0.074, 0.215), Vector3.ZERO, 0.01)
	_pan(device, dark, Vector3(0, 0.05, 0), Vector3(0.15, 0.03, 0.16), Vector3.ZERO, 0.008)
	_pan(device, display, Vector3(0, 0.066, -0.05), Vector3(0.1, 0.004, 0.034))
	var keys: Array[Vector3] = []
	for row in 4:
		for col in 3:
			var at := Vector3(-0.032 + 0.032 * col, 0.067, -0.01 + 0.021 * row)
			_pan(device, key, at, Vector3(0.024, 0.006, 0.016), Vector3.ZERO, 0.002)
			keys.append(at)
	root.set_meta("keys", keys)
	_rod(device, red, Vector3(0.075, 0.05, -0.04), Vector3(0.11, 0.035, -0.07), 0.004, 0.004, 6)
	_rod(device, blue, Vector3(0.075, 0.05, 0.03), Vector3(0.11, 0.035, 0.07), 0.004, 0.004, 6)
	_rod(device, red, Vector3(-0.075, 0.05, 0.05), Vector3(-0.11, 0.035, 0.0), 0.004, 0.004, 6)
	# Left hand holding the left end, forearm going back and down.
	_ball(device, glove, Vector3(-0.17, -0.005, 0.01), Vector3(0.035, 0.05, 0.06), 12)
	_rod(device, glove, Vector3(-0.155, 0.03, -0.03), Vector3(-0.13, 0.04, -0.05), 0.012, 0.011, 8)
	_rod(device, sleeve, Vector3(-0.19, -0.02, 0.05), Vector3(-0.3, -0.2, 0.4), 0.04, 0.06, 16)
	# Right hand, index finger out.
	var finger := Node3D.new()
	finger.name = "Finger"
	root.add_child(finger)
	_ball(finger, glove, Vector3(0.006, 0.0, 0.0), Vector3.ONE * 0.008, 8)
	_rod(finger, glove, Vector3(0.0, 0.002, 0.0), Vector3(0.01, 0.045, 0.035), 0.009, 0.011, 8)
	_ball(finger, glove, Vector3(0.022, 0.06, 0.07), Vector3(0.04, 0.03, 0.045), 12)
	_ball(finger, glove, Vector3(0.03, 0.045, 0.045), Vector3(0.025, 0.018, 0.02), 10)
	_ball(finger, glove, Vector3(-0.012, 0.05, 0.07), Vector3(0.014, 0.012, 0.03), 8)
	_rod(finger, sleeve, Vector3(0.03, 0.06, 0.1), Vector3(0.16, -0.05, 0.42), 0.04, 0.06, 16)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0.07, -0.1)
	root.add_child(muzzle)


## Combat knife: rubber-wrapped handle in the fist, steel crossguard and a
## blade pointing forward with a bright edge and a dark spine.
static func _build_knife(root: Node3D) -> void:
	var dark := _flat(Color(0.12, 0.13, 0.15), 0.6, 0.3)
	var rubber := _flat(Color(0.2, 0.22, 0.24), 0.95)
	var steel := _flat(Color(0.78, 0.8, 0.84), 0.3, 0.55)
	var edge := _flat(Color(0.95, 0.96, 0.98), 0.2, 0.6)
	var accent := _flat(Color(0.95, 0.45, 0.1), 0.6)

	var knife := Node3D.new()
	knife.name = "Gun"
	root.add_child(knife)
	# Handle along the grip line, with wrap rings and a rounded pommel.
	_rod(knife, rubber, Vector3(0, 0.0, 0.012), Vector3(0, -0.13, 0.045), 0.021, 0.019, 14, Vector3(0.85, 1, 1.1))
	for k in 5:
		var y := -0.012 - 0.024 * k
		_ring(knife, dark, Vector3(0, y, 0.012 - y * 0.25), 0.0205, 0.003, Vector3(0, 1, -0.25), Vector3(0.85, 1, 1.1))
	_ball(knife, steel, Vector3(0, -0.142, 0.048), Vector3(0.02, 0.016, 0.022))
	_ring(knife, accent, Vector3(0, -0.128, 0.044), 0.019, 0.004, Vector3(0, 1, -0.25))
	# Crossguard across the top of the fist.
	var guard := Vector3(0, 0.016, 0.008)
	_rod(knife, steel, guard + Vector3(-0.038, 0, 0), guard + Vector3(0.038, 0, 0), 0.009, 0.009, 10, Vector3(1, 1, 0.7))
	_ball(knife, dark, guard, Vector3(0.022, 0.016, 0.02))
	# Blade straight on from the handle (same axis), pointing up: edge in
	# front, spine behind, tapering to a point.
	var up := Vector3(0, 0.13, -0.033).normalized()
	var front := Vector3(0, up.z, -up.y)  # across the blade, towards -Z
	var base := guard + up * 0.02
	var tip := base + up * 0.23
	_rod(knife, steel, base, tip, 0.03, 0.004, 16, Vector3(0.18, 1, 1))
	_rod(knife, edge, base + front * 0.023, tip + front * 0.003, 0.008, 0.002, 10, Vector3(0.12, 1, 1))
	_rod(knife, dark, base - front * 0.026, tip - front * 0.004, 0.0045, 0.0025, 8, Vector3(1.2, 1, 1))
	# Fuller (groove) along the flat of the blade, both sides.
	for side: float in [-1.0, 1.0]:
		_rod(knife, dark, base + up * 0.025 + Vector3(0.004 * side, 0, 0), base + up * 0.14 + Vector3(0.0035 * side, 0, 0),
			0.0035, 0.002, 8, Vector3(0.35, 1, 1))

	_build_hand(root, true)

	var tip_marker := Marker3D.new()
	tip_marker.name = "Muzzle"
	tip_marker.position = tip
	root.add_child(tip_marker)


## Compact submachine gun: boxy receiver with a vented barrel shroud, curved
## magazine in front of the trigger guard, red-dot sight, folded wire stock.
static func _build_smg(root: Node3D) -> void:
	var dark := _flat(Color(0.12, 0.13, 0.15), 0.5, 0.4)
	var body := _flat(Color(0.22, 0.24, 0.27), 0.7, 0.15)
	var steel := _flat(Color(0.55, 0.58, 0.63), 0.3, 0.7)
	var accent := _flat(Color(0.95, 0.45, 0.1), 0.6)
	var dot := _glow(Color(1.0, 0.15, 0.1), 3.0)
	var glass := _flat(Color(0.2, 0.35, 0.4), 0.05, 0.8)
	var energy := _glow(Color(0.25, 1.0, 0.35), 2.5)  # green

	var gun := Node3D.new()
	gun.name = "Gun"
	root.add_child(gun)
	var axis := 0.065

	# Receiver (upper and lower) and ejection port.
	_pan(gun, body, Vector3(0, 0.065, -0.12), Vector3(0.05, 0.06, 0.32), Vector3.ZERO, 0.018)
	_pan(gun, dark, Vector3(0, 0.02, -0.08), Vector3(0.046, 0.04, 0.24), Vector3.ZERO, 0.014)
	_pan(gun, dark, Vector3(0.026, 0.072, -0.07), Vector3(0.006, 0.022, 0.07))
	# Barrel shroud with vent holes, then the barrel and a flash hider.
	_rod(gun, dark, Vector3(0, axis, -0.27), Vector3(0, axis, -0.42), 0.022, 0.022, 16, Vector3.ONE, 0.006)
	for k in 4:
		for side: float in [-1.0, 1.0]:
			_ball(gun, steel, Vector3(0.021 * side, axis, -0.295 - 0.032 * k), Vector3(0.003, 0.008, 0.008), 8)
	_rod(gun, steel, Vector3(0, axis, -0.42), Vector3(0, axis, -0.47), 0.011, 0.011, 12, Vector3.ONE, 0.003)
	_rod(gun, dark, Vector3(0, axis, -0.465), Vector3(0, axis, -0.5), 0.015, 0.014, 12, Vector3.ONE, 0.004)
	# Glowing energy band on the shroud, core in the flash hider, and charge
	# strips along both sides of the receiver and the front of the top rail.
	_ring(gun, energy, Vector3(0, axis, -0.278), 0.023, 0.006, Vector3.BACK)
	_ball(gun, energy, Vector3(0, axis, -0.497), Vector3.ONE * 0.009)
	for side: float in [-1.0, 1.0]:
		_pan(gun, energy, Vector3(0.0255 * side, 0.05, -0.2), Vector3(0.004, 0.008, 0.12))
	_pan(gun, energy, Vector3(0, 0.106, -0.2), Vector3(0.008, 0.005, 0.09))
	# Top rail and red-dot sight.
	_pan(gun, dark, Vector3(0, 0.1, -0.13), Vector3(0.022, 0.01, 0.24))
	_pan(gun, dark, Vector3(0, 0.125, -0.1), Vector3(0.036, 0.04, 0.07), Vector3.ZERO, 0.01)
	_ring(gun, dark, Vector3(0, 0.14, -0.14), 0.022, 0.005, Vector3.BACK)
	_ball(gun, glass, Vector3(0, 0.14, -0.14), Vector3(0.02, 0.02, 0.002))
	_ball(gun, dot, Vector3(0, 0.14, -0.137), Vector3.ONE * 0.0035, 8)
	# Curved magazine with an orange base plate.
	var mag_top := Vector3(0, -0.005, -0.12)
	var mag_bottom := Vector3(0, -0.2, -0.155)
	_rod(gun, dark, mag_top, mag_bottom, 0.024, 0.024, 12, Vector3(0.75, 1, 1.6), 0.006)
	_pan(gun, accent, mag_bottom + Vector3(0, -0.012, -0.003), Vector3(0.042, 0.014, 0.08), Vector3(-10, 0, 0))
	# Cocking handle, pistol grip, trigger guard and trigger.
	_rod(gun, steel, Vector3(-0.026, 0.08, -0.2), Vector3(-0.05, 0.08, -0.2), 0.006, 0.006, 8)
	_ball(gun, dark, Vector3(-0.052, 0.08, -0.2), Vector3.ONE * 0.011)
	_rod(gun, body, Vector3(0, 0.0, 0.012), Vector3(0, -0.125, 0.043), 0.028, 0.026, 14, Vector3(0.8, 1, 1.2))
	_pan(gun, dark, Vector3(0, -0.128, 0.045), Vector3(0.046, 0.014, 0.072), Vector3(-14, 0, 0))
	_ring(gun, dark, Vector3(0, -0.015, -0.045), 0.024, 0.004, Vector3.RIGHT, Vector3(1.4, 1.6, 1.0))
	_rod(gun, steel, Vector3(0, -0.005, -0.045), Vector3(0, -0.03, -0.04), 0.0045, 0.004, 8)
	# Folded wire stock along the left side.
	for y: float in [0.03, 0.085]:
		_rod(gun, steel, Vector3(-0.03, y, 0.04), Vector3(-0.03, y, -0.2), 0.005, 0.005, 8)
	_rod(gun, steel, Vector3(-0.03, 0.03, -0.2), Vector3(-0.03, 0.085, -0.2), 0.005, 0.005, 8)
	_pan(gun, dark, Vector3(-0.03, 0.058, 0.045), Vector3(0.012, 0.075, 0.02), Vector3.ZERO, 0.005)

	_build_hand(root, false)

	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, axis, -0.51)
	root.add_child(muzzle)


## Bolt-action sniper rifle: long fluted barrel with a muzzle brake, scope on
## two rings, box magazine, bolt handle and a skeleton stock going back.
static func _build_sniper(root: Node3D) -> void:
	var dark := _flat(Color(0.11, 0.12, 0.14), 0.5, 0.45)
	var body := _flat(Color(0.32, 0.36, 0.28), 0.75, 0.1)  # olive polymer
	var steel := _flat(Color(0.55, 0.58, 0.63), 0.3, 0.7)
	var lens := _glow(Color(0.35, 0.8, 1.0), 1.2)
	var accent := _flat(Color(0.95, 0.45, 0.1), 0.6)
	var energy := _glow(Color(1.0, 0.12, 0.1), 2.5)  # red

	var rifle := Node3D.new()
	rifle.name = "Gun"
	root.add_child(rifle)
	var axis := 0.075

	# Receiver and chassis.
	_pan(rifle, dark, Vector3(0, 0.06, -0.09), Vector3(0.052, 0.06, 0.32), Vector3.ZERO, 0.02)
	_pan(rifle, body, Vector3(0, 0.025, -0.1), Vector3(0.06, 0.05, 0.42), Vector3.ZERO, 0.022)
	# Handguard with vent slots, around the barrel.
	_pan(rifle, body, Vector3(0, 0.07, -0.43), Vector3(0.056, 0.06, 0.32), Vector3.ZERO, 0.024)
	for k in 5:
		for side: float in [-1.0, 1.0]:
			_pan(rifle, dark, Vector3(0.028 * side, 0.072, -0.32 - 0.05 * k), Vector3(0.006, 0.016, 0.03))
	# Barrel: fluted (rings), then the muzzle brake.
	_rod(rifle, dark, Vector3(0, axis, -0.25), Vector3(0, axis, -0.98), 0.016, 0.013, 16, Vector3.ONE, 0.004)
	for k in 4:
		_ring(rifle, steel, Vector3(0, axis, -0.62 - 0.06 * k), 0.0155, 0.003, Vector3.BACK)
	_rod(rifle, steel, Vector3(0, axis, -0.94), Vector3(0, axis, -1.03), 0.022, 0.022, 16, Vector3.ONE, 0.006)
	for k in 3:
		_ring(rifle, dark, Vector3(0, axis, -0.955 - 0.025 * k), 0.0225, 0.004, Vector3.BACK)
	# Glowing energy band where the barrel leaves the handguard, core in the
	# muzzle brake, charge strip on the handguard and along both chassis sides.
	_ring(rifle, energy, Vector3(0, axis, -0.6), 0.0165, 0.005, Vector3.BACK)
	_ball(rifle, energy, Vector3(0, axis, -1.028), Vector3.ONE * 0.012)
	_pan(rifle, energy, Vector3(0, 0.101, -0.45), Vector3(0.008, 0.006, 0.22))
	for side: float in [-1.0, 1.0]:
		_pan(rifle, energy, Vector3(0.0305 * side, 0.025, -0.16), Vector3(0.004, 0.008, 0.2))
	# Scope: tube, front and rear bells, turrets, two mount rings.
	var scope_y := 0.155
	_rod(rifle, dark, Vector3(0, scope_y, 0.06), Vector3(0, scope_y, -0.28), 0.019, 0.019, 18, Vector3.ONE, 0.004)
	_rod(rifle, dark, Vector3(0, scope_y, -0.24), Vector3(0, scope_y, -0.33), 0.022, 0.032, 18, Vector3.ONE, 0.005)
	_rod(rifle, dark, Vector3(0, scope_y, 0.03), Vector3(0, scope_y, 0.1), 0.026, 0.021, 18, Vector3.ONE, 0.005)
	_ball(rifle, lens, Vector3(0, scope_y, -0.332), Vector3(0.028, 0.028, 0.004))
	_ball(rifle, _flat(Color(0.05, 0.08, 0.1), 0.05, 0.9), Vector3(0, scope_y, 0.102), Vector3(0.02, 0.02, 0.003))
	_ring(rifle, accent, Vector3(0, scope_y, -0.31), 0.032, 0.004, Vector3.BACK)
	_rod(rifle, steel, Vector3(0, scope_y + 0.015, -0.08), Vector3(0, scope_y + 0.045, -0.08), 0.013, 0.013, 12, Vector3.ONE, 0.004)
	_rod(rifle, steel, Vector3(0.015, scope_y, -0.08), Vector3(0.045, scope_y, -0.08), 0.012, 0.012, 12, Vector3.ONE, 0.004)
	for z: float in [0.0, -0.17]:
		_ring(rifle, steel, Vector3(0, scope_y, z), 0.022, 0.006, Vector3.BACK)
		_pan(rifle, steel, Vector3(0, 0.11, z), Vector3(0.02, 0.05, 0.022))
	# Box magazine in front of the grip.
	_pan(rifle, dark, Vector3(0, -0.035, -0.115), Vector3(0.042, 0.1, 0.075), Vector3(8, 0, 0), 0.012)
	_pan(rifle, steel, Vector3(0, -0.085, -0.122), Vector3(0.046, 0.014, 0.08), Vector3(8, 0, 0))
	# Bolt handle on the right, with its round knob.
	_rod(rifle, steel, Vector3(0.026, 0.07, 0.03), Vector3(0.07, 0.04, 0.04), 0.007, 0.006, 8)
	_ball(rifle, dark, Vector3(0.072, 0.038, 0.04), Vector3.ONE * 0.014)
	# Pistol grip (same line as the hand), trigger guard and trigger.
	_rod(rifle, body, Vector3(0, 0.0, 0.012), Vector3(0, -0.125, 0.043), 0.028, 0.026, 14, Vector3(0.8, 1, 1.2))
	_pan(rifle, dark, Vector3(0, -0.128, 0.045), Vector3(0.046, 0.014, 0.072), Vector3(-14, 0, 0))
	_ring(rifle, dark, Vector3(0, -0.015, -0.045), 0.024, 0.004, Vector3.RIGHT, Vector3(1.4, 1.6, 1.0))
	_rod(rifle, steel, Vector3(0, -0.005, -0.045), Vector3(0, -0.03, -0.04), 0.0045, 0.004, 8)
	# Skeleton stock going back to the shoulder, with a rubber butt pad.
	_rod(rifle, body, Vector3(0, 0.05, 0.07), Vector3(0, 0.07, 0.42), 0.022, 0.02, 12, Vector3(1, 1, 0.9))
	_rod(rifle, body, Vector3(0, -0.01, 0.07), Vector3(0, -0.03, 0.4), 0.018, 0.016, 12)
	_pan(rifle, dark, Vector3(0, 0.02, 0.43), Vector3(0.05, 0.14, 0.03), Vector3.ZERO, 0.012)
	_pan(rifle, body, Vector3(0, 0.1, 0.3), Vector3(0.04, 0.025, 0.12), Vector3.ZERO, 0.01)  # cheek rest

	_build_hand(root, false)

	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, axis, -1.04)
	root.add_child(muzzle)


## Heavy pistol: a long square slide of bare steel over a dark frame, with
## a fat muzzle and golden energy.
static func _build_magnum(root: Node3D) -> void:
	var dark := _flat(Color(0.1, 0.1, 0.12), 0.45, 0.45)
	var steel := _flat(Color(0.62, 0.64, 0.68), 0.25, 0.8)
	var energy := _glow(Color(1.0, 0.72, 0.2), 2.5)
	var gun := Node3D.new()
	gun.name = "Gun"
	root.add_child(gun)
	var axis := 0.07
	# Frame, then the slide: square, flattened on top, ribbed at the back.
	_pan(gun, dark, Vector3(0, 0.022, -0.12), Vector3(0.054, 0.06, 0.31), Vector3.ZERO, 0.016)
	_pan(gun, steel, Vector3(0, 0.074, -0.14), Vector3(0.06, 0.06, 0.38), Vector3.ZERO, 0.01)
	_pan(gun, steel, Vector3(0, 0.104, -0.16), Vector3(0.034, 0.016, 0.33), Vector3.ZERO, 0.005)
	for k in 6:
		_pan(gun, dark, Vector3(0, 0.074, 0.034 - 0.012 * k), Vector3(0.063, 0.042, 0.005))
	# Muzzle, gas ports on top with the energy showing through.
	_rod(gun, dark, Vector3(0, axis, -0.32), Vector3(0, axis, -0.37), 0.021, 0.021, 16, Vector3.ONE, 0.005)
	_ball(gun, energy, Vector3(0, axis, -0.368), Vector3.ONE * 0.013)
	for k in 3:
		_pan(gun, energy, Vector3(0, 0.1125, -0.24 - 0.026 * k), Vector3(0.018, 0.005, 0.012))
	for side: float in [-1.0, 1.0]:
		_pan(gun, energy, Vector3(0.0305 * side, 0.066, -0.2), Vector3(0.004, 0.007, 0.15))
		_ball(gun, steel, Vector3(0.027 * side, 0.02, -0.24), Vector3.ONE * 0.006, 8)
		_pan(gun, dark, Vector3(0.012 * side, 0.12, 0.03), Vector3(0.008, 0.018, 0.016))
	_pan(gun, dark, Vector3(0, 0.12, -0.31), Vector3(0.007, 0.02, 0.022))
	# Hammer.
	_rod(gun, steel, Vector3(0, 0.06, 0.05), Vector3(0, 0.1, 0.072), 0.008, 0.007, 8)
	# Pistol grip (same line as the hand), trigger guard and trigger.
	_rod(gun, dark, Vector3(0, 0.0, 0.012), Vector3(0, -0.125, 0.043), 0.028, 0.026, 14, Vector3(0.8, 1, 1.2))
	_pan(gun, dark, Vector3(0, -0.128, 0.045), Vector3(0.046, 0.014, 0.072), Vector3(-14, 0, 0))
	_ring(gun, dark, Vector3(0, -0.015, -0.045), 0.024, 0.004, Vector3.RIGHT, Vector3(1.4, 1.6, 1.0))
	_rod(gun, steel, Vector3(0, -0.005, -0.045), Vector3(0, -0.03, -0.04), 0.0045, 0.004, 8)
	_finish_gun(root, Vector3(0, axis, -0.385))


## Pump shotgun: a thick barrel over its magazine tube, the ribbed pump around
## it, shells on the side and a solid stock.
static func _build_shotgun(root: Node3D) -> void:
	var dark := _flat(Color(0.11, 0.11, 0.13), 0.5, 0.45)
	var body := _flat(Color(0.24, 0.2, 0.18), 0.75, 0.1)
	var steel := _flat(Color(0.5, 0.52, 0.56), 0.3, 0.7)
	var brass := _flat(Color(0.85, 0.62, 0.25), 0.35, 0.7)
	var shell := _flat(Color(0.75, 0.12, 0.08), 0.6)
	var energy := _glow(Color(1.0, 0.4, 0.08), 2.5)
	var gun := Node3D.new()
	gun.name = "Gun"
	root.add_child(gun)
	var axis := 0.085
	# Receiver, with the loading port and a rail of shells on the left.
	_pan(gun, dark, Vector3(0, 0.055, -0.1), Vector3(0.056, 0.09, 0.3), Vector3.ZERO, 0.02)
	_pan(gun, steel, Vector3(0.029, 0.07, -0.12), Vector3(0.005, 0.03, 0.09))
	for k in 4:
		var z := -0.04 - 0.032 * k
		_rod(gun, shell, Vector3(-0.038, 0.045, z), Vector3(-0.038, 0.09, z), 0.011, 0.011, 10, Vector3.ONE, 0.002)
		_rod(gun, brass, Vector3(-0.038, 0.03, z), Vector3(-0.038, 0.045, z), 0.0118, 0.0118, 10, Vector3.ONE, 0.002)
	# Barrel and magazine tube, held together near the muzzle.
	_rod(gun, dark, Vector3(0, axis, -0.24), Vector3(0, axis, -0.78), 0.02, 0.019, 16, Vector3.ONE, 0.004)
	_rod(gun, steel, Vector3(0, 0.04, -0.24), Vector3(0, 0.04, -0.7), 0.0175, 0.0175, 16, Vector3.ONE, 0.006)
	_pan(gun, dark, Vector3(0, 0.062, -0.67), Vector3(0.03, 0.075, 0.022), Vector3.ZERO, 0.008)
	_ring(gun, energy, Vector3(0, axis, -0.62), 0.021, 0.005, Vector3.BACK)
	_ring(gun, energy, Vector3(0, axis, -0.775), 0.017, 0.005, Vector3.BACK)
	_ball(gun, brass, Vector3(0, 0.11, -0.765), Vector3.ONE * 0.006, 8)
	# Pump.
	_rod(gun, body, Vector3(0, 0.04, -0.34), Vector3(0, 0.04, -0.54), 0.034, 0.032, 16, Vector3.ONE, 0.01)
	for k in 6:
		_ring(gun, dark, Vector3(0, 0.04, -0.365 - 0.03 * k), 0.0335, 0.004, Vector3.BACK)
	# Stock and its rubber pad.
	_rod(gun, body, Vector3(0, 0.045, 0.04), Vector3(0, 0.0, 0.36), 0.028, 0.045, 14, Vector3(0.7, 1, 1), 0.012)
	_pan(gun, dark, Vector3(0, 0.0, 0.365), Vector3(0.05, 0.11, 0.026), Vector3(-8, 0, 0), 0.01)
	# Pistol grip (same line as the hand), trigger guard and trigger.
	_rod(gun, body, Vector3(0, 0.0, 0.012), Vector3(0, -0.125, 0.043), 0.028, 0.026, 14, Vector3(0.8, 1, 1.2))
	_pan(gun, dark, Vector3(0, -0.128, 0.045), Vector3(0.046, 0.014, 0.072), Vector3(-14, 0, 0))
	_ring(gun, dark, Vector3(0, -0.015, -0.045), 0.024, 0.004, Vector3.RIGHT, Vector3(1.4, 1.6, 1.0))
	_rod(gun, steel, Vector3(0, -0.005, -0.045), Vector3(0, -0.03, -0.04), 0.0045, 0.004, 8)
	_finish_gun(root, Vector3(0, axis, -0.79))


## AK-47: wooden furniture, the gas tube over the barrel, the long curved
## magazine and the tall front sight.
static func _build_ak47(root: Node3D) -> void:
	var dark := _flat(Color(0.1, 0.1, 0.115), 0.45, 0.5)
	var wood := _flat(Color(0.5, 0.24, 0.1), 0.55)
	var steel := _flat(Color(0.5, 0.52, 0.56), 0.3, 0.7)
	var energy := _glow(Color(1.0, 0.28, 0.08), 2.5)
	var gun := Node3D.new()
	gun.name = "Gun"
	root.add_child(gun)
	var axis := 0.07
	# Receiver and its ribbed, rounded cover.
	_pan(gun, dark, Vector3(0, 0.045, -0.11), Vector3(0.05, 0.07, 0.33), Vector3.ZERO, 0.012)
	_rod(gun, dark, Vector3(0, 0.082, 0.04), Vector3(0, 0.082, -0.22), 0.024, 0.024, 14, Vector3.ONE, 0.008)
	for k in 4:
		_ring(gun, steel, Vector3(0, 0.082, 0.0 - 0.04 * k), 0.0235, 0.0025, Vector3.BACK)
	# Right side: ejection port, bolt handle and the long selector.
	_pan(gun, steel, Vector3(0.0255, 0.07, -0.13), Vector3(0.004, 0.018, 0.08))
	_rod(gun, steel, Vector3(0.024, 0.072, -0.17), Vector3(0.052, 0.072, -0.17), 0.006, 0.006, 8)
	_pan(gun, steel, Vector3(0.0265, 0.035, -0.03), Vector3(0.004, 0.012, 0.13), Vector3(6, 0, 0))
	# Wooden handguard under the barrel and around the gas tube.
	_pan(gun, wood, Vector3(0, 0.05, -0.38), Vector3(0.054, 0.052, 0.21), Vector3.ZERO, 0.018)
	_rod(gun, wood, Vector3(0, 0.1, -0.28), Vector3(0, 0.1, -0.46), 0.02, 0.019, 14, Vector3.ONE, 0.006)
	for side: float in [-1.0, 1.0]:
		_pan(gun, energy, Vector3(0.0275 * side, 0.055, -0.38), Vector3(0.004, 0.008, 0.15))
	# Barrel, gas block, front sight and slanted muzzle.
	_rod(gun, dark, Vector3(0, axis, -0.27), Vector3(0, axis, -0.72), 0.0125, 0.0115, 14, Vector3.ONE, 0.003)
	_rod(gun, steel, Vector3(0, 0.1, -0.46), Vector3(0, 0.1, -0.54), 0.012, 0.012, 12, Vector3.ONE, 0.003)
	_pan(gun, dark, Vector3(0, 0.086, -0.54), Vector3(0.026, 0.055, 0.03), Vector3(20, 0, 0), 0.008)
	_pan(gun, dark, Vector3(0, 0.1, -0.655), Vector3(0.012, 0.075, 0.022), Vector3.ZERO, 0.004)
	_ring(gun, dark, Vector3(0, 0.14, -0.655), 0.012, 0.0035, Vector3.BACK)
	_rod(gun, steel, Vector3(0, axis, -0.7), Vector3(0, axis, -0.755), 0.017, 0.016, 14, Vector3.ONE, 0.004)
	_ball(gun, energy, Vector3(0, axis, -0.753), Vector3.ONE * 0.009)
	# Rear sight.
	_pan(gun, dark, Vector3(0, 0.112, -0.24), Vector3(0.026, 0.018, 0.05), Vector3(6, 0, 0), 0.005)
	# Magazine: four pieces along an arc, bending forward.
	var arc: Array[Vector3] = [Vector3(0, 0.01, -0.145), Vector3(0, -0.055, -0.152), Vector3(0, -0.115, -0.172),
		Vector3(0, -0.168, -0.205), Vector3(0, -0.21, -0.248)]
	for k in 4:
		_rod(gun, dark, arc[k], arc[k + 1], 0.024, 0.024, 12, Vector3(0.75, 1.12, 1.55), 0.004)
	_ball(gun, steel, arc[4], Vector3(0.019, 0.008, 0.038), 10, Vector3(-46, 0, 0))
	# Wooden stock.
	_rod(gun, wood, Vector3(0, 0.05, 0.05), Vector3(0, 0.0, 0.37), 0.026, 0.044, 14, Vector3(0.7, 1, 1), 0.01)
	_pan(gun, steel, Vector3(0, 0.0, 0.372), Vector3(0.042, 0.105, 0.012), Vector3(-9, 0, 0), 0.005)
	# Pistol grip (same line as the hand), trigger guard and trigger.
	_rod(gun, wood, Vector3(0, 0.0, 0.012), Vector3(0, -0.125, 0.043), 0.028, 0.026, 14, Vector3(0.8, 1, 1.2))
	_pan(gun, dark, Vector3(0, -0.128, 0.045), Vector3(0.046, 0.014, 0.072), Vector3(-14, 0, 0))
	_ring(gun, dark, Vector3(0, -0.015, -0.045), 0.024, 0.004, Vector3.RIGHT, Vector3(1.4, 1.6, 1.0))
	_rod(gun, steel, Vector3(0, -0.005, -0.045), Vector3(0, -0.03, -0.04), 0.0045, 0.004, 8)
	_finish_gun(root, Vector3(0, axis, -0.765))


## M4: flat-topped receiver with a holographic sight, railed handguard, a
## triangular front sight and a sliding stock on its tube.
static func _build_m4(root: Node3D) -> void:
	var dark := _flat(Color(0.1, 0.11, 0.125), 0.55, 0.35)
	var body := _flat(Color(0.2, 0.22, 0.25), 0.65, 0.2)
	var steel := _flat(Color(0.55, 0.58, 0.63), 0.3, 0.7)
	var glass := _flat(Color(0.2, 0.35, 0.4), 0.05, 0.8)
	var dot := _glow(Color(1.0, 0.15, 0.1), 3.0)
	var energy := _glow(Color(0.25, 0.5, 1.0), 2.8)
	var gun := Node3D.new()
	gun.name = "Gun"
	root.add_child(gun)
	var axis := 0.072
	# Upper and lower receivers, magazine well, ejection port and its bump.
	_pan(gun, body, Vector3(0, 0.074, -0.11), Vector3(0.048, 0.05, 0.31), Vector3.ZERO, 0.014)
	_pan(gun, dark, Vector3(0, 0.03, -0.09), Vector3(0.044, 0.05, 0.25), Vector3.ZERO, 0.012)
	_pan(gun, dark, Vector3(0, 0.0, -0.165), Vector3(0.046, 0.065, 0.085), Vector3.ZERO, 0.01)
	_pan(gun, steel, Vector3(0.0245, 0.076, -0.13), Vector3(0.004, 0.02, 0.075))
	_ball(gun, body, Vector3(0.026, 0.07, -0.065), Vector3(0.01, 0.014, 0.018), 10)
	# Handguard: railed on its four sides, with cooling slots.
	_pan(gun, dark, Vector3(0, axis, -0.39), Vector3(0.052, 0.054, 0.25), Vector3.ZERO, 0.016)
	for k in 8:
		var z := -0.285 - 0.03 * k
		_pan(gun, body, Vector3(0, 0.102, z), Vector3(0.022, 0.009, 0.014))
		_pan(gun, body, Vector3(0, 0.042, z), Vector3(0.022, 0.009, 0.014))
	for side: float in [-1.0, 1.0]:
		_pan(gun, energy, Vector3(0.0265 * side, axis, -0.39), Vector3(0.004, 0.008, 0.18))
	# Barrel, front sight and flash hider.
	_rod(gun, dark, Vector3(0, axis, -0.5), Vector3(0, axis, -0.68), 0.0115, 0.011, 14, Vector3.ONE, 0.003)
	_rod(gun, dark, Vector3(0, axis, -0.54), Vector3(0, 0.135, -0.565), 0.007, 0.005, 8)
	_rod(gun, dark, Vector3(0, axis, -0.6), Vector3(0, 0.135, -0.57), 0.007, 0.005, 8)
	_ring(gun, energy, Vector3(0, axis, -0.625), 0.0125, 0.004, Vector3.BACK)
	_rod(gun, steel, Vector3(0, axis, -0.665), Vector3(0, axis, -0.72), 0.0165, 0.0165, 14, Vector3.ONE, 0.004)
	for k in 2:
		_ring(gun, dark, Vector3(0, axis, -0.685 - 0.018 * k), 0.0168, 0.003, Vector3.BACK)
	_ball(gun, energy, Vector3(0, axis, -0.718), Vector3.ONE * 0.009)
	# Top rail and holographic sight.
	for k in 9:
		_pan(gun, dark, Vector3(0, 0.103, 0.03 - 0.034 * k), Vector3(0.022, 0.009, 0.018))
	_pan(gun, dark, Vector3(0, 0.12, -0.12), Vector3(0.04, 0.026, 0.09), Vector3.ZERO, 0.008)
	for side: float in [-1.0, 1.0]:
		_pan(gun, dark, Vector3(0.019 * side, 0.15, -0.14), Vector3(0.005, 0.045, 0.03))
	_pan(gun, dark, Vector3(0, 0.173, -0.14), Vector3(0.043, 0.005, 0.03))
	_pan(gun, glass, Vector3(0, 0.15, -0.145), Vector3(0.034, 0.04, 0.002))
	_ball(gun, dot, Vector3(0, 0.15, -0.142), Vector3.ONE * 0.003, 8)
	# Magazine, bent once.
	_pan(gun, body, Vector3(0, -0.07, -0.168), Vector3(0.034, 0.11, 0.068), Vector3(4, 0, 0), 0.008)
	_pan(gun, body, Vector3(0, -0.155, -0.18), Vector3(0.034, 0.09, 0.068), Vector3(13, 0, 0), 0.008)
	_pan(gun, dark, Vector3(0, -0.2, -0.191), Vector3(0.04, 0.014, 0.076), Vector3(13, 0, 0))
	# Tube and sliding stock.
	_rod(gun, steel, Vector3(0, 0.06, 0.04), Vector3(0, 0.06, 0.3), 0.016, 0.016, 14, Vector3.ONE, 0.004)
	_pan(gun, dark, Vector3(0, 0.05, 0.26), Vector3(0.042, 0.06, 0.15), Vector3.ZERO, 0.014)
	_pan(gun, dark, Vector3(0, 0.0, 0.3), Vector3(0.034, 0.075, 0.07), Vector3(-28, 0, 0), 0.012)
	_pan(gun, body, Vector3(0, 0.02, 0.342), Vector3(0.044, 0.135, 0.02), Vector3.ZERO, 0.008)
	# Pistol grip (same line as the hand), trigger guard and trigger.
	_rod(gun, dark, Vector3(0, 0.0, 0.012), Vector3(0, -0.125, 0.043), 0.028, 0.026, 14, Vector3(0.8, 1, 1.2))
	_pan(gun, dark, Vector3(0, -0.128, 0.045), Vector3(0.046, 0.014, 0.072), Vector3(-14, 0, 0))
	_ring(gun, dark, Vector3(0, -0.015, -0.045), 0.024, 0.004, Vector3.RIGHT, Vector3(1.4, 1.6, 1.0))
	_rod(gun, steel, Vector3(0, -0.005, -0.045), Vector3(0, -0.03, -0.04), 0.0045, 0.004, 8)
	_finish_gun(root, Vector3(0, axis, -0.73))


## The hand on the grip, and the mark where shots leave.
static func _finish_gun(root: Node3D, muzzle_at: Vector3) -> void:
	_build_hand(root, false)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = muzzle_at
	root.add_child(muzzle)


# --------------------------------------------------------------- enemies ----

## Builds an enemy model that fits the collision capsule
## (radius 0.4 * size, height 1.8 * size), feet at y = 0, facing -Z.
##
## Node tree: root > "Rig" (scaled by size) > "LeftLeg"/"RightLeg" (hip pivots,
## each with a "Knee" child) and "Torso" (waist pivot) > "Head",
## "LeftArm"/"RightArm" (shoulder pivots, each with an "Elbow" child).
##
## Metadata on the returned node:
##   "body_material": StandardMaterial3D shared by the coloured armour parts
##   "glow_material": StandardMaterial3D of its lights (grunt only)
##   "body_color": the original colour (for restoring after a hit flash)
##   "kind", "size", "rig" (pivot cache) and "anim" (walk cycle settings)
static func build_enemy(kind: String, size: float, color: Color) -> Node3D:
	var key := kind if ENEMY_KINDS.has(kind) else "grunt"
	var template: Dictionary = _template(key)
	var template_body: StandardMaterial3D = template["body"]
	var scene: PackedScene = template["scene"]

	var root: Node3D = scene.instantiate()
	var rig: Node3D = root.get_node("Rig")
	rig.scale = Vector3.ONE * size

	# Each enemy gets its own body material so it can flash on its own.
	var body: StandardMaterial3D = template_body.duplicate()
	body.albedo_color = color
	var template_glow: StandardMaterial3D = template["glow"]
	var glow: StandardMaterial3D = null
	if template_glow:
		glow = template_glow.duplicate()
		SoldierBody.light_up(glow, color)
		root.set_meta("glow_material", glow)
	for mesh_instance: MeshInstance3D in _mesh_instances(root):
		if mesh_instance.material_override == template_body:
			mesh_instance.material_override = body
		elif glow and mesh_instance.material_override == template_glow:
			mesh_instance.material_override = glow
	root.set_meta("body_material", body)
	root.set_meta("body_color", color)
	root.set_meta("kind", kind)
	root.set_meta("size", size)
	root.set_meta("anim", template["anim"])

	var pivots := {"Rig": rig}
	for pivot_name: String in ["Torso", "Head", "LeftLeg", "RightLeg", "LeftArm", "RightArm"]:
		pivots[pivot_name] = rig.find_child(pivot_name, true, false)
	for limb: String in ["LeftLeg", "RightLeg"]:
		var leg: Node3D = pivots[limb]
		pivots[limb + "Knee"] = leg.get_node("Knee")
	for limb: String in ["LeftArm", "RightArm"]:
		var arm: Node3D = pivots[limb]
		pivots[limb + "Elbow"] = arm.get_node("Elbow")
	root.set_meta("rig", pivots)
	return root


## Optional: sculpts the three enemy templates now (a few milliseconds each)
## instead of on the first spawn of each kind. Call once while loading.
static func warm_up() -> void:
	for kind: String in ENEMY_KINDS:
		_template(kind)


static func _template(kind: String) -> Dictionary:
	if _templates.has(kind):
		return _templates[kind]
	var root := Node3D.new()
	root.name = "EnemyModel"
	var rig := Node3D.new()
	rig.name = "Rig"
	root.add_child(rig)
	var body := _flat(Color.WHITE, 0.5, 0.25)
	var glow: StandardMaterial3D = null
	var anim: Dictionary
	match kind:
		"runner":
			anim = _build_runner(rig, body)
			_merge(root)
		"brute":
			anim = _build_brute(rig, body)
			_merge(root)
		_:
			body = SoldierBody.painted()
			glow = StandardMaterial3D.new()
			anim = _build_grunt(rig, body, glow)
	# Kept as a PackedScene (a resource) so nothing leaks when the game quits.
	_own(root, root)
	var scene := PackedScene.new()
	scene.pack(root)
	root.free()
	var template := {"scene": scene, "body": body, "glow": glow, "anim": anim}
	_templates[kind] = template
	return template


static func _own(node: Node, owner: Node) -> void:
	for child: Node in node.get_children():
		child.owner = owner
		_own(child, owner)


## Procedural walk cycle. `time` is in seconds (accumulate delta), `move_ratio`
## is 0 when standing still and 1 at full speed. Call every physics frame.
static func animate_enemy(model: Node3D, time: float, move_ratio: float) -> void:
	if not model.has_meta("rig"):
		return
	var rig: Dictionary = model.get_meta("rig")
	var anim: Dictionary = model.get_meta("anim")
	var size: float = model.get_meta("size")
	var m := clampf(move_ratio, 0.0, 1.0)
	var rate: float = anim["rate"]
	var leg_amp: float = anim["leg"]
	var knee_amp: float = anim["knee"]
	var arm_amp: float = anim["arm"]
	var bob_amp: float = anim["bob"]
	var lean_amp: float = anim["lean"]
	var phase := time * rate
	var swing := sin(phase)
	var lift := cos(phase)
	var idle := sin(time * 2.0) * (1.0 - m)

	_set_x(rig["LeftLeg"], swing * leg_amp * m)
	_set_x(rig["RightLeg"], -swing * leg_amp * m)
	# The knee folds while its leg travels forward.
	_set_x(rig["LeftLegKnee"], -maxf(lift, 0.0) * knee_amp * m)
	_set_x(rig["RightLegKnee"], -maxf(-lift, 0.0) * knee_amp * m)
	_set_x(rig["LeftArm"], -swing * arm_amp * m + idle * 0.03)
	_set_x(rig["RightArm"], swing * arm_amp * m + idle * 0.03)
	_set_x(rig["LeftArmElbow"], maxf(-swing, 0.0) * arm_amp * 0.5 * m)
	_set_x(rig["RightArmElbow"], maxf(swing, 0.0) * arm_amp * 0.5 * m)

	var torso: Node3D = rig["Torso"]
	_set_x(torso, -lean_amp * m + idle * 0.015)
	torso.rotation.y = swing * 0.1 * m
	var head: Node3D = rig["Head"]
	head.rotation.y = -swing * 0.1 * m

	# The body drops slightly when the legs are spread.
	var root_rig: Node3D = rig["Rig"]
	root_rig.position.y = -(1.0 - absf(lift)) * bob_amp * m * size


## Melee strike blended on top of the walk cycle: progress goes 0 -> 1 over the
## attack. Call it AFTER animate_enemy in the same frame (it offsets the pose
## animate_enemy just wrote). progress 0 or 1 leaves the pose untouched.
static func animate_enemy_attack(model: Node3D, progress: float) -> void:
	if not model.has_meta("rig"):
		return
	var rig: Dictionary = model.get_meta("rig")
	var p := clampf(progress, 0.0, 1.0)
	# Quick wind-up (arms pulled back), then a fast strike and a slow recovery.
	var windup := sin(clampf(p / 0.3, 0.0, 1.0) * PI)
	var strike := sin(clampf((p - 0.2) / 0.8, 0.0, 1.0) * PI)
	var arm_angle := -0.5 * windup + 1.7 * strike
	for limb: String in ["LeftArm", "RightArm"]:
		var arm: Node3D = rig[limb]
		arm.rotation.x += arm_angle
		var elbow: Node3D = rig[limb + "Elbow"]
		elbow.rotation.x = lerpf(elbow.rotation.x, 0.15, strike)
	var torso: Node3D = rig["Torso"]
	torso.rotation.x += 0.12 * windup - 0.3 * strike


## Convenience for the hit flash: white while `flashing`, original colour after.
static func flash_enemy(model: Node3D, flashing: bool) -> void:
	var material: StandardMaterial3D = model.get_meta("body_material")
	var color: Color = model.get_meta("body_color")
	material.albedo_color = Color.WHITE if flashing else color
	material.emission_enabled = flashing
	material.emission = Color.WHITE
	material.emission_energy_multiplier = 0.6


## Standard soldier robot: slender, plated in armour over visible joints. The
## pivots are here, the meshes come from Blender (same positions there: see
## PIVOTS in tools/characters/soldier.py).
static func _build_grunt(rig: Node3D, body: StandardMaterial3D, glow: StandardMaterial3D) -> Dictionary:
	var pivots := {"Rig": rig}
	var torso := _pivot(rig, "Torso", Vector3(0, 0.98, 0))
	pivots["Torso"] = torso
	pivots["Head"] = _pivot(torso, "Head", Vector3(0, 0.58, 0))
	for side: String in ["Left", "Right"]:
		var x := -1.0 if side == "Left" else 1.0
		pivots[side + "Leg"] = _pivot(rig, side + "Leg", Vector3(0.14 * x, 0.86, 0))
		pivots[side + "Knee"] = _pivot(pivots[side + "Leg"], "Knee", Vector3(0, -0.42, 0))
		pivots[side + "Arm"] = _pivot(torso, side + "Arm", Vector3(0.3 * x, 0.44, 0))
		pivots[side + "Elbow"] = _pivot(pivots[side + "Arm"], "Elbow", Vector3(0, -UPPER_ARM, 0), 0.3)
	SoldierBody.dress(pivots, body, glow)
	return {"rate": 9.0, "leg": 0.6, "knee": 0.7, "arm": 0.5, "bob": 0.04, "lean": 0.08}


## Slim sprinter: bird legs, teardrop torso leaning forward, long snout with
## swept antennae, back fins, tail and blade arms.
static func _build_runner(rig: Node3D, body: StandardMaterial3D) -> Dictionary:
	var dark := _flat(_DARK, 0.55, 0.3)
	var steel := _flat(_STEEL, 0.35, 0.6)
	var visor := _glow(Color(0.3, 0.95, 1.0), 3.0)

	for side: float in [-1.0, 1.0]:
		# Digitigrade leg: thigh forward, shin back, metatarsus forward, toe pad.
		var leg := _pivot(rig, "LeftLeg" if side < 0.0 else "RightLeg", Vector3(0.13 * side, 0.967, 0.14), 0.5)
		_ball(leg, dark, Vector3.ZERO, Vector3.ONE * 0.075)
		_ball(leg, body, Vector3(0.05 * side, 0, 0), Vector3(0.04, 0.07, 0.07))
		_ball(leg, steel, Vector3(0.09 * side, 0, 0), Vector3.ONE * 0.018, 8)
		_rod(leg, body, Vector3.ZERO, Vector3(0, -0.4, 0), 0.085, 0.05, 14, Vector3(0.8, 1, 1.15))
		_pan(leg, dark, Vector3(0.062 * side, -0.16, 0), Vector3(0.014, 0.2, 0.02))
		_rod(leg, steel, Vector3(0, -0.06, 0.085), Vector3(0, -0.38, 0.04), 0.012, 0.01, 8)
		var knee := _pivot(leg, "Knee", Vector3(0, -0.4, 0), -1.2)
		_ball(knee, dark, Vector3.ZERO, Vector3.ONE * 0.052)
		_ball(knee, steel, Vector3(0.048 * side, 0, 0), Vector3.ONE * 0.02, 8)
		_rod(knee, dark, Vector3.ZERO, Vector3(0, -0.42, 0), 0.04, 0.035)
		_ball(knee, body, Vector3(0, -0.2, 0), Vector3(0.046, 0.14, 0.058))
		var ankle := _pivot(knee, "Ankle", Vector3(0, -0.42, 0), 1.1)
		_ball(ankle, dark, Vector3.ZERO, Vector3.ONE * 0.046)
		_rod(ankle, body, Vector3.ZERO, Vector3(0, -0.27, 0), 0.05, 0.04)
		_rod(ankle, steel, Vector3(0, -0.03, 0.045), Vector3(0, -0.25, 0.04), 0.01, 0.01, 8)
		_pan(ankle, dark, Vector3(0, -0.3, -0.03), Vector3(0.14, 0.058, 0.22), Vector3(-23, 0, 0), 0.028)
		_ball(ankle, body, Vector3(0, -0.285, -0.075), Vector3(0.06, 0.03, 0.065), 12, Vector3(-23, 0, 0))

	_ball(rig, dark, Vector3(0, 0.967, 0.14), Vector3(0.17, 0.075, 0.11), 16)
	# Balancing tail with a glowing tip.
	_rod(rig, steel, Vector3(0, 0.97, 0.2), Vector3(0, 1.06, 0.36), 0.024, 0.008, 8)
	_ball(rig, visor, Vector3(0, 1.062, 0.364), Vector3.ONE * 0.017, 8)

	var torso := _pivot(rig, "Torso", Vector3(0, 1.007, 0.14), -0.55)
	_rod(torso, dark, Vector3.ZERO, Vector3(0, 0.22, 0), 0.065, 0.06)
	_ring(torso, steel, Vector3(0, 0.06, 0), 0.066, 0.01)
	_ring(torso, steel, Vector3(0, 0.115, 0), 0.066, 0.01)
	_ball(torso, body, Vector3(0, 0.32, 0), Vector3(0.19, 0.17, 0.12), 20)
	_ball(torso, body, Vector3(0, 0.3, -0.07), Vector3(0.11, 0.13, 0.07), 16)
	_pan(torso, dark, Vector3(0, 0.3, -0.136), Vector3(0.012, 0.16, 0.014))
	_rod(torso, dark, Vector3(-0.22, 0.4, 0), Vector3(0.22, 0.4, 0), 0.04, 0.04)
	# Glowing power core on the back, held by two clamps.
	_rod(torso, visor, Vector3(0, 0.22, 0.105), Vector3(0, 0.42, 0.105), 0.032, 0.032)
	_ring(torso, steel, Vector3(0, 0.26, 0.105), 0.033, 0.008)
	_ring(torso, steel, Vector3(0, 0.38, 0.105), 0.033, 0.008)
	for side: float in [-1.0, 1.0]:
		# Back fins, swept up and back.
		_ball(torso, body, Vector3(0.12 * side, 0.42, 0.2), Vector3(0.024, 0.2, 0.068), 12, Vector3(60, 0, 0))
		_ball(torso, steel, Vector3(0.13 * side, 0.385, -0.075), Vector3.ONE * 0.014, 8)
		for k in 3:
			_pan(torso, dark, Vector3(0.176 * side, 0.26 + 0.04 * k, 0.0), Vector3(0.024, 0.014, 0.08))

	# Head is levelled again (cancels the torso lean) and pushed forward.
	var head := _pivot(torso, "Head", Vector3(0, 0.5, -0.02), 0.55)
	_rod(head, dark, Vector3(0, -0.04, 0.03), Vector3(0, 0.03, -0.01), 0.045, 0.045)
	_rod(head, body, Vector3(0, 0.05, 0.1), Vector3(0, 0.05, -0.215), 0.09, 0.062, 16)
	_ball(head, visor, Vector3(0, 0.085, -0.115), Vector3(0.078, 0.036, 0.085), 16)
	_ball(head, dark, Vector3(0, 0.0, -0.1), Vector3(0.048, 0.032, 0.085))
	_pan(head, dark, Vector3(0, 0.137, 0.0), Vector3(0.016, 0.014, 0.14))
	for side: float in [-1.0, 1.0]:
		_ball(head, steel, Vector3(0.082 * side, 0.04, 0.02), Vector3.ONE * 0.02, 8)
		_rod(head, steel, Vector3(0.06 * side, 0.1, 0.05), Vector3(0.085 * side, 0.2, 0.2), 0.009, 0.004, 8)
		_ball(head, visor, Vector3(0.085 * side, 0.202, 0.203), Vector3.ONE * 0.012, 8)

	for side: float in [-1.0, 1.0]:
		var arm := _pivot(torso, "LeftArm" if side < 0.0 else "RightArm", Vector3(0.24 * side, 0.4, 0), -0.35)
		_ball(arm, body, Vector3.ZERO, Vector3.ONE * 0.07)
		_ball(arm, steel, Vector3(0.062 * side, 0, 0), Vector3.ONE * 0.016, 8)
		_rod(arm, dark, Vector3.ZERO, Vector3(0, -0.28, 0), 0.045, 0.038)
		_rod(arm, steel, Vector3(0, -0.04, 0.042), Vector3(0, -0.26, 0.036), 0.009, 0.009, 8)
		var elbow := _pivot(arm, "Elbow", Vector3(0, -0.28, 0), 0.9)
		_ball(elbow, dark, Vector3.ZERO, Vector3.ONE * 0.046)
		_rod(elbow, body, Vector3.ZERO, Vector3(0, -0.28, 0), 0.05, 0.04, 12, Vector3(0.8, 1, 1.6))
		_pan(elbow, visor, Vector3(0.036 * side, -0.13, 0), Vector3(0.012, 0.15, 0.014))
		_rod(elbow, steel, Vector3(0, -0.22, 0), Vector3(0, -0.5, 0), 0.036, 0.012, 12, Vector3(0.45, 1, 1.6))

	return {"rate": 15.0, "leg": 0.75, "knee": 0.6, "arm": 0.7, "bob": 0.05, "lean": 0.15}


## Heavy unit: short legs, barrel chest with layered plates, domed pauldrons,
## tiny sunken head, oversized forearms and fists, exhaust stacks.
static func _build_brute(rig: Node3D, body: StandardMaterial3D) -> Dictionary:
	var dark := _flat(_DARK, 0.55, 0.3)
	var steel := _flat(_STEEL, 0.35, 0.6)
	var visor := _glow(Color(1.0, 0.12, 0.05), 2.5)

	for side: float in [-1.0, 1.0]:
		var leg := _pivot(rig, "LeftLeg" if side < 0.0 else "RightLeg", Vector3(0.17 * side, 0.62, 0.02))
		_ball(leg, dark, Vector3.ZERO, Vector3.ONE * 0.11, 16)
		_rod(leg, dark, Vector3.ZERO, Vector3(0, -0.29, 0), 0.105, 0.09, 16)
		_ball(leg, body, Vector3(0.02 * side, -0.13, -0.05), Vector3(0.1, 0.13, 0.08), 16)
		_rod(leg, steel, Vector3(-0.055, -0.04, 0.09), Vector3(-0.055, -0.27, 0.1), 0.016, 0.014, 8)
		_rod(leg, steel, Vector3(0.055, -0.04, 0.09), Vector3(0.055, -0.27, 0.1), 0.016, 0.014, 8)
		var knee := _pivot(leg, "Knee", Vector3(0, -0.3, 0))
		_ball(knee, dark, Vector3.ZERO, Vector3.ONE * 0.09)
		_ball(knee, body, Vector3(0, 0.0, -0.085), Vector3(0.085, 0.09, 0.06))
		_ball(knee, steel, Vector3(0, 0, -0.142), Vector3.ONE * 0.02, 8)
		_rod(knee, body, Vector3(0, -0.01, 0), Vector3(0, -0.26, 0), 0.105, 0.135, 18, Vector3.ONE, 0.04)
		_ring(knee, dark, Vector3(0, -0.19, 0), 0.127, 0.013)
		_ball(knee, steel, Vector3(-0.06, -0.19, -0.118), Vector3.ONE * 0.016, 8)
		_ball(knee, steel, Vector3(0.06, -0.19, -0.118), Vector3.ONE * 0.016, 8)
		_pan(knee, dark, Vector3(0, -0.275, -0.04), Vector3(0.26, 0.09, 0.38), Vector3.ZERO, 0.042)
		_ball(knee, body, Vector3(0, -0.262, -0.165), Vector3(0.11, 0.05, 0.07))

	_pan(rig, dark, Vector3(0, 0.68, 0.02), Vector3(0.44, 0.18, 0.3), Vector3.ZERO, 0.085)
	_ball(rig, body, Vector3(0, 0.66, -0.1), Vector3(0.1, 0.09, 0.06))
	_ball(rig, steel, Vector3(0, 0.67, -0.158), Vector3.ONE * 0.018, 8)

	var torso := _pivot(rig, "Torso", Vector3(0, 0.74, 0.02), -0.12)
	_rod(torso, dark, Vector3(0, -0.03, 0), Vector3(0, 0.24, 0), 0.16, 0.19, 18)
	_ring(torso, steel, Vector3(0, 0.05, 0), 0.172, 0.014)
	_ring(torso, steel, Vector3(0, 0.12, 0), 0.18, 0.014)
	_ball(torso, body, Vector3(0, 0.46, -0.01), Vector3(0.235, 0.26, 0.24), 28)
	_ball(torso, body, Vector3(0, 0.25, -0.12), Vector3(0.13, 0.09, 0.075), 16)
	_ring(torso, dark, Vector3(0, 0.68, -0.05), 0.13, 0.035)
	# Reactor behind a grille.
	_ball(torso, visor, Vector3(0, 0.38, -0.218), Vector3(0.075, 0.058, 0.035), 16)
	_ring(torso, steel, Vector3(0, 0.38, -0.224), 0.078, 0.016, Vector3.BACK, Vector3(1, 1, 0.8))
	for k in 3:
		_pan(torso, dark, Vector3(0, 0.355 + 0.025 * k, -0.25), Vector3(0.12, 0.01, 0.012))
	for side: float in [-1.0, 1.0]:
		# Layered chest slabs with bolts.
		_ball(torso, steel, Vector3(0.15 * side, 0.6, -0.2), Vector3.ONE * 0.017, 8)
		_ball(torso, steel, Vector3(0.17 * side, 0.52, -0.19), Vector3.ONE * 0.017, 8)
		# Exhaust stacks with rounded rims.
		_rod(torso, dark, Vector3(0.13 * side, 0.76, 0.14), Vector3(0.13 * side, 1.02, 0.16), 0.052, 0.04, 12, Vector3.ONE, 0.012)
		_ring(torso, steel, Vector3(0.13 * side, 1.01, 0.159), 0.038, 0.011)
		_ring(torso, steel, Vector3(0.13 * side, 0.88, 0.149), 0.047, 0.008)
	_ball(torso, body, Vector3(0, 0.56, -0.13), Vector3(0.21, 0.115, 0.11), 24)
	# Hump behind the head, with vents.
	_ball(torso, body, Vector3(0, 0.72, 0.08), Vector3(0.2, 0.13, 0.17), 20)
	_pan(torso, steel, Vector3(0, 0.7, 0.238), Vector3(0.18, 0.02, 0.02))
	_pan(torso, steel, Vector3(0, 0.745, 0.238), Vector3(0.16, 0.02, 0.02))

	var head := _pivot(torso, "Head", Vector3(0, 0.67, -0.16), 0.12)
	_ball(head, dark, Vector3(0, 0.07, -0.03), Vector3(0.105, 0.09, 0.105), 18)
	_ball(head, visor, Vector3(0, 0.08, -0.06), Vector3(0.086, 0.028, 0.086), 16)
	_ball(head, body, Vector3(0, 0.125, -0.035), Vector3(0.1, 0.042, 0.1), 16)
	_ball(head, steel, Vector3(0, 0.02, -0.085), Vector3(0.06, 0.035, 0.05))
	_ball(head, steel, Vector3(-0.1, 0.07, -0.02), Vector3.ONE * 0.022, 8)
	_ball(head, steel, Vector3(0.1, 0.07, -0.02), Vector3.ONE * 0.022, 8)

	for side: float in [-1.0, 1.0]:
		var arm := _pivot(torso, "LeftArm" if side < 0.0 else "RightArm", Vector3(0.3 * side, 0.58, -0.02), 0.12)
		_ball(arm, dark, Vector3.ZERO, Vector3.ONE * 0.085)
		_ball(arm, body, Vector3(0, 0.05, 0), Vector3(0.095, 0.14, 0.2), 20)
		_ball(arm, body, Vector3(0, -0.04, 0), Vector3(0.09, 0.1, 0.165), 16)
		_ball(arm, steel, Vector3(0.062 * side, 0.12, -0.1), Vector3.ONE * 0.016, 8)
		_ball(arm, steel, Vector3(0.062 * side, 0.12, 0.1), Vector3.ONE * 0.016, 8)
		_ball(arm, steel, Vector3(0.075 * side, -0.04, 0.0), Vector3.ONE * 0.016, 8)
		_rod(arm, dark, Vector3(0, -0.05, 0), Vector3(0, -0.29, 0), 0.07, 0.065)
		_rod(arm, steel, Vector3(0, -0.09, 0.07), Vector3(0, -0.27, 0.075), 0.014, 0.012, 8)
		var elbow := _pivot(arm, "Elbow", Vector3(0, -0.3, 0), 0.25)
		_ball(elbow, dark, Vector3.ZERO, Vector3.ONE * 0.075)
		_rod(elbow, body, Vector3(0, -0.01, 0), Vector3(0, -0.34, 0), 0.075, 0.095, 18, Vector3(1, 1, 1.25), 0.035)
		_ball(elbow, body, Vector3(0, -0.16, -0.07), Vector3(0.07, 0.12, 0.07))
		_ring(elbow, dark, Vector3(0, -0.29, 0), 0.085, 0.01, Vector3.UP, Vector3(1, 1, 1.25))
		for k in 3:
			_pan(elbow, dark, Vector3(0, -0.09 - 0.04 * k, 0.1), Vector3(0.09, 0.014, 0.024))
		_pan(elbow, dark, Vector3(0, -0.42, 0), Vector3(0.17, 0.14, 0.21), Vector3.ZERO, 0.062)
		for k in 3:
			_ball(elbow, steel, Vector3(-0.05 + 0.05 * k, -0.465, -0.075), Vector3.ONE * 0.028, 8)

	return {"rate": 6.0, "leg": 0.45, "knee": 0.5, "arm": 0.3, "bob": 0.05, "lean": 0.1}


# --------------------------------------------------------------- helpers ----

static func _flat(color: Color, roughness := 0.5, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


static func _glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


static func _place(parent: Node3D, mesh: Mesh, material: Material, xform: Transform3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.transform = xform
	parent.add_child(instance)
	return instance


static func _euler(rotation_deg: Vector3) -> Basis:
	return Basis.from_euler(rotation_deg * (PI / 180.0))


## Ellipsoid: a sphere with the given radii.
static func _ball(parent: Node3D, material: Material, at: Vector3, radii: Vector3,
		segments := 12, rotation_deg := Vector3.ZERO) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	var radial := maxi(roundi(segments * _detail), 10)
	mesh.radial_segments = radial
	mesh.rings = radial / 2
	return _place(parent, mesh, material, Transform3D(_euler(rotation_deg) * Basis.from_scale(radii), at))


## Tapered cylinder from one point to another with rounded rims. By default the
## ends are fully domed (capsule-like); pass a small `bevel` for a flat end
## with a rounded rim. `squash` flattens the cross-section.
static func _rod(parent: Node3D, material: Material, from: Vector3, to: Vector3,
		radius_from: float, radius_to: float, segments := 12, squash := Vector3.ONE,
		bevel := -1.0) -> MeshInstance3D:
	var radial := maxi(roundi(segments * _detail), 10)
	var mesh := _rounded_cylinder(radius_from, radius_to, from.distance_to(to), radial, bevel)
	var basis := _basis_to(to - from) * Basis.from_scale(squash)
	return _place(parent, mesh, material, Transform3D(basis, (from + to) * 0.5))


## Rounded box ("panel"). The default bevel makes thin strips fully rounded.
static func _pan(parent: Node3D, material: Material, at: Vector3, size: Vector3,
		rotation_deg := Vector3.ZERO, bevel := -1.0) -> MeshInstance3D:
	var radius := bevel if bevel >= 0.0 else minf(size.x, minf(size.y, size.z)) * 0.45
	var quality := 3 if radius < 0.012 else 6
	return _place(parent, _rounded_box(size, radius, quality), material, Transform3D(_euler(rotation_deg), at))


## Torus around `axis`; `scale` is applied in the ring's own space (Y = axis).
static func _ring(parent: Node3D, material: Material, at: Vector3, radius: float, tube: float,
		axis := Vector3.UP, scale := Vector3.ONE) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - tube
	mesh.outer_radius = radius + tube
	mesh.rings = roundi(24 * _detail)
	mesh.ring_segments = roundi(10 * _detail)
	return _place(parent, mesh, material, Transform3D(_basis_to(axis) * Basis.from_scale(scale), at))


## Basis whose Y axis points along `direction`.
static func _basis_to(direction: Vector3) -> Basis:
	var d := direction.normalized()
	if d.y < -0.9999:
		return Basis(Vector3.RIGHT, PI)
	if d.y > 0.9999:
		return Basis.IDENTITY
	return Basis(Quaternion(Vector3.UP, d))


## Lathed cylinder along Y (bottom radius at -Y) whose two rims are rounded
## with `bevel` (negative: as round as possible, i.e. domed ends).
static func _rounded_cylinder(radius_bottom: float, radius_top: float, height: float,
		segments := 12, bevel := -1.0) -> ArrayMesh:
	var limit := minf(minf(radius_bottom, radius_top), height * 0.5)
	var b := limit if bevel < 0.0 else minf(bevel, limit)
	var slope := atan2(radius_bottom - radius_top, height)
	var steps := 5
	var points: Array[Vector2] = [Vector2(0, -height * 0.5)]
	var normals: Array[Vector2] = [Vector2(0, -1)]
	for k in steps + 1:
		var angle := lerpf(-PI * 0.5, slope, float(k) / steps)
		var n := Vector2(cos(angle), sin(angle))
		points.append(Vector2(radius_bottom - b, -height * 0.5 + b) + n * b)
		normals.append(n)
	for k in steps + 1:
		var angle := lerpf(slope, PI * 0.5, float(k) / steps)
		var n := Vector2(cos(angle), sin(angle))
		points.append(Vector2(radius_top - b, height * 0.5 - b) + n * b)
		normals.append(n)
	points.append(Vector2(0, height * 0.5))
	normals.append(Vector2(0, 1))

	var vertices := PackedVector3Array()
	var vertex_normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in points.size():
		for i in segments:
			var phi := TAU * i / segments
			var c := cos(phi)
			var s := sin(phi)
			vertices.append(Vector3(points[j].x * c, points[j].y, points[j].x * s))
			vertex_normals.append(Vector3(normals[j].x * c, normals[j].y, normals[j].x * s))
	for j in points.size() - 1:
		for i in segments:
			var i2 := (i + 1) % segments
			var a0 := j * segments + i
			var a1 := j * segments + i2
			var c0 := (j + 1) * segments + i
			var c1 := (j + 1) * segments + i2
			indices.append_array([a0, a1, c0, a1, c1, c0])
	return _array_mesh(vertices, vertex_normals, indices)


## Box whose edges and corners are all rounded with `radius` (smooth normals).
## Built as a sphere cut in eight and pulled apart towards the box corners.
static func _rounded_box(size: Vector3, radius: float, quality := 3) -> ArrayMesh:
	var r := minf(radius, minf(size.x, minf(size.y, size.z)) * 0.5)
	var inner := size * 0.5 - Vector3.ONE * r
	var lon := quality * 4
	var lat := quality * 2
	var vertices := PackedVector3Array()
	var vertex_normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for j in lat:
		var theta := (j + 0.5) * PI / lat
		for i in lon:
			var phi := (i + 0.5) * TAU / lon
			var d := Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi))
			vertices.append(Vector3(signf(d.x) * inner.x, signf(d.y) * inner.y, signf(d.z) * inner.z) + d * r)
			vertex_normals.append(d)
	var cap_y := inner.y + r * cos(0.5 * PI / lat)
	var top := vertices.size()
	vertices.append(Vector3(0, cap_y, 0))
	vertex_normals.append(Vector3.UP)
	var bottom := vertices.size()
	vertices.append(Vector3(0, -cap_y, 0))
	vertex_normals.append(Vector3.DOWN)
	for i in lon:
		var i2 := (i + 1) % lon
		indices.append_array([top, i, i2])
		indices.append_array([bottom, (lat - 1) * lon + i2, (lat - 1) * lon + i])
		for j in lat - 1:
			var a0 := j * lon + i
			var a1 := j * lon + i2
			var c0 := (j + 1) * lon + i
			var c1 := (j + 1) * lon + i2
			indices.append_array([a0, c0, a1, a1, c0, c1])
	return _array_mesh(vertices, vertex_normals, indices)


static func _array_mesh(vertices: PackedVector3Array, normals: PackedVector3Array,
		indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Merges, under every node, the direct MeshInstance3D children that share a
## material into a single mesh. Pivots stay separate nodes, so the model
## animates exactly as before with far fewer draw calls.
static func _merge(node: Node3D) -> void:
	var groups: Dictionary = {}
	for child: Node in node.get_children():
		if child is MeshInstance3D:
			var instance: MeshInstance3D = child
			if not groups.has(instance.material_override):
				groups[instance.material_override] = []
			var group: Array = groups[instance.material_override]
			group.append(instance)
		elif child is Node3D:
			_merge(child)
	for material: Material in groups:
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var indices := PackedInt32Array()
		var parts: Array = groups[material]
		for part: MeshInstance3D in parts:
			var arrays := part.mesh.surface_get_arrays(0)
			var part_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var part_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var part_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var xform := part.transform
			# Normals need the inverse transpose because parts can be squashed.
			var normal_basis := xform.basis.inverse().transposed()
			var offset := vertices.size()
			for v in part_vertices.size():
				vertices.append(xform * part_vertices[v])
				normals.append((normal_basis * part_normals[v]).normalized())
			for index: int in part_indices:
				indices.append(offset + index)
			node.remove_child(part)
			part.free()
		_place(node, _array_mesh(vertices, normals, indices), material, Transform3D.IDENTITY)


## Animation pivot. Its rest rotation around X is kept in the "rest_x" meta so
## the animation can offset from it.
static func _pivot(parent: Node3D, pivot_name: String, at: Vector3, rest_x := 0.0) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = pivot_name
	pivot.position = at
	pivot.rotation.x = rest_x
	pivot.set_meta("rest_x", rest_x)
	parent.add_child(pivot)
	return pivot


## A weapon for a body to hold (no first-person hand), named "Weapon" so that
## a corpse drops it. Empty for the bomb, which the hands hold on their own.
static func build_held_weapon(kind: String) -> Node3D:
	if kind == "bomb":
		var none := Node3D.new()
		none.name = "Weapon"
		none.add_child(Marker3D.new())
		none.get_child(0).name = "Muzzle"
		return none
	var gun := build_weapon(kind)
	gun.set_meta("kind", kind)
	var hand := gun.get_node_or_null("Hand")
	if hand:
		hand.free()
	return gun


## The arms on the weapon held against the chest (`gun`, a child of the
## torso): the right hand on the grip, the left one under the front.
## `throw` (0 to 1) swings the left arm from behind the head to the front.
static func hold_weapon(rig: Dictionary, gun: Node3D, kind: String, throw := -1.0) -> void:
	var hold: Dictionary = HOLD[kind]
	gun.position = hold.at
	gun.visible = true
	var grip: Vector3 = gun.position + gun.basis * Vector3(0, -0.065, 0.02)
	reach(rig["RightArm"], rig["RightArmElbow"], grip, 1.0)
	if hold.has("support"):
		reach(rig["LeftArm"], rig["LeftArmElbow"], gun.position + gun.basis * hold.support, -1.0)
	if throw >= 0.0:
		var hand := Vector3(-0.25, 0.8, 0.15).lerp(Vector3(-0.15, 0.45, -0.5), clampf(throw * 1.6 - 0.3, 0.0, 1.0))
		reach(rig["LeftArm"], rig["LeftArmElbow"], hand, -1.0)


## Kneeling, blended over the walk cycle by `amount` (0 to 1): down on the
## left knee when still, a low crouched walk when moving.
static func kneel(rig: Dictionary, amount: float, move_ratio: float, time: float) -> void:
	var k := smoothstep(0.0, 1.0, amount)
	var m := clampf(move_ratio, 0.0, 1.0)
	var swing := sin(time * 7.0) * m
	var lift := cos(time * 7.0) * m
	# Still: left knee on the ground, right foot planted ahead.
	var still := [-0.15, -1.45, 1.45, -1.5, -0.36]
	# Moving: both thighs forward, stepping in turn.
	var walk := [0.85 + swing * 0.35, -1.45 - maxf(lift, 0.0) * 0.3, 0.85 - swing * 0.35, -1.45 - maxf(-lift, 0.0) * 0.3, -0.3]
	var pose := []
	for i in 5:
		pose.append(lerpf(still[i], walk[i], m))
	rig["LeftLeg"].rotation.x = lerpf(rig["LeftLeg"].rotation.x, pose[0], k)
	rig["LeftLegKnee"].rotation.x = lerpf(rig["LeftLegKnee"].rotation.x, pose[1], k)
	rig["RightLeg"].rotation.x = lerpf(rig["RightLeg"].rotation.x, pose[2], k)
	rig["RightLegKnee"].rotation.x = lerpf(rig["RightLegKnee"].rotation.x, pose[3], k)
	rig["Rig"].position.y = lerpf(rig["Rig"].position.y, pose[4], k)
	rig["Torso"].rotation.x = lerpf(rig["Torso"].rotation.x, -0.15 * m, k)


## Planting: down on the left knee, the bomb on the right thigh, the right
## index typing on its keypad (`keypad`, world space) and the left hand
## holding it. `side` is the body's right, `time` drives the typing.
static func kneel_and_type(rig: Dictionary, keypad: Vector3, side: Vector3, time: float) -> void:
	rig["Rig"].position.y = -0.36
	rig["LeftLeg"].rotation = Vector3(-0.15, 0, 0)
	rig["LeftLegKnee"].rotation = Vector3(-1.45, 0, 0)
	rig["RightLeg"].rotation = Vector3(1.45, 0, 0)
	rig["RightLegKnee"].rotation = Vector3(-1.5, 0, 0)
	var torso: Node3D = rig["Torso"]
	torso.rotation = Vector3(-0.35, 0, 0)
	var to_torso := torso.global_transform.affine_inverse()
	var tap := maxf(sin(time * 15.0), 0.0)
	var key: Vector3 = keypad + Vector3(randf_range(-0.004, 0.004), 0.02 + 0.04 * tap, 0)
	reach(rig["RightArm"], rig["RightArmElbow"], to_torso * key, 1.0)
	reach(rig["LeftArm"], rig["LeftArmElbow"], to_torso * (keypad - side * 0.14 + Vector3(0, -0.03, 0)), -1.0)


## Two-bone arm: turns the shoulder and bends the elbow so that the hand ends
## at `target` (in the torso's space), the elbow pointing down and outwards.
static func reach(arm: Node3D, elbow: Node3D, target: Vector3, side: float) -> void:
	var shoulder := arm.position
	var to := target - shoulder
	var distance := clampf(to.length(), 0.05, UPPER_ARM + FOREARM - 0.002)
	var dir := to.normalized()
	var cos_shoulder := (UPPER_ARM * UPPER_ARM + distance * distance - FOREARM * FOREARM) / (2.0 * UPPER_ARM * distance)
	var opening := acos(clampf(cos_shoulder, -1.0, 1.0))
	var pole := Vector3(side * 0.7, -1.0, 0.3)
	var away := pole - dir * pole.dot(dir)
	if away.length() < 0.001:
		away = Vector3(side, 0, 0)
	away = away.normalized()
	var upper := dir * cos(opening) + away * sin(opening)
	var fore := (shoulder + dir * distance - (shoulder + upper * UPPER_ARM)).normalized()
	# The arm's -Y runs along the upper arm; the elbow folds towards its -Z.
	var bend := fore - upper * fore.dot(upper)
	var z := -bend.normalized() if bend.length() > 0.001 else Vector3.BACK
	var y := -upper
	arm.basis = Basis(y.cross(z), y, z)
	elbow.basis = Basis(Vector3.RIGHT, upper.angle_to(fore))


## Puts every visible part of `node` on these render layers.
static func set_layers(node: Node, layers: int) -> void:
	if node is VisualInstance3D:
		node.layers = layers
	for child: Node in node.get_children():
		set_layers(child, layers)


static func _set_x(pivot: Node3D, offset: float) -> void:
	var rest: float = pivot.get_meta("rest_x", 0.0)
	pivot.rotation.x = rest + offset


static func _mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		found.append(node)
	for child: Node in node.get_children():
		found.append_array(_mesh_instances(child))
	return found
