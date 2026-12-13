extends Node
## Sound effects synthesised in code at startup (no audio files needed), plus
## the announcer's voice lines (Ogg files in assets/sfx, see CREDITS.md there).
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
	"wave_clear": -8.0,
	"game_over": -4.0,
	"pickup_health": -6.0,
	"pickup_ammo": -4.0,
	"empty": -6.0,
	"headshot": -3.0,
	"sniper": -4.0,
	"smg": -11.0,
	"knife_swing": -8.0,
	"knife_hit": -4.0,
	"switch": -8.0,
	"grenade_bounce": -4.0,
	"flag_taken": -6.0,
	"flag_alarm": -6.0,
	"flag_return": -8.0,
	"bomb_beep": -14.0,
	"bomb_planted": -6.0,
	"bomb_defused": -6.0,
	"bomb_pickup": -8.0,
	"bomb_arm": -5.0,
	"bomb_defuse": -7.0,
	"explosion": 0.0,
}
## Announcer voice lines: assets/sfx/<name>_1.ogg (or .wav), played with announce().
const VOICES := ["announce_first_blood", "announce_elimination", "announce_double",
	"announce_triple", "announce_quadra", "announce_penta", "announce_you_died",
	"announce_headshot"]
const VOICE_VOLUME := -3.0

var _players := {}
var _voices := {}
var _voice_player: AudioStreamPlayer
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
	_register("wave_clear", _make_tone([[523.0, 523.0], [659.0, 659.0], [784.0, 784.0]], 0.12, 10.0))
	_register("pickup_health", _make_tone([[660.0, 660.0], [880.0, 990.0]], 0.09, 8.0))
	_register("pickup_ammo", _make_click(0.06, 2400.0))
	_register("headshot", _make_tone([[1500.0, 1500.0], [2000.0, 2100.0]], 0.07, 14.0))
	_register("empty", _make_click(0.03, 900.0))
	_register("sniper", _make_sniper())
	_register("smg", _make_smg())
	_register("knife_swing", _make_whoosh())
	_register("knife_hit", _make_knife_hit())
	_register("switch", _make_click(0.05, 1400.0))
	_register("grenade_bounce", _make_click(0.06, 3400.0))
	_register("game_over", _make_tone([[392.0, 370.0], [311.0, 294.0], [262.0, 196.0]], 0.3, 4.0))
	_register("flag_taken", _make_tone([[587.0, 587.0], [784.0, 784.0], [1175.0, 1175.0]], 0.1, 9.0))
	_register("flag_alarm", _make_tone([[880.0, 880.0], [622.0, 622.0], [880.0, 880.0], [622.0, 622.0]], 0.13, 5.0))
	_register("flag_return", _make_tone([[784.0, 784.0], [587.0, 660.0]], 0.12, 9.0))
	_register("bomb_beep", _make_tone([[1850.0, 1850.0]], 0.07, 30.0))
	_register("bomb_planted", _make_tone([[700.0, 700.0], [700.0, 700.0], [1050.0, 1050.0]], 0.09, 12.0))
	_register("bomb_defused", _make_tone([[1050.0, 1050.0], [784.0, 784.0], [523.0, 640.0]], 0.11, 9.0))
	_register("bomb_pickup", _make_click(0.06, 2000.0))
	_register("bomb_arm", _make_buzz(110.0, 117.0, 0.13))
	_register("bomb_defuse", _make_click(0.07, 2600.0))
	_register("explosion", _make_explosion())
	_voice_player = AudioStreamPlayer.new()
	_voice_player.volume_db = VOICE_VOLUME
	add_child(_voice_player)
	for voice: String in VOICES:
		var stream := _load_voice(voice)
		if stream:
			_voices[voice] = stream


func play(sound: StringName) -> void:
	var player: AudioStreamPlayer = _players.get(sound)
	if player:
		player.play()


## Announcer voice line. One voice at a time: a new line cuts the previous one.
func announce(voice: StringName) -> void:
	var stream: AudioStream = _voices.get(voice)
	if stream:
		_voice_player.stream = stream
		_voice_player.play()


## The imported resource, or the file itself when the project was never
## opened in the editor (nothing imported yet).
func _load_voice(voice: String) -> AudioStream:
	for extension: String in ["ogg", "wav"]:
		var path := "res://assets/sfx/%s_1.%s" % [voice, extension]
		if ResourceLoader.exists(path):
			return load(path)
		if FileAccess.file_exists(path):
			if extension == "ogg":
				return AudioStreamOggVorbis.load_from_file(path)
			return AudioStreamWAV.load_from_file(path)
	return null


## Plays a sound in the 3D world (fades with distance, heard from its side),
## pitched up or down by `pitch`.
func play_at(sound: StringName, where: Vector3, pitch := 1.0) -> void:
	var source: AudioStreamPlayer = _players.get(sound)
	var scene := get_tree().current_scene
	if source == null or scene == null or not scene.is_inside_tree():
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = source.stream
	player.volume_db = source.volume_db + 4.0
	player.unit_size = 6.0
	player.max_distance = 120.0
	player.pitch_scale = pitch
	player.finished.connect(player.queue_free)
	scene.add_child(player)
	player.global_position = where
	player.play()


func _register(sound: StringName, stream: AudioStream) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = stream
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
## A low electric buzz: two detuned sawtooth waves grinding against each other,
## with crackle, cut short. Sounds like something wrong being switched on.
func _make_buzz(hz_a: float, hz_b: float, duration: float) -> AudioStreamWAV:
	var count := int(MIX_RATE * duration)
	var out := PackedFloat32Array()
	out.resize(count)
	var phase_a := 0.0
	var phase_b := 0.0
	for i in count:
		var t := float(i) / MIX_RATE
		phase_a = fmod(phase_a + hz_a / MIX_RATE, 1.0)
		phase_b = fmod(phase_b + hz_b / MIX_RATE, 1.0)
		var saw := (2.0 * phase_a - 1.0) + (2.0 * phase_b - 1.0)
		var crackle := randf_range(-1.0, 1.0) * (1.0 if randf() < 0.08 else 0.25)
		var envelope := minf(t / 0.004, 1.0) * clampf((duration - t) / 0.03, 0.0, 1.0)
		out[i] = tanh((saw * 0.9 + crackle * 0.5) * 1.6) * 0.5 * envelope
	return _to_stream(out)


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
			var attack := minf(t / 0.005, 1.0)
			out[k * per_note + i] = sin(phase) * 0.6 * attack * exp(-t * decay)
	return _to_stream(out)
