extends CanvasLayer
## Frame shared by the start screen, the lobby and the pause menu: a bar of
## entries at the top, the page they open, and a band at the bottom (the deck)
## for what can be done from there, with the main action at its right end.
## Works the same with the mouse, the keyboard (arrows, Enter, Escape, Page Up
## / Down) and a gamepad (A, B, shoulder buttons).

const Kit := preload("res://scripts/menu_kit.gd")
const SettingsPage := preload("res://scripts/settings_page.gd")
const ControlsPage := preload("res://scripts/controls_page.gd")

const BAR_HEIGHT := 84

## The last thing used was a gamepad / the mouse: what the hints and the focus follow.
static var _gamepad := false
static var _pointer := false

var root: Control
## Page on show ("" before the first one).
var page := ""

var _title: Label
var _entries: HBoxContainer
var _end_entries: HBoxContainer
var _slot: MarginContainer
var _deck: PanelContainer
var _question: Control
var _hints: HBoxContainer
var _builders := {}  # page -> what builds it
var _nav := {}  # page -> its Button in the bar
var _asking := false


func _ready() -> void:
	root = Control.new()
	root.theme = Kit.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_build_background()

	var whole := Kit.column(0)
	whole.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	whole.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(whole)

	var edges := _margins(Kit.SIDE, 0, Kit.SIDE - 16, 0)
	whole.add_child(edges)
	var bar := Kit.row(8)
	bar.custom_minimum_size.y = BAR_HEIGHT
	edges.add_child(bar)
	_title = Kit.heading("", 28)
	_title.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_title)
	var apart := Control.new()
	apart.custom_minimum_size.x = 28
	bar.add_child(apart)
	_entries = Kit.row(4)
	bar.add_child(_entries)
	bar.add_child(Kit.spacer())
	_hints = Kit.row(8)
	bar.add_child(_hints)
	_end_entries = Kit.row(4)
	bar.add_child(_end_entries)

	_slot = _margins(Kit.SIDE, 28, Kit.SIDE, 32)
	_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	whole.add_child(_slot)

	_deck = Kit.panel(Kit.SURFACE)
	Kit.glass(_deck)
	_deck.visible = false
	whole.add_child(_deck)
	_show_hints()


func _margins(left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var made := MarginContainer.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_constant_override("margin_left", left)
	made.add_theme_constant_override("margin_top", top)
	made.add_theme_constant_override("margin_right", right)
	made.add_theme_constant_override("margin_bottom", bottom)
	return made


## Behind everything.
func _build_background() -> void:
	var plain := ColorRect.new()
	plain.color = Kit.GROUND
	plain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(plain)


# ------------------------------------------------------------------ entries --

func set_title(text: String) -> void:
	_title.text = text


func clear_entries() -> void:
	for box: HBoxContainer in [_entries, _end_entries]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_nav.clear()
	_builders.clear()


## An entry that opens a page. `build` returns the page. Its metadata, all
## optional: `first_focus`, the control that gets the focus; `deck`, what goes
## in the band at the bottom.
func add_page(id: String, text: String, build: Callable) -> void:
	_builders[id] = build
	var entry := Kit.button(text, open_page.bind(id), "Nav")
	entry.toggle_mode = true
	_entries.add_child(entry)
	_nav[id] = entry


func add_common_pages() -> void:
	add_page("settings", "Réglages", func() -> Control: return SettingsPage.new())
	add_page("controls", "Commandes", func() -> Control: return ControlsPage.new())


## An entry at the end of the bar, that does something at once.
func add_action(text: String, action: Callable) -> Button:
	var entry := Kit.button(text, action, "Nav")
	_end_entries.add_child(entry)
	return entry


## A band between the bar and the page, for news that belongs to no page.
func add_band(band: Control) -> void:
	_slot.add_sibling(band)
	band.get_parent().move_child(band, _slot.get_index())


# -------------------------------------------------------------------- pages --

func open_page(id: String) -> void:
	var content: Control = _builders[id].call()
	page = id
	_asking = false
	_question = null
	for box: Container in [_slot, _deck]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	for entry: String in _nav:
		_nav[entry].set_pressed_no_signal(entry == page)
	var deck: Control = content.get_meta("deck") if content.has_meta("deck") else _common_deck()
	_deck.visible = deck != null
	if deck:
		_deck.add_child(deck)
	_slot.add_child(content)
	_on_page(id)
	content.modulate.a = 0.0
	content.create_tween().tween_property(content, "modulate:a", 1.0, 0.12)
	_focus_first()


## The deck of the pages that don't bring their own.
func _common_deck() -> Control:
	return null


## Called each time a page is shown.
func _on_page(_id: String) -> void:
	pass


func _focus_first() -> void:
	var content := _slot.get_child(0)
	var first: Control = content.get_meta("first_focus") if content.has_meta("first_focus") else _nav.get(page)
	if first:
		focus(first)


## Asks before losing something: the question takes the place of the deck.
## Cancel (or Escape) brings it back.
func ask(question: String, consequence: String, yes: String, action: Callable) -> void:
	if _asking:
		_back_from_question()
	var line := Kit.row(48)
	var texts := Kit.column(6)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(texts)
	texts.add_child(Kit.heading(question, 32))
	texts.add_child(Kit.paragraph(consequence))
	var no := Kit.button("Annuler", _back_from_question)
	no.custom_minimum_size = Vector2(180, 64)
	no.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(no)
	_question = Kit.deck(line, Kit.button(yes, action, "Danger"))
	for child: Control in _deck.get_children():
		child.visible = false
	_deck.add_child(_question)
	_deck.visible = true
	_asking = true
	focus(no)


func _back_from_question() -> void:
	_asking = false
	_deck.remove_child(_question)
	_question.queue_free()
	_question = null
	for child: Control in _deck.get_children():
		child.visible = true
	_deck.visible = _deck.get_child_count() > 0
	_focus_first()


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
	var changed := gamepad != _gamepad or pointer != _pointer
	_pointer = pointer
	_gamepad = gamepad
	if changed:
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


## Only for those who play without the mouse: it needs no explanation.
func _show_hints() -> void:
	_hints.visible = not _pointer
	for child in _hints.get_children():
		_hints.remove_child(child)
		child.queue_free()
	var hints := [["Croix", "Choisir"], ["A", "Valider"], ["B", "Retour"], ["LB / RB", "Page"]] if _gamepad \
		else [["Flèches", "Choisir"], ["Entrée", "Valider"], ["Échap", "Retour"]]
	for hint: Array in hints:
		var key := Kit.cap(hint[0])
		key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_hints.add_child(key)
		_hints.add_child(Kit.label(hint[1], 17, Kit.SOFT))
		var apart := Control.new()
		apart.custom_minimum_size.x = 6
		_hints.add_child(apart)
