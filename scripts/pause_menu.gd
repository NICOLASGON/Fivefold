extends CanvasLayer
## Pause menu toggled with Escape (or Start on a gamepad): freezes the game and
## offers Resume, Restart (same mode), Change mode and Quit. Keeps running
## while the tree is paused. In a network game nothing stops: the match goes on
## behind the menu, and only the host can restart it or go back to the lobby.

signal restart_requested
signal mode_change_requested
signal quit_requested
## Network game: leave it, back to the start screen.
signal leave_requested

## Off while the game mode is being chosen (Escape does nothing then).
var enabled := true

var _root: Control
var _resume_button: Button
var _title: Label
var _restart_button: Button
var _change_button: Button
var _leave_button: Button
var _network := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10

	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.12, 0.16, 0.97)
	style.border_color = Color(0.35, 0.85, 1.0, 0.6)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(36)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	var title := Label.new()
	_title = title
	title.text = "Pause"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_constant_override("outline_size", 8)
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	box.add_child(title)

	_resume_button = _make_button(box, "Reprendre", close)
	_restart_button = _make_button(box, "Recommencer", func() -> void: restart_requested.emit())
	_change_button = _make_button(box, "Changer de mode ou de carte", func() -> void: mode_change_requested.emit())
	_leave_button = _make_button(box, "Quitter la partie", func() -> void: leave_requested.emit())
	_leave_button.visible = false
	_make_button(box, "Quitter le jeu", func() -> void: quit_requested.emit())

	var hint := Label.new()
	hint.text = "ZQSD : se déplacer   Espace : sauter   Clic : tirer   Clic droit : lunette on/off   R : recharger\n1 / 2 / 3 / 4 ou molette : couteau, pistolet, mitraillette, sniper   E : poser ou désamorcer la bombe   F11 : plein écran"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	box.add_child(hint)

	_root.visible = false


func set_network(online: bool, hosting: bool) -> void:
	_network = online
	_title.text = "Menu" if online else "Pause"
	_restart_button.visible = hosting or not online
	_change_button.visible = hosting or not online
	_change_button.text = "Retour au salon" if online else "Changer de mode ou de carte"
	_leave_button.visible = online
	_leave_button.text = "Fermer la partie réseau" if hosting else "Quitter la partie réseau"


func _make_button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(380, 60)
	button.add_theme_font_size_override("font_size", 28)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and enabled:
		toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_fullscreen"):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()


## Switches between fullscreen (the default at startup) and a window.
func toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func is_open() -> bool:
	return _root.visible


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func open() -> void:
	_root.visible = true
	get_tree().paused = not _network
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resume_button.grab_focus()


func close() -> void:
	_root.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
