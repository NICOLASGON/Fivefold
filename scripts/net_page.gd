extends VBoxContainer
## Local network page: your name, creating a game, the games found on the
## network, or joining one by its address. While connecting, only that shows.

const Kit := preload("res://scripts/menu_kit.gd")

## Offered first in the lobby of a new game.
var map := "train"
var mode := "ctf"

var _finder: VBoxContainer
var _connecting: VBoxContainer
var _target: Label
var _cancel: Button
var _name_field: LineEdit
var _address_field: LineEdit
var _games: VBoxContainer
var _message: Label
var _join_message: Label


func _init() -> void:
	add_theme_constant_override("separation", 14)
	add_child(Kit.heading("Réseau local"))
	_finder = Kit.column(12)
	_finder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_finder)
	_finder.add_child(Kit.paragraph("Jusqu'à 10 joueurs sur le même réseau. Des soldats IA prennent les places libres."))
	_message = _message_label()
	_finder.add_child(Kit.gap(4))

	var name_row := Kit.row()
	_finder.add_child(name_row)
	var name_label := Kit.label("Ton nom")
	name_label.custom_minimum_size.x = 100
	name_row.add_child(name_label)
	_name_field = _field(Net.my_name, "Joueur")
	_name_field.max_length = Net.NAME_LENGTH
	name_row.add_child(_name_field)
	_finder.add_child(Kit.gap(4))
	var create := Kit.button("Créer une partie", _create, "Primary")
	_finder.add_child(create)
	set_meta("first_focus", create)

	var found_title := Kit.heading("Parties trouvées", 26)
	found_title.custom_minimum_size.y = 48
	found_title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_finder.add_child(found_title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.get_v_scroll_bar().mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	scroll.follow_focus = true
	# Room for the outline of the focus, which the scroll area would cut.
	var outset := MarginContainer.new()
	outset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outset.add_theme_constant_override("margin_left", -6)
	outset.add_theme_constant_override("margin_right", -6)
	outset.add_child(scroll)
	_finder.add_child(outset)
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 6)
	scroll.add_child(inset)
	_games = Kit.column(10)
	inset.add_child(_games)

	_finder.add_child(Kit.heading("Rejoindre par adresse", 26))
	var address_row := Kit.row()
	_finder.add_child(address_row)
	_address_field = _field(Net.last_address, "192.168.1.20")
	_address_field.text_submitted.connect(_join)
	address_row.add_child(_address_field)
	address_row.add_child(Kit.button("Rejoindre", func() -> void: _join(_address_field.text)))

	_join_message = _message_label()

	_connecting = Kit.column(16)
	_connecting.visible = false
	add_child(_connecting)
	_target = Kit.paragraph("", 0, Kit.INK)
	_connecting.add_child(_target)
	_cancel = Kit.button("Annuler", Net.cancel_join)
	_connecting.add_child(_cancel)


func _ready() -> void:
	Net.games_changed.connect(_list_games)
	Net.failed.connect(_on_failed)
	_say(_message, Net.farewell)
	Net.farewell = ""
	Net.start_search()
	_list_games()


func _exit_tree() -> void:
	Net.stop_search()
	# The page is left while still connecting: give up.
	if Net.online and Net.players.is_empty():
		Net.cancel_join.call_deferred()


func _field(text: String, hint: String) -> LineEdit:
	var field := LineEdit.new()
	field.text = text
	field.placeholder_text = hint
	field.custom_minimum_size.y = 50
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return field


func _message_label() -> Label:
	var made := Kit.paragraph("", 0, Kit.AMBER)
	made.visible = false
	_finder.add_child(made)
	return made


## Each message shows next to what it is about.
func _say(where: Label, text: String) -> void:
	where.text = text
	where.visible = text != ""


## Rows are updated in place, so the list doesn't move under the pointer.
func _list_games() -> void:
	var rows := {}
	for child in _games.get_children():
		if child.has_meta("id") and Net.games.has(child.get_meta("id")):
			rows[child.get_meta("id")] = child
		else:
			_games.remove_child(child)
			child.queue_free()
	if Net.games.is_empty():
		_games.add_child(Kit.paragraph("Recherche en cours. Crée une partie, ou attends que quelqu'un en ouvre une : elle apparaîtra ici."))
		return
	for id: String in Net.games:
		var found: Dictionary = Net.games[id]
		var entry: Button = rows.get(id)
		if entry == null:
			entry = Kit.button("", func() -> void:
				if Net.games.has(id):
					_join(Net.games[id].address))
			entry.set_meta("id", id)
			entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
			entry.clip_text = true
			_games.add_child(entry)
		var full: bool = found.players >= Net.MAX_PLAYERS
		entry.disabled = full
		entry.text = "%s, %d/%d joueurs%s" % [found.name, found.players, Net.MAX_PLAYERS,
			", complet" if full else (", match en cours" if found.running else "")]


func _create() -> void:
	Net.set_my_name(_name_field.text)
	_say(_message, Net.host(map, mode))


func _join(address: String) -> void:
	if Net.online:
		return
	Net.set_my_name(_name_field.text)
	_say(_message, "")
	_say(_join_message, "")
	_target.text = "Connexion à %s…" % address.strip_edges()
	_finder.visible = false
	_connecting.visible = true
	_cancel.grab_focus(true)
	Net.join(address)


## The connection didn't work, or was cancelled (no reason then).
func _on_failed(reason: String) -> void:
	if not is_inside_tree():
		return
	_connecting.visible = false
	_finder.visible = true
	_say(_join_message, reason)
	_address_field.grab_focus(true)
	Net.start_search()
	_list_games()
