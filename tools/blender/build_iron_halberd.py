"""Low-poly generic iron halberd (scripted, headless Blender).

Same conventions as build_iron_weapons.py: origin at the grip (where the right hand closes, about a third
of the way up from the butt), the head along +Z (glTF/Godot +Y), the flat of the axe blade facing +-Y
(Godot +-Z). The axe's cutting edge points +X and the back hook -X. It has no scabbard: like the spear it
hangs bare on the back. Laid out against the 1.85 m mock-up, then scaled by SCALE (0.81) to fit the 1.5 m
in-game void creature. Flat-shaded, one material per colour, sharing the iron weapons' palette.

blender -b -P tools/blender/build_iron_halberd.py -- <halberd_dir>
  -> <halberd_dir>/iron_halberd.glb, source/iron_halberd.blend
"""
import sys, os, math
import bpy, bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mesh_kit import script_args, mat, new_obj, loft, ngon, diamond, box, export  # noqa: E402

OUT = script_args()[0]

# Layout (mock-up metres, before SCALE). The origin is the right hand.
BUTT = -0.74
SHAFT_R = 0.0165
SOCKET_BOTTOM = 0.95        # iron socket sleeve from here up to SOCKET_TOP
SOCKET_TOP = 1.21
LANGET_BOTTOM = 0.74        # iron strips nailed down the shaft below the socket
AXE_ROOT = (1.035, 1.165)     # where the axe blade leaves the socket
HOOK_ROOT = (1.075, 1.135)  # where the back hook leaves it
SPIKE_BASE = 1.235
TIP = 1.52
SCALE = 0.81


def materials():
    """The iron weapons' palette (build_iron_weapons.py), so the halberd matches the spear and longsword."""
    return {
        "iron": mat("iron", (0.36, 0.37, 0.39), 0.38),
        "dark_iron": mat("dark_iron", (0.13, 0.12, 0.15), 0.55),
        "grip": mat("grip_leather", (0.46, 0.14, 0.025), 0.75),
        "wrap": mat("grip_wrap", (0.1, 0.04, 0.008), 0.8),
        "ash": mat("ash_wood", (0.42, 0.27, 0.12), 0.85),
    }


def finish(o):
    o.data.transform(Matrix.Scale(SCALE, 4))
    print(o.name, "tris:", sum(len(p.vertices) - 2 for p in o.data.polygons),
          "dims:", tuple(round(v, 3) for v in o.dimensions))


def loft3d(bm, rings, mat_index, tip=None, cap_first=True, cap_last=True):
    """Like mesh_kit.loft, but each ring is a list of 3-D points (so sections need not be flat in z)."""
    vs = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(vs[0])
    faces = []
    for a, b in zip(vs, vs[1:]):
        for i in range(n):
            j = (i + 1) % n
            faces.append(bm.faces.new((a[i], a[j], b[j], b[i])))
    if cap_first:
        faces.append(bm.faces.new(list(reversed(vs[0]))))
    if tip is not None:
        t = bm.verts.new(tip)
        for i in range(n):
            faces.append(bm.faces.new((vs[-1][i], vs[-1][(i + 1) % n], t)))
    elif cap_last:
        faces.append(bm.faces.new(vs[-1]))
    for f in faces:
        f.material_index = mat_index


def axe_blade(bm, mat_index, n=9):
    """The axe on +X: a broad crescent edge on a narrower neck, its lower horn swept down into a beard.
    Each ring is a pentagonal slice from the socket out to the edge: thick at the root and cheek, sharp
    at the edge."""
    z0, z1 = AXE_ROOT
    rings = []
    for k in range(n):
        t = k / (n - 1)
        # cutting edge: a convex arc from the bearded lower horn (low, swept back) to the upper horn
        a = math.radians(-62 + 112 * t)
        ex = 0.035 + 0.165 * math.cos(a)
        ez = 1.115 + 0.165 * math.sin(a)
        rz = z0 + (z1 - z0) * t
        # cheek: two-thirds of the way out, its curve pulled in toward the neck
        cx = 0.018 + (ex - 0.018) * 0.62
        cz = rz + (ez - rz) * 0.55
        rings.append([
            (0.015, 0.0105, rz), (cx, 0.0085, cz), (ex, 0.0, ez), (cx, -0.0085, cz), (0.015, -0.0105, rz),
        ])
    loft3d(bm, rings, mat_index)


def back_hook(bm, mat_index):
    """The back hook on -X: a tapering diamond-section fluke that curls down to a point."""
    z0, z1 = HOOK_ROOT
    zc = (z0 + z1) / 2
    path = [Vector((-0.015, 0, zc)), Vector((-0.06, 0, zc - 0.005)), Vector((-0.1, 0, zc - 0.025)),
            Vector((-0.125, 0, zc - 0.06))]
    hws = [(z1 - z0) / 2, 0.022, 0.014, 0.007]   # half height in the plane of the axe
    hts = [0.01, 0.0085, 0.006, 0.004]           # half thickness across it
    y = Vector((0, 1, 0))
    rings = []
    for i, p in enumerate(path):
        d = (path[min(i + 1, 3)] - path[max(i - 1, 0)]).normalized()
        up = y.cross(d).normalized()
        rings.append([tuple(p + up * hws[i]), tuple(p + y * hts[i]), tuple(p - up * hws[i]), tuple(p - y * hts[i])])
    tip = path[-1] + (path[-1] - path[-2]).normalized() * 0.04
    loft3d(bm, rings, mat_index, tip=tuple(tip))


def build_halberd():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    M = materials()
    bm = bmesh.new()
    # shaft (ash 0): octagonal, a touch thicker toward the butt
    loft(bm, [
        (BUTT + 0.05, ngon(SHAFT_R * 1.1, SHAFT_R * 1.1, 8)),
        (0.0, ngon(SHAFT_R, SHAFT_R, 8)),
        (SOCKET_BOTTOM + 0.02, ngon(SHAFT_R * 0.95, SHAFT_R * 0.95, 8)),
    ], 0)
    # two leather grips (2) for two hands, each edged with dark wrap rings (4)
    for lo, hi in ((-0.1, 0.1), (0.34, 0.5)):
        loft(bm, [(lo, ngon(0.0185, 0.0185, 8)), (hi, ngon(0.0185, 0.0185, 8))], 2)
        for zc in (lo, hi):
            loft(bm, [(zc - 0.008, ngon(0.0205, 0.0205, 8)), (zc + 0.008, ngon(0.0205, 0.0205, 8))], 4)
    # butt cap (dark iron 1): a short ferrule ending in a blunt point
    loft(bm, [(BUTT + 0.07, ngon(0.0195, 0.0195, 8)), (BUTT + 0.02, ngon(0.018, 0.018, 8))], 1,
         tip=(0, 0, BUTT))
    # langets (dark iron 1): iron strips down both flats of the shaft, guarding it below the head
    for s in (-1, 1):
        lo_y, hi_y = sorted((s * (SHAFT_R - 0.002), s * (SHAFT_R + 0.004)))
        box(bm, (-0.0075, lo_y, LANGET_BOTTOM), (0.0075, hi_y, SOCKET_BOTTOM + 0.01), 1)
    # socket (dark iron 1): a sleeve over the shaft's top, banded at the foot, collared under the spike
    loft(bm, [
        (SOCKET_BOTTOM, ngon(0.0225, 0.0225, 8)),
        (SOCKET_BOTTOM + 0.02, ngon(0.0225, 0.0225, 8)),
        (SOCKET_BOTTOM + 0.021, ngon(0.019, 0.019, 8)),
        (SOCKET_TOP - 0.02, ngon(0.0185, 0.0185, 8)),
        (SOCKET_TOP - 0.019, ngon(0.023, 0.023, 8)),
        (SOCKET_TOP, ngon(0.023, 0.023, 8)),
    ], 1)
    # axe blade and back hook (iron 3)
    axe_blade(bm, 3)
    back_hook(bm, 3)
    # top spike (iron 3): a long, narrow diamond-section thrusting point
    loft(bm, [
        (SOCKET_TOP - 0.005, diamond(0.016, 0.013)),
        (SPIKE_BASE + 0.05, diamond(0.024, 0.012)),
        (TIP - 0.08, diamond(0.013, 0.008)),
    ], 3, tip=(0, 0, TIP))
    bm.normal_update()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    halberd = new_obj("IronHalberd", bm, [M["ash"], M["dark_iron"], M["grip"], M["iron"], M["wrap"]])

    finish(halberd)
    os.makedirs(os.path.join(OUT, "source"), exist_ok=True)
    export(halberd, os.path.join(OUT, "iron_halberd.glb"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "source", "iron_halberd.blend"))


build_halberd()
print("done")
