extends CanvasLayer
## The player's visor. Everything it shows is drawn straight on the screen by
## a canvas (hud_canvas.gd), sharp to the pixel. The visor has a little
## inertia when you turn or jump (it moves by whole pixels), and it breaks up
## for an instant when you are hit. The crosshair, the sniper scope and the
## damage vignette don't move.

const CrosshairScript := preload("res://scripts/crosshair.gd")
const ScopeScript := preload("res://scripts/scope.gd")
const PlayerScript := preload("res://scripts/player.gd")
const CanvasScript := preload("res://scripts/hud_canvas.gd")

## For set_spectating(): dead, with no living ally to watch.
const NOBODY := "-"
## Colour of an announcement: neutral, a team's colour (0 blue, 1 red) or a warning.
const TONE_NEUTRAL := -1
const TONE_BLUE := 0
const TONE_RED := 1
const TONE_WARNING := 2
## How far the visor lags behind a turn of the head, in pixels of the 900-high layout.
const SWAY_PER_TURN := 5.0
const SWAY_PER_FALL := 1.2
const SWAY_MAX := 20.0


## Red closing in from the edges of the screen: a flash when hit, a slow
## pulse while health is low.
class Vignette extends Control:
	var hit := 0.0
	var low := false
	var _t := 0.0

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		hit = move_toward(hit, 0.0, delta / 0.45)
		queue_redraw()

	func _draw() -> void:
		var strength := hit * 0.5
		if low:
			strength = maxf(strength, 0.13 + 0.06 * sin(_t * 5.0))
		if strength <= 0.01:
			return
		var depth := size.y * 0.18
		var outer := Color(0.85, 0.05, 0.03, strength)
		var inner := Color(0.85, 0.05, 0.03, 0.0)
		var s := size
		var corners := [Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)]
		var inset := [Vector2(depth, depth), Vector2(s.x - depth, depth), s - Vector2(depth, depth), Vector2(depth, s.y - depth)]
		for i in 4:
			var j := (i + 1) % 4
			draw_polygon(PackedVector2Array([corners[i], corners[j], inset[j], inset[i]]),
				PackedColorArray([outer, outer, inner, inner]))


## Seconds a full glare lasts, and how long it takes to fade at the end.
const GLARE_TIME := 3.8
const GLARE_FADE := 1.7

var _canvas: Control
var _glare: ColorRect
var _glare_left := 0.0
var _smoke: ColorRect
var _daze: ColorRect
var _daze_time := 0.0
var _watching := ""
var _watching_view := ""
var _respawn_in := 0
var _crosshair: Control
var _scope: Control
var _vignette: Vignette
var _player: Node3D
var _last_yaw := 0.0
var _last_pitch := 0.0
var _sway := Vector2.ZERO
var _glitch := 0.0
var _message_id := 0


func _ready() -> void:
	# First of all: it bends the picture of the arena, not the visor.
	_daze = _veil(Color.WHITE)
	_daze.material = ShaderMaterial.new()
	_daze.material.shader = preload("res://shaders/daze.gdshader")
	_daze.visible = false
	_smoke = _veil(Color(0.5, 0.51, 0.525))
	_vignette = Vignette.new()
	add_child(_vignette)
	_scope = ScopeScript.new()
	add_child(_scope)
	_crosshair = CrosshairScript.new()
	add_child(_crosshair)
	_glare = _veil(Color.WHITE)
	_canvas = CanvasScript.new()
	add_child(_canvas)


## A colour over the whole view, under the panels.
func _veil(color: Color) -> ColorRect:
	var veil := ColorRect.new()
	veil.color = Color(color, 0.0)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	return veil


## Dazzled by a flash (0 to 1); 0 clears it.
func blind(glare: float) -> void:
	_glare_left = maxf(_glare_left, glare * GLARE_TIME) if glare > 0.0 else 0.0


func is_blind() -> bool:
	return _glare_left > GLARE_FADE * 0.6


## How much of the view the smoke around you fills.
func set_smoke(amount: float) -> void:
	_smoke.color.a = amount


func set_gear(armor: int, helmet: bool, kit: bool) -> void:
	_canvas.armor = armor
	_canvas.helmet = helmet
	_canvas.kit = kit


func _process(delta: float) -> void:
	_glare_left = maxf(_glare_left - delta, 0.0)
	_glare.color.a = minf(_glare_left / GLARE_FADE, 1.0)
	_glitch = move_toward(_glitch, 0.0, delta / 0.25)
	_canvas.glitch = _glitch
	var target := Vector2.ZERO
	_show_daze(delta)
	_canvas.primed = is_instance_valid(_player) and _player.primed
	if is_instance_valid(_player) and delta > 0.0:
		# The visor trails the head: it slides against a turn, and against a jump or a fall.
		var yaw := _player.rotation.y
		var pitch: float = _player.camera.rotation.x
		target = Vector2(angle_difference(_last_yaw, yaw), pitch - _last_pitch) / delta * SWAY_PER_TURN
		target.y += clampf(_player.velocity.y, -8.0, 8.0) * SWAY_PER_FALL
		target = target.limit_length(SWAY_MAX)
		_last_yaw = yaw
		_last_pitch = pitch
		# The crosshair opens up to where the next shot can go.
		var cone: float = _player.current_spread() + _player.WEAPONS[_player.current].get("cone", 0.0)
		var reach := tan(cone) / tan(deg_to_rad(_player.camera.fov) / 2.0) * _crosshair.size.y / 2.0
		if _watching == "":
			_crosshair.gap = lerpf(_crosshair.gap, clampf(reach, 4.0, 90.0), minf(delta * 25.0, 1.0))
	_sway = _sway.lerp(target, 1.0 - exp(-delta * 10.0))
	# Whole screen pixels only: a visor between two pixels would look blurred.
	var layout := get_viewport().get_visible_rect().size
	var pixel := maxf(get_tree().root.size.y / maxf(layout.y, 1.0), 0.01)
	_canvas.pixel = pixel
	_canvas.position = (_sway * pixel).round() / pixel


## Stunned by a grenade: the view sways and blurs (see player.gd).
func _show_daze(delta: float) -> void:
	var amount: float = _player.dazed if is_instance_valid(_player) else 0.0
	_daze.visible = amount > 0.0
	if amount <= 0.0:
		_daze_time = 0.0
		return
	_daze_time += delta
	_daze.material.set_shader_parameter("amount", smoothstep(0.0, 1.0, amount))
	_daze.material.set_shader_parameter("time", _daze_time)
	_daze.material.set_shader_parameter("aspect", _daze.size.x / maxf(_daze.size.y, 1.0))


## Whose head the visor is on (for its inertia).
func track(player: Node3D) -> void:
	_player = player
	_last_yaw = player.rotation.y
	_last_pitch = player.camera.rotation.x


## Adds a control (the minimap) to the visor, so it moves with the rest.
func attach(control: Control) -> void:
	_canvas.add_child(control)


## The rifles with a scope have no crosshair: without the scope you aim blind, through the
## scope its reticle does the job.
func set_weapon(kind: String) -> void:
	_crosshair.show_cross = kind != "bomb" and not PlayerScript.WEAPONS[kind].has("scope")
	_canvas.weapon = kind


func set_slots(slots: Array[String]) -> void:
	_canvas.slots = slots


## Dead: hides the crosshair, ammo and weapons, shows whom you are watching.
## An empty name goes back to the normal view.
## `view` names the view, `eyes`: through their eyes, with a crosshair.
func set_spectating(target_name: String, view := "", eyes := false) -> void:
	_crosshair.visible = target_name == "" or eyes
	_watching = target_name
	_watching_view = view
	if target_name == "":
		set_weapon(_canvas.weapon)
	_update_strip()


## Through the eyes of an ally: the crosshair suits their weapon.
func set_watched_weapon(kind: String) -> void:
	_crosshair.show_cross = kind != "bomb" and not PlayerScript.WEAPONS[kind].has("scope")
	_crosshair.gap = 8.0


## Dead and waiting: seconds left before coming back (0: not waiting).
func set_respawn_in(seconds: int) -> void:
	if seconds == _respawn_in:
		return
	_respawn_in = seconds
	_update_strip()


func _update_strip() -> void:
	if _watching == "":
		_canvas.spectating = ""
		return
	var text := "Aucun allié en vie" if _watching == NOBODY else "Tu regardes %s, %s. Clic : allié suivant. Espace : changer de vue" % [_watching, _watching_view]
	if _respawn_in > 0:
		text = "Réapparition dans %d s. %s" % [_respawn_in, text]
	_canvas.spectating = text


## Sniper scope view on or off.
func set_scoped(scoped: bool) -> void:
	_scope.visible = scoped


## Magazine and reserve of the weapon in hand (current < 0: no ammo, the knife).
func set_ammo(current: int, reserve: int, reloading: bool) -> void:
	_canvas.set_ammo(current, reserve, reloading)


## Team of the player who wears the visor.
func set_team(team: int) -> void:
	_canvas.my_team = team


func set_round(number: int) -> void:
	_canvas.round_number = number


func set_round_score(blue: int, red: int) -> void:
	_canvas.score = [blue, red]


## alert: the clock blinks red whatever the time left (the bomb's fuse).
func set_clock(seconds: float, alert := false) -> void:
	_canvas.clock_seconds = seconds
	_canvas.clock_alert = alert


## Eliminations made by each team in this round (they decide it when time runs out).
func set_round_kills(blue: int, red: int) -> void:
	_canvas.round_kills = [blue, red]
	_canvas.side_label = "élim."


## Bomb mode: how many are still alive on each side (nobody comes back during a round).
func set_alive(blue: int, red: int) -> void:
	_canvas.round_kills = [blue, red]
	_canvas.side_label = "en vie"


## Bomb mode: one line under the score instead of the flags. alert: 0 quiet,
## 1 needs attention (amber), 2 danger (planted, blinks red). progress: the
## bar under it (0 to 1).
func set_bomb_status(text: String, alert := 0, progress := 0.0) -> void:
	_canvas.bomb = {"text": text, "alert": alert, "progress": progress}


## Where the flag of `team` is: state 0 on its base, 1 carried, 2 on the
## ground (progress: share of the time left before it goes home by itself).
func set_flag_status(team: int, state: int, status: String, progress := 0.0) -> void:
	_canvas.flags[team] = {"state": state, "text": status, "progress": progress}


## What to do with the flag or the bomb, at the bottom of the screen ("" hides
## it). progress >= 0: a bar fills under the text (planting, defusing).
func set_carrying(text: String, icon := "flag", progress := -1.0) -> void:
	_canvas.carrying = text
	_canvas.carrying_icon = icon
	_canvas.carrying_progress = progress


## Whether that strip is free for something else.
func is_strip_free() -> bool:
	return _canvas.carrying == "" and _canvas.spectating == ""


## Adds "killer, weapon, victim" to the feed (top right), for 6 seconds.
func add_kill(killer: String, killer_team: int, victim: String, victim_team: int, weapon: String, headshot: bool,
		teamkill := false, mine := false) -> void:
	_canvas.add_kill(killer, killer_team, victim, victim_team, weapon, headshot, teamkill, mine)


## The scoreboard: for each team, its lines {name, kills, deaths, alive, mine,
## note}, best first. Empty: hidden.
func set_board(teams: Array) -> void:
	_canvas.board = teams


## The orders you can give, or the messages you can send: [[key, text, current]...]. Empty: hidden.
func set_orders(lines: Array, title := "") -> void:
	_canvas.orders = lines
	_canvas.orders_title = title


## Someone of your team speaks over the radio.
func add_radio(who: String, text: String, team: int) -> void:
	_canvas.add_radio(who, text, team)


## Who is under the crosshair; stays a moment once they no longer are.
## health_left: their health in percent (< 0: not told).
func set_target(who: String, team: int, ally: bool, health_left: int) -> void:
	_canvas.set_target(who, team, ally, health_left)


## Adds a flag or bomb event to the feed, in the colour of the team that did it.
func add_event(text: String, team: int, mine := false, icon := "flag") -> void:
	_canvas.add_event(text, team, mine, icon)


func set_health(current: int, maximum: int) -> void:
	_canvas.set_health(current, maximum)
	_vignette.low = current > 0 and current <= maximum * 0.3


## Your money; a change shows for a moment beside it.
func set_money(money: int) -> void:
	_canvas.set_money(money)


## How to buy, beside the money ("" when you can't).
func set_shop_hint(text: String) -> void:
	_canvas.shop_hint = text


func set_kills(kills: int) -> void:
	_canvas.kills = kills


func show_hit(headshot: bool, _killed: bool) -> void:
	_crosshair.show_hit(headshot)


## You were hit: red closes in from the edges and the visor breaks up for an instant.
func flash_damage() -> void:
	_vignette.hit = 1.0
	_glitch = 1.0


## Big announcement that stays until the next one: a title, a line of detail.
func show_message(title: String, detail := "", tone := TONE_NEUTRAL) -> void:
	_message_id += 1
	_canvas.show_message(title, detail, tone, 0.0)


## Big announcement for a few seconds.
func flash_message(title: String, detail := "", duration := 2.0, tone := TONE_NEUTRAL) -> void:
	_message_id += 1
	_canvas.show_message(title, detail, tone, duration)


## Start of a round: its number, what to do, and the seconds left before it goes live.
func show_countdown(round_number: int, seconds_left: int, detail := "") -> void:
	_message_id += 1
	_canvas.show_message("Manche %d" % round_number, detail, TONE_NEUTRAL, 0.0, seconds_left)
