extends Node
## The player's preferences, kept in user://settings.cfg and applied at once.
## Registered as the "Settings" autoload, before the sounds: it creates the
## audio bus of the announcer.

signal changed
## The picture is to be drawn another way (see graphics.gd).
signal quality_changed

const Graphics := preload("res://scripts/graphics.gd")

const PATH := "user://settings.cfg"
const VOICE_BUS := &"Voice"
## Everything heard through your ears in the game, voices included: muffled when
## a grenade stuns you (see Sfx.muffle). The menus and the ringing are not in it.
const WORLD_BUS := &"World"
const DEFAULTS := {
	"mouse_sensitivity": 1.0,  # times the normal speed
	"stick_sensitivity": 1.0,
	"invert_y": false,
	"fov": 90.0,
	"volume": 1.0,
	"voice_volume": 1.0,
}
## Seconds without a change before writing the file (a slider changes a lot).
const SAVE_DELAY := 0.6

var mouse_sensitivity := 1.0
var stick_sensitivity := 1.0
var invert_y := false
var fov := 90.0
var volume := 1.0
var voice_volume := 1.0
var fullscreen := true
## "low", "medium" or "high": what suits the computer until the player chooses.
var quality := "high"
## What the start screen offers first.
var last_mode := "ctf"
var last_map := ""
var last_skill := "normal"

var _save_left := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, WORLD_BUS)
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, VOICE_BUS)
	AudioServer.set_bus_send(AudioServer.bus_count - 1, WORLD_BUS)
	quality = Graphics.suggested()
	var config := ConfigFile.new()
	if config.load(PATH) == OK:
		var chosen := str(config.get_value("settings", "quality", quality))
		if Graphics.LEVELS.has(chosen):
			quality = chosen
		mouse_sensitivity = clampf(_number(config, "mouse_sensitivity"), 0.2, 3.0)
		stick_sensitivity = clampf(_number(config, "stick_sensitivity"), 0.2, 3.0)
		invert_y = config.get_value("settings", "invert_y", false) == true
		fov = clampf(_number(config, "fov"), 70.0, 110.0)
		volume = clampf(_number(config, "volume"), 0.0, 1.0)
		voice_volume = clampf(_number(config, "voice_volume"), 0.0, 1.0)
		fullscreen = config.get_value("settings", "fullscreen", true) == true
		last_mode = str(config.get_value("last", "mode", last_mode))
		last_map = str(config.get_value("last", "map", last_map))
		last_skill = str(config.get_value("last", "skill", last_skill))
		if not fullscreen:
			_apply_window()
	_apply_volumes()
	Graphics.apply_shared()
	_fit()
	get_window().size_changed.connect(_fit)


func _process(delta: float) -> void:
	if _save_left > 0.0:
		_save_left -= delta
		if _save_left <= 0.0:
			_save()


func _exit_tree() -> void:
	if _save_left > 0.0:
		_save()


## Changes one of the preferences by its name.
func change(what: StringName, value: Variant) -> void:
	if get(what) == value:
		return
	set(what, value)
	_save_left = SAVE_DELAY
	match what:
		&"volume", &"voice_volume":
			_apply_volumes()
		&"fullscreen":
			_apply_window()
		&"quality":
			Graphics.apply_shared()
			_fit()
			quality_changed.emit()
	changed.emit()


func reset() -> void:
	for what: String in DEFAULTS:
		change(what, DEFAULTS[what])
	change(&"quality", Graphics.suggested())


func toggle_fullscreen() -> void:
	fullscreen = is_fullscreen()  # the system may have changed it meanwhile
	change(&"fullscreen", not fullscreen)


func is_fullscreen() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]


func _number(config: ConfigFile, what: String) -> float:
	var value: Variant = config.get_value("settings", what, DEFAULTS[what])
	return float(value) if value is float or value is int else DEFAULTS[what]


func _apply_window() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func _fit() -> void:
	Graphics.fit(get_window(), get_window().size.y)


func _apply_volumes() -> void:
	_set_volume(0, volume)
	_set_volume(AudioServer.get_bus_index(VOICE_BUS), voice_volume)


func _set_volume(bus: int, level: float) -> void:
	AudioServer.set_bus_mute(bus, level <= 0.0)
	# Squared: the slider then sounds even from one end to the other.
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(level * level, 0.0001)))


func _save() -> void:
	_save_left = 0.0
	var config := ConfigFile.new()
	config.load(PATH)
	for what: String in DEFAULTS:
		config.set_value("settings", what, get(what))
	config.set_value("settings", "fullscreen", fullscreen)
	config.set_value("settings", "quality", quality)
	config.set_value("last", "mode", last_mode)
	config.set_value("last", "map", last_map)
	config.set_value("last", "skill", last_skill)
	config.save(PATH)
