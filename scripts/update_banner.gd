extends PanelContainer
## The band of the start screen that tells of a new version (see updater.gd):
## it starts the installation and shows the download, then the game starts
## again by itself. When the game can't replace itself, its button opens the
## page of the release in the browser instead.

## A button of the band had the focus and is gone: it is to go somewhere else.
signal focus_dropped

const Kit := preload("res://scripts/menu_kit.gd")

const HEIGHT := 64

## False where nothing may be interrupted (the lobby).
var allowed := true:
	set(value):
		allowed = value
		_refresh()

var _title: Label
var _note: Label
var _gauge: ProgressBar
var _count: Label
var _actions: HBoxContainer
var _buttons: Array[Button] = []


func _init() -> void:
	custom_minimum_size.y = HEIGHT
	visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Kit.SURFACE
	style.content_margin_left = Kit.SIDE
	style.content_margin_right = Kit.SIDE
	add_theme_stylebox_override("panel", style)

	var line := Kit.row(16)
	add_child(line)
	var mark := ColorRect.new()
	mark.color = Kit.BLUE_LIGHT
	mark.custom_minimum_size = Vector2(10, 10)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(mark)
	_title = Kit.label("", 21)
	line.add_child(_title)
	_note = Kit.label("", 19, Kit.SOFT)
	_note.add_theme_font_override("font", Kit.medium())
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(_note)

	_gauge = ProgressBar.new()
	_gauge.max_value = 1.0
	_gauge.step = 0.0
	_gauge.show_percentage = false
	_gauge.custom_minimum_size.y = 6
	_gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part: Array in [["background", Color(Kit.TEXT, 0.18)], ["fill", Kit.BLUE_LIGHT]]:
		var box := StyleBoxFlat.new()
		box.bg_color = part[1]
		_gauge.add_theme_stylebox_override(part[0], box)
	line.add_child(_gauge)
	_count = Kit.label("", 19)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(_count)

	_actions = Kit.row(10)
	line.add_child(_actions)


func _ready() -> void:
	Updater.changed.connect(_refresh)
	_refresh()


func _process(_delta: float) -> void:
	if visible and Updater.state == Updater.State.DOWNLOADING:
		_show_progress()


func _refresh() -> void:
	if not is_inside_tree():
		return
	var focused := false  # asked before anything is hidden: what is hidden loses the focus
	for button in _buttons:
		focused = focused or button.has_focus()
		button.visible = false
		button.queue_free()
	_buttons.clear()
	visible = allowed and Updater.wants_banner()

	var note := ""
	var note_color := Kit.SOFT
	match Updater.state:
		Updater.State.AVAILABLE:
			_title.text = "Version %s disponible" % Updater.latest
			if Updater.error != "":
				note = Updater.error
				note_color = Kit.RED_LIGHT
			elif Updater.can_install():
				note = "Version installée : %s" % Updater.current
			else:
				note = "À installer depuis la page de cette version."
			_add("Mettre à jour" if Updater.can_install() else "Télécharger", Updater.install, true)
			_add("Plus tard", Updater.dismiss)
		Updater.State.DOWNLOADING:
			_title.text = "Téléchargement de la version %s" % Updater.latest
			_add("Annuler", Updater.cancel)
		Updater.State.INSTALLING:
			_title.text = "Installation de la version %s" % Updater.latest
			note = "Le jeu va se relancer."
		Updater.State.READY:
			_title.text = "Version %s prête" % Updater.latest
			note = "Elle s'installera à la relance du jeu."
			_add("Redémarrer", Updater.apply, true)
			_add("Plus tard", Updater.dismiss)
		Updater.State.RESTARTING:
			_title.text = "Version %s installée" % Updater.latest
			note = "Relance du jeu…"
	var downloading := Updater.state == Updater.State.DOWNLOADING
	_note.visible = not downloading
	_note.text = note
	_note.add_theme_color_override("font_color", note_color)
	_gauge.visible = downloading
	_count.visible = downloading
	if downloading:
		# As wide as it gets: the gauge keeps its length while the figures change.
		var widest := "100 %%  ·  %d Mo" % roundi(Updater.megabytes())
		_count.custom_minimum_size.x = _count.get_theme_font("font").get_string_size(widest, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		_show_progress()
	if focused:
		if visible and not _buttons.is_empty():
			_buttons[0].grab_focus()
		else:
			focus_dropped.emit()


func _show_progress() -> void:
	var done := Updater.progress()
	_gauge.value = done
	_count.text = "%d %%  ·  %d Mo" % [roundi(done * 100.0), roundi(Updater.megabytes())]


func _add(text: String, action: Callable, main := false) -> void:
	var made := Kit.button(text, action, "Primary" if main else "")
	made.custom_minimum_size.y = 44
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if main:
		made.add_theme_font_size_override("font_size", 19)
	_actions.add_child(made)
	_buttons.append(made)
