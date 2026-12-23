extends RefCounted
## The weapons, the grenades and the bomb: modelled in Blender like the
## soldiers (see soldier_body.gd), with the same materials.
##
## The meshes and their textures come from tools/weapons/build_arsenal.py
## (assets/weapons). In the .glb files each piece has up to three meshes:
## <piece>_shell (neutral parts), <piece>_team (painted in the colour of whoever
## holds it) and <piece>_glow (its lights). Sizes repeated here are those of
## tools/weapons/arsenal.py.

const Guns := preload("res://assets/weapons/guns.glb")
const GunsAlbedo := preload("res://assets/weapons/guns_albedo.png")
const GunsNormals := preload("res://assets/weapons/guns_normal.png")
const GunsSurface := preload("res://assets/weapons/guns_orm.png")
const Gear := preload("res://assets/weapons/gear.glb")
const GearAlbedo := preload("res://assets/weapons/gear_albedo.png")
const GearNormals := preload("res://assets/weapons/gear_normal.png")
const GearSurface := preload("res://assets/weapons/gear_orm.png")

const Support := preload("res://assets/weapons/support.glb")
const SupportAlbedo := preload("res://assets/weapons/support_albedo.png")
const SupportNormals := preload("res://assets/weapons/support_normal.png")
const SupportSurface := preload("res://assets/weapons/support_orm.png")

## Which file each weapon is in: [meshes, colours, normals, surface]. The others are in GEAR.
const GUNS := [Guns, GunsAlbedo, GunsNormals, GunsSurface]
const GEAR := [Gear, GearAlbedo, GearNormals, GearSurface]
const SUPPORT := [Support, SupportAlbedo, SupportNormals, SupportSurface]
const FILES := {"shotgun": GUNS, "smg": GUNS, "ak47": GUNS, "m4": GUNS, "sniper": GUNS,
	"scout": SUPPORT, "machinegun": SUPPORT}

## Colour of each weapon's lights.
const LIGHTS := {
	"knife": Color(0.35, 0.85, 1.0),
	"pistol": Color(0.25, 0.9, 1.0),
	"magnum": Color(1.0, 0.72, 0.2),
	"shotgun": Color(1.0, 0.4, 0.08),
	"smg": Color(0.25, 1.0, 0.35),
	"ak47": Color(1.0, 0.28, 0.08),
	"m4": Color(0.25, 0.5, 1.0),
	"sniper": Color(1.0, 0.12, 0.1),
	"scout": Color(0.68, 0.38, 1.0),
	"machinegun": Color(0.85, 1.0, 0.2),
	"grenade": Color(1.0, 0.35, 0.1),
	"flash": Color(0.75, 0.9, 1.0),
	"smoke": Color(0.3, 1.0, 0.45),
}
const GLOW_ENERGY := 2.4

## Tip of the barrel (or of the blade), from the top of the grip.
const MUZZLES := {
	"knife": Vector3(0, 0.249, -0.057),
	"pistol": Vector3(0, 0.062, -0.385),
	"magnum": Vector3(0, 0.07, -0.385),
	"shotgun": Vector3(0, 0.085, -0.79),
	"smg": Vector3(0, 0.065, -0.51),
	"ak47": Vector3(0, 0.07, -0.765),
	"m4": Vector3(0, 0.072, -0.73),
	"sniper": Vector3(0, 0.075, -1.04),
	"scout": Vector3(0, 0.07, -0.92),
	"machinegun": Vector3(0, 0.074, -0.86),
	"grenade": Vector3(0, 0, -0.06),
	"flash": Vector3(0, 0, -0.06),
	"smoke": Vector3(0, 0, -0.06),
}

## Middle of the ring of the pin (see fuse() in tools/weapons/arsenal.py).
const PINS := {
	"grenade": Vector3(-0.026, 0.064, 0),
	"flash": Vector3(-0.026, 0.07, 0),
	"smoke": Vector3(-0.026, 0.07, 0),
}
static var _pins := {}

## The bomb's keypad: its middle, on top of the keys, and the step between
## them (three across, four deep).
const KEYPAD := Vector3(-0.03, 0.0905, 0.046)
const KEY_STEP := Vector2(0.026, 0.0205)


## Puts the meshes of a weapon under `parent`. Returns the material of the parts
## painted in `color`.
static func dress(parent: Node3D, kind: String, color: Color) -> StandardMaterial3D:
	var paint := _painted(kind)
	paint.albedo_color = color
	_add(parent, kind, {"shell": _painted(kind), "team": paint, "glow": _light(LIGHTS[kind], GLOW_ENERGY)})
	return paint


## Takes the ring of the pin off a grenade dressed in `parent`, as a part of its
## own named "Pin" that can be moved or hidden. Returns it.
static func part_pin(parent: Node3D, kind: String) -> MeshInstance3D:
	var shell: MeshInstance3D = parent.get_node(kind.capitalize() + "Shell")
	if not _pins.has(kind):
		_pins[kind] = _split(shell.mesh, PINS[kind])
	shell.mesh = _pins[kind][0]
	var pin := MeshInstance3D.new()
	pin.name = "Pin"
	pin.mesh = _pins[kind][1]
	pin.material_override = shell.material_override
	parent.add_child(pin)
	return pin


## The mesh without the ring around `centre`, and the ring.
static func _split(mesh: Mesh, centre: Vector3) -> Array[Mesh]:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var parts: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	for i in range(0, corners.size(), 3):
		var in_ring := true
		for k in 3:
			var away := points[corners[i + k]] - centre
			var radius := Vector2(away.x, away.y).length()
			in_ring = in_ring and absf(away.z) < 0.002 and radius > 0.009 and radius < 0.0136
		parts[int(in_ring)].append_array(corners.slice(i, i + 3))
	var made: Array[Mesh] = []
	for part in parts:
		var piece := ArrayMesh.new()
		if not part.is_empty():
			arrays[Mesh.ARRAY_INDEX] = part
			piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		made.append(piece)
	return made


## The bomb, lying flat on y = 0, panel up. Its "display" and "core" metas are
## the materials of its two lights, which change on their own.
static func build_bomb() -> Node3D:
	var root := Node3D.new()
	var display := _light(Color(1.0, 0.25, 0.12), 2.2)
	var core := _light(Color(1.0, 0.12, 0.08), 0.6)
	_add(root, "bomb", {"shell": _painted("bomb")})
	_add(root, "bombDisplay", {"glow": display})
	_add(root, "bombCore", {"glow": core})
	root.set_meta("display", display)
	root.set_meta("core", core)
	return root


## Top of every key of the bomb, in its own space.
static func bomb_keys() -> Array[Vector3]:
	var keys: Array[Vector3] = []
	for row in 4:
		for col in 3:
			keys.append(KEYPAD + Vector3((col - 1) * KEY_STEP.x, 0, (row - 1.5) * KEY_STEP.y))
	return keys


static func _add(parent: Node3D, piece: String, layers: Dictionary) -> void:
	var file: PackedScene = FILES.get(piece, GEAR)[0]
	var source := file.instantiate()
	for layer: String in layers:
		var part := source.find_child("%s_%s" % [piece, layer], true, false) as MeshInstance3D
		if part == null:
			continue
		var shown := MeshInstance3D.new()
		shown.name = piece.capitalize().replace(" ", "") + layer.capitalize()
		shown.mesh = part.mesh
		shown.material_override = layers[layer]
		parent.add_child(shown)
	source.free()


## Baked maps, tinted by the material's colour.
static func _painted(kind: String) -> StandardMaterial3D:
	var maps: Array = FILES.get(kind, GEAR)
	var surface: Texture2D = maps[3]
	var material := StandardMaterial3D.new()
	material.albedo_texture = maps[1]
	material.normal_enabled = true
	material.normal_texture = maps[2]
	material.roughness_texture = surface
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	material.metallic = 1.0
	material.metallic_texture = surface
	material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	material.ao_enabled = true
	material.ao_texture = surface
	material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return material


static func _light(color: Color, energy: float) -> StandardMaterial3D:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color.BLACK
	glow.emission_enabled = true
	glow.emission = color
	glow.emission_energy_multiplier = energy
	return glow
