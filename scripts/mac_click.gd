extends Node
## macOS turns Ctrl + left click into a right click, so holding Ctrl to kneel
## would stop you from firing. This turns it back into a left click.
## Nothing tells it from a real right click with Ctrl held: that one fires too.

var _held := false


func _init() -> void:
	# The release must get through even if the game is paused meanwhile.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_RIGHT:
		return
	# Ctrl may be let go before the button: the release follows the press.
	if event.pressed and event.ctrl_pressed:
		_held = true
	elif event.pressed or not _held:
		return
	else:
		_held = false
	get_viewport().set_input_as_handled()
	_send_left(event, event.pressed)


func _exit_tree() -> void:
	if _held:
		_send_left(InputEventMouseButton.new(), false)


func _send_left(from: InputEventMouseButton, pressed: bool) -> void:
	var left: InputEventMouseButton = from.duplicate()
	left.button_index = MOUSE_BUTTON_LEFT
	left.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	left.pressed = pressed
	Input.parse_input_event(left)
