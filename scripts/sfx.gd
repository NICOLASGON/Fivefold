extends Node
## Sound effects, most of them synthesised in code at startup. The footsteps, the
## work on the bomb, the end of a round and the announcer's voice lines are
## recordings (assets/sfx, see CREDITS.md there).
## Registered as the "Sfx" autoload: call Sfx.play("shot") from anywhere.

const MIX_RATE := 22050

## Volume offset per sound, in dB.
const VOLUMES := {
	"shot": -8.0,
	"hit": -6.0,
	"enemy_death": -4.0,
	"hurt": -2.0,
	"reload_out": -6.0,
	"reload_in": -4.0,
	"wave_start": -8.0,
	"pickup_health": -6.0,
	"pickup_ammo": -4.0,
	"empty": -6.0,
	"headshot": -3.0,
	"sniper": -4.0,
	"smg": -11.0,
	"step": -13.0,
	"flash": -3.0,
	"ringing": -16.0,
	"tinnitus": -15.0,
	"smoke": -12.0,
	"magnum": -5.0,
	"shotgun": -4.0,
	"ak47": -7.0,
	"m4": -9.0,
	"scout": -6.0,
	"machinegun": -7.0,
	"knife_swing": -8.0,
	"knife_hit": -4.0,
	"switch": -8.0,
	"grenade_bounce": -4.0,
	"pin": -7.0,
	"flag_taken": -6.0,
	"flag_alarm": -6.0,
	"flag_return": -8.0,
	"bomb_beep": -14.0,
	"bomb_planted": -6.0,
	"bomb_defused": -6.0,
	"bomb_pickup": -8.0,
	"bomb_arm": -8.0,
	"bomb_defuse": -7.0,
	"explosion": 0.0,
	"ui_move": -22.0,
	"ui_press": -12.0,
	"buy": -8.0,
	"impact_stone": -10.0,
	"impact_metal": -12.0,
	"impact_wood": -9.0,
	"whistle": -6.0,
	"radio": -13.0,
}
## Announcer voice lines: assets/sfx/<name>_1.ogg (or .wav), played with announce().
const VOICES := ["announce_first_blood", "announce_elimination", "announce_double",
	"announce_triple", "announce_quadra", "announce_penta", "announce_you_died",
	"announce_headshot", "announce_victory", "announce_defeat"]
const VOICE_VOLUME := -3.0

## Radio messages: assets/sfx/radio/<voice>_<message>.ogg (made by
## tools/voices/build_radio.py). A soldier always has the same voice, by place in
## the team: who speaks, and how high.
const RADIO_CAST := [["man", 1.0], ["woman", 1.0], ["man", 0.94], ["woman", 0.94], ["man", 1.06]]
const RADIO_VOLUME := -3.0
## One speaks at a time: the others wait their turn, but not longer than this (seconds).
const RADIO_PATIENCE := 4.0

## Ears stunned by a grenade: how long they ring, and how dull the rest sounds
## at worst (cutoff in Hz, and dB lost).
const TINNITUS_TIME := 6.0
const MUFFLED_HZ := 380.0
const MUFFLED_DB := -9.0

var _dullness: AudioEffectLowPassFilter
var _players := {}
var _radio_player: AudioStreamPlayer
var _radio_queue: Array[Dictionary] = []
var _radio_lines := {}
var _voices := {}
var _voice_player: AudioStreamPlayer
var _next_voice := &""
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 42
	_register("shot", _make_shot())
	_register("hit", _make_tone([[1200.0, 700.0]], 0.07, 60.0))
	_register("enemy_death", _make_enemy_death())
	_register("hurt", _make_hurt())
	_register("reload_out", _make_click(0.05, 3000.0))
	_register("reload_in", _make_click(0.08, 1800.0))
	_register("wave_start", _make_tone([[440.0, 440.0], [660.0, 660.0]], 0.14, 12.0))
	_register("pickup_health", _make_tone([[660.0, 660.0], [880.0, 990.0]], 0.09, 8.0))
	_register("pickup_ammo", _make_click(0.06, 2400.0))
	_register("headshot", _make_tone([[1500.0, 1500.0], [2000.0, 2100.0]], 0.07, 14.0))
	_register("empty", _make_click(0.03, 900.0))
	_register("sniper", _make_sniper())
	_register("smg", _make_smg())
	_register("step", _load_takes("step", 9))
	_register("flash", _make_gun(0.35, 700.0, 160.0, 22.0, 20.0, 0.4))
	_register("ringing", _make_tone([[3150.0, 3100.0]], 2.6, 1.6))
	_register("tinnitus", _make_tinnitus())
	_register("smoke", _make_hiss())
	_register("magnum", _make_gun(0.38, 130.0, 38.0, 30.0, 11.0, 0.5))
	_register("shotgun", _make_shotgun())
	_register("ak47", _make_gun(0.24, 170.0, 48.0, 34.0, 18.0, 0.45))
	_register("m4", _make_gun(0.18, 230.0, 75.0, 46.0, 26.0, 0.3))
	_register("scout", _make_gun(0.45, 190.0, 45.0, 40.0, 13.0, 0.6))
	_register("machinegun", _make_gun(0.26, 140.0, 40.0, 28.0, 17.0, 0.55))
	_register("knife_swing", _make_whoosh())
	_register("knife_hit", _make_knife_hit())
	_register("switch", _make_click(0.05, 1400.0))
	_register("grenade_bounce", _make_click(0.06, 3400.0))
	_register("pin", _make_click(0.09, 4200.0))
	_register("flag_taken", _make_tone([[587.0, 587.0], [784.0, 784.0], [1175.0, 1175.0]], 0.1, 9.0))
	_register("flag_alarm", _make_tone([[880.0, 880.0], [622.0, 622.0], [880.0, 880.0], [622.0, 622.0]], 0.13, 5.0))
	_register("flag_return", _make_tone([[784.0, 784.0], [587.0, 660.0]], 0.12, 9.0))
	_register("bomb_beep", _make_tone([[1850.0, 1850.0]], 0.07, 30.0))
	_register("bomb_planted", _make_tone([[700.0, 700.0], [700.0, 700.0], [1050.0, 1050.0]], 0.09, 12.0))
	_register("bomb_defused", _make_tone([[1050.0, 1050.0], [784.0, 784.0], [523.0, 640.0]], 0.11, 9.0))
	_register("bomb_pickup", _make_click(0.06, 2000.0))
	_register("bomb_arm", _load_takes("bomb_arm", 2))
	_register("bomb_defuse", _load_takes("bomb_defuse", 5))
	_register("explosion", _make_explosion())
	_register("buy", _make_tone([[1320.0, 1320.0], [1760.0, 1760.0]], 0.06, 22.0))
	_register("impact_stone", _make_impact(0.16, 0.5, [[210.0, 45.0, 0.5]], 38.0))
	_register("impact_metal", _make_impact(0.4, 0.9, [[1720.0, 13.0, 0.3], [2930.0, 18.0, 0.22], [4410.0, 26.0, 0.14]], 90.0))
	_register("impact_wood", _make_impact(0.14, 0.3, [[330.0, 40.0, 0.6], [760.0, 60.0, 0.3]], 60.0))
	_register("radio", _make_squelch())
	_register("whistle", _make_whistle())
	# The menus are heard while the game is paused.
	_register("ui_move", _make_click(0.03, 2600.0))
	_register("ui_press", _make_click(0.05, 1700.0))
	for sound: String in ["ui_move", "ui_press"]:
		_players[sound].process_mode = Node.PROCESS_MODE_ALWAYS
	for sound: String in ["ui_move", "ui_press", "ringing", "tinnitus"]:
		_players[sound].bus = &"Master"
	_dullness = AudioEffectLowPassFilter.new()
	_dullness.db = AudioEffectFilter.FILTER_12DB
	AudioServer.add_bus_effect(AudioServer.get_bus_index(Settings.WORLD_BUS), _dullness)
	muffle(0.0)
	_voice_player = AudioStreamPlayer.new()
	_voice_player.bus = Settings.VOICE_BUS
	_voice_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_voice_player.volume_db = VOICE_VOLUME
	_voice_player.finished.connect(_announce_next)
	add_child(_voice_player)
	_radio_player = AudioStreamPlayer.new()
	_radio_player.bus = Settings.VOICE_BUS
	_radio_player.volume_db = RADIO_VOLUME
	_radio_player.finished.connect(_next_on_radio)
	add_child(_radio_player)
	for voice: String in VOICES:
		var stream := _load_sound(voice + "_1")
		if stream:
			_voices[voice] = stream


func play(sound: StringName, pitch := 1.0) -> void:
	var player: AudioStreamPlayer = _players.get(sound)
	if player:
		player.pitch_scale = pitch
		player.play()


## Ears ringing after an explosion close by (0 to 1): the weaker, the later it
## is taken up in its long fade.
func ring(strength: float) -> void:
	_players["tinnitus"].play((1.0 - clampf(strength, 0.0, 1.0)) * TINNITUS_TIME * 0.8)


## How dull everything but the ringing sounds: 0 (as usual) to 1.
func muffle(amount: float) -> void:
	var bus := AudioServer.get_bus_index(Settings.WORLD_BUS)
	AudioServer.set_bus_effect_enabled(bus, 0, amount > 0.0)
	AudioServer.set_bus_volume_db(bus, MUFFLED_DB * amount)
	_dullness.cutoff_hz = 18000.0 * pow(MUFFLED_HZ / 18000.0, amount)


## Ears back to normal at once.
func clear_ears() -> void:
	_players["tinnitus"].stop()
	muffle(0.0)


## Announcer voice line. One voice at a time: a new line cuts the previous one.
func announce(voice: StringName) -> void:
	_next_voice = &""
	var stream: AudioStream = _voices.get(voice)
	if stream:
		_voice_player.stream = stream
		_voice_player.play()


## The teammate at `rank` (0 to 4) in the team says `what` (see RADIO in main.gd).
func speak(rank: int, what: String) -> void:
	var part: Array = RADIO_CAST[posmod(rank, RADIO_CAST.size())]
	var name := "%s_%s" % [part[0], what]
	if not _radio_lines.has(name):
		_radio_lines[name] = _load_sound("radio/" + name)
	_radio_queue.append({"line": _radio_lines[name], "pitch": part[1], "since": Time.get_ticks_msec()})
	if not _radio_player.playing:
		_next_on_radio()


## Nothing more to hear from the last round.
func hush_radio() -> void:
	_radio_queue.clear()
	_radio_player.stop()


func _next_on_radio() -> void:
	while not _radio_queue.is_empty():
		var next: Dictionary = _radio_queue.pop_front()
		if Time.get_ticks_msec() - next.since > RADIO_PATIENCE * 1000.0:
			continue
		play("radio", randf_range(0.95, 1.05))
		if next.line:
			_radio_player.stream = next.line
			_radio_player.pitch_scale = next.pitch
			_radio_player.play()
			return


## Said once the line being spoken (the elimination that won the round) is over.
func announce_after(voice: StringName) -> void:
	_next_voice = voice
	if not _voice_player.playing:
		_announce_next()


func _announce_next() -> void:
	if _next_voice != &"":
		announce(_next_voice)


## The imported resource, or the file itself when the project was never
## opened in the editor (nothing imported yet).
func _load_sound(file: String) -> AudioStream:
	for extension: String in ["ogg", "wav"]:
		var path := "res://assets/sfx/%s.%s" % [file, extension]
		if ResourceLoader.exists(path):
			return load(path)
		if FileAccess.file_exists(path):
			if extension == "ogg":
				return AudioStreamOggVorbis.load_from_file(path)
			return AudioStreamWAV.load_from_file(path)
	return null


## Several recordings of the same sound (<name>_1, <name>_2...): each time
## another one is heard, never the same twice in a row.
func _load_takes(sound: String, count: int) -> AudioStream:
	if count == 1:
		return _load_sound(sound + "_1")
	var takes := AudioStreamRandomizer.new()
	takes.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for i in count:
		var take := _load_sound("%s_%d" % [sound, i + 1])
		if take:
			takes.add_stream(-1, take)
	return takes


## Plays a sound in the 3D world (fades with distance, heard from its side),
## pitched up or down by `pitch`. Nobody hears it beyond `reach` metres.
func play_at(sound: StringName, where: Vector3, pitch := 1.0, reach := 120.0, unit := 6.0) -> void:
	var source: AudioStreamPlayer = _players.get(sound)
	var scene := get_tree().current_scene
	if source == null or scene == null or not scene.is_inside_tree():
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = source.stream
	player.bus = Settings.WORLD_BUS
	player.volume_db = source.volume_db + 4.0
	player.unit_size = unit
	player.max_distance = reach
	player.pitch_scale = pitch
	player.finished.connect(player.queue_free)
	scene.add_child(player)
	player.global_position = where
	player.play()


func _register(sound: StringName, stream: AudioStream) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = Settings.WORLD_BUS
	player.max_polyphony = 6
	player.volume_db = VOLUMES.get(sound, 0.0)
	add_child(player)
	_players[sound] = player


# --- Synthesis ------------------------------------------------------------------

func _to_stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream


func _make_shot() -> AudioStreamWAV:
	# Noise crack + low thump.
	var n := int(MIX_RATE * 0.25)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		phase += TAU * lerpf(160.0, 50.0, t / 0.25) / MIX_RATE
		var noise := _rng.randf_range(-1.0, 1.0) * exp(-t * 28.0)
		var thump := sin(phase) * exp(-t * 18.0)
		out[i] = noise * 0.7 + thump * 0.8
	return _to_stream(out)


func _make_sniper() -> AudioStreamWAV:
	# Sharp crack, deep boom and a long tail.
	var duration := 0.7
	var n := int(MIX_RATE * duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var smooth := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		phase += TAU * lerpf(110.0, 35.0, minf(t / 0.4, 1.0)) / MIX_RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		smooth = lerpf(smooth, noise, 0.15)  # low-passed rumble
		var crack := noise * exp(-t * 45.0)
		var boom := sin(phase) * exp(-t * 7.0)
		var tail := smooth * exp(-t * 5.0)
		out[i] = crack * 0.8 + boom * 0.9 + tail * 0.9
	return _to_stream(out)


func _make_smg() -> AudioStreamWAV:
	# Short, snappy crack with a light thump: fits a fast fire rate.
	var n := int(MIX_RATE * 0.12)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		phase += TAU * lerpf(240.0, 90.0, t / 0.12) / MIX_RATE
		var noise := _rng.randf_range(-1.0, 1.0) * exp(-t * 55.0)
		var thump := sin(phase) * exp(-t * 35.0)
		out[i] = noise * 0.75 + thump * 0.6
	return _to_stream(out)


## A noise crack over a thump that falls from one pitch to another, with a
## rumbling tail. The decays say how fast the crack and the thump die out.
func _gun_samples(duration: float, hz_from: float, hz_to: float, crack_decay: float, thump_decay: float,
		tail: float) -> PackedFloat32Array:
	var n := int(MIX_RATE * duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var smooth := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		phase += TAU * lerpf(hz_from, hz_to, minf(t / duration * 1.5, 1.0)) / MIX_RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		smooth = lerpf(smooth, noise, 0.2)
		var fade := minf((duration - t) / 0.03, 1.0)
		out[i] = (noise * exp(-t * crack_decay) * 0.75 + sin(phase) * exp(-t * thump_decay) * 0.85
			+ smooth * exp(-t * thump_decay * 0.6) * tail) * fade
	return out


func _make_gun(duration: float, hz_from: float, hz_to: float, crack_decay: float, thump_decay: float,
		tail: float) -> AudioStreamWAV:
	return _to_stream(_gun_samples(duration, hz_from, hz_to, crack_decay, thump_decay, tail))


## A wide boom, then the pump: back, and forward again.
func _make_shotgun() -> AudioStreamWAV:
	var out := _gun_samples(0.75, 120.0, 34.0, 20.0, 9.0, 1.0)
	for clack: Array in [[0.42, 900.0], [0.56, 1300.0]]:
		var start := int(clack[0] * MIX_RATE)
		for i in int(0.06 * MIX_RATE):
			var t := float(i) / MIX_RATE
			out[start + i] += (_rng.randf_range(-1.0, 1.0) * 0.35 + sin(TAU * clack[1] * t) * 0.15) * exp(-t * 70.0)
	return _to_stream(out)


## Gas rushing out, then dying down.
func _make_hiss() -> AudioStreamWAV:
	var duration := 2.2
	var n := int(MIX_RATE * duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.35)
		out[i] = (noise - low) * minf(t / 0.05, 1.0) * exp(-t * 1.6) * minf((duration - t) / 0.2, 1.0) * 0.7
	return _to_stream(out)


func _make_whoosh() -> AudioStreamWAV:
	# Band of noise swelling then fading: a blade cutting the air.
	var duration := 0.22
	var n := int(MIX_RATE * duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var lower := 0.0
	for i in n:
		var t := float(i) / duration / MIX_RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, lerpf(0.15, 0.45, t))
		lower = lerpf(lower, low, 0.08)
		out[i] = (low - lower) * sin(t * PI) * 1.6
	return _to_stream(out)


## A shot landing: a burst of noise (`bright` 0 to 1: dull to sharp, dying out
## at `decay`) over what it makes ring, each [hz, decay, loudness].
func _make_impact(duration: float, bright: float, rings: Array, decay: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var smooth := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		smooth = lerpf(smooth, _rng.randf_range(-1.0, 1.0), bright)
		var sample := smooth * exp(-t * decay) * 0.9
		for ring: Array in rings:
			sample += sin(TAU * ring[0] * t) * exp(-t * ring[1]) * ring[2]
		out[i] = sample * minf((duration - t) / 0.02, 1.0)
	return _to_stream(out)


## Ears ringing: two high notes that beat against each other, fading slowly.
func _make_tinnitus() -> AudioStreamWAV:
	var n := int(MIX_RATE * TINNITUS_TIME)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / MIX_RATE
		var fade := minf(t / 0.05, 1.0) * pow(1.0 - t / TINNITUS_TIME, 1.6)
		out[i] = (sin(TAU * 3520.0 * t) * 0.5 + sin(TAU * 3523.5 * t) * 0.3 + sin(TAU * 5870.0 * t) * 0.12) * fade
	return _to_stream(out)


## A radio opening: a short beep, then the crackle of the carrier.
func _make_squelch() -> AudioStreamWAV:
	var duration := 0.22
	var n := int(MIX_RATE * duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var lower := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		low = lerpf(low, _rng.randf_range(-1.0, 1.0), 0.5)
		lower = lerpf(lower, low, 0.15)
		var beep := sin(TAU * 1150.0 * t) * minf(t / 0.003, 1.0) * clampf((0.06 - t) / 0.01, 0.0, 1.0)
		var crackle := (low - lower) * clampf((t - 0.05) / 0.01, 0.0, 1.0) * clampf((duration - t) / 0.05, 0.0, 1.0)
		out[i] = beep * 0.45 + crackle * 0.7
	return _to_stream(out)


## A shot passing by: the sharp crack, then the air closing behind it.
func _make_whistle() -> AudioStreamWAV:
	var duration := 0.2
	var n := int(MIX_RATE * duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var low := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, lerpf(0.6, 0.12, t / duration))
		phase += TAU * lerpf(3600.0, 900.0, sqrt(t / duration)) / MIX_RATE
		out[i] = noise * exp(-t * 260.0) * 0.8 + (low * 0.7 + sin(phase) * 0.16) * exp(-t * 22.0) * minf(t / 0.004, 1.0) \
			* minf((duration - t) / 0.03, 1.0)
	return _to_stream(out)


func _make_knife_hit() -> AudioStreamWAV:
	# Dull thud with a metallic tick.
	var n := int(MIX_RATE * 0.16)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		phase += TAU * lerpf(220.0, 90.0, t / 0.16) / MIX_RATE
		var thud := sin(phase) * exp(-t * 30.0)
		var tick := sin(TAU * 2600.0 * t) * exp(-t * 120.0)
		out[i] = thud * 0.9 + tick * 0.35 + _rng.randf_range(-1.0, 1.0) * exp(-t * 60.0) * 0.3
	return _to_stream(out)


func _make_enemy_death() -> AudioStreamWAV:
	# Falling pitch with a bit of grit.
	var duration := 0.45
	var n := int(MIX_RATE * duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		phase += TAU * lerpf(520.0, 60.0, t / duration) / MIX_RATE
		var square := 1.0 if sin(phase) > 0.0 else -1.0
		out[i] = (square * 0.35 + _rng.randf_range(-0.3, 0.3)) * exp(-t * 6.0)
	return _to_stream(out)


## Sharp crack, then a deep rumble that rolls away.
func _make_explosion() -> AudioStreamWAV:
	var duration := 2.4
	var n := int(MIX_RATE * duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var lower := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		low += (noise - low) * 0.08  # crude low-pass, twice
		lower += (low - lower) * 0.15
		phase += TAU * lerpf(70.0, 32.0, minf(t / 0.8, 1.0)) / MIX_RATE
		var attack := minf(t / 0.004, 1.0)
		var rumble := (lower * 3.4 + sin(phase) * 0.5) * exp(-t * 2.0)
		var crack := noise * 0.7 * exp(-t * 16.0)
		out[i] = clampf((rumble + crack) * attack, -1.0, 1.0)
	return _to_stream(out)


func _make_hurt() -> AudioStreamWAV:
	var n := int(MIX_RATE * 0.25)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		phase += TAU * 75.0 / MIX_RATE
		out[i] = (sin(phase) * 0.9 + _rng.randf_range(-0.4, 0.4)) * exp(-t * 14.0)
	return _to_stream(out)


func _make_click(duration: float, ring_hz: float) -> AudioStreamWAV:
	# Metallic click: filtered noise burst plus a short ringing tone.
	var n := int(MIX_RATE * duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var previous := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		var high := noise - previous  # crude high-pass
		previous = noise
		out[i] = (high * 0.4 + sin(TAU * ring_hz * t) * 0.5) * exp(-t * 70.0)
	return _to_stream(out)


## Sequence of notes; each note is [start_hz, end_hz], all of the same length.
func _make_tone(notes: Array, note_length: float, decay: float) -> AudioStreamWAV:
	var per_note := int(MIX_RATE * note_length)
	var out := PackedFloat32Array()
	out.resize(per_note * notes.size())
	var phase := 0.0
	for k in notes.size():
		var note: Array = notes[k]
		for i in per_note:
			var t := float(i) / MIX_RATE
			phase += TAU * lerpf(note[0], note[1], t / note_length) / MIX_RATE
			# Fades in and out: a note cut short clicks.
			var attack := minf(t / 0.005, 1.0) * minf((note_length - t) / 0.012, 1.0)
			out[k * per_note + i] = sin(phase) * 0.6 * attack * exp(-t * decay)
	return _to_stream(out)
