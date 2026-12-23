extends Control
## What the visor shows, drawn by hand every frame: score cluster and flags
## (top centre), kill and flag feed (top right), vitals (bottom left), weapons
## and ammo (bottom right), objective strip (bottom centre) and the big
## announcements (upper centre, clear of the crosshair).
## hud.gd owns this canvas, feeds it and moves it with the player's head.

const PlayerScript := preload("res://scripts/player.gd")
const Economy := preload("res://scripts/economy.gd")
const WeaponIcons := preload("res://scripts/weapon_icons.gd")

## Palette: cool visor ink on dark glass, the weapons' cyan for your own
## systems, the arena's hazard amber for what needs attention.
const INK := Color(0.92, 0.96, 0.95)
const GLASS := Color(0.035, 0.06, 0.075, 0.62)
const EDGE := Color(0.92, 0.96, 0.95, 0.22)
const CYAN := Color(0.49, 0.91, 0.89)
const AMBER := Color(1.0, 0.69, 0.13)
const ALIVE := Color(0.36, 0.9, 0.45)
const DANGER := Color(1.0, 0.3, 0.24)
const TEAM: Array[Color] = [Color(0.27, 0.54, 0.98), Color(0.94, 0.26, 0.22)]

const MARGIN := 28.0
const PANEL := Vector2(310, 86)
const FEED_TIME := 6.0
const FEED_LINES := 5
const RADIO_TIME := 5.0
const RADIO_LINES := 4
const TARGET_TIME := 2.0
const MONEY_CHANGE_TIME := 3.0
const TONE_WARNING := 2
const TEAM_NAMES := ["Bleus", "Rouges"]
const ICON_HEIGHT := 17.0
enum Flag { HOME, CARRIED, DROPPED }

static var _fonts := {}

var health := 100
var max_health := 100
var kills := 0
var armor := 0
var helmet := false
var kit := false
var money := Economy.START
## How to buy, while you can.
var shop_hint := ""
var weapon := "pistol"
## The weapons that can be taken in hand (empty: all of them).
var slots: Array[String] = []
var ammo := 0
var reserve := 0
var reloading := false
var round_number := 1
var score := [0, 0]
var round_kills := [0, 0]
var clock_seconds := 0.0
## The clock blinks red (bomb planted: it shows the fuse).
var clock_alert := false
## Word after the numbers beside the scores: "élim." (eliminations) or "en vie".
var side_label := "élim."
## Per team: {state: Flag, text, progress (1 → 0 while a dropped flag waits)}.
var flags: Array[Dictionary] = [
	{"state": Flag.HOME, "text": "à sa base", "progress": 0.0},
	{"state": Flag.HOME, "text": "à sa base", "progress": 0.0},
]
## What to do with the flag you carry or the bomb ("" when nothing to do),
## its icon ("flag", "bomb" or "" for none), and a progress bar (< 0: none).
var carrying := ""
var carrying_icon := "flag"
var carrying_progress := -1.0
## Bomb mode: {text, alert, progress} shown under the score in place of the flags.
var bomb := {}
## Team of the player who wears this visor.
var my_team := 0
## Whom you are watching while dead ("" when alive).
var spectating := ""
## The scoreboard and the orders menu (see hud.gd), empty while hidden.
var board: Array = []
var orders: Array = []
var orders_title := ""
## 1 just after a hit, back to 0 in a moment: the panels jump sideways.
var glitch := 0.0
## Screen pixels per layout unit, to put text exactly on the pixels.
var pixel := 1.0

var _stencil: Font
## A grenade is held with its pin out.
var primed := false
var _data: Font
var _small: Font
var _t := 0.0
var _ghost_health := 100.0
var _ghost_delay := 0.0
var _reload_age := 0.0
var _feed: Array[Dictionary] = []
var _radio: Array[Dictionary] = []
## Who is, or was a moment ago, under the crosshair: {who, team, ally, health, age}.
var _target := {}
var _money_change := 0
var _money_age := 100.0
var _message := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Stencil for the few big numbers and announcements (painted markings, as
	# on the arena's crates and ramps), a condensed grotesque for the rest.
	_stencil = _font("SairaStencilOne-Regular.ttf")
	_data = _tabular(_font("BarlowCondensed-SemiBold.ttf"))
	_small = _font("BarlowCondensed-Medium.ttf")


func _process(delta: float) -> void:
	_t += delta
	_reload_age += delta
	_money_age += delta
	# Lost health lingers in white for a moment, then drains away.
	_ghost_delay -= delta
	if _ghost_health < health:
		_ghost_health = health
	elif _ghost_delay <= 0.0:
		_ghost_health = move_toward(_ghost_health, health, delta * 90.0)
	for entry in _feed:
		entry.age += delta
	_feed = _feed.filter(func(entry: Dictionary) -> bool: return entry.age < FEED_TIME)
	for line in _radio:
		line.age += delta
	_radio = _radio.filter(func(line: Dictionary) -> bool: return line.age < RADIO_TIME)
	if not _target.is_empty():
		_target.age += delta
		if _target.age >= TARGET_TIME:
			_target = {}
	if not _message.is_empty():
		_message.age += delta
		_message.count_age += delta
		if _message.duration > 0.0 and _message.age >= _message.duration:
			_message = {}
	queue_redraw()


# ------------------------------------------------------------------ feeding --

func set_health(current: int, maximum: int) -> void:
	if current < health:
		_ghost_delay = 0.35
	health = current
	max_health = maximum


func set_money(amount: int) -> void:
	if amount == money:
		return
	# Changes close together add up.
	_money_change = amount - money + (_money_change if _money_age < MONEY_CHANGE_TIME else 0)
	_money_age = 0.0
	money = amount


func set_ammo(current: int, in_reserve: int, is_reloading: bool) -> void:
	if is_reloading and not reloading:
		_reload_age = 0.0
	ammo = current
	reserve = in_reserve
	reloading = is_reloading


## Kill line: killer, weapon (and a reticle for a headshot), victim. `mine`
## marks the lines you are part of.
func add_kill(killer: String, killer_team: int, victim: String, victim_team: int, weapon_used: String, headshot: bool,
		teamkill: bool, mine: bool) -> void:
	_push({"left": killer, "left_color": TEAM[killer_team], "icon": weapon_used if weapon_used != "" else "kill",
		"head": headshot, "icon_color": INK, "right": victim, "right_color": TEAM[victim_team],
		"tag": "tir allié" if teamkill else "", "mine": mine})


## Flag or bomb line, in the colour of the team that did it.
func add_event(text: String, team: int, mine: bool, icon := "flag") -> void:
	_push({"left": "", "left_color": INK, "icon": icon, "icon_color": TEAM[team], "right": text,
		"right_color": TEAM[team], "tag": "", "mine": mine})


## What someone of the team said over the radio.
func add_radio(who: String, text: String, team: int) -> void:
	_radio.append({"who": who, "text": text, "team": team, "age": 0.0})
	while _radio.size() > RADIO_LINES:
		_radio.pop_front()


func set_target(who: String, team: int, ally: bool, health_left: int) -> void:
	_target = {"who": who, "team": team, "ally": ally, "health": health_left, "age": 0.0}


func _push(entry: Dictionary) -> void:
	entry["age"] = 0.0
	_feed.append(entry)
	while _feed.size() > FEED_LINES:
		_feed.pop_front()


## Big announcement. duration 0: stays until the next one. count > 0: a large
## countdown digit under it.
func show_message(title: String, sub: String, tone: int, duration: float, count := 0) -> void:
	# A countdown ticking down keeps its title in place: only the digit punches in.
	var same: bool = count > 0 and _message.get("title", "") == title and _message.get("count", 0) > 0
	_message = {"title": title, "sub": sub, "tone": tone, "duration": duration, "count": count,
		"age": _message.age if same else 0.0, "count_age": 0.0}


func clear_message() -> void:
	_message = {}


# ------------------------------------------------------------------ drawing --

func _draw() -> void:
	var parts: Array[Callable] = [_draw_score, _draw_flags if bomb.is_empty() else _draw_bomb, _draw_feed,
		_draw_vitals, _draw_money, _draw_strip, _draw_orders, _draw_radio]
	if spectating == "":
		parts.append_array([_draw_ammo, _draw_slots])
	for i in parts.size():
		draw_set_transform(_jolt(i))
		parts[i].call()
	draw_set_transform(Vector2.ZERO)
	_draw_target()
	_draw_board()
	_draw_message()


## Just after a hit, some panels jump sideways for a few frames.
func _jolt(part: int) -> Vector2:
	if glitch <= 0.0:
		return Vector2.ZERO
	var roll := fposmod(sin(floorf(_t * 40.0) * 12.9898 + part * 78.233) * 43758.5453, 1.0)
	if roll < 0.45:
		return Vector2.ZERO
	return Vector2(roundf((roll - 0.725) * 130.0 * glitch), 0.0)


## Top centre: the two scores in their team colours around the clock, the
## round under it, each team's eliminations of the round on the outside.
func _draw_score() -> void:
	var cx := size.x / 2.0
	var top := 16.0
	_plate(Rect2(cx - 58, top, 116, 46))
	var total := ceili(maxf(clock_seconds, 0.0))
	var clock_color := INK
	if total <= 10 or clock_alert:
		clock_color = Color(DANGER, 0.7 + 0.3 * absf(sin(_t * 6.0)))
	@warning_ignore("integer_division")
	_text(_data, Vector2(cx, top + 34), "%d:%02d" % [total / 60, total % 60], 32, clock_color, 1)
	_text(_small, Vector2(cx, top + 66), "Manche %d" % round_number, 17, INK.darkened(0.15), 1, true)
	for team in 2:
		var tint := TEAM[team]
		var block := Rect2(cx - 138 if team == 0 else cx + 64, top, 74, 58)
		_plate(block, 3 if team == 0 else 2, 14.0, Color(tint.darkened(0.5), 0.92), Color(tint, 0.9))
		_text(_stencil, Vector2(block.get_center().x, top + 45), str(score[team]), 42, INK, 1)
		var outside := block.position.x - 14.0 if team == 0 else block.end.x + 14.0
		_text(_data, Vector2(outside, top + 28), "%d %s" % [round_kills[team], side_label], 20, tint, 2 if team == 0 else 0, true)


## Under the score: where each flag is. A flag on its base stays quiet; one
## that is carried or on the ground gets a plate (blinking red when it is
## yours on an opponent's back), with the time left before it goes home.
func _draw_flags() -> void:
	var cx := size.x / 2.0
	var top := 96.0
	for team in 2:
		var flag := flags[team]
		var tint := TEAM[team]
		var home: bool = flag.state == Flag.HOME
		var text: String = flag.text
		var width := _width(_data, text, 18) + 46.0
		var rect := Rect2(cx - 12.0 - width if team == 0 else cx + 12.0, top, width, 28)
		if not home:
			var stolen: bool = team == my_team and flag.state == Flag.CARRIED
			var edge := Color(DANGER, 0.45 + 0.55 * absf(sin(_t * 5.0))) if stolen else Color(tint, 0.8)
			_plate(rect, -1, 0.0, GLASS, edge)
			if flag.state == Flag.DROPPED:
				draw_rect(Rect2(rect.position.x, rect.end.y - 2.0, width * clampf(flag.progress, 0.0, 1.0), 2.0), tint)
		_flag_icon(Vector2(rect.position.x + 13.0, rect.end.y - 5.0), 17.0, tint)
		_text(_data, Vector2(rect.position.x + 34.0, rect.end.y - 8.0), text, 18, INK.darkened(0.2) if home else INK, 0, home)


## Bomb mode, under the score: where the bomb is. Quiet while nothing
## happens, amber when it needs attention, blinking red once planted, with
## a bar for the fuse.
func _draw_bomb() -> void:
	var text: String = bomb.text
	if text == "":
		return
	var alert: int = bomb.alert
	var progress: float = bomb.progress
	var width := _width(_data, text, 18) + 48.0
	var rect := Rect2(size.x / 2.0 - width / 2.0, 96.0, width, 28)
	var tint := INK.darkened(0.2) if alert == 0 else (AMBER if alert == 1 else DANGER)
	if alert > 0:
		var edge := Color(DANGER, 0.45 + 0.55 * absf(sin(_t * 6.0))) if alert == 2 else Color(AMBER, 0.8)
		_plate(rect, -1, 0.0, GLASS, edge)
		if progress > 0.0:
			draw_rect(Rect2(rect.position.x, rect.end.y - 2.0, width * clampf(progress, 0.0, 1.0), 2.0), tint)
	_bomb_icon(Vector2(rect.position.x + 17.0, rect.position.y + 15.0), 20.0, tint)
	_text(_data, Vector2(rect.position.x + 34.0, rect.end.y - 8.0), text, 18, INK.darkened(0.2) if alert == 0 else INK, 0, alert == 0)


## Top right: who killed whom and what happens to the flags. New lines slide
## in from the edge; the ones you are part of get a bright edge.
func _draw_feed() -> void:
	var y := MARGIN
	for entry in _feed:
		var appear := clampf(entry.age / 0.2, 0.0, 1.0)
		var slide := pow(1.0 - appear, 3.0) * 48.0
		var alpha: float = clampf((FEED_TIME - entry.age) / 0.8, 0.0, 1.0) * appear
		var left: String = entry.left
		var right: String = entry.right
		var tag: String = entry.tag
		var icon: String = entry.icon
		var icon_width := WeaponIcons.width(icon, ICON_HEIGHT) if WeaponIcons.has(icon) else 20.0
		var head: bool = entry.get("head", false)
		var width := 24.0 + icon_width + (24.0 if head else 0.0) + 8.0 + _width(_data, right, 19)
		if left != "":
			width += _width(_data, left, 19) + 8.0
		if tag != "":
			width += _width(_small, tag, 17) + 10.0
		var rect := Rect2(size.x - MARGIN - width + slide, y, width, 30)
		_plate(rect, -1, 0.0, Color(GLASS, GLASS.a * alpha),
			Color(INK, 0.8 * alpha) if entry.mine else Color(EDGE, EDGE.a * alpha))
		var cursor := rect.position.x + 12.0
		var baseline := y + 21.0
		if left != "":
			cursor += _text(_data, Vector2(cursor, baseline), left, 19, Color(entry.left_color, alpha)) + 8.0
		var icon_color := Color(entry.icon_color, alpha)
		var mid := Vector2(cursor + 10.0, y + 15.0)
		if WeaponIcons.has(icon):
			WeaponIcons.draw(self, icon, Vector2(cursor, y + 6.5), ICON_HEIGHT, icon_color)
		match icon:
			"kill":  # a shot: streak and arrow head
				draw_line(mid + Vector2(-9, 0), mid + Vector2(3, 0), Color(icon_color, alpha * 0.8), 2.0, true)
				draw_colored_polygon(PackedVector2Array([mid + Vector2(9, 0), mid + Vector2(2, -5), mid + Vector2(2, 5)]), icon_color)
			"flag":
				_flag_icon(Vector2(cursor + 5.0, y + 24.0), 17.0, icon_color)
			"bomb":
				_bomb_icon(mid, 18.0, icon_color)
			"order":
				_order_icon(mid, icon_color)
		cursor += icon_width
		if head:  # a reticle on the head
			var aim := Vector2(cursor + 14.0, y + 15.0)
			draw_arc(aim, 6.5, 0.0, TAU, 24, Color(AMBER, alpha), 2.0, true)
			draw_circle(aim, 2.2, Color(AMBER, alpha))
			cursor += 24.0
		cursor += 8.0
		cursor += _text(_data, Vector2(cursor, baseline), right, 19, Color(entry.right_color, alpha))
		if tag != "":
			_text(_small, Vector2(cursor + 10.0, baseline), tag, 17, Color(AMBER, alpha))
		y += 36.0


## Bottom left: health as a painted number and a 20-segment gauge (lost
## health lingers in white), and your eliminations.
func _draw_vitals() -> void:
	var rect := Rect2(Vector2(MARGIN, size.y - MARGIN - PANEL.y), PANEL)
	var ratio := float(health) / maxf(max_health, 1.0)
	var ghost := _ghost_health / maxf(max_health, 1.0)
	var low := ratio <= 0.3
	var tint := DANGER if low else CYAN
	_plate(rect, 1, 16.0)
	draw_rect(Rect2(rect.position, Vector2(4, rect.size.y)), tint)
	_text(_small, rect.position + Vector2(18, 24), "Vie", 17, Color(INK, 0.6))
	var number_color := INK
	if low:
		number_color = Color(DANGER, 0.65 + 0.35 * absf(sin(_t * 5.0)) if health > 0 else 0.6)
	_text(_stencil, Vector2(rect.position.x + 18, rect.end.y - 14), str(health), 50, number_color)
	var gauge := Rect2(rect.position.x + 112, rect.position.y + 36, 180, 14)
	var segments := 20
	var gap := 2.0
	var width := (gauge.size.x - gap * (segments - 1)) / segments
	for i in segments:
		var from := float(i) / segments
		var color := Color(INK, 0.14)
		if ratio > from:
			color = tint
		elif ghost > from:
			color = Color(1, 1, 1, 0.9)
		draw_rect(Rect2(gauge.position.x + i * (width + gap), gauge.position.y, width, gauge.size.y), color)
	_caption(Vector2(gauge.position.x, rect.end.y - 14), "Éliminations", str(kills))
	if kit:
		_text(_data, Vector2(gauge.end.x, rect.end.y - 14), "Kit", 18, AMBER, 2)
	# The vest: what is left of it, above the gauge and as a thin line under it.
	if armor > 0:
		_text(_small, Vector2(gauge.position.x, rect.position.y + 26), "Gilet et casque" if helmet else "Gilet", 17, Color(INK, 0.6))
		_text(_data, Vector2(gauge.end.x, rect.position.y + 26), str(armor), 18, INK, 2)
		draw_rect(Rect2(gauge.position.x, gauge.end.y + 3, gauge.size.x, 3), Color(INK, 0.14))
		draw_rect(Rect2(gauge.position.x, gauge.end.y + 3, gauge.size.x * clampf(armor / 100.0, 0.0, 1.0), 3), INK)


## Above the vitals: your money, what it just gained or lost, and how to buy.
func _draw_money() -> void:
	var rect := Rect2(MARGIN, size.y - MARGIN - PANEL.y - 46.0, PANEL.x, 38)
	_plate(rect)
	draw_rect(Rect2(rect.position, Vector2(4, rect.size.y)), AMBER)
	var baseline := rect.end.y - 11.0
	var cursor := rect.position.x + 18.0
	cursor += _text(_data, Vector2(cursor, baseline), Economy.dollars(money), 26, INK) + 12.0
	if _money_age < MONEY_CHANGE_TIME and _money_change != 0:
		var alpha := clampf((MONEY_CHANGE_TIME - _money_age) / 0.5, 0.0, 1.0)
		_text(_data, Vector2(cursor, baseline), Economy.dollars(_money_change, true), 20,
			Color(CYAN if _money_change > 0 else DANGER, alpha))
	if shop_hint != "":
		_text(_data, Vector2(rect.end.x - 14.0, baseline), shop_hint, 19, AMBER, 2)


## Bottom right: the magazine, one tick per round left, and the reserve.
func _draw_ammo() -> void:
	var rect := Rect2(Vector2(size.x - MARGIN - PANEL.x, size.y - MARGIN - PANEL.y), PANEL)
	var stats: Dictionary = PlayerScript.WEAPONS[weapon]
	var melee := ammo < 0
	var low := not melee and not stats.has("throw") and not reloading and (ammo == 0 or (ammo <= 3 and reserve == 0))
	var tint := DANGER if low else (AMBER if reloading else CYAN)
	_plate(rect, 0, 16.0)
	draw_rect(Rect2(rect.end.x - 4, rect.position.y, 4, rect.size.y), tint)
	_text(_small, Vector2(rect.end.x - 18, rect.position.y + 24), stats.name, 17, Color(INK, 0.6), 2)
	var gauge := Rect2(rect.position.x + 18, rect.position.y + 36, 180, 14)
	var caption_at := Vector2(gauge.position.x, rect.end.y - 14)
	if stats.has("bomb"):
		# No ammo: the bomb, and what to do with it.
		_bomb_icon(Vector2(rect.end.x - 44, rect.end.y - 34), 34.0, AMBER)
		draw_rect(gauge, Color(AMBER, 0.3))
		_text(_small, caption_at, "Maintiens le tir sur A ou B", 17, AMBER)
		return
	if melee:
		# No magazine: a blade mark where the count would be.
		draw_rect(Rect2(rect.end.x - 62, rect.end.y - 34, 44, 5), INK)
		draw_rect(gauge, Color(INK, 0.14))
		_caption(caption_at, "Corps à corps", "")
		return
	_text(_stencil, Vector2(rect.end.x - 18, rect.end.y - 14), str(ammo), 50, DANGER if low else INK, 2)
	if reloading:
		var progress := clampf(_reload_age / float(stats.reload), 0.0, 1.0)
		draw_rect(gauge, Color(INK, 0.14))
		draw_rect(Rect2(gauge.position, Vector2(gauge.size.x * progress, gauge.size.y)), AMBER)
		_text(_small, caption_at, "Rechargement", 17, AMBER)
		return
	var rounds: int = stats.magazine
	var gap := 2.0
	var width := (gauge.size.x - gap * (rounds - 1)) / rounds
	for i in rounds:
		draw_rect(Rect2(gauge.position.x + i * (width + gap), gauge.position.y, width, gauge.size.y),
			tint if i < ammo else Color(INK, 0.14))
	if stats.has("throw"):
		_text(_small, caption_at, "Relâche pour lancer" if primed else "Maintiens le tir", 17, AMBER if primed else Color(INK, 0.6))
	else:
		_caption(caption_at, "Réserve", str(reserve))


## Above the ammo: the weapons you can take in hand and their keys, the one
## in hand on a plate.
func _draw_slots() -> void:
	var right := size.x - MARGIN
	var top := size.y - MARGIN - PANEL.y - 40.0
	for i in range(PlayerScript.ORDER.size() - 1, -1, -1):
		var kind: String = PlayerScript.ORDER[i]
		if not slots.is_empty() and not slots.has(kind):
			continue
		var label: String = PlayerScript.WEAPONS[kind].name
		var active := kind == weapon
		var width := _width(_small, label, 18) + 40.0
		var rect := Rect2(right - width, top, width, 30)
		if active:
			_plate(rect)
			draw_rect(Rect2(rect.position.x, rect.end.y - 3.0, width, 3.0), AMBER)
		# Opaque even when not in hand: see-through text over the world looks smudged.
		var dim := 0.0 if active else 0.3
		_text(_data, Vector2(rect.position.x + 10, top + 21), str(PlayerScript.WEAPONS[kind].slot), 18, AMBER.darkened(dim), 0, not active)
		_text(_small, Vector2(rect.position.x + 27, top + 21), label, 18, INK.darkened(dim), 0, not active)
		right -= width + 6.0


## Bottom centre: what to do with the flag or the bomb (with the progress of
## a plant or a defuse), or whom you watch while dead.
func _draw_strip() -> void:
	var objective := carrying != ""
	var text := carrying if objective else spectating
	if text == "":
		return
	var with_icon := objective and carrying_icon != ""
	var width := _width(_data, text, 21) + (64.0 if with_icon else 36.0)
	if objective and carrying_progress >= 0.0:
		width = maxf(width, 360.0)
	var rect := Rect2(size.x / 2.0 - width / 2.0, size.y - MARGIN - 40.0, width, 40)
	_plate(rect, -1, 0.0, GLASS, Color(AMBER, 0.8) if objective else EDGE)
	draw_rect(Rect2(rect.position, Vector2(4, rect.size.y)), AMBER if objective else INK)
	var cursor := rect.position.x + 20.0
	if with_icon:
		if carrying_icon == "bomb":
			_bomb_icon(Vector2(cursor + 9.0, rect.get_center().y + 1.0), 22.0, AMBER)
		else:
			_flag_icon(Vector2(cursor + 2.0, rect.end.y - 10.0), 20.0, TEAM[1 - my_team])
		cursor += 30.0
	if objective:
		if carrying_progress >= 0.0:
			var bar := Rect2(rect.position.x + 4.0, rect.end.y - 5.0, rect.size.x - 4.0, 5.0)
			draw_rect(bar, Color(INK, 0.14))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(carrying_progress, 0.0, 1.0), bar.size.y)), AMBER)
	_text(_data, Vector2(cursor, rect.end.y - 13.0), text, 21, INK)


## Upper centre: stencilled title over a rule, a line of detail, and the
## countdown digit. Punches in, fades out.
func _draw_message() -> void:
	if _message.is_empty():
		return
	var age: float = _message.age
	var alpha := clampf(age / 0.12, 0.0, 1.0)
	if _message.duration > 0.0:
		alpha *= clampf((_message.duration - age) / 0.3, 0.0, 1.0)
	if alpha <= 0.0:
		return
	var tint := INK
	if _message.tone == TONE_WARNING:
		tint = AMBER
	elif _message.tone >= 0:
		tint = TEAM[_message.tone]
	var center := Vector2(size.x / 2.0, size.y * 0.25)
	var punch := 1.0 + 0.14 * pow(1.0 - clampf(age / 0.2, 0.0, 1.0), 2.0)
	draw_set_transform(center, 0.0, Vector2.ONE * punch)
	var width := _text(_stencil, Vector2.ZERO, _message.title, 62, Color(tint, alpha), 1, true)
	var rule := (width / 2.0 + 24.0) * (1.0 - pow(1.0 - clampf(age / 0.35, 0.0, 1.0), 3.0))
	draw_line(Vector2(-rule, 18), Vector2(rule, 18), Color(0, 0, 0, 0.45 * alpha), 5.0)
	draw_line(Vector2(-rule, 18), Vector2(rule, 18), Color(tint, alpha), 2.0)
	if _message.sub != "":
		_text(_data, Vector2(0, 54), _message.sub, 27, Color(INK, alpha), 1, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _message.count > 0 and board.is_empty():
		var beat := 1.0 + 0.3 * pow(1.0 - clampf(_message.count_age / 0.25, 0.0, 1.0), 2.0)
		draw_set_transform(center + Vector2(0, 150), 0.0, Vector2.ONE * beat)
		_text(_stencil, Vector2.ZERO, str(_message.count), 120, Color(INK, alpha), 1, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The scoreboard, under the announcements: a table per team, with the rounds
## won, then everyone's eliminations and deaths, the dead dimmed.
func _draw_board() -> void:
	if board.is_empty():
		return
	const WIDTH := 460.0
	const ROW := 36.0
	var top := size.y * 0.25 + 90.0
	for team in 2:
		var tint := TEAM[team]
		var lines: Array = board[team]
		var left := size.x / 2.0 - WIDTH - 8.0 if team == 0 else size.x / 2.0 + 8.0
		var head := Rect2(left, top, WIDTH, 52)
		_plate(head, 0 if team == 0 else 1, 14.0, Color(tint.darkened(0.5), 0.95), Color(tint, 0.9))
		var name_end := left + 22.0 + _text(_stencil, Vector2(left + 22.0, head.end.y - 14.0), TEAM_NAMES[team], 32, INK)
		var living := lines.filter(func(line: Dictionary) -> bool: return line.alive).size()
		_text(_small, Vector2(name_end + 16.0, head.end.y - 16.0), "%d / %d en vie" % [living, lines.size()], 18, INK)
		var kills_at := left + WIDTH - 104.0
		var deaths_at := left + WIDTH - 42.0
		_text(_small, Vector2(kills_at, head.end.y - 16.0), "Élim.", 18, INK, 1)
		_text(_small, Vector2(deaths_at, head.end.y - 16.0), "Morts", 18, INK, 1)
		_plate(Rect2(left, head.end.y, WIDTH, ROW * lines.size() + 12.0), -1, 0.0, Color(GLASS, 0.88))
		for i in lines.size():
			var line: Dictionary = lines[i]
			var row := Rect2(left, head.end.y + 6.0 + ROW * i, WIDTH, ROW)
			var baseline := row.end.y - 11.0
			# The dead: a dark row, a skull, the name struck out and a red label.
			var ink := INK if line.alive else Color(INK, 0.6)
			if not line.alive:
				draw_rect(row, Color(0.0, 0.0, 0.0, 0.5))
			if line.mine:
				draw_rect(row, Color(INK, 0.1))
				draw_rect(Rect2(row.position, Vector2(4, ROW)), INK)
			var mark := Vector2(left + 27.0, row.get_center().y)
			if line.alive:
				draw_circle(mark, 5.0, ALIVE, true, -1.0, true)
			else:
				_skull_icon(mark, 18.0, DANGER)
			var start := left + 48.0
			var end := start + _text(_data, Vector2(start, baseline), line.name, 22, ink)
			if not line.alive:
				draw_line(Vector2(start - 3.0, row.get_center().y + 1.0), Vector2(end + 3.0, row.get_center().y + 1.0), Color(DANGER, 0.75), 1.5)
				var label := Rect2(end + 14.0, row.position.y + 7.0, _width(_data, "MORT", 17) + 16.0, ROW - 14.0)
				draw_rect(label, DANGER.darkened(0.25))
				_text(_data, Vector2(label.position.x + 8.0, label.end.y - 5.0), "MORT", 17, INK)
			elif line.note != "":
				_text(_small, Vector2(end + 12.0, baseline), line.note, 18, AMBER)
			_text(_data, Vector2(kills_at, baseline), str(line.kills), 22, ink, 1)
			_text(_data, Vector2(deaths_at, baseline), str(line.deaths), 22, ink, 1)


## Under the minimap: the orders you can give, and their keys. The one your
## soldiers follow is in amber.
func _draw_orders() -> void:
	if orders.is_empty():
		return
	const ROW := 34.0
	var key_width := 0.0
	var text_width := _width(_small, orders_title, 18)
	for line: Array in orders:
		key_width = maxf(key_width, _width(_data, line[0], 20))
		text_width = maxf(text_width, _width(_data, line[1], 20))
	var rect := Rect2(MARGIN, 300.0, key_width + text_width + 50.0, 40.0 + ROW * orders.size())
	_plate(rect)
	draw_rect(Rect2(rect.position, Vector2(4, rect.size.y)), AMBER)
	_text(_small, rect.position + Vector2(18, 25), orders_title, 18, Color(INK, 0.6))
	for i in orders.size():
		var baseline := rect.position.y + 57.0 + ROW * i
		_text(_data, Vector2(rect.position.x + 18.0, baseline), orders[i][0], 20, AMBER)
		_text(_data, Vector2(rect.position.x + 32.0 + key_width, baseline), orders[i][1], 20, AMBER if orders[i][2] else INK)


## Bottom left, over the money: what the team says, the latest at the bottom.
func _draw_radio() -> void:
	var y := size.y - MARGIN - PANEL.y - 90.0
	for i in range(_radio.size() - 1, -1, -1):
		var line := _radio[i]
		var alpha: float = clampf(line.age / 0.15, 0.0, 1.0) * clampf((RADIO_TIME - line.age) / 0.6, 0.0, 1.0)
		var who: String = line.who + " :"
		var width := _width(_data, who, 19) + 8.0 + _width(_data, line.text, 19)
		_plate(Rect2(MARGIN, y, width + 26.0, 30), -1, 0.0, Color(GLASS, GLASS.a * alpha), Color(EDGE, EDGE.a * alpha))
		var cursor := MARGIN + 13.0
		cursor += _text(_data, Vector2(cursor, y + 21.0), who, 19, Color(TEAM[line.team], alpha)) + 8.0
		_text(_data, Vector2(cursor, y + 21.0), line.text, 19, Color(INK, alpha))
		y -= 34.0


## Under the crosshair, clear of its arms when it opens up: who is under it. Like the
## crosshair, it doesn't move with the visor.
func _draw_target() -> void:
	if _target.is_empty():
		return
	var alpha := clampf((TARGET_TIME - _target.age) / 0.3, 0.0, 1.0)
	var label := "Allié :" if _target.ally else "Ennemi :"
	var health_text := "%d %%" % _target.health if _target.health >= 0 else ""
	var width := _width(_data, label, 21) + 8.0 + _width(_data, _target.who, 21)
	if health_text != "":
		width += 12.0 + _width(_data, health_text, 21)
	var at := size / 2.0 - position + Vector2(-width / 2.0, 80.0)
	at.x += _text(_data, at, label, 21, Color(INK, alpha), 0, true) + 8.0
	at.x += _text(_data, at, _target.who, 21, Color(TEAM[_target.team].lightened(0.25), alpha), 0, true) + 12.0
	if health_text != "":
		_text(_data, at, health_text, 21, Color(INK, alpha), 0, true)


# ------------------------------------------------------------------ helpers --

## Dark glass plate with a fine edge, and one corner cut off if asked
## (0 top left, 1 top right, 2 bottom right, 3 bottom left).
func _plate(rect: Rect2, cut_corner := -1, cut := 14.0, fill := GLASS, edge := EDGE) -> void:
	var a := rect.position
	var b := rect.end
	var points := PackedVector2Array()
	if cut_corner == 0:
		points.append_array([Vector2(a.x, a.y + cut), Vector2(a.x + cut, a.y)])
	else:
		points.append(a)
	if cut_corner == 1:
		points.append_array([Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut)])
	else:
		points.append(Vector2(b.x, a.y))
	if cut_corner == 2:
		points.append_array([Vector2(b.x, b.y - cut), Vector2(b.x - cut, b.y)])
	else:
		points.append(b)
	if cut_corner == 3:
		points.append_array([Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut)])
	else:
		points.append(Vector2(a.x, b.y))
	draw_colored_polygon(points, fill)
	points.append(points[0])
	draw_polyline(points, edge, 1.0, true)


## Text on a baseline; align 0 left, 1 centre, 2 right. The shadow is for
## text that floats over the world instead of sitting on a plate.
## Returns the width drawn.
func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color, align := 0, shadow := false) -> float:
	var width := _width(font, text, font_size)
	var x := at.x
	if align == 1:
		x -= width / 2.0
	elif align == 2:
		x -= width
	# On whole screen pixels, so the glyphs stay sharp.
	x = roundf(x * pixel) / pixel
	at.y = roundf(at.y * pixel) / pixel
	if shadow:
		draw_string_outline(font, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			maxi(3, font_size / 10), Color(0, 0, 0, 0.8 * color.a))
	draw_string(font, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	return width


func _width(font: Font, text: String, font_size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Quiet label followed by its value.
func _caption(at: Vector2, label: String, value: String) -> void:
	var width := _text(_small, at, label, 17, Color(INK, 0.6))
	if value != "":
		_text(_data, at + Vector2(width + 8.0, 0), value, 19, INK)


## Pennant on a pole, standing on `foot`.
func _flag_icon(foot: Vector2, height: float, color: Color) -> void:
	var top := foot + Vector2(0, -height)
	draw_line(foot, top, Color(INK, color.a), 1.5, true)
	draw_colored_polygon(PackedVector2Array([top, top + Vector2(height * 0.75, height * 0.28),
		top + Vector2(0, height * 0.56)]), color)


## A speech bubble, centred on `center`: an order.
func _order_icon(center: Vector2, color: Color) -> void:
	draw_rect(Rect2(center + Vector2(-9, -7), Vector2(18, 11)), color)
	draw_colored_polygon(PackedVector2Array([center + Vector2(-5, 3), center + Vector2(1, 3), center + Vector2(-5, 9)]), color)


## A skull centred on `center`: dead.
func _skull_icon(center: Vector2, height: float, color: Color) -> void:
	var unit := height / 18.0
	draw_circle(center + Vector2(0, -2.0) * unit, 7.5 * unit, color, true, -1.0, true)
	draw_rect(Rect2(center + Vector2(-4.5, 3.0) * unit, Vector2(9.0, 6.0) * unit), color)
	for side: float in [-1.0, 1.0]:
		draw_circle(center + Vector2(3.0 * side, -1.5) * unit, 2.1 * unit, Color.BLACK, true, -1.0, true)
		draw_rect(Rect2(center + Vector2(1.7 * side - 0.5, 5.5) * unit, Vector2(1.0, 3.5) * unit), Color.BLACK)


## A block of charges with a dark display and a short antenna, centred on `center`.
func _bomb_icon(center: Vector2, width: float, color: Color) -> void:
	var height := width * 0.6
	var body := Rect2(center - Vector2(width, height) / 2.0 + Vector2(0, height * 0.2), Vector2(width, height))
	draw_line(Vector2(body.end.x - width * 0.2, body.position.y), Vector2(body.end.x - width * 0.06, body.position.y - height * 0.55),
		Color(INK, color.a), 1.5, true)
	draw_rect(body, color)
	draw_rect(Rect2(body.position + Vector2(width * 0.2, height * 0.28), Vector2(width * 0.42, height * 0.36)),
		Color(0.05, 0.06, 0.07, color.a))


## The font file from assets/fonts: the imported resource, the file itself
## when nothing was imported yet, or the engine's font if it is missing.
static func _font(file: String) -> Font:
	if _fonts.has(file):
		return _fonts[file]
	var path := "res://assets/fonts/" + file
	var font: Font = null
	if ResourceLoader.exists(path):
		font = load(path)
	elif FileAccess.file_exists(path):
		var loaded := FontFile.new()
		if loaded.load_dynamic_font(path) == OK:
			font = loaded
	if font == null:
		font = ThemeDB.fallback_font
	_fonts[file] = font
	return font


## Same font with digits of equal width, so counters don't jitter.
static func _tabular(font: Font) -> Font:
	var variation := FontVariation.new()
	variation.base_font = font
	variation.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	return variation
