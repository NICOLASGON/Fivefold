"""Builds the soldier in Blender: models it, bakes its textures, exports it.

    blender --background --factory-startup --python tools/characters/build_soldier.py [-- options]

    --preview DIR   only renders pictures of the model into DIR (fast, writes nothing else)

Writes assets/characters/soldier.glb and its three textures (used by the
game), and tools/characters/soldier.blend (to look at or retouch by hand).

In the .glb every pivot of the rig has up to three meshes, named
<pivot>_<shell|team|glow>: the neutral parts, the parts painted in the team's
colour, and the lights. Their origin is the pivot.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import kit  # noqa: E402
import soldier  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "assets", "characters")
SIZE = 2048
TEAM_PREVIEW = (0.03, 0.15, 0.80)

# Material classes: colour (linear), roughness, metallic, how much the edges
# wear down to bare metal, and the colour of that metal.
FINISHES = {
    "team": ((0.86, 0.86, 0.86), 0.36, 0.10, 0.55, (0.95, 0.95, 0.95)),
    "ceramic": ((0.27, 0.285, 0.305), 0.40, 0.15, 0.95, (0.62, 0.63, 0.65)),
    "paint": ((0.72, 0.73, 0.74), 0.5, 0.0, 0.6, (0.25, 0.26, 0.28)),
    "graphite": ((0.026, 0.028, 0.034), 0.44, 0.55, 0.85, (0.30, 0.31, 0.33)),
    "rubber": ((0.016, 0.017, 0.020), 0.72, 0.0, 0.25, (0.06, 0.06, 0.07)),
    "steel": ((0.42, 0.43, 0.45), 0.27, 0.95, 0.5, (0.75, 0.76, 0.78)),
    "glass": ((0.006, 0.007, 0.010), 0.08, 0.3, 0.0, (0, 0, 0)),
    "glow": ((1, 1, 1), 0.4, 0.0, 0.0, (0, 0, 0)),
}


# ---------------------------------------------------------------- materials --

def make_material(name):
    """Painted metal: chipped edges, dirt in the recesses, slight mottling.
    Returns the material and the sockets to bake (colour, orm)."""
    color, rough, metal, wear, bare = FINISHES[name]
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")

    def node(kind, **inputs):
        made = nodes.new(kind)
        for key, value in inputs.items():
            made.inputs[int(key[1:]) if key[0] == "_" and key[1:].isdigit() else key].default_value = value
        return made

    def math_node(operation, a, b=0.0, clamp=True):
        made = nodes.new("ShaderNodeMath")
        made.operation = operation
        made.use_clamp = clamp
        for i, value in enumerate((a, b)):
            if isinstance(value, (int, float)):
                made.inputs[i].default_value = value
            else:
                links.new(value, made.inputs[i])
        return made.outputs[0]

    def mix(factor, a, b):
        made = nodes.new("ShaderNodeMix")
        made.data_type = "RGBA"
        links.new(factor, made.inputs[0])
        for i, value in ((6, a), (7, b)):
            if isinstance(value, tuple):
                made.inputs[i].default_value = (*value, 1)
            else:
                links.new(value, made.inputs[i])
        return made.outputs[2]

    if name == "glow":
        shader.inputs["Base Color"].default_value = (0, 0, 0, 1)
        shader.inputs["Emission Color"].default_value = (0.25, 0.6, 1.0, 1)
        shader.inputs["Emission Strength"].default_value = 6.0
        return material, None, None

    place = nodes.new("ShaderNodeTexCoord").outputs["Object"]
    mottle = node("ShaderNodeTexNoise", Scale=22.0, Detail=5.0)
    links.new(place, mottle.inputs["Vector"])
    chips = node("ShaderNodeTexNoise", Scale=95.0, Detail=6.0)
    links.new(place, chips.inputs["Vector"])
    # Edges: where the rounded normal leaves the true one.
    bevel = node("ShaderNodeBevel", Radius=0.005)
    bevel.samples = 4
    geometry = nodes.new("ShaderNodeNewGeometry")
    dot = nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    links.new(bevel.outputs[0], dot.inputs[0])
    links.new(geometry.outputs["Normal"], dot.inputs[1])
    edge = math_node("MULTIPLY", math_node("SUBTRACT", 0.992, dot.outputs["Value"]), 22.0)
    ragged = math_node("MULTIPLY", math_node("SUBTRACT", chips.outputs["Fac"], 0.44), 9.0)
    worn = math_node("MULTIPLY", math_node("MULTIPLY", edge, ragged), wear)
    # Recesses.
    occlusion = node("ShaderNodeAmbientOcclusion", Distance=0.035)
    occlusion.samples = 6
    open_air = occlusion.outputs["AO"]
    dirt = math_node("MULTIPLY", math_node("POWER", math_node("SUBTRACT", 1.0, open_air), 1.4), 0.75)

    tint = node("ShaderNodeMapRange")
    links.new(mottle.outputs["Fac"], tint.inputs["Value"])
    for i, value in ((1, 0.3), (2, 0.7), (3, 0.90), (4, 1.06)):
        tint.inputs[i].default_value = value
    shade = nodes.new("ShaderNodeVectorMath")
    shade.operation = "SCALE"
    shade.inputs[0].default_value = color
    links.new(tint.outputs[0], shade.inputs["Scale"])
    painted = mix(worn, shade.outputs[0], bare)
    final = mix(dirt, painted, tuple(c * 0.16 for c in color))

    roughness = math_node("ADD", rough - 0.07, math_node("MULTIPLY", mottle.outputs["Fac"], 0.14))
    roughness = math_node("ADD", roughness, math_node("MULTIPLY", dirt, 0.35))
    metallic = math_node("ADD", metal, math_node("MULTIPLY", worn, 0.7 * (1 - metal)))
    combined = nodes.new("ShaderNodeCombineColor")
    links.new(open_air, combined.inputs[0])
    links.new(roughness, combined.inputs[1])
    links.new(metallic, combined.inputs[2])

    if name == "team":  # shown in blue in Blender; the baked map stays white
        blue = nodes.new("ShaderNodeMix")
        blue.data_type = "RGBA"
        blue.blend_type = "MULTIPLY"
        blue.inputs[0].default_value = 1.0
        links.new(final, blue.inputs[6])
        blue.inputs[7].default_value = (*TEAM_PREVIEW, 1)
        links.new(blue.outputs[2], shader.inputs["Base Color"])
    else:
        links.new(final, shader.inputs["Base Color"])
    links.new(roughness, shader.inputs["Roughness"])
    links.new(metallic, shader.inputs["Metallic"])
    links.new(bevel.outputs[0], shader.inputs["Normal"])
    return material, final, combined.outputs[0]


# ----------------------------------------------------------------- assembly --

def offset(pivot):
    return kit.to_blender(soldier.PIVOTS[pivot])


def activate(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def join(objects, name):
    activate(objects)
    if len(objects) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = obj.data.name = name
    return obj


def assemble(materials):
    """One mesh per pivot and layer (shell, team, glow), standing in place."""
    groups = {}
    for pivot, kind, obj in kit.PARTS:
        obj.data.materials.clear()
        obj.data.materials.append(materials[kind])
        layer = kind if kind in ("team", "glow") else "shell"
        groups.setdefault((pivot, layer), []).append(obj)
    made = {}
    for (pivot, layer), objects in groups.items():
        obj = join(objects, f"{pivot}_{layer}")
        obj.location = offset(pivot)
        made[(pivot, layer)] = obj
    bpy.context.view_layer.update()
    return made


def cull(made):
    """Deletes the faces nobody can see: the backs of the plates, and what they
    cover. A face stays if a ray leaving it gets away from the parts of its own
    pivot (the other pivots move, so they hide nothing for good)."""
    directions = []
    for k in range(90):  # evenly spread over the sphere
        z = 1 - (2 * k + 1) / 90
        r, a = math.sqrt(1 - z * z), k * 2.399963
        directions.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    before = after = 0
    for pivot in {pivot for pivot, _layer in made}:
        group = [obj for (name, _layer), obj in made.items() if name == pivot]
        verts, faces = [], []
        for obj in group:
            start = len(verts)
            verts += [v.co.copy() for v in obj.data.vertices]
            faces += [[start + i for i in f.vertices] for f in obj.data.polygons]
        tree = BVHTree.FromPolygons(verts, faces)

        def seen(face):
            center = face.calc_center_median()
            points = [center] + [center.lerp(v.co, 0.9) for v in face.verts]
            if face.calc_area() > 1e-4:
                points += [center.lerp(v.co, 0.5) for v in face.verts]
                points += [center.lerp((e.verts[0].co + e.verts[1].co) / 2, 0.85) for e in face.edges]
            for point in points:
                start = point + face.normal * 2e-4
                for way in directions:
                    if way.dot(face.normal) > 0.03 and tree.ray_cast(start, way, 1.0)[0] is None:
                        return True
            return False

        for obj in group:
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            before += len(bm.faces)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if not seen(f)], context="FACES")
            after += len(bm.faces)
            bm.to_mesh(obj.data)
            bm.free()
    print(f"culled {before} faces to {after}")


def mirror(made):
    """Left limbs, from the right ones: same mesh, reflected across x = 0."""
    result = {}
    for (pivot, layer), obj in made.items():
        if pivot not in soldier.MIRRORED:
            result[(pivot, layer)] = obj
            continue
        left = obj.copy()
        left.data = obj.data.copy()
        bpy.context.scene.collection.objects.link(left)
        normals = [Vector(n.vector) for n in left.data.corner_normals]
        left.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
        left.data.flip_normals()
        flipped = []
        for face in left.data.polygons:  # flipping keeps each face's first corner and reverses the rest
            loops = list(face.loop_indices)
            for loop in [loops[0]] + loops[:0:-1]:
                n = normals[loop]
                flipped.append((-n.x, n.y, n.z))
        left.data.normals_split_custom_set(flipped)
        left.location.x = -obj.location.x
        obj.name = obj.data.name = f"Right{pivot}_{layer}"
        left.name = left.data.name = f"Left{pivot}_{layer}"
        result[("Right" + pivot, layer)] = obj
        result[("Left" + pivot, layer)] = left
    bpy.context.view_layer.update()
    return result


# ------------------------------------------------------------------- render --

def use_cycles(samples):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    preferences = bpy.context.preferences.addons["cycles"].preferences
    try:
        preferences.compute_device_type = "METAL"
        preferences.get_devices()
        for device in preferences.devices:
            device.use = True
        scene.cycles.device = "GPU"
    except TypeError:
        pass  # no Metal here: the processor does it
    scene.cycles.samples = samples


def preview(folder, views):
    use_cycles(24)
    scene = bpy.context.scene
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 800, 1100
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("studio")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.40, 0.48, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.55
    scene.world = world

    def area(at, power, size, color):
        light = bpy.data.lights.new("light", "AREA")
        light.energy, light.size, light.color = power, size, color
        obj = bpy.data.objects.new("light", light)
        obj.location = kit.to_blender(at)
        obj.rotation_euler = (kit.to_blender((0, 1, 0)) - obj.location).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(obj)

    area((2.2, 2.8, -2.6), 190, 1.4, (1, 0.95, 0.88))
    area((-3.0, 1.6, -1.6), 70, 2.0, (0.75, 0.85, 1))
    area((-1.2, 2.6, 3.0), 190, 1.2, (0.85, 0.92, 1))
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    for name, (at, target, lens) in views.items():
        camera.location = kit.to_blender(at)
        camera.rotation_euler = (kit.to_blender(target) - camera.location).to_track_quat("-Z", "Y").to_euler()
        camera.data.lens = lens
        scene.render.filepath = os.path.join(folder, name + ".png")
        bpy.ops.render.render(write_still=True)


VIEWS = {
    "front": ((0.9, 1.35, -4.4), (0, 0.9, 0), 74),
    "back": ((-1.6, 1.5, 4.2), (0, 0.9, 0), 74),
    "bust": ((0.75, 1.62, -1.9), (0, 1.42, 0), 80),
}


# ------------------------------------------------------------------- baking --

def select_like_uv(objects):
    """In edit mode, selects the faces whose UVs are selected. Returns how many."""
    count = 0
    for obj in objects:
        bm = bmesh.from_edit_mesh(obj.data)
        chosen = [f for f in bm.faces if all(loop.uv_select_vert for loop in f.loops)]
        for face in bm.faces:
            face.select_set(False)
        for face in chosen:
            face.select_set(True)
        count += len(chosen)
        bmesh.update_edit_mesh(obj.data)
    return count


def unwrap(objects):
    """All the parts share one atlas."""
    activate(objects)
    for obj in objects:
        while obj.data.uv_layers:
            obj.data.uv_layers.remove(obj.data.uv_layers[0])
        obj.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0, area_weight=0.0)
    pack = {"rotate": True, "margin_method": "FRACTION", "margin": 0.0016, "shape_method": "CONCAVE"}
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(**pack)
    # An island folded over itself would bake two places onto one: cut it finer.
    for limit in (35, 15, 1):
        bpy.ops.uv.select_all(action="DESELECT")
        bpy.ops.uv.select_overlap()
        folded = select_like_uv(objects)
        print("folded faces:", folded)
        if folded == 0:
            break
        bpy.ops.uv.smart_project(angle_limit=math.radians(limit), island_margin=0.0, area_weight=0.0)
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.average_islands_scale()
        bpy.ops.uv.pack_islands(**pack)
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.object.mode_set(mode="OBJECT")


def bake(objects, sources, folder=OUT, prefix="soldier"):
    """Bakes colour, normal and occlusion/roughness/metal maps."""
    os.makedirs(folder, exist_ok=True)
    use_cycles(24)
    scene = bpy.context.scene
    scene.render.bake.margin = 6
    images = {}
    for name in ("albedo", "normal", "orm"):
        image = bpy.data.images.new(prefix + "_" + name, SIZE, SIZE)
        image.colorspace_settings.name = "sRGB" if name == "albedo" else "Non-Color"
        images[name] = image
        for material, color, orm in sources:
            nodes, links = material.node_tree.nodes, material.node_tree.links
            target = nodes.new("ShaderNodeTexImage")
            target.image = image
            nodes.active = target
            if name != "normal":
                output = next(n for n in nodes if n.type == "OUTPUT_MATERIAL")
                emission = nodes.new("ShaderNodeEmission")
                links.new(color if name == "albedo" else orm, emission.inputs[0])
                links.new(emission.outputs[0], output.inputs["Surface"])
        activate(objects)
        bpy.ops.object.bake(type="NORMAL" if name == "normal" else "EMIT", use_clear=True)
        image.filepath_raw = os.path.join(folder, f"{prefix}_{name}.png")
        image.file_format = "PNG"
        image.save()
        print("baked", name)
        for material, _color, _orm in sources:  # back to the shader
            nodes, links = material.node_tree.nodes, material.node_tree.links
            output = next(n for n in nodes if n.type == "OUTPUT_MATERIAL")
            shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
            links.new(shader.outputs[0], output.inputs["Surface"])
    return images


def textured(images, name, tint):
    """Material that shows the baked maps, for the .blend and the .glb."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    maps = {}
    for key, image in images.items():
        maps[key] = nodes.new("ShaderNodeTexImage")
        maps[key].image = image
    color = nodes.new("ShaderNodeMix")
    color.data_type = "RGBA"
    color.blend_type = "MULTIPLY"
    color.inputs[0].default_value = 1.0
    links.new(maps["albedo"].outputs[0], color.inputs[6])
    color.inputs[7].default_value = (*tint, 1)
    links.new(color.outputs[2], shader.inputs["Base Color"])
    split = nodes.new("ShaderNodeSeparateColor")
    links.new(maps["orm"].outputs[0], split.inputs[0])
    links.new(split.outputs[1], shader.inputs["Roughness"])
    links.new(split.outputs[2], shader.inputs["Metallic"])
    bump = nodes.new("ShaderNodeNormalMap")
    links.new(maps["normal"].outputs[0], bump.inputs["Color"])
    links.new(bump.outputs[0], shader.inputs["Normal"])
    return material


def replace_material(obj, material):
    for face in obj.data.polygons:
        face.material_index = 0
    obj.data.materials.clear()
    obj.data.materials.append(material)


def main():
    options = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.length_unit = "METERS"
    soldier.build()
    made = {name: make_material(name) for name in FINISHES}
    parts = assemble({name: entry[0] for name, entry in made.items()})
    cull(parts)
    if "--preview" in options:
        parts = mirror(parts)
        report(parts)
        preview(options[options.index("--preview") + 1], VIEWS)
        return

    baked = [obj for (_pivot, layer), obj in parts.items() if layer != "glow"]
    unwrap(baked)
    if "--unwrap" in options:
        return
    images = bake(baked, [entry for name, entry in made.items() if name != "glow"])
    shell = textured(images, "Shell", (1, 1, 1))
    team = textured(images, "Team", TEAM_PREVIEW)
    for (_pivot, layer), obj in parts.items():
        if layer != "glow":
            replace_material(obj, team if layer == "team" else shell)
    parts = mirror(parts)
    report(parts)

    activate(list(parts.values()))
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "soldier.glb"), export_format="GLB", use_selection=True,
        export_materials="NONE", export_animations=False, export_yup=True)
    for name in FINISHES:
        if name != "glow":
            bpy.data.materials.remove(made[name][0])
    bpy.data.orphans_purge(do_recursive=True)
    for image in images.values():
        image.filepath = bpy.path.relpath(image.filepath_raw, start=HERE)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "soldier.blend"), relative_remap=False)
    print("written", OUT)


def report(parts):
    total = 0
    for (pivot, layer), obj in parts.items():
        total += sum(len(f.vertices) - 2 for f in obj.data.polygons)
    low = min((obj.matrix_world @ v.co).z for obj in parts.values() for v in obj.data.vertices)
    high = max((obj.matrix_world @ v.co).z for obj in parts.values() for v in obj.data.vertices)
    for (pivot, layer), obj in parts.items():
        if not pivot.startswith("Left"):
            print("  ", pivot, layer, sum(len(f.vertices) - 2 for f in obj.data.polygons))
    print(f"{len(parts)} meshes, {total} triangles, from {low:.3f} to {high:.3f} m")


if __name__ == "__main__":
    main()
