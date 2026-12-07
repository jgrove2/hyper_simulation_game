"""Low-poly folded clothes: the ground models of the linen garments and the cloak (headless Blender).

Each worn garment gets a folded stand-in for when it lies in the world (ItemData.model, shown by ItemPickup
and rendered for its inventory icon). Same conventions as build_consumables.py: flat-shaded, one material per
colour, a touch bigger than real so they read from the game camera, then scaled by SCALE (0.81) for the 1.5 m
void creature. The colours are the worn garments' (build_linen_clothing.py's palette; the cloak's from
ClothCloakData), so a dropped shirt reads as the shirt you took off.

Origin at the centre of the bottom of the pile, lying flat, up along +Z (Godot +Y). The neck or waistband
end points +Y (Godot -Z).

  linen_shirt      cream, three folds, round collar with a drawstring tied in a bow
  linen_tunic      oat, longer, laced V neck, its cord belt tied round the bundle
  linen_trousers   flax, long and narrow, two legs, drawstring waistband
  linen_breeches   oat, shorter, two legs with cord ties at the calf
  linen_shorts     cream, small square, drawstring waistband
  linen_hooded_cape  charcoal, heavy four-fold bundle, the leather hood laid on top over the mantle tiers,
                   brass buckle

blender -b -P tools/blender/build_folded_clothing.py -- <clothing_dir>
  -> <clothing_dir>/<id>_folded.glb for each id above, <clothing_dir>/source/folded_clothing.blend
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mesh_kit import export, mat, new_obj, script_args  # noqa: E402

OUT = script_args()[0]
SRC = os.path.join(OUT, "source")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
SCALE = 0.81


def srgb(h):
    """A '#rrggbb' colour as linear RGB (Blender's base colour space)."""
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


# build_linen_clothing.py's palette, and ClothCloakData's defaults for the cloak.
HEX = {
    "oat": "#a39478", "oat_trim": "#766a54",
    "cream": "#cfc7b3", "cream_trim": "#9b917c",
    "flax": "#6f6556", "flax_trim": "#4b443a",
    "cord": "#4a3a28", "shade": "#2e2920",
    "cloak": "#363940", "cloak_edge": "#24262b", "brass": "#b08a3e",
}
_MATS = {}


def material(key, rough=0.9, metal=0.0):
    if key not in _MATS:
        _MATS[key] = mat(f"folded_{key}", srgb(HEX[key]), rough, metal)
    return _MATS[key]


def linen(base):
    """Material list for a linen garment: 0 cloth, 1 trim (hems, collar), 2 cord, 3 shade (the dark
    inside seen through the neck hole and slit)."""
    return [material(base), material(base + "_trim"), material("cord", 0.85), material("shade")]


MAIN, TRIM, CORD, SHADE = 0, 1, 2, 3


# ------------------------------------------------------------------ shapes
def rounded_rect(cx, cy, hx, hy, c):
    """Eight-point rectangle with chamfered corners (c = chamfer), counter-clockwise."""
    return [(cx + hx, cy - hy + c), (cx + hx, cy + hy - c), (cx + hx - c, cy + hy), (cx - hx + c, cy + hy),
            (cx - hx, cy + hy - c), (cx - hx, cy - hy + c), (cx - hx + c, cy - hy), (cx + hx - c, cy - hy)]


def loft_rings(bm, sections, mats, cap_bottom=MAIN, cap_top=MAIN):
    """sections: (z, ring) bottom to top; mats[i] colours the band from ring i to i+1. None = no cap."""
    rings = [[bm.verts.new((x, y, z)) for x, y in ring] for z, ring in sections]
    n = len(rings[0])
    for k, (a, b) in enumerate(zip(rings, rings[1:])):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i])).material_index = mats[k]
    if cap_bottom is not None:
        bm.faces.new(list(reversed(rings[0]))).material_index = cap_bottom
    if cap_top is not None:
        bm.faces.new(rings[-1]).material_index = cap_top
    return rings


def pillow(bm, cx, cy, hx, hy, z0, h, mat_i=MAIN, edge=None, dome=0.003, top=None):
    """One soft fold of cloth: a slab with rounded edges and a slightly puffed top. edge colours the
    side band (a hem), top the cap. Returns the height of its top centre."""
    b = h * 0.42            # how far the edge rounds in: deep enough that stacked folds read as layers
    c = min(hx, hy) * 0.3
    edge = mat_i if edge is None else edge
    top = mat_i if top is None else top
    loft_rings(bm, [
        (z0, rounded_rect(cx, cy, hx - b, hy - b, c * 0.8)),
        (z0 + b, rounded_rect(cx, cy, hx, hy, c)),
        (z0 + h - b, rounded_rect(cx, cy, hx, hy, c)),
        (z0 + h, rounded_rect(cx, cy, hx - b, hy - b, c * 0.8)),
        (z0 + h + dome, rounded_rect(cx, cy, (hx - b) * 0.6, (hy - b) * 0.6, c * 0.5)),
    ], [mat_i, edge, mat_i, top], cap_bottom=mat_i, cap_top=top)
    return z0 + h + dome


def stack(bm, hx, hy, layers, h, mat_i=MAIN, hem_every=2, shift=0.004):
    """A pile of folds, each a touch offset so the fold lines show; every hem_every-th has a trim hem.
    Returns the height of the top fold's top."""
    z = 0.0
    for i in range(layers):
        dx = shift if i % 2 else -shift
        edge = TRIM if hem_every and i % hem_every == hem_every - 1 else mat_i
        pillow(bm, dx, 0, hx - 0.002 * i, hy - 0.002 * i, z, h, mat_i, edge=edge, dome=0.0015)
        z += h
    return z


def tube(bm, pts, r, mat_i, sides=6, closed=False, flat=1.0):
    """A cord along a polyline. flat < 1 squashes it vertically (a cord lying on cloth)."""
    pts = [Vector(p) for p in pts]
    n = len(pts)
    rings = []
    for i, p in enumerate(pts):
        if closed:
            d = (pts[(i + 1) % n] - pts[i - 1]).normalized()
        else:
            d = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
        side = d.cross(ref).normalized()
        up = side.cross(d).normalized()
        rings.append([bm.verts.new(p + side * math.cos(a) * r + up * math.sin(a) * r * flat)
                      for a in (2 * math.pi * k / sides for k in range(sides))])
    pairs = list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if closed else [])
    for ra, rb in pairs:
        for k in range(sides):
            bm.faces.new((ra[k], ra[(k + 1) % sides], rb[(k + 1) % sides], rb[k])).material_index = mat_i
    if not closed:
        bm.faces.new(list(reversed(rings[0]))).material_index = mat_i
        bm.faces.new(rings[-1]).material_index = mat_i


def nub(bm, c, r, mat_i, squash=0.6):
    """A small knot: a squashed hexagonal bead."""
    cx, cy, cz = c
    loft_rings(bm, [
        (cz - r * squash, [(cx + x, cy + y) for x, y in hexagon(r * 0.55)]),
        (cz, [(cx + x, cy + y) for x, y in hexagon(r)]),
        (cz + r * squash, [(cx + x, cy + y) for x, y in hexagon(r * 0.55)]),
    ], [mat_i, mat_i], cap_bottom=mat_i, cap_top=mat_i)


def hexagon(r):
    return [(r * math.cos(math.pi * k / 3 + math.pi / 6), r * math.sin(math.pi * k / 3 + math.pi / 6))
            for k in range(6)]


def bow(bm, c, z, r, loop, tail, mat_i, turn=0.0):
    """A drawstring bow lying flat at height z: knot, two loops and two tails, pointing -Y (towards the
    garment's middle) and rotated by turn radians."""
    rot = Matrix.Rotation(turn, 3, "Z")
    o = Vector((c[0], c[1], z))

    def at(x, y, dz=0.0):
        return o + rot @ Vector((x, y, dz))

    for s in (-1, 1):
        # loop: out sideways and back to the knot
        tube(bm, [at(0, 0, r * 0.3), at(s * loop * 0.45, loop * 0.28, r * 0.2), at(s * loop, loop * 0.12),
                  at(s * loop * 0.95, -loop * 0.18), at(s * loop * 0.45, -loop * 0.2), at(0, 0, r * 0.3)],
             r, mat_i, flat=0.7)
        # tail: down towards the middle with a knotted end
        end = at(s * tail * 0.35, -tail)
        tube(bm, [at(0, 0, r * 0.3), at(s * tail * 0.18, -tail * 0.5), end], r, mat_i, flat=0.7)
        nub(bm, end, r * 1.5, mat_i)
    nub(bm, at(0, 0, r * 0.4), r * 2.0, mat_i)


def neck_hole(bm, cy, z, rx, ry, cord_r, mat_collar, mat_hole):
    """A round neckline on top of a folded top: a dark hole and a raised hem round it."""
    n = 12
    ring = [(rx * math.cos(2 * math.pi * k / n), cy + ry * math.sin(2 * math.pi * k / n)) for k in range(n)]
    hole = [(x * 0.82, cy + (y - cy) * 0.78) for x, y in ring]
    loft_rings(bm, [(z - 0.002, hole), (z + 0.0022, hole)], [mat_hole], cap_bottom=None, cap_top=mat_hole)
    tube(bm, [(x, y, z + cord_r * 0.5) for x, y in ring], cord_r, mat_collar, closed=True, flat=0.6)


def finish(bm, name, mats):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = new_obj(name, bm, mats)
    o.data.transform(Matrix.Scale(SCALE, 4))
    print(name, "tris:", sum(len(p.vertices) - 2 for p in o.data.polygons),
          "dims:", tuple(round(v, 3) for v in o.dimensions))
    return o


# ------------------------------------------------------------------ garments
def shirt():
    """Cream, folded with the sleeves tucked behind: three folds, the round collar on top near the
    +Y edge, the drawstring tied in a bow at the front of the neck."""
    bm = bmesh.new()
    hx, hy, h = 0.15, 0.125, 0.017
    z = stack(bm, hx, hy, 3, h)
    neck_y = hy - 0.055
    neck_hole(bm, neck_y, z, 0.055, 0.035, 0.0055, TRIM, SHADE)
    bow(bm, (0, neck_y - 0.035), z + 0.004, 0.0028, 0.022, 0.045, CORD)
    return finish(bm, "LinenShirtFolded", linen("cream"))


def tunic():
    """Oat, folded longer than the shirt, with a laced V slit under the neck and the cord belt tied
    round the middle of the bundle."""
    bm = bmesh.new()
    hx, hy, h = 0.15, 0.15, 0.018
    z = stack(bm, hx, hy, 3, h)
    neck_y = hy - 0.055
    # V slit: a dark wedge from the neck down the chest
    slit_top, slit_bot = neck_y - 0.03, neck_y - 0.105
    wedge = [(0.012, slit_top + 0.01), (0.0, slit_bot), (-0.012, slit_top + 0.01)]
    loft_rings(bm, [(z - 0.001, wedge), (z + 0.0021, wedge)], [SHADE], cap_bottom=None, cap_top=SHADE)
    neck_hole(bm, neck_y, z, 0.055, 0.035, 0.0055, TRIM, SHADE)
    # laces criss-crossing the slit
    r = 0.0022
    # one cord zig-zagging down the slit, crossing it at each eyelet pair
    pts = [((0.02 if i % 2 == 0 else -0.02) * (1 - i / 9), slit_top - 0.005 - 0.013 * i, z + 0.0022 + r)
           for i in range(6)]
    tube(bm, pts, r, CORD, flat=0.7)
    # the belt: tied round the bundle across its middle, knot on top, tails trailing off the side
    br = 0.0045
    by = -0.04
    left, right, bottom, top = -hx - br * 0.3, hx + br * 0.3, -br * 0.2, z + br * 0.6
    loop = [(0.0, by, top), (right - 0.012, by, top - 0.002), (right, by, top - 0.012), (right, by, bottom + 0.01),
            (right - 0.012, by, bottom), (left + 0.012, by, bottom), (left, by, bottom + 0.01),
            (left, by, top - 0.012), (left + 0.012, by, top - 0.002)]
    tube(bm, loop, br, CORD, closed=True, flat=0.8)
    nub(bm, (0.0, by, top + br * 0.4), br * 2.0, CORD)
    tube(bm, [(0.0, by, top + br * 0.5), (0.04, by - 0.03, top + br * 0.2), (0.07, by - 0.075, top),
              (0.1, by - 0.095, top - 0.001)], br * 0.85, CORD, flat=0.7)
    tube(bm, [(0.0, by, top + br * 0.5), (-0.03, by - 0.04, top + br * 0.2), (-0.035, by - 0.09, top)],
         br * 0.85, CORD, flat=0.7)
    for end in ((0.1, by - 0.095, top - 0.001), (-0.035, by - 0.09, top)):
        nub(bm, end, br * 1.3, CORD)
    return finish(bm, "LinenTunicFolded", linen("oat"))


def legwear(name, base, hx, hy, layers, leg_share, ties=False):
    """Trousers-like garments folded lengthwise: a stack of folds with the two legs side by side on top
    (a gap between them), a trim waistband at +Y with its drawstring bow, trim hems at the leg ends.
    leg_share = how much of the length the separate legs take. ties = cord ties at the hems (breeches)."""
    bm = bmesh.new()
    h = 0.017
    z = stack(bm, hx, hy, layers, h, hem_every=0)
    # the top fold: seat at +Y, legs at -Y
    leg_len = 2 * hy * leg_share
    gap = 0.006
    leg_hx = hx / 2 - gap / 2
    seat_hy = (2 * hy - leg_len) / 2
    seat_cy = hy - seat_hy
    pillow(bm, 0, seat_cy, hx, seat_hy, z, h, MAIN, dome=0.002)
    leg_cy = -hy + leg_len / 2
    for s in (-1, 1):
        cx = s * (leg_hx + gap / 2)
        # the leg, its hem a trim cuff at the -Y end
        pillow(bm, cx, leg_cy + 0.01, leg_hx * 0.96, leg_len / 2 - 0.01 + 0.012, z, h, MAIN, dome=0.002)
        pillow(bm, cx, -hy + 0.012, leg_hx * 0.98, 0.012, z - 0.001, h + 0.002, TRIM, dome=0.0)
        if ties:
            tz = z + h + 0.002
            for t in (-1, 1):
                end = (cx + t * 0.025, -hy - 0.035, 0.006)
                tube(bm, [(cx + t * 0.006, -hy + 0.012, tz), (cx + t * 0.012, -hy - 0.004, tz - 0.006),
                          (cx + t * 0.02, -hy - 0.02, 0.012), end], 0.0024, CORD, flat=0.8)
                nub(bm, end, 0.0035, CORD)
    top = z + h + 0.002
    # waistband: a raised trim band across the +Y end
    wb = 0.016
    pillow(bm, 0, hy - wb, hx + 0.002, wb, top - 0.006, 0.01, TRIM, dome=0.001)
    bow(bm, (0, hy - wb), top + 0.006, 0.0026, 0.02, 0.04, CORD)
    return finish(bm, name, linen(base))


def cloak():
    """Charcoal cape folded into a heavy bundle; the leather hood lies on top over two mantle tiers,
    the brass buckle at the throat (+Y)."""
    mats = [material("cloak", 0.85), material("cloak_edge", 0.85), material("cloak", 0.6),
            material("brass", 0.35, 0.8)]
    LEATHER, BRASS = 2, 3
    bm = bmesh.new()
    hx, hy, h = 0.19, 0.16, 0.019
    z = stack(bm, hx, hy, 4, h, hem_every=2, shift=0.005)
    # mantle tiers: two shorter layered folds with dark edges, stepping up towards the throat
    z1 = pillow(bm, 0.0, 0.03, hx * 0.86, hy * 0.78, z - 0.002, 0.014, LEATHER, edge=TRIM, dome=0.001)
    z2 = pillow(bm, 0.0, 0.06, hx * 0.7, hy * 0.6, z1 - 0.002, 0.014, LEATHER, edge=TRIM, dome=0.001)
    # hood, folded flat: a soft arch lofted from the throat (+Y) back to its point (-Y)
    hood = []
    n = 9
    for y, rx, rz in ((0.11, 0.078, 0.03), (0.07, 0.1, 0.042), (0.0, 0.106, 0.046), (-0.06, 0.096, 0.04),
                      (-0.105, 0.072, 0.028), (-0.135, 0.036, 0.015)):
        hood.append([Vector((rx * math.cos(math.pi * k / (n - 1)), y, z2 - 0.003 + rz * math.sin(math.pi * k / (n - 1))))
                     for k in range(n)])
    vs = [[bm.verts.new(p) for p in ring] for ring in hood]
    for a, b in zip(vs, vs[1:]):
        for i in range(n - 1):
            bm.faces.new((a[i], b[i], b[i + 1], a[i + 1])).material_index = LEATHER
        bm.faces.new((a[-1], b[-1], b[0], a[0])).material_index = LEATHER  # underside
    tip = bm.verts.new((0.0, -0.15, z2 + 0.002))
    for i in range(n - 1):
        bm.faces.new((vs[-1][i], tip, vs[-1][i + 1])).material_index = LEATHER
    bm.faces.new((vs[-1][-1], tip, vs[-1][0])).material_index = LEATHER
    # hood opening: a dark crescent at the throat end
    front = vs[0]
    inner = [bm.verts.new(v.co * 1.0 + Vector((0, 0.002, 0)) - (v.co - Vector((0, v.co.y, z2 - 0.003))) * 0.25)
             for v in front]
    for i in range(n - 1):
        bm.faces.new((front[i + 1], inner[i + 1], inner[i], front[i])).material_index = TRIM
    bm.faces.new(list(reversed(inner)) + []).material_index = TRIM
    # seam down the middle of the hood
    seam = [Vector((0.0, ring[0].y, ring[n // 2].z + 0.0015)) for ring in hood[:-1]] + [Vector((0.0, -0.148, z2 + 0.003))]
    tube(bm, seam, 0.0022, TRIM, flat=0.5)
    # buckle at the throat: a brass frame and pin on a strap, rivets either side
    bz = z2 + 0.01
    by = hy - 0.012
    pillow(bm, 0.0, by, 0.05, 0.009, z2 - 0.006, 0.014, LEATHER, edge=TRIM, dome=0.0)
    tube(bm, [(-0.014, by - 0.011, bz), (0.014, by - 0.011, bz), (0.014, by + 0.011, bz),
              (-0.014, by + 0.011, bz)], 0.0028, BRASS, sides=4, closed=True)
    tube(bm, [(0.0, by - 0.011, bz + 0.001), (0.0, by + 0.013, bz + 0.002)], 0.0018, BRASS, sides=4)
    for x in (-0.036, 0.036):
        nub(bm, (x, by, z2 + 0.0085), 0.004, BRASS)
    return finish(bm, "LinenHoodedCapeFolded", mats)


GARMENTS = [
    ("linen_shirt", shirt),
    ("linen_tunic", tunic),
    ("linen_trousers", lambda: legwear("LinenTrousersFolded", "flax", 0.11, 0.19, 3, 0.62)),
    ("linen_breeches", lambda: legwear("LinenBreechesFolded", "oat", 0.115, 0.15, 3, 0.55, ties=True)),
    ("linen_shorts", lambda: legwear("LinenShortsFolded", "cream", 0.12, 0.1, 2, 0.4)),
    ("linen_hooded_cape", cloak),
]

objects = []
for item_id, build in GARMENTS:
    o = build()
    export(o, os.path.join(OUT, f"{item_id}_folded.glb"))
    objects.append(o)
# lay them out side by side in the .blend so the source is easy to look over (the glbs are at the origin)
for i, o in enumerate(objects):
    o.location = ((i % 3) * 0.45 - 0.45, (i // 3) * -0.45, 0)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "folded_clothing.blend"))
print("done")
