extends RefCounted
## What every menu is made of: one theme (colours, type, states of each
## control) and a few ready-made rows. Selected = pale and filled; the main
## action = amber and filled; keyboard or gamepad focus = an outline around
## the control, whatever its state.

const Skills := preload("res://scripts/skills.gd")
const HudCanvas := preload("res://scripts/hud_canvas.gd")

const INK := HudCanvas.INK
const AMBER := HudCanvas.AMBER
const DANGER := HudCanvas.DANGER
const SOFT := Color(0.66, 0.76, 0.77)
const PANEL := Color(0.031, 0.078, 0.094)
const RAISED := Color(0.078, 0.145, 0.165)
const RAISED_HOVER := Color(0.118, 0.208, 0.231)
const DARK := Color(0.02, 0.06, 0.075)
## Behind the arena on the start screen.
const TABLE := Color(0.075, 0.19, 0.22)

const MODES := {
	"ctf": {
		"name": "Capture du drapeau",
		"text": "Prends le drapeau adverse et rapporte-le à ta base pendant que le tien y est encore. Si tu meurs, tu reviens au bout de 5 secondes.",
	},
	"bomb": {
		"name": "Bombe",
		"text": "Une équipe pose la bombe sur le site A ou B, l'autre l'en empêche ou la désamorce. Si tu meurs, tu attends la manche suivante. Les rôles s'inversent après 4 manches.",
	},
}

static var _theme: Theme


## Flags or bomb, for the choice of a mode.
class ModeIcon extends Control:
	var kind := "ctf"
	var ink := INK:
		set(value):
			ink = value
			queue_redraw()

	func _init(mode: String) -> void:
		kind = mode
		custom_minimum_size = Vector2(76, 48)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if kind == "ctf":
			_flag(Vector2(4, 46), 44.0, HudCanvas.TEAM[0])
			_flag(Vector2(46, 46), 34.0, HudCanvas.TEAM[1])
		else:
			draw_line(Vector2(50, 20), Vector2(60, 6), ink, 3.0, true)
			draw_circle(Vector2(60, 6), 4.0, DANGER)
			draw_rect(Rect2(2, 20, 66, 27), AMBER)
			draw_rect(Rect2(14, 26, 32, 14), DARK)
			draw_rect(Rect2(18, 30, 16, 6), DANGER)

	func _flag(foot: Vector2, height: float, color: Color) -> void:
		var top := foot - Vector2(0, height)
		draw_line(foot, top, ink, 3.0, true)
		draw_colored_polygon(PackedVector2Array([top, top + Vector2(height * 0.75, height * 0.27), top + Vector2(0, height * 0.54)]), color)


# ------------------------------------------------------------------- theme --

static func stencil() -> Font:
	return HudCanvas._font("SairaStencilOne-Regular.ttf")


static func semibold() -> Font:
	return HudCanvas._font("BarlowCondensed-SemiBold.ttf")


static func medium() -> Font:
	return HudCanvas._font("BarlowCondensed-Medium.ttf")


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	_theme = t
	t.default_font = semibold()
	t.default_font_size = 23
	t.set_color("font_color", "Label", INK)

	# Ordinary buttons, then their variations.
	_button_type(t, "Button", RAISED, RAISED_HOVER, INK, 12)
	_button_type(t, "Choice", RAISED, RAISED_HOVER, INK, 12)
	for state: String in ["pressed", "hover_pressed"]:
		t.set_stylebox(state, "Choice", _box(INK, 12))
		t.set_color("font_%s_color" % state, "Choice", DARK)
	_button_type(t, "Primary", AMBER, AMBER.lightened(0.25), DARK, 14)
	t.set_font("font", "Primary", stencil())
	t.set_font_size("font_size", "Primary", 32)
	t.set_stylebox("focus", "Primary", _outline(INK, 6))
	_button_type(t, "Danger", DANGER.darkened(0.25), DANGER.darkened(0.1), Color.WHITE, 12)
	t.set_stylebox("focus", "Danger", _outline(INK, 6))

	# Entries of the rail: bare text, a bar beside the open page.
	_button_type(t, "Nav", Color(RAISED, 0.0), RAISED, SOFT, 14)
	t.set_font_size("font_size", "Nav", 28)
	t.set_color("font_hover_color", "Nav", INK)
	t.set_color("font_focus_color", "Nav", INK)
	for state: String in ["pressed", "hover_pressed"]:
		var open := _box(RAISED, 14)
		open.border_color = AMBER
		open.border_width_left = 5
		t.set_stylebox(state, "Nav", open)
		t.set_color("font_%s_color" % state, "Nav", INK)

	t.set_font_size("font_size", "LineEdit", 24)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(SOFT, 0.6))
	t.set_color("caret_color", "LineEdit", AMBER)
	t.set_color("selection_color", "LineEdit", Color(AMBER, 0.4))
	var field := _box(DARK, 12)
	field.border_color = Color(SOFT, 0.45)
	field.set_border_width_all(1)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", _outline(AMBER, 0))

	var track := _box(DARK.lightened(0.12), 0)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var filled := _box(INK, 0)
	filled.content_margin_top = 4
	filled.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	t.set_icon("grabber", "HSlider", _block(12, 28, INK))
	t.set_icon("grabber_highlight", "HSlider", _block(12, 28, AMBER))
	t.set_stylebox("focus", "HSlider", _outline(AMBER, 5))

	var bar := _box(Color(INK, 0.08), 0)
	bar.content_margin_left = 3
	bar.content_margin_right = 3
	t.set_stylebox("scroll", "VScrollBar", bar)
	for state: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(state, "VScrollBar", _box(Color(INK, 0.35 if state == "grabber" else 0.7), 0))
	return t


static func _button_type(t: Theme, type: String, color: Color, hover: Color, ink: Color, margin: float) -> void:
	if type != "Button":
		t.set_type_variation(type, "Button")
	t.set_stylebox("normal", type, _box(color, margin))
	t.set_stylebox("hover", type, _box(hover, margin))
	t.set_stylebox("pressed", type, _box(hover, margin))
	t.set_stylebox("hover_pressed", type, _box(hover, margin))
	t.set_stylebox("disabled", type, _box(Color(color, color.a * 0.45), margin))
	t.set_stylebox("focus", type, _outline(AMBER, 3))
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(state, type, ink)
	t.set_color("font_disabled_color", type, Color(ink, 0.45))


static func _box(color: Color, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(2)
	box.set_content_margin_all(margin)
	return box


## Drawn over the control, `gap` pixels out.
static func _outline(color: Color, gap: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = color
	box.set_border_width_all(3)
	box.set_corner_radius_all(3)
	box.set_expand_margin_all(gap)
	return box


static func _block(width: int, height: int, color: Color) -> Texture2D:
	var image := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


# ------------------------------------------------------------------ pieces --

static func column(gap := 14) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	return box


static func row(gap := 12) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", gap)
	return box


static func heading(text: String, font_size := 44) -> Label:
	var made := label(text, font_size)
	made.add_theme_font_override("font", stencil())
	return made


static func label(text: String, font_size := 23, color := INK) -> Label:
	var made := Label.new()
	made.text = text
	made.add_theme_font_size_override("font_size", font_size)
	made.add_theme_color_override("font_color", color)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


## Text on several lines. `lines`: room kept for it, so nothing below moves when it changes.
static func paragraph(text: String, lines := 0, color := SOFT) -> Label:
	var made := label(text, 22, color)
	made.add_theme_font_override("font", medium())
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.custom_minimum_size.y = lines * 30.0
	return made


## Sets a part of the page apart from what is above it.
static func gap(height := 12) -> Control:
	var made := Control.new()
	made.custom_minimum_size.y = height
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


static func spacer() -> Control:
	var made := Control.new()
	made.size_flags_vertical = Control.SIZE_EXPAND_FILL
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


static func button(text: String, action: Callable, variation := "") -> Button:
	var made := Button.new()
	made.text = text
	made.theme_type_variation = variation
	made.custom_minimum_size.y = 72.0 if variation == "Primary" else 50.0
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
	made.size_flags_stretch_ratio = 1.0
	made.clip_text = true
	return made


## Choice of the mode of the match: icon and name. Returns {mode: Button}.
static func mode_choices(parent: Control, compact: bool, action: Callable) -> Dictionary:
	var line := row()
	parent.add_child(line)
	var group := ButtonGroup.new()
	var made := {}
	for mode: String in MODES:
		var option := choice(MODES[mode].name, group, func() -> void: action.call(mode))
		line.add_child(option)
		made[mode] = option
		if compact:
			continue
		option.custom_minimum_size.y = 124
		option.alignment = HORIZONTAL_ALIGNMENT_LEFT
		option.text = ""
		var box := column(8)
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		option.add_child(box)
		var icon := ModeIcon.new(mode)
		box.add_child(icon)
		box.add_child(spacer())
		var title := label(MODES[mode].name, 25)
		box.add_child(title)
		option.toggled.connect(func(on: bool) -> void:
			icon.ink = DARK if on else INK
			title.add_theme_color_override("font_color", DARK if on else INK))
	return made


## Choice of the map, with its size (on a second line, unless `compact`). Returns {map id: Button}.
static func map_choices(parent: Control, compact: bool, action: Callable) -> Dictionary:
	var Level := preload("res://scripts/level.gd")
	var line := row()
	parent.add_child(line)
	var group := ButtonGroup.new()
	var made := {}
	for map: String in Level.MAPS:
		var extent := Level.map_size(map)
		var option := choice(Level.MAPS[map].name, group, func() -> void: action.call(map))
		if not compact:
			option.text += "\n%d × %d m" % [roundi(extent.x), roundi(extent.y)]
			option.alignment = HORIZONTAL_ALIGNMENT_LEFT
			option.custom_minimum_size.y = 80
		line.add_child(option)
		made[map] = option
	return made


## Choice of how good the AI soldiers are. Returns {level id: Button}.
static func skill_choices(parent: Control, action: Callable) -> Dictionary:
	var line := row()
	parent.add_child(line)
	var group := ButtonGroup.new()
	var made := {}
	for skill: String in Skills.LEVELS:
		var option := choice(Skills.LEVELS[skill].name, group, func() -> void: action.call(skill))
		line.add_child(option)
		made[skill] = option
	return made


## A key or a gamepad button, drawn as a small cap.
static func cap(text: String) -> Label:
	var made := label(text, 19)
	var box := _box(RAISED_HOVER, 0)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 1
	box.content_margin_bottom = 1
	box.border_color = Color(SOFT, 0.5)
	box.border_width_bottom = 2
	made.add_theme_stylebox_override("normal", box)
	made.custom_minimum_size.x = 28
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return made


## What the key at this place is called on the player's keyboard (Z for W on AZERTY).
static func key_name(physical: Key) -> String:
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(physical)
	return OS.get_keycode_string(DisplayServer.keyboard_get_label_from_physical(physical))
