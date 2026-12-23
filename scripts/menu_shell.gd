extends CanvasLayer
## Frame shared by the start screen, the lobby and the pause menu: on the left
## a panel with a rail of entries and the page they open; the rest of the
## screen stays free for the arena or the game. Works the same with the mouse,
## the keyboard (arrows, Enter, Escape, Page Up / Down) and a gamepad (A, B,
## shoulder buttons).

const Kit := preload("res://scripts/menu_kit.gd")
const SettingsPage := preload("res://scripts/settings_page.gd")
const ControlsPage := preload("res://scripts/controls_page.gd")

const MARGIN := 36
const RAIL_WIDTH := 236
const PAGE_WIDTH := 476
## Width of the panel, in layout pixels.
const WIDTH := MARGIN * 4 + RAIL_WIDTH + PAGE_WIDTH - MARGIN

## The last thing used was a gamepad / the mouse: what the hints and the focus follow.
static var _gamepad := false
static var _pointer := false

var root: Control
## Page on show ("" before the first one).
var page := ""

var _title: Label
var _entries: VBoxContainer
var _bottom_entries: VBoxContainer
var _slot: MarginContainer
var _hints: HBoxContainer
var _builders := {}  # page -> what builds it
var _nav := {}  # page -> its Button in the rail
var _asking := false


func _ready() -> void:
	root = Control.new()
	root.theme = Kit.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_build_background()

	var panel := PanelContainer.new()
	var glass := StyleBoxFlat.new()
	glass.bg_color = Kit.PANEL
	glass.set_content_margin_all(MARGIN)
	glass.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", glass)
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.custom_minimum_size.x = WIDTH
	root.add_child(panel)
	var whole := Kit.column(20)
	panel.add_child(whole)

	var sides := Kit.row(MARGIN)
	sides.size_flags_vertical = Control.SIZE_EXPAND_FILL
	whole.add_child(sides)
	var rail := Kit.column(24)
	rail.custom_minimum_size.x = RAIL_WIDTH
	sides.add_child(rail)
	_title = Kit.heading("", 50)
	rail.add_child(_title)
	_entries = Kit.column(6)
	rail.add_child(_entries)
	rail.add_child(Kit.spacer())
	_bottom_entries = Kit.column(6)
	rail.add_child(_bottom_entries)
	_slot = MarginContainer.new()
	_slot.custom_minimum_size.x = PAGE_WIDTH
	_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sides.add_child(_slot)

	_hints = Kit.row(8)
	whole.add_child(_hints)
	_show_hints()


## Between the panel and the game: nothing, unless a menu needs something there.
func _build_background() -> void:
	pass


# ------------------------------------------------------------------ entries --

func set_title(text: String) -> void:
	_title.text = text


func clear_entries() -> void:
	for box: VBoxContainer in [_entries, _bottom_entries]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_nav.clear()
	_builders.clear()


## An entry that opens a page. `build` returns the page; if it has a
## `first_focus` metadata, that control gets the focus.
func add_page(id: String, text: String, build: Callable) -> void:
	_builders[id] = build
	var entry := Kit.button(text, open_page.bind(id), "Nav")
	entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
	entry.toggle_mode = true
	_entries.add_child(entry)
	_nav[id] = entry


func add_common_pages() -> void:
	add_page("settings", "Réglages", func() -> Control: return SettingsPage.new())
	add_page("controls", "Commandes", func() -> Control: return ControlsPage.new())


## An entry that does something at once.
func add_action(text: String, action: Callable, at_bottom := false) -> Button:
	var entry := Kit.button(text, action, "Nav")
	entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
	(_bottom_entries if at_bottom else _entries).add_child(entry)
	return entry


# -------------------------------------------------------------------- pages --

func open_page(id: String) -> void:
	page = id
	_asking = false
	_show(_builders[id].call())


## Asks before losing something. Cancel (or Escape) comes back to the page.
func ask(question: String, consequence: String, yes: String, action: Callable) -> void:
	var box := Kit.column(16)
	var title := Kit.heading(question, 38)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(title)
	box.add_child(Kit.paragraph(consequence))
	box.add_child(Kit.gap(4))
	var buttons := Kit.row()
	box.add_child(buttons)
	var no := Kit.button("Annuler", _back_from_question)
	var confirm := Kit.button(yes, action, "Danger")
	for button: Button in [no, confirm]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
	box.set_meta("first_focus", no)
	_asking = true
	_show(box)


func _back_from_question() -> void:
	open_page(page)


func _show(content: Control) -> void:
	for child in _slot.get_children():
		_slot.remove_child(child)
		child.queue_free()
	for id: String in _nav:
		_nav[id].set_pressed_no_signal(id == page and not _asking)
	_slot.add_child(content)
	content.modulate.a = 0.0
	content.create_tween().tween_property(content, "modulate:a", 1.0, 0.12)
	var first: Control = content.get_meta("first_focus") if content.has_meta("first_focus") else null
	if first == null:
		first = _nav.get(page)
	if first:
		focus(first)


## The outline only shows for the keyboard and the gamepad.
func focus(control: Control) -> void:
	if control.is_inside_tree() and control.is_visible_in_tree():
		control.grab_focus(_pointer)


# -------------------------------------------------------------------- input --

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		_used(true, false)
	elif event is InputEventKey:
		_used(false, false)
	elif event is InputEventMouseButton or (event is InputEventMouseMotion and event.relative.length() > 2.0):
		_used(false, true)


func _used(gamepad: bool, pointer: bool) -> void:
	_pointer = pointer
	if gamepad != _gamepad:
		_gamepad = gamepad
		_show_hints()


func _unhandled_input(event: InputEvent) -> void:
	if not root.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _asking:
			_back_from_question()
		else:
			_back()
	elif event.is_action_pressed("ui_page_down") or _is_button(event, JOY_BUTTON_RIGHT_SHOULDER):
		get_viewport().set_input_as_handled()
		_turn_page(1)
	elif event.is_action_pressed("ui_page_up") or _is_button(event, JOY_BUTTON_LEFT_SHOULDER):
		get_viewport().set_input_as_handled()
		_turn_page(-1)


func _is_button(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and event.pressed and event.button_index == button


func _turn_page(step: int) -> void:
	var ids := _nav.keys()
	if ids.is_empty():
		return
	var at := ids.find(page)
	Sfx.play("ui_press")
	open_page(ids[posmod(at + step, ids.size()) if at >= 0 else (0 if step > 0 else ids.size() - 1)])


## Escape or B, when no question is asked.
func _back() -> void:
	pass


func _show_hints() -> void:
	for child in _hints.get_children():
		_hints.remove_child(child)
		child.queue_free()
	var hints := [["Croix", "Choisir"], ["A", "Valider"], ["B", "Retour"], ["LB / RB", "Changer de page"]] if _gamepad \
		else [["Flèches", "Choisir"], ["Entrée", "Valider"], ["Échap", "Retour"]]
	for hint: Array in hints:
		_hints.add_child(Kit.cap(hint[0]))
		var what := Kit.label(hint[1], 19, Kit.SOFT)
		_hints.add_child(what)
		var gap := Control.new()
		gap.custom_minimum_size.x = 12
		_hints.add_child(gap)
