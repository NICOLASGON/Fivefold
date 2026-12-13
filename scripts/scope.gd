extends Control
## Sniper scope overlay: black all around a round lens, with a fine reticle
## (cross with a gap and a dot in the middle) and range ticks.

const LINE := Color(0, 0, 0, 0.9)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	visible = false


func _draw() -> void:
	var view := size
	var center := view / 2.0
	var radius := view.y * 0.46
	# Black mask: a very thick ring around the lens covers everything outside it.
	var far := view.length()
	draw_arc(center, radius + far / 2.0, 0.0, TAU, 160, Color.BLACK, far)
	# Slight vignette inside the rim.
	for i in 6:
		draw_arc(center, radius - i * 4.0, 0.0, TAU, 160, Color(0, 0, 0, 0.35 - i * 0.05), 4.0)
	draw_arc(center, radius, 0.0, TAU, 160, Color(0.1, 0.1, 0.1), 3.0)
	# Reticle: thick posts from the rim, thin lines near the centre.
	var gap := 14.0
	for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(center + dir * radius, center + dir * radius * 0.45, LINE, 5.0)
		draw_line(center + dir * radius * 0.45, center + dir * gap, LINE, 1.5)
	draw_circle(center, 2.0, LINE)  # aiming point
	# Range ticks on the lower post and the horizontal line.
	for k in range(1, 5):
		var d := radius * 0.09 * k
		draw_line(center + Vector2(-6, d), center + Vector2(6, d), LINE, 1.5)
		draw_line(center + Vector2(d, -5), center + Vector2(d, 5), LINE, 1.5)
		draw_line(center + Vector2(-d, -5), center + Vector2(-d, 5), LINE, 1.5)
