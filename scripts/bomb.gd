extends Node3D
## The bomb of the bomb mode, and its two sites (A and B, on the defenders'
## side). One attacker carries it on their back. Inside a site, the carrier
## plants it by holding still for PLANT_TIME seconds; it then goes off after
## FUSE_TIME seconds unless a defender defuses it (DEFUSE_TIME seconds, or KIT_TIME with a kit, next
## to it). A carrier who dies drops it: another attacker picks it up by
## walking over it, defenders can't touch it.
## Call reset() at the start of every round, and work() every physics frame
## while someone holds the use key (or an AI soldier is busy with it).

const Models := preload("res://scripts/models.gd")
const HudCanvas := preload("res://scripts/hud_canvas.gd")

signal picked_up(bomb: Node3D, carrier: Node3D)
## carrier_slot: place in the match of the one who dropped it.
signal dropped(bomb: Node3D, carrier_slot: int)
signal planted(bomb: Node3D, by: Node3D, site: int)
signal defused(bomb: Node3D, by: Node3D)
signal exploded(bomb: Node3D)

enum State { CARRIED, DROPPED, PLANTED, DEFUSED, EXPLODED }

const PLANT_TIME := 3.0
const DEFUSE_TIME := 10.0
const KIT_TIME := 5.0
const FUSE_TIME := 40.0
const SITE_RADIUS := 4.0
const SITE_NAMES := ["A", "B"]
const PICKUP_RADIUS := 1.3
const DEFUSE_REACH := 1.8
## How far above or below the bomb a body can be and still reach it.
const REACH_HEIGHT := 2.0
## Everyone within BLAST_RADIUS is hurt, the closer the worse; nobody
## survives within KILL_RADIUS.
const BLAST_RADIUS := 15.0
const KILL_RADIUS := 7.0
const Explosion := preload("res://scripts/explosion.gd")
## Middle of the keypad on top of the control box, in the device's space.
const KEYPAD_CENTER := Vector3(-0.01, 0.133, 0.04)
const AMBER := Color(1.0, 0.69, 0.13)

static var _marker_texture: ImageTexture

## Team that has the bomb and must plant it (the other one defends the sites).
var attackers := 0
## Centres of the two sites, on the floor.
var sites: Array[Vector3] = []
## The bomb can only be picked up, planted, defused or go off while a round is live.
var active := false
## Shown from the host's game: only changes on their word (see main.gd).
var mirror := false
## DEFUSED until the first reset(): nothing to follow, nothing to pick up.
var state := State.DEFUSED
var carrier: Node3D
## Where the bomb is right now (on the floor once dropped or planted).
var spot := Vector3.ZERO
## Site it was planted on (index in `sites`), -1 before.
var site := -1
var fuse_left := FUSE_TIME
## Site the attacking soldiers go for this round.
var target_site := 0
## Who is planting or defusing right now (null: nobody), and how far along (0 to 1).
var worker: Node3D
var progress := 0.0

var _device: Node3D
var _led: MeshInstance3D
var _led_material: StandardMaterial3D
var _display_material: StandardMaterial3D
var _light: OmniLight3D
var _marker: Sprite3D
var _site_nodes: Array[Node3D] = []
var _carrier_slot := -1
## Who has just thrown it: not picked up again before they step away.
var _thrown_by: Node3D
var _work_frame := -10
var _beep_left := 0.0
var _blink := 0.0
var _work_sound := 0.0


func _ready() -> void:
	add_to_group("bombs")
	_build_device()
	_device.visible = false


## A new round: `new_carrier` has the bomb, the sites are `new_sites`.
func reset(new_carrier: Node3D, new_sites: Array[Vector3], new_attackers: int) -> void:
	attackers = new_attackers
	if new_sites != sites:
		sites = new_sites.duplicate()
		_build_sites()
	site = -1
	fuse_left = FUSE_TIME
	worker = null
	progress = 0.0
	give_to(new_carrier)
	_set_armed(false)


## The icon over the bomb (hidden by walls, like the bomb itself): the
## attackers always see it, the defenders only once it is planted. The game
## sets this for the player's team.
func set_marker_visible(shown: bool) -> void:
	_marker.visible = shown and state != State.EXPLODED


## Index of the site `point` stands in, or -1.
func site_at(point: Vector3) -> int:
	for i in sites.size():
		var center := sites[i]
		if Vector2(point.x - center.x, point.z - center.z).length() <= SITE_RADIUS \
				and absf(point.y - center.y) < REACH_HEIGHT:
			return i
	return -1


func can_plant(who: Node3D) -> bool:
	return active and state == State.CARRIED and who == carrier and site_at(who.global_position) >= 0


func can_defuse(who: Node3D) -> bool:
	return active and state == State.PLANTED and who.team != attackers and _within(who, spot, DEFUSE_REACH)


## Someone keeps planting or defusing for this physics frame. The progress is
## lost as soon as they stop for a frame (they let go, moved away or died).
## Only one at a time. Returns true while the work goes on.
func work(who: Node3D, delta: float) -> bool:
	if not _alive(who):
		return false
	var planting := can_plant(who)
	if not planting and not can_defuse(who):
		return false
	var frame := Engine.get_physics_frames()
	if worker != null and worker != who and frame - _work_frame <= 1:
		return false
	if worker != who:
		worker = who
		progress = 0.0
		_work_sound = 0.0
	_work_frame = frame
	_make_work_sound(planting, delta)
	progress += delta / (PLANT_TIME if planting else (KIT_TIME if who.purse.get("kit", false) else DEFUSE_TIME))
	if progress >= 1.0:
		worker = null
		progress = 0.0
		if planting:
			_plant(who)
		else:
			_defuse(who)
	return true


## Heard while it goes on: a low electric buzz, at uneven intervals and
## slowly rising, while it is being armed; the clicks of the tools while
## it is being defused.
func _make_work_sound(planting: bool, delta: float) -> void:
	_work_sound -= delta
	if _work_sound > 0.0:
		return
	var at := worker.global_position + Vector3(0, 0.6, 0)
	if planting:
		_work_sound = randf_range(0.2, 0.42)
		Sfx.play_at("bomb_arm", at, lerpf(0.85, 1.2, progress) * randf_range(0.97, 1.03))
	else:
		_work_sound = randf_range(0.35, 0.55)
		Sfx.play_at("bomb_defuse", at, randf_range(0.85, 1.15))


func _physics_process(delta: float) -> void:
	if mirror:
		if state == State.CARRIED and _alive(carrier):
			_follow_carrier()
		elif state == State.PLANTED and active:
			fuse_left = maxf(fuse_left - delta, 0.0)
			_tick(delta)
		if is_instance_valid(worker):
			_make_work_sound(state == State.CARRIED, delta)
		return
	if worker != null and Engine.get_physics_frames() - _work_frame > 1:
		worker = null
		progress = 0.0
	match state:
		State.CARRIED:
			if not _alive(carrier):
				drop()
				return
			_follow_carrier()
		State.DROPPED:
			if active:
				_check_pickup()
		State.PLANTED:
			if not active:
				return
			fuse_left -= delta
			_tick(delta)
			if fuse_left <= 0.0:
				_explode()


func _alive(body: Node3D) -> bool:
	return is_instance_valid(body) and not body.is_queued_for_deletion() and body.is_alive()


func _within(body: Node3D, point: Vector3, radius: float) -> bool:
	var at := body.global_position
	return Vector2(at.x - point.x, at.z - point.z).length() < radius and absf(at.y - point.y) < REACH_HEIGHT


## The nearest living attacker standing on the dropped bomb picks it up.
func _check_pickup() -> void:
	if not is_instance_valid(_thrown_by) or not _within(_thrown_by, spot, PICKUP_RADIUS + 0.3):
		_thrown_by = null
	var nearest: Node3D = null
	var nearest_distance := INF
	for body: Node3D in get_tree().get_nodes_in_group("combatants"):
		if body.team != attackers or not _alive(body) or body == _thrown_by \
				or not _within(body, spot, PICKUP_RADIUS):
			continue
		var distance := body.global_position.distance_to(spot)
		if distance < nearest_distance:
			nearest = body
			nearest_distance = distance
	if nearest == null:
		return
	give_to(nearest)
	picked_up.emit(self, nearest)


func give_to(body: Node3D) -> void:
	state = State.CARRIED
	carrier = body
	_carrier_slot = body.slot
	_show_on(body)
	_follow_carrier()


## Where the bomb sits on a soldier's torso: flat against the black backpack
## (centred 0.34 up, its back face 0.25 behind the torso pivot), panel out.
const ON_BACKPACK := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.0, 0.31, 0.255))


func _follow_carrier() -> void:
	spot = carrier.global_position
	_place_on_carrier()


## Strapped to the carrier's backpack, following the torso as it leans and
## sways (updated every frame, after the walk animation moved it).
func _process(_delta: float) -> void:
	if state == State.CARRIED and _alive(carrier):
		_place_on_carrier()
	# The icon stays straight above the bomb, however the bomb is turned.
	_marker.global_position = _device.global_position + Vector3.UP * 0.9


## On the carrier's back, or on a soldier's thigh while it plants it.
func _place_on_carrier() -> void:
	if worker == carrier:
		_on_carrier_thigh()
	else:
		_strap_to_carrier()


## A soldier planting it kneels with it on the right thigh, keypad up.
func _on_carrier_thigh() -> void:
	var model: Node3D = carrier.get("_model")
	if model == null or not model.has_meta("rig"):
		return
	var leg: Node3D = model.get_meta("rig").get("RightLeg")
	var at := leg.global_transform * Vector3(-0.02, -0.26, 0.0)
	_device.global_basis = Basis(Vector3.UP, carrier.global_rotation.y + PI / 2.0)
	_device.global_position = at + Vector3.UP * 0.05


## Where a finger presses the keypad (world space).
func keypad_point() -> Vector3:
	return _device.global_transform * KEYPAD_CENTER


func _strap_to_carrier() -> void:
	var model: Node3D = carrier.get("_model")
	var torso: Node3D = null
	if model != null and model.has_meta("rig"):
		torso = model.get_meta("rig").get("Torso")
	if torso:
		_device.global_transform = torso.global_transform * ON_BACKPACK
	else:
		_device.global_basis = Basis(Vector3.UP, carrier.global_rotation.y) * Basis(Vector3.RIGHT, PI / 2.0)
		_device.global_position = spot + carrier.global_basis * Vector3(0.0, 1.3, 0.25)


## The carrier lets go of the bomb (they died): it falls where they stand.
func drop() -> void:
	if state != State.CARRIED:
		return
	if is_instance_valid(carrier):
		spot = carrier.global_position
	put_down(spot)
	dropped.emit(self, _carrier_slot)


## The carrier throws it to `at`, for someone else to take.
func throw_to(at: Vector3) -> void:
	if state != State.CARRIED:
		return
	var by := carrier
	put_down(at)
	_thrown_by = by
	dropped.emit(self, _carrier_slot)


func put_down(at: Vector3) -> void:
	spot = at
	_thrown_by = null
	carrier = null
	state = State.DROPPED
	worker = null
	progress = 0.0
	_lay_down()


func _plant(by: Node3D) -> void:
	arm(by.global_position)
	planted.emit(self, by, site)


func arm(at: Vector3) -> void:
	site = site_at(at)
	spot = at
	carrier = null
	worker = null
	state = State.PLANTED
	fuse_left = FUSE_TIME
	_beep_left = 0.0
	_lay_down()
	_set_armed(true)


func _defuse(by: Node3D) -> void:
	disarm()
	defused.emit(self, by)


func disarm() -> void:
	worker = null
	state = State.DEFUSED
	_set_armed(false)
	_led_material.emission = Color(0.2, 1.0, 0.35)
	_led_material.emission_energy_multiplier = 3.0
	_display_material.emission = Color(0.2, 1.0, 0.35)
	_light.light_energy = 0.0
	Sfx.play_at("bomb_defused", spot)


## On the carrier: your camera does not see it on your own body.
func _show_on(body: Node3D) -> void:
	_device.visible = true
	Models.set_layers(_device, Models.BODY_LAYER if "camera" in body else 1)


## On the floor under `spot`, lying flat, turned any way.
func _lay_down() -> void:
	spot = _ground_below(spot)
	_device.visible = true
	Models.set_layers(_device, 1)
	_device.global_basis = Basis(Vector3.UP, randf() * TAU)
	_device.global_position = spot


## Planted: beeps faster and faster, the light blinks with each beep.
func _tick(delta: float) -> void:
	_beep_left -= delta
	_blink = maxf(_blink - delta, 0.0)
	if _beep_left <= 0.0:
		_beep_left = 1.0 if fuse_left > 20.0 else (0.5 if fuse_left > 10.0 else (0.25 if fuse_left > 4.0 else 0.12))
		_blink = minf(0.09, _beep_left * 0.5)
		Sfx.play_at("bomb_beep", spot)
	var on := _blink > 0.0
	_led_material.emission_energy_multiplier = 8.0 if on else 0.6
	_light.light_energy = 2.5 if on else 0.0
	_marker.modulate = Color(1.0, 0.3, 0.24) if on else Color(1.0, 0.3, 0.24, 0.75)


## Goes off: everyone close enough is caught in the blast.
func _explode() -> void:
	burst()
	exploded.emit(self)
	Explosion.blast(get_tree(), spot, KILL_RADIUS, BLAST_RADIUS, null, -1, false, "bomb")


## What the explosion looks and sounds like.
func burst() -> void:
	state = State.EXPLODED
	active = false
	_device.visible = false
	_marker.visible = false
	Sfx.play("explosion")
	Explosion.fireball(get_parent(), spot + Vector3(0, 0.6, 0))


func _set_armed(armed: bool) -> void:
	_led_material.emission = Color(1.0, 0.12, 0.08)
	_led_material.emission_energy_multiplier = 0.6
	_display_material.emission = Color(1.0, 0.25, 0.12)
	_display_material.emission_energy_multiplier = 2.5 if armed else 0.8
	_light.light_energy = 0.0
	_blink = 0.0
	_marker.modulate = Color(1.0, 0.3, 0.24) if armed else AMBER


## The floor under `point` (a carrier can die in mid-air or on a crate).
func _ground_below(point: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.5, point + Vector3.DOWN * 30.0)
	var bodies: Array[RID] = []
	for body: Node3D in get_tree().get_nodes_in_group("combatants"):
		bodies.append(body.get_rid())
	query.exclude = bodies
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if hit else point


# ------------------------------------------------------------------ visuals --

## Three charges taped together under a control box with a display, a
## blinking light and a short antenna. Built lying flat, panel up.
func _build_device() -> void:
	_device = Node3D.new()
	_device.top_level = true
	add_child(_device)
	var charge := _material(Color(0.5, 0.46, 0.33), 0.85, 0.0)
	var tape := _material(Color(0.1, 0.1, 0.11), 0.6, 0.0)
	var box := _material(Color(0.14, 0.15, 0.17), 0.45, 0.5)
	_display_material = _material(Color(0.12, 0.03, 0.02), 0.3, 0.0)
	_display_material.emission_enabled = true
	_led_material = _material(Color(0.3, 0.05, 0.03), 0.3, 0.0)
	_led_material.emission_enabled = true

	for z in [-0.075, 0.0, 0.075]:
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.042
		cylinder.bottom_radius = 0.042
		cylinder.height = 0.32
		_part(cylinder, charge, Vector3(0, 0.042, z), Vector3(0, 0, PI / 2.0))
	for x in [-0.1, 0.1]:
		_part(_box_mesh(Vector3(0.03, 0.095, 0.24)), tape, Vector3(x, 0.045, 0))
	_part(_box_mesh(Vector3(0.17, 0.05, 0.13)), box, Vector3(0, 0.105, 0))
	_part(_box_mesh(Vector3(0.1, 0.008, 0.045)), _display_material, Vector3(-0.012, 0.132, -0.02))
	# Keypad: three keys by two rows.
	var key := _material(Color(0.68, 0.7, 0.72), 0.4, 0.3)
	for row in 2:
		for col in 3:
			_part(_box_mesh(Vector3(0.022, 0.006, 0.014)), key,
				KEYPAD_CENTER + Vector3(-0.026 + 0.026 * col, -0.001, -0.009 + 0.018 * row))
	var led_mesh := SphereMesh.new()
	led_mesh.radius = 0.013
	led_mesh.height = 0.026
	_led = _part(led_mesh, _led_material, Vector3(0.06, 0.134, 0.035))
	var antenna := CylinderMesh.new()
	antenna.top_radius = 0.004
	antenna.bottom_radius = 0.006
	antenna.height = 0.16
	_part(antenna, tape, Vector3(0.065, 0.2, -0.045))

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.2, 0.12)
	_light.omni_range = 4.0
	_light.position.y = 0.3
	_device.add_child(_light)

	_marker = Sprite3D.new()
	_marker.texture = _marker_image()
	_marker.top_level = true  # placed above the bomb in _process
	_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker.fixed_size = true
	_marker.shaded = false
	_marker.pixel_size = 0.0011
	_marker.render_priority = 1
	_device.add_child(_marker)


func _part(mesh: Mesh, material: Material, at: Vector3, turn := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.rotation = turn
	_device.add_child(part)
	return part


func _box_mesh(box_size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	return mesh


func _material(albedo: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = albedo
	material.roughness = roughness
	material.metallic = metallic
	return material


## Each site: an amber ring painted on the floor around it, its letter on the
## floor in the middle, and the letter floating above it (hidden by walls).
func _build_sites() -> void:
	for node in _site_nodes:
		node.queue_free()
	_site_nodes.clear()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = AMBER
	paint.emission_enabled = true
	paint.emission = AMBER
	paint.emission_energy_multiplier = 1.4
	var stencil := HudCanvas._font("SairaStencilOne-Regular.ttf")
	for i in sites.size():
		var node := Node3D.new()
		node.top_level = true
		add_child(node)
		node.global_position = sites[i]
		_site_nodes.append(node)

		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = SITE_RADIUS - 0.16
		ring_mesh.outer_radius = SITE_RADIUS
		ring_mesh.rings = 48
		var ring := MeshInstance3D.new()
		ring.mesh = ring_mesh
		ring.material_override = paint
		ring.scale.y = 0.15
		ring.position.y = 0.01
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(ring)

		var painted := Label3D.new()
		painted.text = SITE_NAMES[i]
		painted.font = stencil
		painted.font_size = 256
		painted.pixel_size = 0.009
		painted.outline_size = 0
		painted.modulate = Color(AMBER, 0.55)
		painted.shaded = false
		painted.double_sided = false
		# Lying on the floor, readable for the attackers walking in from the middle of the map.
		painted.rotation = Vector3(-PI / 2.0, PI if sites[i].z > 0.0 else 0.0, 0.0)
		painted.position.y = 0.02
		node.add_child(painted)

		var floating := Label3D.new()
		floating.text = SITE_NAMES[i]
		floating.font = stencil
		floating.font_size = 48
		floating.outline_size = 10
		floating.pixel_size = 0.001
		floating.fixed_size = true
		floating.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		floating.modulate = AMBER
		floating.outline_modulate = Color(0, 0, 0, 0.8)
		floating.position.y = 3.2
		node.add_child(floating)


## A small bomb (block, display, antenna) with a dark outline, drawn once.
static func _marker_image() -> ImageTexture:
	if _marker_texture:
		return _marker_texture
	var side := 48
	var shape := BitMap.new()
	shape.create(Vector2i(side, side))
	for y in side:
		for x in side:
			var body := x >= 7 and x <= 40 and y >= 20 and y <= 38
			var antenna := x >= 32 and x <= 34 and y >= 7 and y < 20
			var tip := Vector2(x - 33.0, y - 7.0).length() <= 3.0
			shape.set_bit(x, y, body or antenna or tip)
	var outline := BitMap.new()
	outline.create(Vector2i(side, side))
	for y in side:
		for x in side:
			outline.set_bit(x, y, shape.get_bit(x, y))
	outline.grow_mask(2, Rect2i(0, 0, side, side))
	var image := Image.create(side, side, false, Image.FORMAT_RGBA8)
	for y in side:
		for x in side:
			var display := x >= 14 and x <= 28 and y >= 25 and y <= 32
			if shape.get_bit(x, y):
				image.set_pixel(x, y, Color(0.1, 0.1, 0.1) if display else Color.WHITE)
			elif outline.get_bit(x, y):
				image.set_pixel(x, y, Color(0, 0, 0, 0.85))
	_marker_texture = ImageTexture.create_from_image(image)
	return _marker_texture
