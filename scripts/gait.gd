extends RefCounted
## How the soldiers' legs move: each foot aims for a spot on the ground, the
## hip, knee and ankle follow.
##
## A foot on the ground travels backwards as fast as the body goes forwards,
## whatever the direction, then lifts and steps ahead. Forwards and backwards
## the legs take turns. Sideways the hips turn a little that way and the feet
## do a side shuffle: the leading foot opens, the other one closes up behind
## it without crossing. In between, the two blend.
##
## Lengths are those of the soldier's rig (see _build_grunt() in models.gd).

const THIGH := 0.42
const SHIN := 0.366
const HIP := Vector3(0.14, 0.86, 0.0)
const ANKLE_HEIGHT := 0.074
## From the ankle to the tip of the toes and to the heel.
const TOE := 0.186
const HEEL := 0.082

const RUN := 4.2
## Furthest a foot goes ahead of the hip, then behind it: running, sideways, backwards.
const REACH := 0.42
const SIDE_REACH := 0.33
const BACK_REACH := 0.38
## How far the hips turn towards where a side step goes (radians).
const HIP_TURN := 0.42
const CROUCH_DROP := 0.25
const KNEEL_DROP := 0.36


## Call every physics frame. `velocity`: in the body's own space. `crouch`:
## 0 standing, 1 crouched. Then the arms can take the weapon.
static func advance(model: Node3D, delta: float, velocity: Vector3, crouch := 0.0, airborne := false) -> void:
	var rig: Dictionary = model.get_meta("rig")
	if not model.has_meta("gait"):
		model.set_meta("gait", {"phase": randf(), "move": Vector2.ZERO, "air": 0.0, "time": randf() * 10.0})
	var gait: Dictionary = model.get_meta("gait")
	# Starts, stops and changes of direction take a moment.
	var move: Vector2 = gait.move
	move = move.lerp(Vector2(velocity.x, velocity.z), 1.0 - exp(-14.0 * delta))
	gait.move = move
	gait.air = move_toward(gait.air, 1.0 if airborne else 0.0, delta * 7.0)
	gait.time += delta
	var air := smoothstep(0.0, 1.0, gait.air)
	var low := smoothstep(0.0, 1.0, crouch)
	var speed := move.length()
	var going := smoothstep(0.0, 1.0, speed)  # 0 standing still, 1 stepping
	var pace := clampf(speed / RUN, 0.0, 1.0)
	var heading := move / maxf(speed, 0.001)

	# The hips turn towards a side step (away from it when backing off), the
	# chest keeps facing ahead.
	var turn := -HIP_TURN * heading.x * going * clampf(1.0 - 4.0 * maxf(heading.y, 0.0), -1.0, 1.0)
	var way := heading.rotated(turn)  # the heading, seen from the hips
	var ahead := -way.y
	var sideways := clampf(way.x * 1.12, -1.0, 1.0)
	var side := absf(sideways)

	var cycle := lerpf(0.95, 0.56, pace) * lerpf(1.0, 0.78, side) * lerpf(1.0, 0.85, low)
	cycle *= sqrt(RUN / maxf(speed, RUN))  # faster still: quicker steps
	var planted := lerpf(0.6, 0.36, pace) * clampf(remap(speed, RUN, 6.0, 1.0, 0.83), 0.8, 1.0)  # share of the cycle a foot spends on the ground
	var limit := lerpf(REACH if ahead >= 0.0 else BACK_REACH, SIDE_REACH, side)
	var reach := minf(speed * planted * cycle / 2.0, limit) * (1.0 - air)
	gait.phase = fposmod(gait.phase + delta / cycle * going, 1.0)

	# Half a cycle between the feet forwards, much less sideways: the one on the
	# side you go to first, the other right after.
	var phases := {"Left": fposmod(gait.phase + 0.5 + 0.35 * sideways, 1.0), "Right": gait.phase}
	var feet := {}
	var pitches := {}
	var support := 0.0
	for leg: String in phases:
		var out := -1.0 if leg == "Left" else 1.0
		var at: float = phases[leg]
		var along: float
		var lift := 0.0
		var pitch: float  # toes up
		if at < planted:
			var k := at / planted
			along = 1.0 - 2.0 * k
			support = maxf(support, sin(k * PI))
			# Lands on the heel, leaves from the toes (the other way round backwards).
			pitch = 0.22 * smoothstep(0.35, 0.0, k) - 0.6 * smoothstep(0.55, 1.0, k)
		else:
			var k := (at - planted) / (1.0 - planted)
			along = -cos(k * PI)
			lift = sin(k * PI)
			pitch = lerpf(-0.6, 0.22, smoothstep(0.1, 0.9, k))
		pitch *= ahead if ahead >= 0.0 else 0.4 * ahead
		pitch *= pace * (1.0 - side * 0.6)
		var height := lerpf(0.05, lerpf(0.17, 0.09, side), pace) * lerpf(1.0, 0.7, low)
		var foot := Vector3(out * (0.02 + 0.03 * side * going + 0.03 * low), 0.0, 0.0)
		foot += Vector3(way.x, 0.0, way.y) * along * reach
		# The heel comes up behind while the leg swings through.
		foot.z += lift * 0.1 * pace * maxf(ahead, 0.0)
		foot.y = lift * height * going
		# In the air: legs gathered, one ahead of the other.
		foot = foot.lerp(Vector3(out * 0.03, 0.2 if leg == "Left" else 0.1, -0.14 if leg == "Left" else 0.12), air)
		pitch = lerpf(pitch, -0.35, air)
		feet[leg] = foot
		pitches[leg] = pitch

	var hips: Node3D = rig["Rig"]
	var drop := 0.012 + 0.05 * pace + 0.035 * side * pace + 0.04 * support * pace
	drop = lerpf(drop, CROUCH_DROP + 0.02 * support, low) * (1.0 - air) + 0.02 * air
	hips.position.y = -drop
	hips.rotation = Vector3(0.0, turn, 0.0)
	for leg: String in feet:
		_place_foot(rig, leg, feet[leg], pitches[leg], drop)

	# The chest leans into the run, or over the leading foot.
	var time: float = gait.time
	var idle := sin(time * 2.0) * (1.0 - going)
	var swing := sin(TAU * (gait.phase - planted / 2.0)) * pace * (1.0 - side)
	var torso: Node3D = rig["Torso"]
	torso.rotation = Vector3(heading.y * pace * (0.13 if heading.y < 0.0 else 0.05) - 0.08 * low * going + idle * 0.015,
		-turn + swing * 0.08, -heading.x * pace * 0.07)
	var head: Node3D = rig["Head"]
	head.rotation = Vector3(head.get_meta("rest_x", 0.0), -swing * 0.08, heading.x * pace * 0.05)
	for arm: String in ["Left", "Right"]:
		var out := -1.0 if arm == "Left" else 1.0
		var forward := swing * out * signf(ahead)
		rig[arm + "Arm"].rotation = Vector3(forward * 0.5 + idle * 0.03, 0.0, 0.1 * side * pace * out)
		var elbow: Node3D = rig[arm + "ArmElbow"]
		elbow.rotation = Vector3(elbow.get_meta("rest_x", 0.0) + pace * 0.5 + maxf(forward, 0.0) * 0.3, 0.0, 0.0)

	# Crouched and still: down on the left knee, the right foot planted ahead.
	var down := low * (1.0 - going)
	if down > 0.0:
		hips.position.y = lerpf(hips.position.y, -KNEEL_DROP, down)
		_bend(rig, "Left", -0.15, -1.45, 0.0, down)
		_bend(rig, "Right", 1.45, -1.5, 0.05, down)


## Brings the ankle over `foot` (from its place at rest, feet together under
## the hips), the sole tilted by `pitch` but never through the ground.
static func _place_foot(rig: Dictionary, leg: String, foot: Vector3, pitch: float, drop: float) -> void:
	var sole := ANKLE_HEIGHT * cos(pitch) + (HEEL * sin(pitch) if pitch > 0.0 else -TOE * sin(pitch))
	var target := foot + Vector3(0.0, sole - HIP.y + drop, 0.0)
	var distance := clampf(target.length(), 0.2, THIGH + SHIN - 0.002)
	var dir := target.normalized()
	var opening := acos(clampf((THIGH * THIGH + distance * distance - SHIN * SHIN) / (2.0 * THIGH * distance), -1.0, 1.0))
	# The knee points ahead, slightly outwards.
	var pole := Vector3(-0.12 if leg == "Left" else 0.12, 0.0, -1.0)
	var knee_way := (pole - dir * pole.dot(dir)).normalized()
	var thigh := dir * cos(opening) + knee_way * sin(opening)
	var shin := (dir * distance - thigh * THIGH).normalized()
	var y := -thigh
	var z := -(knee_way - thigh * knee_way.dot(thigh)).normalized()
	var hip: Node3D = rig[leg + "Leg"]
	var knee: Node3D = rig[leg + "LegKnee"]
	var ankle: Node3D = rig[leg + "LegFoot"]
	hip.basis = Basis(y.cross(z), y, z)
	knee.basis = Basis(Vector3.RIGHT, -thigh.angle_to(shin))
	ankle.basis = (hip.basis * knee.basis).inverse() * Basis(Vector3.RIGHT, pitch)


static func _bend(rig: Dictionary, leg: String, hip: float, knee: float, ankle: float, weight: float) -> void:
	var pose := {"Leg": hip, "LegKnee": knee, "LegFoot": ankle}
	for joint: String in pose:
		var node: Node3D = rig[leg + joint]
		node.quaternion = node.quaternion.slerp(Quaternion(Vector3.RIGHT, pose[joint]), weight)
