extends Control
## Start screen: signs planted in the arena seen from above, showing what the
## selected mode is played around (the flags, or the bomb sites and where each
## side starts).

const Kit := preload("res://scripts/menu_kit.gd")
const TEAM := Kit.HudCanvas.TEAM
const POLE := 13.0  # metres
const TEXT := 23

var level: Node3D
var mode := "ctf"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_instance_valid(level) or level.bomb_sites.size() < 2:
		return
	if mode == "bomb":
		_sign(camera, _middle(level.north_spawns), "Défenseurs", Kit.INK)
		_sign(camera, level.bomb_sites[0], "Site A", Kit.AMBER)
		_sign(camera, level.bomb_sites[1], "Site B", Kit.AMBER)
		_sign(camera, _middle(level.south_spawns), "Attaquants", Kit.INK)
	else:
		_sign(camera, level.flag_bases[1], "Drapeau rouge", TEAM[1])
		_sign(camera, level.flag_bases[0], "Drapeau bleu", TEAM[0])


func _middle(points: Array[Vector3]) -> Vector3:
	var sum := Vector3.ZERO
	for point in points:
		sum += point
	return sum / maxf(points.size(), 1.0)


func _sign(camera: Camera3D, at: Vector3, text: String, color: Color) -> void:
	if camera.is_position_behind(at):
		return
	var foot := camera.unproject_position(at)
	var top := camera.unproject_position(at + Vector3(0, POLE, 0))
	var font := Kit.semibold()
	var extent := Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT).x + 24, 36)
	draw_line(foot, top, color, 3.0, true)
	draw_circle(foot, 6.0, color)
	var plate := Rect2((top - Vector2(extent.x / 2.0, extent.y)).round(), extent)
	draw_rect(plate, color)
	var ink := Color.WHITE if color in TEAM else Kit.DARK
	draw_string(font, plate.position + Vector2(12, 26), text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT, ink)
