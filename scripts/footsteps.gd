extends RefCounted
## The noise a body makes on the ground: a step every couple of metres when it
## runs, and a thud when it lands. Walking slowly or kneeling makes none.
## Worked out on each machine from how the body moves: nothing to send.

## Above this speed (m/s) you are heard.
const QUIET_SPEED := 3.7
const STRIDE := 2.1
## Falling at least this fast makes noise on landing.
const LANDING_SPEED := 4.2
## How far away the sound can be heard, and how far the AI soldiers notice it.
const REACH := 26.0
const NOTICED := 13.0

var _run := 0.0
var _falling := false


## Every physics frame. `own`: it is you, heard from inside.
func advance(body: Node3D, moving: Vector3, grounded: bool, delta: float, own := false) -> void:
	if moving.y < -LANDING_SPEED:
		_falling = true
	elif _falling and grounded and moving.y > -1.0:
		_falling = false
		_run = 0.0
		_sound(body, own, 0.75)
		return
	var speed := Vector2(moving.x, moving.z).length()
	if speed < QUIET_SPEED:
		# Forgotten little by little: zigzagging is no way to run in silence.
		_run = move_toward(_run, STRIDE * 0.5, delta * 3.0)
		return
	if not grounded:
		return
	_run += speed * delta
	if _run >= STRIDE:
		_run -= STRIDE
		_sound(body, own, randf_range(0.92, 1.1))


func _sound(body: Node3D, own: bool, pitch: float) -> void:
	if own:
		Sfx.play("step", pitch)
	else:
		Sfx.play_at("step", body.global_position, pitch, REACH, 5.0)
	if not Net.is_authority():
		return
	for soldier: Node3D in body.get_tree().get_nodes_in_group("soldiers"):
		if soldier.has_method("hear") and soldier.team != body.team \
				and soldier.global_position.distance_to(body.global_position) < NOTICED:
			soldier.hear(body.global_position)
