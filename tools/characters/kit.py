"""Hard-surface modelling helpers for Blender (see build_soldier.py).

Everything is written in the game's axes (metres, +X right, +Y up, -Z forward)
and converted to Blender's (+Z up) only when a mesh is created.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

BEVEL_ANGLE = math.radians(32)

# (pivot, material class, object)
PARTS = []
_pivot = ""


def pivot(name):
    """The parts made from now on belong to this pivot of the rig."""
    global _pivot
    _pivot = name


def move(name, by):
    """Shifts all the parts of a pivot."""
    for owner, _material, obj in PARTS:
        if owner == name:
            obj.data.transform(Matrix.Translation(to_blender(by)))


def to_blender(p):
    return Vector((p[0], -p[2], p[1]))


# --------------------------------------------------------------- raw solids --

def _object(verts, faces):
    mesh = bpy.data.meshes.new("part")
    mesh.from_pydata([to_blender(v) for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("part", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _spow(v, e):
    return math.copysign(abs(v) ** e, v)


def _catmull(a, b, c, d, t):
    return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)


def section(y, w, f, b, cx=0.0, cz=0.0, n=2.8):
    """Cross-section of a hull: half-width, depth in front, depth behind,
    centre, and squareness (2: ellipse, 4 and more: rounded box)."""
    return (y, w, f, b, cx, cz, n)


def hull(sections, grow=0.0, seg=32, sub=3):
    """Smooth closed volume lofted through the sections, `grow` thicker."""
    rings = []
    last = len(sections) - 1
    for i in range(last):
        four = [sections[max(i - 1, 0)], sections[i], sections[i + 1], sections[min(i + 2, last)]]
        for k in range(sub):
            rings.append([_catmull(*[s[j] for s in four], k / sub) for j in range(7)])
    rings.append(list(sections[last]))
    rings[0][0] -= grow * math.copysign(1, sections[last][0] - sections[0][0])
    rings[-1][0] += grow * math.copysign(1, sections[last][0] - sections[0][0])
    verts, faces = [], []
    for y, w, f, b, cx, cz, n in rings:
        for i in range(seg):
            a = math.tau * (i + 0.5) / seg
            c, s = math.cos(a), math.sin(a)
            depth = (f if s < 0 else b) + grow
            verts.append((cx + (w + grow) * _spow(c, 2 / n), y, cz + depth * _spow(s, 2 / n)))
    for r in range(len(rings) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((r * seg + i, r * seg + j, (r + 1) * seg + j, (r + 1) * seg + i))
    faces.append(tuple(range(seg)))
    faces.append(tuple((len(rings) - 1) * seg + i for i in reversed(range(seg))))
    return _object(verts, faces)


def prism(outline, axis, lo, hi):
    """Outline extruded along an axis: (x, y) along z, (z, y) along x, (x, z) along y."""
    place = {"z": lambda u, v, t: (u, v, t), "x": lambda u, v, t: (t, v, u), "y": lambda u, v, t: (u, t, v)}[axis]
    n = len(outline)
    verts = [place(u, v, lo) for u, v in outline] + [place(u, v, hi) for u, v in outline]
    faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
    faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return _object(verts, faces)


def box_solid(at, size):
    x, y, z = at
    a, b, c = (s / 2 for s in size)
    return prism([(x - a, y - b), (x + a, y - b), (x + a, y + b), (x - a, y + b)], "z", z - c, z + c)


def flip(outline):
    """Mirror image of an outline."""
    return [(-u, v) for u, v in reversed(outline)]


def both(half):
    """Symmetrical outline from its right half, listed from top to bottom."""
    return list(half) + [(-u, v) for u, v in reversed(half) if abs(u) > 1e-6]


# ---------------------------------------------------------------- finishing --

def _apply(obj, modifier):
    with bpy.context.temp_override(object=obj, active_object=obj, selected_objects=[obj]):
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def boolean(obj, other, how):
    modifier = obj.modifiers.new("cut", "BOOLEAN")
    modifier.operation = how
    modifier.solver = "EXACT"
    modifier.object = other
    _apply(obj, modifier)
    bpy.data.objects.remove(other, do_unlink=True)


def finish(obj, material, bevel=0.0025, segments=1):
    """Cleans the mesh, bevels its hard edges and files it under its pivot."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=4e-4)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=2e-4)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1.5), verts=bm.verts, edges=bm.edges)
    bm.to_mesh(obj.data)
    bm.free()
    if len(obj.data.polygons) == 0:
        raise RuntimeError("empty part in " + _pivot + " / " + material)
    if bevel > 0.0:
        modifier = obj.modifiers.new("bevel", "BEVEL")
        modifier.width = bevel
        modifier.segments = segments
        modifier.limit_method = "ANGLE"
        modifier.angle_limit = BEVEL_ANGLE
        modifier.use_clamp_overlap = True
        modifier.miter_outer = "MITER_ARC"
        _apply(obj, modifier)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=3e-4)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bmesh.ops.join_triangles(bm, faces=[f for f in bm.faces if len(f.verts) == 3],
        angle_face_threshold=math.radians(12), angle_shape_threshold=math.radians(50))
    for face in bm.faces:
        face.smooth = True
    for edge in bm.edges:
        edge.smooth = len(edge.link_faces) == 2 and edge.calc_face_angle(0.0) < math.radians(48)
    bm.to_mesh(obj.data)
    bm.free()
    modifier = obj.modifiers.new("normals", "WEIGHTED_NORMAL")
    modifier.keep_sharp = True
    modifier.weight = 60
    _apply(obj, modifier)
    PARTS.append((_pivot, material, obj))
    return obj


# -------------------------------------------------------------------- parts --

def body(sections, material, grow=0.0, cuts=(), bevel=0.003, seg=24, sub=2):
    obj = hull(sections, grow, seg, sub)
    for cut in cuts:
        boolean(obj, cut, "DIFFERENCE")
    return finish(obj, material, bevel)


def plate(sections, material, grow, thick, outline, axis, lo, hi, cuts=(), bevel=0.0028, seg=32, sub=2):
    """Armour plate: the piece of the hull's skin that lies inside an outline."""
    obj = hull(sections, grow, seg, sub)
    boolean(obj, prism(outline, axis, lo, hi), "INTERSECT")
    boolean(obj, hull(sections, grow - thick, seg, sub), "DIFFERENCE")
    for cut in cuts:
        boolean(obj, cut, "DIFFERENCE")
    return finish(obj, material, bevel)


def slab(outline, axis, lo, hi, material, bevel=0.003, cuts=(), segments=1):
    obj = prism(outline, axis, lo, hi)
    for cut in cuts:
        boolean(obj, cut, "DIFFERENCE")
    return finish(obj, material, bevel, segments)


def box(at, size, material, bevel=0.003, cuts=()):
    obj = box_solid(at, size)
    for cut in cuts:
        boolean(obj, cut, "DIFFERENCE")
    return finish(obj, material, bevel)


def _frame(direction):
    y = Vector(direction).normalized()
    helper = Vector((0, 0, 1)) if abs(y.z) < 0.9 else Vector((1, 0, 0))
    x = helper.cross(y).normalized()
    return Matrix((x, y, x.cross(y))).transposed()


def lathe_solid(at, axis, profile, seg=24):
    """Profile of (radius, distance along the axis) turned around the axis."""
    turn = _frame(axis)
    verts, faces = [], []
    for radius, along in profile:
        for i in range(seg):
            a = math.tau * (i + 0.5) / seg
            verts.append(Vector(at) + turn @ Vector((radius * math.cos(a), along, radius * math.sin(a))))
    rings = len(profile)
    for r in range(rings - 1):
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((r * seg + i, r * seg + j, (r + 1) * seg + j, (r + 1) * seg + i))
    faces.append(tuple(range(seg)))
    faces.append(tuple((rings - 1) * seg + i for i in reversed(range(seg))))
    return _object(verts, faces)


def lathe(at, axis, profile, material, seg=24, bevel=0.0015):
    return finish(lathe_solid(at, axis, profile, seg), material, bevel, 1)


def rod(start, end, radius, material, seg=12, radius_end=None, bevel=0.0012):
    length = (Vector(end) - Vector(start)).length
    return lathe(start, Vector(end) - Vector(start),
        [(radius, 0), (radius if radius_end is None else radius_end, length)], material, seg, bevel)


def ball(at, radius, material, seg=20, rings=10):
    profile = [(radius * math.sin(math.pi * k / rings), -radius * math.cos(math.pi * k / rings)) for k in range(1, rings)]
    return lathe(at, (1, 0, 0), profile, material, seg, 0.0)


def piston(start, end, radius, share=0.55):
    """Hydraulic strut: a dark sleeve, a polished rod, an eye at each end."""
    a, b = Vector(start), Vector(end)
    middle = a.lerp(b, share)
    rod(a, middle, radius, "graphite", 12)
    rod(a.lerp(b, share - 0.06), a.lerp(b, share + 0.02), radius * 1.25, "steel", 12)
    rod(middle, b, radius * 0.55, "steel", 10)
    for end_point in (a, b):
        rod(end_point - Vector((radius * 1.3, 0, 0)), end_point + Vector((radius * 1.3, 0, 0)), radius * 1.15, "graphite", 10, None, 0)


def beam(start, end, wide, deep, material, bevel=0.003, taper=1.0):
    """Bar of rectangular section; `wide` along z, `deep` across."""
    a, b = Vector(start), Vector(end)
    along = (b - a).normalized()
    z = Vector((0, 0, 1))
    side = along.cross(z).normalized()
    z = side.cross(along)
    verts = []
    for point, k in ((a, 1.0), (b, taper)):
        for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            verts.append(point + side * (u * deep * k / 2) + z * (v * wide * k / 2))
    faces = [(0, 1, 2, 3), (7, 6, 5, 4)] + [(i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i) for i in range(4)]
    return finish(_object(verts, faces), material, bevel)


def hose(points, radius, material="rubber", seg=8, steps=4):
    """Cable through the points."""
    pts = [Vector(p) for p in points]
    path = []
    for i in range(len(pts) - 1):
        four = [pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]]
        path += [Vector([_catmull(*[p[j] for p in four], k / steps) for j in range(3)]) for k in range(steps)]
    path.append(pts[-1])
    verts, faces = [], []
    normal = None
    for i, p in enumerate(path):
        along = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        if normal is None:
            normal = along.orthogonal().normalized()
        normal = (normal - along * normal.dot(along)).normalized()
        other = along.cross(normal)
        for k in range(seg):
            a = math.tau * k / seg
            verts.append(p + normal * (radius * math.cos(a)) + other * (radius * math.sin(a)))
    for r in range(len(path) - 1):
        for k in range(seg):
            j = (k + 1) % seg
            faces.append((r * seg + k, r * seg + j, (r + 1) * seg + j, (r + 1) * seg + k))
    faces.append(tuple(range(seg)))
    faces.append(tuple((len(path) - 1) * seg + k for k in reversed(range(seg))))
    return finish(_object(verts, faces), material, 0.0)


def bolt(at, axis, radius=0.006, material="steel"):
    """Hexagonal socket screw, half sunk."""
    lathe(at, axis, [(radius, -0.004), (radius, 0.0015), (radius * 0.55, 0.0016), (radius * 0.5, -0.001)], material, 12, 0.0)
