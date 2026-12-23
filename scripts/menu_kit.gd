extends RefCounted
## What every menu is made of: one theme (colours, type, states of each
## control) and a few ready-made pieces. The menus are dark, light on them being
## what is selected, and speak with the colours of the two teams: blue = yours, the
## main action and the focus; red = the opponents and what destroys something.
## Over the game they are of glass (see `glass`).

const Skills := preload("res://scripts/skills.gd")
const HudCanvas := preload("res://scripts/hud_canvas.gd")

## The page, and the surfaces laid on it.
const GROUND := Color(0.075, 0.09, 0.112)
const SURFACE := Color(0.105, 0.125, 0.152)
## Buttons on a surface or on glass, then those straight on the page.
const RAISED := Color(1, 1, 1, 0.1)
const RAISED_HOVER := Color(1, 1, 1, 0.2)
const SOLID := Color(0.17, 0.195, 0.23)
const SOLID_HOVER := Color(0.25, 0.28, 0.325)
const TEXT := Color(0.965, 0.973, 0.98)
const SOFT := Color(0.74, 0.785, 0.83)
## What is selected is light, and written on in dark.
const DARK := Color(0.067, 0.086, 0.11)
const DARK_SOFT := Color(0.29, 0.335, 0.385)
const LINE := Color(0.72, 0.76, 0.8)
const BLUE := Color(0.075, 0.27, 0.84)
const RED := Color(0.8, 0.145, 0.11)
## The same as lines or text on dark.
const BLUE_LIGHT := Color(0.45, 0.65, 1.0)
const RED_LIGHT := Color(1.0, 0.52, 0.46)
const TEAM_LIGHT: Array[Color] = [BLUE_LIGHT, RED_LIGHT]
const TEAM: Array[Color] = [BLUE, RED]

## Free space on both sides of the screen.
const SIDE := 64
## Main action of a deck, at its right end.
const ACTION_WIDTH := 330

const MODES := {
	"ctf": {
		"name": "Capture du drapeau",
		"aim": "Rapporte celui d'en face",
		"text": "Prends le drapeau adverse et rapporte-le à ta base pendant que le tien y est encore. Si tu meurs, tu reviens au bout de 5 secondes.",
	},
	"bomb": {
		"name": "Bombe",
		"aim": "Pose-la, ou désamorce-la",
		"text": "Une équipe pose la bombe sur le site A ou B, l'autre l'en empêche ou la désamorce. Si tu meurs, tu attends la manche suivante. Les rôles s'inversent après 4 manches.",
	},
}

## What to expect from the AI soldiers of each level (see skills.gd).
const SKILL_TEXTS := {
	"easy": "Visent mal, réagissent tard",
	"normal": "Un match équilibré",
	"hard": "Précis, et vite sur toi",
	"expert": "Visent souvent la tête",
}

static var _theme: Theme
static var _fonts := {}


## A map from above: its picture once it is taken (see map_pictures.gd), its
## plan until then. Lies like the model on the start screen: the blue team's
## end on the left, the red one's on the right.
class Plan extends Control:
	const Pictures := preload("res://scripts/map_pictures.gd")
	const Level := preload("res://scripts/level.gd")
	## How dark each kind of cell is; the others are open floor.
	const SHADES := {"X": 1.0, "#": 1.0, "o": 0.7, "O": 0.7, "m": 0.55, "M": 0.55, "c": 0.4, "C": 0.4,
		"w": 0.6, "d": 0.45, "b": 0.45, "l": 0.45, "a": 0.45, "g": 0.45, "k": 0.7, "h": 0.6, "L": 0.7, "p": 0.16, "1": 0.16, "2": 0.16, "=": 0.1,
		"D": 0.3, "W": 0.8}
	var map := ""
	var _shown: Texture2D
	var ink := TEXT:
		set(value):
			ink = value
			queue_redraw()

	func _init(map_id: String) -> void:
		map = map_id
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _process(_delta: float) -> void:
		_shown = Pictures.taken.get(map)
		if _shown:
			set_process(false)
			queue_redraw()

	func _draw() -> void:
		if _shown:
			# Fills the room it has, without being stretched.
			var whole := _shown.get_size()
			var part := size * minf(whole.x / size.x, whole.y / size.y)
			draw_texture_rect_region(_shown, Rect2(Vector2.ZERO, size), Rect2((whole - part) / 2.0, part))
			return
		var plan: Array = Level.MAPS[map].ground
		var over: Array = Level.MAPS[map].upper
		var unit := minf(size.y / plan[0].length(), size.x / plan.size())
		var corner := ((size - Vector2(plan.size(), plan[0].length()) * unit) / 2.0).round()
		draw_rect(Rect2(corner, Vector2(plan.size(), plan[0].length()) * unit), SOLID)
		for row in plan.size():
			# Runs of the same shade in one piece: no seams between the cells.
			var from := 0
			for col in range(1, plan[row].length() + 1):
				var shade := _shade(plan, over, row, from)
				if col < plan[row].length() and _shade(plan, over, row, col) == shade:
					continue
				if shade > 0.0:
					draw_rect(Rect2(corner + Vector2(plan.size() - 1 - row, from) * unit, Vector2(1, col - from) * unit), Color(TEXT, shade * 0.3))
				from = col

	func _shade(plan: Array, over: Array, row: int, col: int) -> float:
		return maxf(SHADES.get(plan[row][col], 0.0), 0.28 if over[row][col] != " " else 0.0)


## The flag, or the bomb, in one colour.
class ModeIcon extends Control:
	var mode := ""
	var ink := TEXT:
		set(value):
			ink = value
			queue_redraw()

	func _init(kind: String) -> void:
		mode = kind
		custom_minimum_size = Vector2(44, 44)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if mode == "ctf":
			draw_rect(Rect2(7, 3, 4, 39), ink)
			draw_colored_polygon(PackedVector2Array([Vector2(13, 5), Vector2(40, 5), Vector2(33, 14.5), Vector2(40, 24), Vector2(13, 24)]), ink)
		else:
			# Its body with the screen and the keys cut out, and the antenna.
			draw_line(Vector2(33, 15), Vector2(38, 4), ink, 3.0, true)
			for piece: Rect2 in [Rect2(3, 14, 38, 5), Rect2(3, 28, 38, 4), Rect2(3, 37, 38, 4), Rect2(3, 14, 5, 27), Rect2(36, 14, 5, 27),
					Rect2(12, 21.5, 14, 4), Rect2(14, 32, 4, 5), Rect2(23, 32, 4, 5)]:
				draw_rect(piece, ink)


## As many bars filled as the level is high, out of four.
class Gauge extends Control:
	var level := 1
	var ink := TEXT:
		set(value):
			ink = value
			queue_redraw()

	func _init(height: int) -> void:
		level = height
		custom_minimum_size = Vector2(70, 8)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in 4:
			draw_rect(Rect2(i * 18.0, 0, 15, 6), Color(ink, 1.0 if i < level else 0.22))


## The triangle that starts things.
class PlayIcon extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(40, 44)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_colored_polygon(PackedVector2Array([Vector2(2, 2), Vector2(38, 22), Vector2(2, 42)]), Color.WHITE)


# ------------------------------------------------------------------- theme --

## Archivo, at that weight (100 to 900) and width (62 to 125, 100 = normal).
static func font(weight: int, width := 100) -> Font:
	var key := weight * 1000 + width
	if not _fonts.has(key):
		var server := TextServerManager.get_primary_interface()
		var made := FontVariation.new()
		made.base_font = HudCanvas._font("Archivo-Variable.ttf")
		made.variation_opentype = {server.name_to_tag("wght"): weight, server.name_to_tag("wdth"): width}
		made.opentype_features = {server.name_to_tag("tnum"): 1}
		_fonts[key] = made
	return _fonts[key]


static func display() -> Font:
	return font(800, 122)


static func semibold() -> Font:
	return font(600)


static func medium() -> Font:
	return font(480)


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	_theme = t
	t.default_font = semibold()
	t.default_font_size = 20
	t.set_color("font_color", "Label", TEXT)

	# Ordinary buttons, then their variations.
	_button_type(t, "Button", RAISED, RAISED_HOVER, TEXT, 14)
	_button_type(t, "Choice", RAISED, RAISED_HOVER, TEXT, 14)
	for state: String in ["pressed", "hover_pressed"]:
		t.set_stylebox(state, "Choice", _box(TEXT, 14))
		t.set_color("font_%s_color" % state, "Choice", DARK)
	# The same, straight on the page instead of a surface.
	_button_type(t, "Page", SOLID, SOLID_HOVER, TEXT, 14)
	_button_type(t, "PageChoice", SOLID, SOLID_HOVER, TEXT, 14)
	for state: String in ["pressed", "hover_pressed"]:
		t.set_stylebox(state, "PageChoice", _box(TEXT, 14))
		t.set_color("font_%s_color" % state, "PageChoice", DARK)
	_button_type(t, "Primary", BLUE, BLUE.lightened(0.14), Color.WHITE, 24)
	_button_type(t, "Danger", RED, RED.lightened(0.14), Color.WHITE, 24)
	for type: String in ["Primary", "Danger"]:
		t.set_font("font", type, display())
		t.set_font_size("font_size", type, 25)
	# At the end of a deck, against the edges of the screen: outlined inside.
	for type: String in ["Primary", "Danger"]:
		var flush := type + "Flush"
		_button_type(t, flush, BLUE if type == "Primary" else RED, (BLUE if type == "Primary" else RED).lightened(0.14), Color.WHITE, 24)
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			t.get_stylebox(state, flush).set_corner_radius_all(0)
		t.set_font("font", flush, display())
		t.set_font_size("font_size", flush, 27)
		t.set_stylebox("focus", flush, _outline(Color.WHITE, -9))

	# Entries of the top bar: bare text, underlined on the open page.
	_button_type(t, "Nav", Color(TEXT, 0.0), Color(TEXT, 0.07), SOFT, 16)
	t.set_font_size("font_size", "Nav", 21)
	for state: String in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(state, "Nav", TEXT)
	for state: String in ["pressed", "hover_pressed"]:
		var open := _box(Color(TEXT, 0.0), 16)
		open.set_corner_radius_all(0)
		open.border_color = BLUE_LIGHT
		open.border_width_bottom = 5
		t.set_stylebox(state, "Nav", open)
	t.set_stylebox("focus", "Nav", _outline(BLUE_LIGHT, 0))

	t.set_font_size("font_size", "LineEdit", 21)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(SOFT, 0.7))
	t.set_color("caret_color", "LineEdit", BLUE_LIGHT)
	t.set_color("selection_color", "LineEdit", Color(BLUE_LIGHT, 0.35))
	var field := _box(SURFACE, 14)
	field.border_color = SOFT
	field.set_border_width_all(1)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", _outline(BLUE_LIGHT, 0))

	var track := _box(Color(TEXT, 0.18), 0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var filled := _box(BLUE_LIGHT, 0)
	filled.content_margin_top = 3
	filled.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	t.set_icon("grabber", "HSlider", _disc(26, TEXT))
	t.set_icon("grabber_highlight", "HSlider", _disc(26, BLUE_LIGHT))
	t.set_stylebox("focus", "HSlider", _outline(BLUE_LIGHT, 6))

	var bar := _box(Color(TEXT, 0.08), 0)
	bar.content_margin_left = 3
	bar.content_margin_right = 3
	t.set_stylebox("scroll", "VScrollBar", bar)
	for state: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(state, "VScrollBar", _box(Color(TEXT, 0.35 if state == "grabber" else 0.7), 0))
	return t


static func _button_type(t: Theme, type: String, color: Color, hover: Color, ink: Color, margin: float) -> void:
	if type != "Button":
		t.set_type_variation(type, "Button")
	t.set_stylebox("normal", type, _box(color, margin))
	t.set_stylebox("hover", type, _box(hover, margin))
	t.set_stylebox("pressed", type, _box(hover, margin))
	t.set_stylebox("hover_pressed", type, _box(hover, margin))
	t.set_stylebox("disabled", type, _box(Color(color, color.a * 0.5), margin))
	t.set_stylebox("focus", type, _outline(BLUE_LIGHT, 4))
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(state, type, ink)
	t.set_color("font_disabled_color", type, Color(ink, 0.5))


static func _box(color: Color, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(5)
	box.set_content_margin_all(margin)
	box.content_margin_top = minf(margin, 8.0)
	box.content_margin_bottom = minf(margin, 8.0)
	return box


## Drawn over the control, `gap` pixels out (or in, below 0).
static func _outline(color: Color, gap: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = color
	box.set_border_width_all(3)
	box.set_corner_radius_all(maxi(5 + int(gap), 3))
	box.set_expand_margin_all(gap)
	return box


## Drawn twice as large as shown, to stay sharp on dense screens.
static func _disc(width: int, color: Color) -> Texture2D:
	var side := width * 2
	var image := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	for y in side:
		for x in side:
			var far := Vector2(x + 0.5 - width, y + 0.5 - width).length()
			image.set_pixel(x, y, Color(color, clampf(width - far, 0.0, 1.0)))
	var made := ImageTexture.create_from_image(image)
	made.set_size_override(Vector2i(width, width))
	return made


# ------------------------------------------------------------------ pieces --

static func column(gap := 14) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	return box


static func row(gap := 12) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	return box


## A surface; `left`, `top`... : the room inside it.
static func panel(color: Color, left := 0, top := 0, right := 0, bottom := 0, radius := 0) -> PanelContainer:
	var made := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.content_margin_left = left
	style.content_margin_top = top
	style.content_margin_right = right
	style.content_margin_bottom = bottom
	style.set_corner_radius_all(radius)
	made.add_theme_stylebox_override("panel", style)
	return made


## Makes a surface of dark glass: what is behind it is guessed, out of focus.
static func glass(surface: PanelContainer) -> void:
	var frosted := ShaderMaterial.new()
	frosted.shader = preload("res://shaders/frosted.gdshader")
	frosted.set_shader_parameter("tint", Color(0.035, 0.045, 0.06))
	frosted.set_shader_parameter("cover", 0.74)
	frosted.set_shader_parameter("blur", 4.0)
	surface.material = frosted


static func heading(text: String, font_size := 44, color := TEXT) -> Label:
	var made := label(text, font_size, color)
	made.add_theme_font_override("font", display())
	made.add_theme_constant_override("line_spacing", -roundi(font_size * 0.12))
	return made


static func label(text: String, font_size := 20, color := TEXT) -> Label:
	var made := Label.new()
	made.text = text
	made.add_theme_font_size_override("font_size", font_size)
	made.add_theme_color_override("font_color", color)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


## Text on several lines. `lines`: room kept for it, so nothing below moves when it changes.
static func paragraph(text: String, lines := 0, color := SOFT) -> Label:
	var made := label(text, 20, color)
	made.add_theme_font_override("font", medium())
	made.add_theme_constant_override("line_spacing", 5)
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.custom_minimum_size.y = lines * 28.0
	return made


## Sets a part of the page apart from what is above it.
static func gap(height := 12) -> Control:
	var made := Control.new()
	made.custom_minimum_size.y = height
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


## Takes the free room, in a row as in a column.
static func spacer() -> Control:
	var made := Control.new()
	made.size_flags_vertical = Control.SIZE_EXPAND_FILL
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


static func button(text: String, action: Callable, variation := "") -> Button:
	var made := Button.new()
	made.text = text
	made.theme_type_variation = variation
	made.custom_minimum_size.y = 72.0 if variation in ["Primary", "Danger"] else 52.0
	made.pressed.connect(func() -> void: Sfx.play("ui_press"))
	made.pressed.connect(action)
	clickable(made)
	return made


## What everything that can be clicked has in common: the hand pointer (the
## arrow while disabled), and a tick when the pointer, the arrows or the stick
## reach it.
static func clickable(control: Control) -> void:
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if control is Button:
		control.draw.connect(func() -> void:  # redrawn whenever it is enabled or disabled
			control.mouse_default_cursor_shape = Control.CURSOR_ARROW if control.disabled else Control.CURSOR_POINTING_HAND)
	control.mouse_entered.connect(func() -> void:
		if not (control is Button and control.disabled):
			Sfx.play("ui_move"))
	control.focus_entered.connect(func() -> void:
		for action: String in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_focus_next", "ui_focus_prev"]:
			if Input.is_action_pressed(action):
				Sfx.play("ui_move")
				return)


## One of several options, side by side; `group` keeps a single one selected.
static func choice(text: String, group: ButtonGroup, action: Callable) -> Button:
	var made := button(text, action, "Choice")
	made.toggle_mode = true
	made.button_group = group
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.size_flags_vertical = Control.SIZE_EXPAND_FILL
	made.clip_text = true
	return made


# -------------------------------------------------------------------- deck --

## The band at the bottom of the screen: `content` on the left, and against the
## right edge the button that does the main thing, if there is one.
static func deck(content: Control, action: Button = null) -> HBoxContainer:
	var line := row(0)
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.add_theme_constant_override("margin_left", SIDE)
	room.add_theme_constant_override("margin_right", 32 if action else SIDE)
	room.add_theme_constant_override("margin_top", 20)
	room.add_theme_constant_override("margin_bottom", 26)
	room.add_child(content)
	line.add_child(room)
	if action:
		action.theme_type_variation += "Flush"
		action.custom_minimum_size.x = ACTION_WIDTH
		line.add_child(action)
	return line


## Everything a match is made of, for the start screen and the lobby of the
## host. Returns {root, modes: {id: Button}, maps, skills, start: Button,
## start_title: Label}.
static func match_deck(pick_mode: Callable, pick_map: Callable, pick_skill: Callable, start: Callable) -> Dictionary:
	var Level := preload("res://scripts/level.gd")
	var line := row(24)
	var made := {"modes": {}, "maps": {}, "skills": {}}

	var modes := _deck_part(line, "Mode", 296)
	var stack := column(10)
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	modes.add_child(stack)
	var group := ButtonGroup.new()
	for mode: String in MODES:
		var option := _mode_card(mode, group, func() -> void: pick_mode.call(mode))
		stack.add_child(option)
		made.modes[mode] = option

	_deck_rule(line)
	var maps := _deck_part(line, "Carte", 0)
	maps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cards := row(10)
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	maps.add_child(cards)
	group = ButtonGroup.new()
	for map: String in Level.MAPS:
		var card := _map_card(map, group, func() -> void: pick_map.call(map))
		cards.add_child(card)
		made.maps[map] = card

	_deck_rule(line)
	var skills := _deck_part(line, "Adversaires IA", 256)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	skills.add_child(grid)
	var expect := label("", 17, SOFT)
	expect.add_theme_font_override("font", medium())
	skills.add_child(expect)
	group = ButtonGroup.new()
	for skill: String in Skills.LEVELS:
		var option := _skill_card(skill, group, func() -> void: pick_skill.call(skill))
		option.toggled.connect(func(on: bool) -> void:
			if on:
				expect.text = SKILL_TEXTS.get(skill, ""))
		grid.add_child(option)
		made.skills[skill] = option

	# The main action says what it starts.
	made.start = button("", start, "Primary")
	var inside := _inside(made.start, column(4), 28)
	inside.add_child(PlayIcon.new())
	inside.add_child(spacer())
	made.start_title = heading("Lancer la partie", 28, Color.WHITE)
	inside.add_child(made.start_title)
	var picked := {"mode": "", "map": ""}
	var summary := label("", 19, Color(1, 1, 1, 0.88))
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inside.add_child(summary)
	var follow := func(option: Button, what: String, text: String) -> void:
		option.toggled.connect(func(on: bool) -> void:
			if on:
				picked[what] = text
				summary.text = "%s sur %s" % [picked.mode, picked.map])
	for mode: String in MODES:
		follow.call(made.modes[mode], "mode", MODES[mode].name)
	for map: String in Level.MAPS:
		follow.call(made.maps[map], "map", Level.MAPS[map].name)
	made.root = deck(line, made.start)
	return made


static func _deck_part(line: Control, title: String, width: int) -> VBoxContainer:
	var part := column(10)
	part.custom_minimum_size = Vector2(width, 226)
	part.add_child(label(title, 19))
	line.add_child(part)
	return part


static func _deck_rule(line: Control) -> void:
	var rule := ColorRect.new()
	rule.color = Color(TEXT, 0.18)
	rule.custom_minimum_size.x = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(rule)


## Lays `box` over the whole button, `margin` pixels in.
static func _inside(option: Button, box: BoxContainer, margin: int) -> BoxContainer:
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, margin)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	option.add_child(box)
	return box


## What is drawn on a card turns dark when the card is selected.
static func _follow_choice(card: Button, inked: Array, softer: Array) -> void:
	card.toggled.connect(func(on: bool) -> void:
		for piece: Control in inked + softer:
			var color := DARK if on else TEXT
			if softer.has(piece):
				color = DARK_SOFT if on else SOFT
			if piece is Label:
				piece.add_theme_color_override("font_color", color)
			else:
				piece.ink = color)


## The icon of the mode, its name and what it is about.
static func _mode_card(mode: String, group: ButtonGroup, action: Callable) -> Button:
	var card := choice("", group, action)
	var box := _inside(card, row(16), 16)
	var icon := ModeIcon.new(mode)
	box.add_child(icon)
	var texts := column(0)
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(texts)
	var title := label(MODES[mode].name, 20)
	var aim := label(MODES[mode].aim, 17, SOFT)
	aim.add_theme_font_override("font", medium())
	texts.add_child(title)
	texts.add_child(aim)
	_follow_choice(card, [icon, title], [aim])
	return card


## The level and how high it is.
static func _skill_card(skill: String, group: ButtonGroup, action: Callable) -> Button:
	var card := choice("", group, action)
	var box := _inside(card, column(7), 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := label(Skills.LEVELS[skill].name, 19)
	var gauge := Gauge.new(Skills.LEVELS.keys().find(skill) + 1)
	box.add_child(title)
	box.add_child(gauge)
	_follow_choice(card, [title, gauge], [])
	return card


## The map from above, its name and its size.
static func _map_card(map: String, group: ButtonGroup, action: Callable) -> Button:
	var Level := preload("res://scripts/level.gd")
	var card := choice("", group, action)
	var box := _inside(card, column(0), 6)
	var plan := Plan.new(map)
	plan.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(plan)
	box.add_child(gap(6))
	var extent := Level.map_size(map)
	var title := label(Level.MAPS[map].name, 19)
	var room := label("%d × %d m" % [roundi(extent.x), roundi(extent.y)], 16, SOFT)
	for text: Label in [title, room]:
		var inset := MarginContainer.new()
		inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inset.add_theme_constant_override("margin_left", 6)
		text.clip_text = true
		inset.add_child(text)
		box.add_child(inset)
	box.add_child(gap(2))
	_follow_choice(card, [plan, title], [room])
	return card


# -------------------------------------------------------------------- keys --

## A key or a gamepad button, drawn as a small cap.
static func cap(text: String) -> Label:
	var made := label(text, 17, DARK)
	var box := _box(TEXT, 0)
	box.content_margin_left = 9
	box.content_margin_right = 9
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	box.border_color = LINE
	box.set_border_width_all(1)
	box.border_width_bottom = 3
	made.add_theme_stylebox_override("normal", box)
	made.custom_minimum_size.x = 30
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return made


## What the key at this place is called on the player's keyboard (Z for W on AZERTY).
static func key_name(physical: Key) -> String:
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(physical)
	return OS.get_keycode_string(DisplayServer.keyboard_get_label_from_physical(physical))
