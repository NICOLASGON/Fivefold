extends Control
## Crosshair at the centre of the screen, with a dark outline so it stays
## visible on any background, and a hit marker (X) that flashes on hits:
## white for a body hit, red and bigger for a headshot.

@export var color := Color.WHITE
@export var outline_color := Color(0, 0, 0, 0.85)
@export var arm_length := 12.0
@export var gap := 5.0:
	set(value):
		if absf(value - gap) > 0.2:
			gap = value
			queue_redraw()
@export var thickness := 3.0
@export var dot_radius := 2.0

const HIT_TIME := 0.18
const HEADSHOT_TIME := 0.35

var _hit_left := 0.0
## The cross itself (hidden for the sniper: no aiming help outside the scope).
## Hit markers are drawn either way.
var show_cross := true:
	set(value):
		show_cross = value
		queue_redraw()
var _hit_duration := HIT_TIME
var _headshot := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func show_hit(headshot: bool) -> void:
	_headshot = headshot
	_hit_duration = HEADSHOT_TIME if headshot else HIT_TIME
	_hit_left = _hit_duration
	queue_redraw()


func _process(delta: float) -> void:
	if _hit_left > 0.0:
		_hit_left = maxf(_hit_left - delta, 0.0)
		queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var arms := [
		[Vector2(-gap - arm_length, 0), Vector2(-gap, 0)],
		[Vector2(gap, 0), Vector2(gap + arm_length, 0)],
		[Vector2(0, -gap - arm_length), Vector2(0, -gap)],
		[Vector2(0, gap), Vector2(0, gap + arm_length)],
	]
	# Outline first, then the white crosshair on top.
	if show_cross:
		for arm: Array in arms:
			var direction: Vector2 = (arm[1] - arm[0]).normalized()
			draw_line(c + arm[0] - direction, c + arm[1] + direction, outline_color, thickness + 2.0)
		draw_circle(c, dot_radius + 1.0, outline_color)
		for arm: Array in arms:
			draw_line(c + arm[0], c + arm[1], color, thickness)
		draw_circle(c, dot_radius, color)

	if _hit_left > 0.0:
		var fade := _hit_left / _hit_duration
		var marker_color := Color(1, 0.2, 0.2, fade) if _headshot else Color(1, 1, 1, fade)
		var inner := 9.0 if _headshot else 7.0
		var outer := 22.0 if _headshot else 15.0
		for diagonal: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var d := diagonal.normalized()
			draw_line(c + d * inner, c + d * outer, Color(0, 0, 0, 0.8 * fade), thickness + 2.0)
			draw_line(c + d * inner, c + d * outer, marker_color, thickness)
