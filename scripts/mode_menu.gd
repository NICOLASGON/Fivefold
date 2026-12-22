extends CanvasLayer
## Shown when the game starts: pick the map (it is rebuilt at once behind the
## menu), then the mode of the match, capture the flag or bomb, which starts
## it, over a slow flight around the arena. Mouse, arrows and Enter, keys
## 1 and 2 for the mode and C for the map, or a gamepad. L opens the local
## network screen.

signal chosen(mode: String)
signal map_chosen(map: String)
signal quit_requested
signal network_requested

const HudCanvas := preload("res://scripts/hud_canvas.gd")
const Level := preload("res://scripts/level.gd")

const INK := HudCanvas.INK
const AMBER := HudCanvas.AMBER
const GLASS := Color(0.035, 0.06, 0.075, 0.86)
const MODES := [
	{
		"id": "ctf", "icon": "flag", "name": "Capture du drapeau",
		"text": "Prends le drapeau rouge et ramène-le sur ta base pendant que le tien y est encore. Les morts reviennent au bout de 5 s.",
	},
	{
		"id": "bomb", "icon": "bomb", "name": "Bombe",
		"text": "Une équipe pose la bombe sur le site A ou B, l'autre l'en empêche ou la désamorce. Pas de retour en jeu pendant la manche. Changement de camp après 4 manches.",
	},
]


## Flag or bomb drawn large at the top of a card.
class ModeIcon extends Control:
	var kind := "flag"

	func _ready() -> void:
		custom_minimum_size = Vector2(0, 64)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var foot := Vector2(6, 58)
		if kind == "flag":
			var top := foot + Vector2(0, -52)
			draw_line(foot, top, INK, 3.0, true)
			draw_colored_polygon(PackedVector2Array([top, top + Vector2(44, 15), top + Vector2(0, 30)]), HudCanvas.TEAM[1])
			var top_blue := foot + Vector2(58, -40)
			draw_line(foot + Vector2(58, 0), top_blue, INK, 3.0, true)
			draw_colored_polygon(PackedVector2Array([top_blue, top_blue + Vector2(32, 11), top_blue + Vector2(0, 22)]), HudCanvas.TEAM[0])
		else:
			var body := Rect2(Vector2(4, 24), Vector2(74, 34))
			draw_line(Vector2(body.end.x - 16, body.position.y), Vector2(body.end.x - 4, 6), INK, 3.0, true)
			draw_circle(Vector2(body.end.x - 4, 6), 3.5, HudCanvas.DANGER)
			draw_rect(body, AMBER)
			for k in range(1, 3):
				var x := body.position.x + body.size.x * k / 3.0
				draw_line(Vector2(x, body.position.y), Vector2(x, body.end.y), Color(0, 0, 0, 0.35), 2.0)
			draw_rect(Rect2(body.position + Vector2(16, 9), Vector2(34, 15)), Color(0.05, 0.06, 0.07))
			draw_rect(Rect2(body.position + Vector2(20, 13), Vector2(18, 7)), HudCanvas.DANGER)


## The map selected when the menu opens.
var map := Level.DEFAULT_MAP

var _cards: Array[Button] = []
var _map_buttons := {}  # map id -> Button
var _done := false


func _ready() -> void:
	layer = 9
	var stencil := HudCanvas._font("SairaStencilOne-Regular.ttf")
	var data := HudCanvas._font("BarlowCondensed-SemiBold.ttf")
	var small := HudCanvas._font("BarlowCondensed-Medium.ttf")

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.04, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)

	column.add_child(_label("Mode de jeu", stencil, 76, INK, true))
	column.add_child(_label("5 contre 5 : toi et 4 alliés bleus contre 5 rouges, premier à 5 manches", data, 26, Color(INK, 0.8), true))
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	column.add_child(gap)

	var maps := HBoxContainer.new()
	maps.alignment = BoxContainer.ALIGNMENT_CENTER
	maps.add_theme_constant_override("separation", 14)
	column.add_child(maps)
	maps.add_child(_label("Carte", stencil, 30, INK, false))
	var group := ButtonGroup.new()
	for map_id: String in Level.MAPS:
		var button := _map_button(map_id, group, data)
		maps.add_child(button)
		_map_buttons[map_id] = button
	var gap_maps := Control.new()
	gap_maps.custom_minimum_size.y = 8
	column.add_child(gap_maps)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 28)
	column.add_child(row)
	for i in MODES.size():
		var card := _card(MODES[i], i + 1, stencil, data, small)
		row.add_child(card)
		_cards.append(card)

	var network := Button.new()
	network.text = "Multijoueur en réseau local (L)"
	style_button(network, data)
	network.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	network.pressed.connect(_open_network)
	column.add_child(network)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 24)
	column.add_child(footer)
	footer.add_child(_label("Clic, flèches et Entrée, ou touches 1 et 2   ·   C : changer de carte   ·   L : réseau local", small, 21, Color(INK, 0.7), false))
	var quit := Button.new()
	quit.text = "Quitter le jeu"
	quit.flat = true
	quit.focus_mode = Control.FOCUS_NONE
	quit.add_theme_font_override("font", data)
	quit.add_theme_font_size_override("font_size", 21)
	quit.add_theme_color_override("font_color", Color(INK, 0.7))
	quit.add_theme_color_override("font_hover_color", AMBER)
	quit.pressed.connect(func() -> void: quit_requested.emit())
	footer.add_child(quit)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_cards[0].grab_focus.call_deferred()


static func _label(text: String, font: Font, font_size: int, color: Color, centered: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	if centered:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## A map to play on: its name and size. The selected one stays lit in amber.
func _map_button(map_id: String, group: ButtonGroup, font: Font) -> Button:
	var button := Button.new()
	var extent := Level.map_size(map_id)
	button.text = "%s   %d × %d m" % [Level.MAPS[map_id].name, roundi(extent.x), roundi(extent.y)]
	button.toggle_mode = true
	button.button_group = group
	button.button_pressed = map_id == map
	style_button(button, font)
	button.pressed.connect(func() -> void: _pick_map(map_id))
	return button


## Dark glass, lit in amber when pointed at or selected (network screen too).
static func style_button(button: Button, font: Font) -> void:
	button.custom_minimum_size = Vector2(300, 52)
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", 24)
	for state: String in ["normal", "hover", "focus", "pressed", "hover_pressed"]:
		var style := StyleBoxFlat.new()
		var selected := state.ends_with("pressed")
		style.bg_color = Color(0.07, 0.1, 0.12, 0.92) if state != "normal" else GLASS
		style.border_color = AMBER if state != "normal" else Color(INK, 0.25)
		style.set_border_width_all(2 if selected else 1)
		style.border_width_left = 6 if selected else 1
		if state == "focus":
			style.draw_center = false  # drawn over the button: only its edge
		style.set_content_margin_all(10)
		button.add_theme_stylebox_override(state, style)
	button.add_theme_color_override("font_color", Color(INK, 0.75))
	for state: String in ["font_hover_color", "font_focus_color"]:
		button.add_theme_color_override(state, INK)
	for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, AMBER)


func _pick_map(map_id: String) -> void:
	if _done or map_id == map:
		return
	map = map_id
	_map_buttons[map_id].button_pressed = true
	map_chosen.emit(map_id)


## A large button: icon, name, what the mode is about, its key. Lit in amber
## when pointed at or selected.
func _card(mode: Dictionary, key: int, stencil: Font, data: Font, small: Font) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(470, 372)
	for state: String in ["normal", "hover", "focus", "pressed"]:
		var style := StyleBoxFlat.new()
		var lit := state != "normal"
		style.bg_color = Color(0.07, 0.1, 0.12, 0.92) if lit else GLASS
		style.border_color = AMBER if lit else Color(INK, 0.25)
		style.set_border_width_all(2 if lit else 1)
		style.border_width_left = 6 if lit else 1
		card.add_theme_stylebox_override(state, style)
	card.pressed.connect(func() -> void: _choose(mode.id))

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 30)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(box)
	var icon := ModeIcon.new()
	icon.kind = mode.icon
	box.add_child(icon)
	box.add_child(_label(mode.name, stencil, 42, INK, false))
	var text := _label(mode.text, data, 23, Color(INK, 0.85), false)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(text)
	box.add_child(_label("Touche %d" % key, small, 20, AMBER, false))
	return card


func _unhandled_input(event: InputEvent) -> void:
	# C: the next map.
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_C:
		get_viewport().set_input_as_handled()
		var ids: Array = Level.MAPS.keys()
		_pick_map(ids[(ids.find(map) + 1) % ids.size()])
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_L:
		get_viewport().set_input_as_handled()
		_open_network()
		return
	for i in _cards.size():
		if event.is_action_pressed("weapon_%d" % (i + 1)):
			get_viewport().set_input_as_handled()
			_choose(MODES[i].id)
			return


func _open_network() -> void:
	if not _done:
		_done = true
		network_requested.emit()


## Only the first choice counts.
func _choose(mode_id: String) -> void:
	if _done:
		return
	_done = true
	chosen.emit(mode_id)
