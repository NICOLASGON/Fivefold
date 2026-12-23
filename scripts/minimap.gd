extends Control
## Top-down minimap, north up, showing the whole level: walls, the upper floor
## (lighter, with its walls), covered places (darker), ramps, blocks and pillars, allies (always),
## enemies (only while your team sees them), the flags and their bases or the
## bomb sites and the bomb, and the player's facing. People upstairs get a
## white ring.

const MAP_SIZE := 250.0
const MARGIN := 28.0

const BACKGROUND := Color(0.035, 0.06, 0.075, 0.62)
const FLOOR := Color(0.18, 0.2, 0.24, 0.55)
const WALL := Color(0.62, 0.66, 0.74, 0.9)
const BUILDING := Color(0.3, 0.32, 0.37, 0.92)
const ROOF := Color(0.05, 0.06, 0.08, 0.45)
const UPPER := Color(0.42, 0.45, 0.5, 0.75)
const UPPER_WALL := Color(0.85, 0.88, 0.94, 0.95)
const RAMP := Color(0.78, 0.5, 0.26, 0.9)
const TRACKS := Color(0.3, 0.27, 0.24, 0.7)
const QUAY := Color(0.33, 0.35, 0.39, 0.7)
const WAGON := Color(0.62, 0.34, 0.24, 0.8)
const COVER := Color(0.45, 0.55, 0.7, 0.9)
const PLAYER := Color(0.3, 1.0, 0.5)
const ALLY := Color(0.4, 0.65, 1.0)
const ENEMY := Color(1.0, 0.3, 0.25)
const SITE := Color(1.0, 0.69, 0.13)
const BombScript := preload("res://scripts/bomb.gd")

var level: Node3D
var player: Node3D
## Capture the flag: both flags (always shown, even on an enemy's back).
var flags: Array[Node3D] = []
## Bomb mode: the bomb (its sites always shown; the bomb itself when your team
## has it, or once it is planted).
var bomb: Node3D

## Places told over the radio: {spot, age, enemy}, ringed for PING_TIME seconds.
var _pings: Array[Dictionary] = []
const PING_TIME := 3.5

var _letters: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letters = preload("res://scripts/hud_canvas.gd")._font("SairaStencilOne-Regular.ttf")
	# Top-left corner of the visor.
	position = Vector2(MARGIN, MARGIN)
	size = Vector2(MAP_SIZE, MAP_SIZE)


func _process(delta: float) -> void:
	for ping in _pings:
		ping.age += delta
	_pings = _pings.filter(func(p: Dictionary) -> bool: return p.age < PING_TIME)
	queue_redraw()


## Someone of the team talks about that place.
func ping(spot: Vector3, enemy: bool) -> void:
	_pings.append({"spot": spot, "age": 0.0, "enemy": enemy})


func _draw() -> void:
	if not is_instance_valid(level):
		return
	var world: Vector2 = level.world_size()
	var scale_px := MAP_SIZE / maxf(world.x, world.y)

	draw_rect(Rect2(Vector2.ZERO, Vector2(MAP_SIZE, MAP_SIZE)), BACKGROUND)
	draw_rect(Rect2(Vector2.ZERO, world * scale_px), FLOOR)

	# Ground walls, blocks and pillars, then the upper floor over them.
	var cell_px: float = level.CELL * scale_px
	for row in level.rows():
		for col in level.columns():
			var cell := Rect2(col * cell_px, row * cell_px, cell_px + 0.5, cell_px + 0.5)
			var ch: String = level.ground[row][col]
			if level.QUAY_CHARS.contains(ch):
				draw_rect(cell, QUAY)
			elif level.is_raised(col, row):
				draw_rect(cell, WAGON)
			match ch:
				"=":
					draw_rect(cell, TRACKS)
				"h", "L":
					draw_rect(cell, WALL)
				"#", "W":
					draw_rect(cell, WALL)
				"X":
					draw_rect(cell, BUILDING)
				"m", "M", "k":
					draw_rect(cell.grow(-cell_px * 0.15), COVER)
				"o", "O":
					draw_rect(cell.grow(-cell_px * 0.33), WALL)
	for row in level.rows():
		for col in level.columns():
			var cell := Rect2(col * cell_px, row * cell_px, cell_px + 0.5, cell_px + 0.5)
			match level.upper[row][col]:
				".", "t":
					draw_rect(cell, UPPER)
				"#":
					draw_rect(cell, UPPER_WALL)
				"r":
					draw_rect(cell, ROOF)
	for ramp: Dictionary in level.ramps:
		var rect := _world_rect(ramp.rect, world, scale_px)
		draw_rect(rect, RAMP)
		# Chevron pointing uphill.
		var step := Vector2(ramp.step)
		var across := Vector2(-step.y, step.x) * cell_px * 0.3
		var tip := rect.get_center() + step * cell_px * 0.5
		var back := rect.get_center() - step * cell_px * 0.2
		draw_polyline(PackedVector2Array([back + across, tip, back - across]), Color(0.1, 0.07, 0.04, 0.9), 1.5)

	# Flag bases: a ring where each flag stands and has to be brought back.
	for flag in flags:
		draw_arc(_to_map(flag.home, world, scale_px), 6.5, 0.0, TAU, 20, Color(ENEMY if flag.team == 1 else ALLY, 0.9), 1.5)

	# Bomb sites: an amber circle with its letter.
	if is_instance_valid(bomb):
		for i in bomb.sites.size():
			var at := _to_map(bomb.sites[i], world, scale_px)
			draw_circle(at, BombScript.SITE_RADIUS * scale_px, Color(SITE, 0.16))
			draw_arc(at, BombScript.SITE_RADIUS * scale_px, 0.0, TAU, 24, Color(SITE, 0.9), 1.5)
			var letter: String = BombScript.SITE_NAMES[i]
			var width := _letters.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			draw_string(_letters, at + Vector2(-width / 2.0, 6.0), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, SITE)

	var now := Time.get_ticks_msec() / 1000.0
	for soldier in get_tree().get_nodes_in_group("soldiers"):
		if not soldier.is_alive():
			continue
		var ally: bool = soldier.team == player.team
		if not ally and soldier.spotted_until < now:
			continue
		var e := _to_map(soldier.global_position, world, scale_px)
		draw_circle(e, 5.0, Color.BLACK)
		draw_circle(e, 4.0, ALLY if soldier.team == 0 else ENEMY)
		if _upstairs(soldier):
			draw_arc(e, 6.0, 0.0, TAU, 14, Color.WHITE, 1.2)

	if is_instance_valid(player) and player.is_alive():
		var center := _to_map(player.global_position, world, scale_px)
		var forward3 := -player.global_basis.z
		var forward := Vector2(forward3.x, forward3.z).normalized()
		var side := Vector2(-forward.y, forward.x)
		var points := PackedVector2Array([
			center + forward * 8.0,
			center - forward * 5.0 + side * 5.0,
			center - forward * 2.5,
			center - forward * 5.0 - side * 5.0,
		])
		draw_colored_polygon(points, PLAYER)
		var outline := points.duplicate()
		outline.append(points[0])
		draw_polyline(outline, Color.WHITE if _upstairs(player) else Color.BLACK, 1.0)

	# Flags on top of everything: a pennant on a pole, at the flag's foot.
	for flag in flags:
		var foot := _to_map(flag.spot, world, scale_px)
		var pennant := PackedVector2Array([foot + Vector2(0, -13), foot + Vector2(10, -9), foot + Vector2(0, -5)])
		var edge := pennant.duplicate()
		edge.append(pennant[0])
		draw_line(foot, foot + Vector2(0, -13), Color.BLACK, 3.0)
		draw_colored_polygon(pennant, ENEMY if flag.team == 1 else ALLY)
		draw_polyline(edge, Color.BLACK, 1.0)
		draw_line(foot, foot + Vector2(0, -13), Color.WHITE, 1.0)

	if is_instance_valid(bomb) and is_instance_valid(player) and bomb.state != BombScript.State.EXPLODED \
			and (bomb.attackers == player.team or bomb.state == BombScript.State.PLANTED):
		var at := _to_map(bomb.spot, world, scale_px)
		var blink: bool = bomb.state == BombScript.State.PLANTED and fmod(now, 0.5) < 0.25
		var body := Rect2(at - Vector2(6, 4), Vector2(12, 8))
		draw_rect(body.grow(1.0), Color.BLACK)
		draw_rect(body, ENEMY if blink else SITE)
		draw_rect(Rect2(at - Vector2(3, 1.5), Vector2(5, 3)), Color(0.05, 0.06, 0.07))

	for ping in _pings:
		var alpha := clampf((PING_TIME - ping.age) / 0.6, 0.0, 1.0)
		var wave := fmod(ping.age, 1.0)
		var at := _to_map(ping.spot, world, scale_px)
		var ink: Color = ENEMY if ping.enemy else SITE
		draw_arc(at, 4.0 + 12.0 * wave, 0.0, TAU, 24, Color(ink, alpha * (1.0 - wave)), 2.0, true)
		draw_arc(at, 4.0, 0.0, TAU, 16, Color(ink, alpha), 2.0, true)

	draw_rect(Rect2(Vector2.ZERO, Vector2(MAP_SIZE, MAP_SIZE)), Color(0.92, 0.96, 0.95, 0.3), false, 1.0)


func _upstairs(body: Node3D) -> bool:
	return body.global_position.y > level.UPPER_HEIGHT - 1.0


func _to_map(world_position: Vector3, world: Vector2, scale_px: float) -> Vector2:
	return Vector2(world_position.x + world.x / 2.0, world_position.z + world.y / 2.0) * scale_px


func _world_rect(rect: Rect2, world: Vector2, scale_px: float) -> Rect2:
	return Rect2((rect.position + world / 2.0) * scale_px, rect.size * scale_px)
