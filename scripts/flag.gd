extends Node3D
## Capture-the-flag flag of one team. It stands on its base pad until an
## opponent walks over it and carries it away. The carrier scores by bringing
## it to their own base while their own flag stands there. A carrier who dies
## drops it (the game calls drop() at once, as the dead come straight back): an opponent picks it up again, a teammate of the flag sends it
## home by touching it, and it goes home by itself after RETURN_TIME.
## Set team, color and position (the base) before adding it to the tree, then rival.

signal taken(flag: Node3D, carrier: Node3D)
## carrier_slot: place in the match of the one who dropped it.
signal dropped(flag: Node3D, carrier_slot: int)
## by is null when the flag went home by itself.
signal returned(flag: Node3D, by: Node3D)
signal captured(flag: Node3D, carrier: Node3D)

enum State { HOME, CARRIED, DROPPED }

const Models := preload("res://scripts/models.gd")
const TOUCH_RADIUS := 1.6
const CAPTURE_RADIUS := 2.2
## How far above or below the flag a body can be and still reach it.
const REACH_HEIGHT := 2.0
const RETURN_TIME := 20.0
const POLE_HEIGHT := 2.6
const CLOTH_SIZE := Vector2(1.1, 0.7)

const CLOTH_SHADER := "
shader_type spatial;
render_mode cull_disabled;

uniform vec3 tint : source_color = vec3(0.2, 0.45, 0.95);
uniform vec2 cloth_size = vec2(1.1, 0.7);
varying vec2 cloth;

void vertex() {
	// cloth.x: 0 at the pole, 1 at the free end, which waves the most.
	cloth = VERTEX.xy / cloth_size + vec2(0.5);
	float wave = sin(TIME * 5.0 - cloth.x * 7.0) * 0.1
		+ sin(TIME * 3.1 - cloth.x * 4.0 + cloth.y * 2.0) * 0.05;
	VERTEX.z += wave * cloth.x;
	VERTEX.y -= cloth.x * cloth.x * 0.06;
}

void fragment() {
	float band = smoothstep(0.38, 0.41, cloth.y) - smoothstep(0.59, 0.62, cloth.y);
	vec3 base = mix(tint, vec3(0.95), band * 0.9);
	ALBEDO = base;
	EMISSION = base * 0.25;
	ROUGHNESS = 0.85;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
"

static var _marker_texture: ImageTexture

var team := 0
var color := Color(0.2, 0.45, 0.95)
## The other team's flag (a capture needs it to stand on its base).
var rival: Node3D
## Flags can only be taken, returned and captured while a round is live.
var active := false
## Shown from the host's game: only moves on their word (see main.gd).
var mirror := false
var state := State.HOME
var carrier: Node3D
## Seconds before a dropped flag goes home by itself.
var return_left := 0.0
## Base position, and where the flag is right now (on the ground).
var home := Vector3.ZERO
var spot := Vector3.ZERO

var _banner: Node3D
var _carrier_slot := -1


func _ready() -> void:
	add_to_group("flags")
	home = global_position
	spot = home
	_build_pad()
	_build_banner()


func is_home() -> bool:
	return state == State.HOME


## Back on its base, for a new round.
func reset() -> void:
	state = State.HOME
	carrier = null
	return_left = 0.0
	spot = home
	_banner.visible = true
	Models.set_layers(_banner, 1)
	_banner.transform = Transform3D.IDENTITY


func _physics_process(delta: float) -> void:
	if mirror:
		if state == State.CARRIED and _carrier_alive():
			_follow_carrier()
		elif state == State.DROPPED and active:
			return_left = maxf(return_left - delta, 0.0)
		return
	match state:
		State.CARRIED:
			if not _carrier_alive():
				drop()
				return
			_follow_carrier()
			if active and rival != null and rival.is_home() and _within(carrier, rival.home, CAPTURE_RADIUS):
				active = false
				captured.emit(self, carrier)
		State.HOME:
			if active:
				_check_touch()
		State.DROPPED:
			if not active:
				return
			return_left -= delta
			if return_left <= 0.0:
				_return_home(null)
			else:
				_check_touch()


func _carrier_alive() -> bool:
	return is_instance_valid(carrier) and not carrier.is_queued_for_deletion() and carrier.is_alive()


func _within(body: Node3D, point: Vector3, radius: float) -> bool:
	var at := body.global_position
	return Vector2(at.x - point.x, at.z - point.z).length() < radius \
		and absf(at.y - point.y) < REACH_HEIGHT


## The nearest living body on the flag: an opponent takes it, a teammate of
## the flag sends it home (teammates walk through their own flag on its base).
func _check_touch() -> void:
	var nearest: Node3D = null
	var nearest_distance := INF
	for body: Node3D in get_tree().get_nodes_in_group("combatants"):
		if not body.is_alive() or body.is_queued_for_deletion():
			continue
		if state == State.HOME and body.team == team:
			continue
		if not _within(body, spot, TOUCH_RADIUS):
			continue
		var distance := body.global_position.distance_to(spot)
		if distance < nearest_distance:
			nearest = body
			nearest_distance = distance
	if nearest == null:
		return
	if nearest.team == team:
		_return_home(nearest)
	else:
		_take(nearest)


func _take(body: Node3D) -> void:
	give_to(body)
	taken.emit(self, body)


func give_to(body: Node3D) -> void:
	state = State.CARRIED
	carrier = body
	_carrier_slot = body.slot
	# On your own back your camera does not see it.
	Models.set_layers(_banner, Models.BODY_LAYER if "camera" in body else 1)
	_follow_carrier()


## Strapped to the carrier's back, leaning backwards, cloth trailing behind.
func _follow_carrier() -> void:
	spot = carrier.global_position
	var yaw := carrier.global_rotation.y - PI / 2.0
	_banner.global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -0.3)
	_banner.global_position = spot + carrier.global_basis * Vector3(0.0, 0.5, 0.3)


## The carrier lets go of the flag: it stays where they stand.
func drop() -> void:
	if state != State.CARRIED:
		return
	if is_instance_valid(carrier):
		spot = carrier.global_position
	put_down(spot)
	dropped.emit(self, _carrier_slot)


func put_down(at: Vector3) -> void:
	carrier = null
	state = State.DROPPED
	return_left = RETURN_TIME
	spot = _ground_below(at)
	_banner.visible = true
	Models.set_layers(_banner, 1)
	_banner.global_basis = Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.BACK, -0.12)
	_banner.global_position = spot


func _return_home(by: Node3D) -> void:
	reset()
	returned.emit(self, by)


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

## Base pad: a dark disc with a glowing ring in the team colour. It stays at
## the base, and shows where the flag has to be brought back.
func _build_pad() -> void:
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 1.5
	disc_mesh.bottom_radius = 1.5
	disc_mesh.height = 0.05
	var disc_material := StandardMaterial3D.new()
	disc_material.albedo_color = color.darkened(0.75)
	disc_material.metallic = 0.5
	disc_material.roughness = 0.5
	var disc := MeshInstance3D.new()
	disc.mesh = disc_mesh
	disc.material_override = disc_material
	disc.position.y = 0.025
	add_child(disc)

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.36
	ring_mesh.outer_radius = 1.5
	var ring := MeshInstance3D.new()
	ring.mesh = ring_mesh
	ring.material_override = _glow_material(3.0)
	ring.position.y = 0.05
	ring.scale.y = 0.4
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)


## Pole, waving cloth, a light in the team colour and a marker seen through walls.
func _build_banner() -> void:
	_banner = Node3D.new()
	add_child(_banner)

	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.75, 0.76, 0.8)
	metal.metallic = 0.9
	metal.roughness = 0.3
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.03
	pole_mesh.bottom_radius = 0.03
	pole_mesh.height = POLE_HEIGHT
	var pole := MeshInstance3D.new()
	pole.mesh = pole_mesh
	pole.material_override = metal
	pole.position.y = POLE_HEIGHT / 2.0
	_banner.add_child(pole)
	var knob_mesh := SphereMesh.new()
	knob_mesh.radius = 0.07
	knob_mesh.height = 0.14
	var knob := MeshInstance3D.new()
	knob.mesh = knob_mesh
	knob.material_override = _glow_material(2.0)
	knob.position.y = POLE_HEIGHT
	_banner.add_child(knob)

	var cloth_mesh := QuadMesh.new()
	cloth_mesh.size = CLOTH_SIZE
	cloth_mesh.subdivide_width = 14
	cloth_mesh.subdivide_depth = 4
	var shader := Shader.new()
	shader.code = CLOTH_SHADER
	var cloth_material := ShaderMaterial.new()
	cloth_material.shader = shader
	cloth_material.set_shader_parameter("tint", color)
	cloth_material.set_shader_parameter("cloth_size", CLOTH_SIZE)
	var cloth := MeshInstance3D.new()
	cloth.mesh = cloth_mesh
	cloth.material_override = cloth_material
	cloth.position = Vector3(0.03 + CLOTH_SIZE.x / 2.0, POLE_HEIGHT - CLOTH_SIZE.y / 2.0 - 0.08, 0.0)
	# The waves leave the mesh's resting bounds: don't let them get culled.
	cloth.extra_cull_margin = 0.3
	_banner.add_child(cloth)

	var light := OmniLight3D.new()
	light.position.y = 1.7
	light.light_color = color.lightened(0.2)
	light.light_energy = 1.4
	light.omni_range = 5.0
	_banner.add_child(light)

	var marker := Sprite3D.new()
	marker.texture = _marker()
	marker.position.y = POLE_HEIGHT + 0.7
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.fixed_size = true
	marker.no_depth_test = true
	marker.shaded = false
	marker.pixel_size = 0.0012
	marker.modulate = color.lightened(0.35)
	marker.render_priority = 1
	_banner.add_child(marker)


func _glow_material(energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color.lightened(0.15)
	material.emission_energy_multiplier = energy
	return material


## White pennant on a pole with a dark outline, drawn once and tinted per team.
static func _marker() -> ImageTexture:
	if _marker_texture:
		return _marker_texture
	var side := 48
	var shape := BitMap.new()
	shape.create(Vector2i(side, side))
	for y in side:
		for x in side:
			var pole := x >= 10 and x <= 13 and y >= 5 and y <= 43
			var pennant := x >= 14 and x <= 42 and absf(y - 16.0) <= 10.0 * (1.0 - (x - 14) / 28.0)
			shape.set_bit(x, y, pole or pennant)
	var outline := BitMap.new()
	outline.create(Vector2i(side, side))
	outline.set_bit_rect(Rect2i(0, 0, side, side), false)
	for y in side:
		for x in side:
			outline.set_bit(x, y, shape.get_bit(x, y))
	outline.grow_mask(2, Rect2i(0, 0, side, side))
	var image := Image.create(side, side, false, Image.FORMAT_RGBA8)
	for y in side:
		for x in side:
			if shape.get_bit(x, y):
				image.set_pixel(x, y, Color.WHITE)
			elif outline.get_bit(x, y):
				image.set_pixel(x, y, Color(0, 0, 0, 0.85))
	_marker_texture = ImageTexture.create_from_image(image)
	return _marker_texture
