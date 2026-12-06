"""Build linen street clothes fitted and skinned to a void rig (bpy 4.2).

    python build_linen_clothing.py -- <void_x_rigged.blend> <out_dir> [garment ...]
    python export_clothing_glb.py -- <out_dir>/linen_<sex>.blend <out_dir>/<sex>
    python render_outfits.py -- <out_dir>/linen_<sex>.blend <prefix> linen_tunic+linen_trousers,...

Writes <out_dir>/linen_<sex>.blend (body + rig + every garment, real size);
export_clothing_glb writes one game-scale glb per garment (garment + Armature)
for assets/characters/void_creature/clothing/<sex>/. Garments: tunic, shirt,
vest (sleeveless shirt), trousers, breeches, shorts (cut from the body so they
inherit its weights, see clothing_kit.py) and cape_up / cape_down (hood + mantle
+ back cape, draped on the arms-down pose and un-posed, see linen_cape.py).
Run it on assets/characters/void_creature/source/void_{male,female}_rigged.blend.
The hood leaves about 5 cm round the scalp for hair.
"""
import math
import os
import sys

import bpy
import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import clothing_kit as K  # noqa: E402
import linen_cape  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
SRC, OUT = argv[0], argv[1]
ONLY = set(argv[2:])

B = K.Body(SRC)
SEX = "female" if B.female else "male"
S = B.height / 1.80          # body scale vs the male
sm, lp = K.smoothstep, K.lerp

# Palette: undyed, bleached and dyed linens + darker trims and cords.
COL = {
    "oat": K.srgb("#a39478"), "oat_trim": K.srgb("#766a54"),
    "cream": K.srgb("#cfc7b3"), "cream_trim": K.srgb("#9b917c"),
    "flax": K.srgb("#6f6556"), "flax_trim": K.srgb("#4b443a"),
    "russet": K.srgb("#7e4632"), "russet_trim": K.srgb("#552c1f"),
    "moss": K.srgb("#4f5a3a"), "moss_trim": K.srgb("#353d27"),
    "cord": K.srgb("#4a3a28"),
}


def mats(base, trim):
    return [K.mat(f"linen_{base}", COL[base]), K.mat(f"linen_{base}_trim", COL[trim]), K.mat("linen_cord", COL["cord"])]


MAIN, TRIM, CORD = 0, 1, 2


def g(name):
    return K.group_index(B, name)


def find_loop(loops, key):
    return max(loops, key=lambda r: key(K.loop_center(r)))


# ======================================================================= tops
def top_shell(neck_drop, neck_tilt, hem_z, sleeve_x):
    bm = B.bmesh_copy()
    K.cut(bm, (0, 0, B.neck + 0.04 * S), (0, 0, 1))                   # head off
    K.cut(bm, (0, 0, B.neck - neck_drop), (0, -neck_tilt, 1),          # neckline, lower in front
          region=lambda c: abs(c.x) < B.shoulder_x * 0.85 and c.z > B.chest)
    K.cut(bm, (0, 0, hem_z), (0, 0, -1))                              # hem
    K.cut(bm, (sleeve_x, 0, 0), (1, 0, 0))                            # sleeves
    K.cut(bm, (-sleeve_x, 0, 0), (-1, 0, 0))
    K.keep_largest(bm)
    return bm


def skirt(bm, ring, length, flare, steps, ease):
    """Extrude the hem ring down into a skirt that clears the thighs."""
    rings = [ring]
    c0 = K.loop_center(ring)
    dl = bm.verts.layers.deform.active
    hips, ll, rl = g("Hips"), g("LeftUpLeg"), g("RightUpLeg")
    for k in range(1, steps + 1):
        t = k / steps
        prev = rings[-1]
        idx = {v: i for i, v in enumerate(prev)}
        base = ring

        def place(v, t=t, idx=idx):
            o = base[idx[v]].co
            d = Vector((o.x - c0.x, o.y - c0.y, 0))
            p = Vector((c0.x + d.x * (1 + flare * t), c0.y + d.y * (1 + flare * t * 0.8), o.z - length * t))
            return p
        new, faces = K.extrude_ring(bm, prev, place)
        for v in new:
            # follow the hips, with a growing share of the leg on that side
            share = 0.45 * t
            side = sm(-0.10 * S, 0.10 * S, v.co.x)
            v[dl].clear()
            v[dl][hips] = 1 - share
            v[dl][ll] = share * side
            v[dl][rl] = share * (1 - side)
        rings.append(new)
    # keep the skirt off the thighs
    for _ in range(4):
        for r in rings[1:]:
            for v in r:
                d, n, loc = B.signed_dist(v.co)
                want = ease
                if d < want:
                    v.co = loc + n * want
        # relax each ring along itself and between rings
        for i in range(1, len(rings)):
            r = rings[i]
            cos = [v.co.copy() for v in r]
            for j, v in enumerate(r):
                a, b = cos[j - 1], cos[(j + 1) % len(r)]
                v.co = cos[j].lerp((a + b) / 2, 0.5)
    return rings


def laces(bm, x0, z_top, z_bot, y_of, crosses, weights_of):
    """Criss-cross cord over a front slit."""
    pts = []
    n = crosses * 2
    for i in range(n + 1):
        z = lp(z_top, z_bot, i / n)
        x = x0 * (1 if i % 2 == 0 else -1) * lp(1.0, 0.4, i / n)
        p = Vector((x, 0, z)); p.y = y_of(p) - 0.004
        pts.append(p)
    path = []
    for i in range(len(pts) - 1):
        for k in range(4):
            path.append(pts[i].lerp(pts[i + 1], k / 4))
    path.append(pts[-1])
    # hanging tie ends
    end = pts[-1]
    for k in range(1, 6):
        q = end + Vector((0.004 * k, -0.004, -0.018 * k))
        q.y = min(q.y, y_of(q) - 0.006)
        path.append(q)
    K.tube(bm, path, 0.0036 * S, segs=5, mat=CORD, weights=[weights_of(p) for p in path])


def surface_y(ob_bvh):
    """Front surface y of a mesh at (x, z), by a ray from the front."""
    def f(p):
        hit = ob_bvh.ray_cast(Vector((p.x, -1.0, p.z)), Vector((0, 1, 0)))
        return hit[0].y if hit[0] is not None else p.y
    return f


def belt(bm, z, radius, knot_x, tails, weights_of):
    """A cord belt sitting on the garment at height z, knotted at front knot_x."""
    bvh = BVHTree.FromBMesh(bm)
    path = []
    n = 48
    for i in range(n):
        a = 2 * math.pi * i / n
        d = Vector((math.sin(a), -math.cos(a), 0))
        o = Vector((0, 0.0, z)) + d * 0.6
        hit = bvh.ray_cast(o, -d)
        p = hit[0] + d * radius * 1.6 if hit[0] is not None else Vector((0, 0, z))
        path.append(p)
    K.tube(bm, path, radius, segs=6, closed=True, mat=CORD, weights=[weights_of(p) for p in path])
    # knot + two hanging tails
    a = math.asin(max(-1, min(1, knot_x / 0.2)))
    k = min(path, key=lambda p: (p.x - knot_x) ** 2 + (p.y + 1) ** 2 * 0.01)
    k = k + Vector((0, -radius * 1.2, 0))
    knot = []
    for i in range(9):
        t = i / 8 * 2 * math.pi
        knot.append(k + Vector((math.cos(t) * radius * 1.4, -math.sin(t) * radius * 1.0 - radius, math.sin(t) * radius * 1.4)))
    K.tube(bm, knot, radius * 1.05, segs=6, mat=CORD, weights=[weights_of(k)] * len(knot))
    for dx, ln in tails:
        tp = [k + Vector((dx * i / 6, -radius * 1.5 - 0.004 * i / 6, -ln * i / 6)) for i in range(7)]
        K.tube(bm, tp, lambda t: radius * (1 - 0.3 * t), segs=6, mat=CORD,
               weights=[weights_of(k)] * len(tp))


def finish(bm, name, base, trim, decimate=None):
    bm.normal_update()
    bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if f.material_index != CORD])
    ob = K.to_object(bm, name, B, mats(base, trim))
    # make sure the shell faces point away from the body
    me = ob.data
    out = 0
    for p in me.polygons[:400]:
        c = p.center
        d, n, loc = B.signed_dist(c)
        out += 1 if p.normal.dot(c - loc) >= 0 else -1
    if out < 0:
        bm2 = bmesh.new(); bm2.from_mesh(me)
        bmesh.ops.reverse_faces(bm2, faces=bm2.faces[:])
        bm2.to_mesh(me); bm2.free()
    K.normalize_weights(ob)
    ob["garment"] = name
    return ob


def weights_of(p):
    return B.weights_near(p)


# ---------------------------------------------------------------- tunic
def build_tunic():
    """Short-sleeved laced tunic to mid-thigh, belted with a cord."""
    hem_z = B.crotch + 0.07 * S
    sleeve_x = B.shoulder_x + 0.50 * (B.elbow_x - B.shoulder_x)
    bm = top_shell(0.03 * S, 0.45, hem_z, sleeve_x)

    def ease(p):
        e = 0.014 * S + 0.012 * S * sm(B.chest, B.hips, p.z)          # looser at the belly/hips
        ax = abs(p.x)
        e += 0.020 * S * sm(B.shoulder_x, sleeve_x, ax)               # wide short sleeves
        return e
    K.fit(bm, B, ease, iters=30)
    # V-neck slit at the front
    vb = B.neck - 0.19 * S
    K.delete_faces(bm, lambda c: c.y < -0.03 and c.z > vb + 1.7 * abs(c.x) and c.z > vb)
    K.fit(bm, B, ease, iters=6, offset_first=False)
    loops = K.boundary_loops(bm)
    hem = find_loop(loops, lambda c: -c.z)
    sl_l = find_loop(loops, lambda c: c.x)
    sl_r = find_loop(loops, lambda c: -c.x)
    neck = find_loop(loops, lambda c: c.z)
    rings = skirt(bm, hem, (hem_z - (B.crotch - 0.22 * S)), 0.30, 6, 0.03 * S)
    # hem band: last ring of faces is trim, then fold inside
    last = rings[-1]
    band, _ = K.extrude_ring(bm, last, lambda v: v.co + Vector((0, 0, -0.025 * S)) + (v.co - K.loop_center(last)).normalized() * 0.003, TRIM)
    K.fold_hem(bm, band, Vector((0, 0, -1)), 0.02, 0.006, TRIM)
    # rolled sleeve cuffs
    for ring, sx in ((sl_l, 1), (sl_r, -1)):
        c = K.loop_center(ring)
        cuff, _ = K.extrude_ring(bm, ring, lambda v, c=c: c + (v.co - c) * 1.12 + Vector((0.004 * sx, 0, 0)), TRIM)
        cuff2, _ = K.extrude_ring(bm, cuff, lambda v, sx=sx: v.co + Vector((0.03 * S * sx, 0, 0)), TRIM)
        K.fold_hem(bm, cuff2, Vector((sx, 0, 0)), 0.02, 0.006, TRIM)
    # neckline trim
    c = K.loop_center(neck)
    nb, _ = K.extrude_ring(bm, neck, lambda v: v.co + Vector((0, 0, 0.012 * S)) + (v.co - c).normalized() * 0.004, TRIM)
    K.fold_hem(bm, nb, Vector((0, 0, 1)), 0.015, 0.005, TRIM)
    bm.normal_update()
    bvh = BVHTree.FromBMesh(bm)
    laces(bm, 0.022 * S, B.neck - 0.07 * S, vb + 0.015, surface_y(bvh), 3, weights_of)
    belt(bm, B.waist - 0.02 * S, 0.008 * S, -0.06 * S, [(0.01, 0.16 * S), (-0.015, 0.12 * S)], weights_of)
    return finish(bm, "linen_tunic", "oat", "oat_trim")


# ---------------------------------------------------------------- shirt
def build_shirt():
    """Long, loose sleeves gathered at the wrist, wide drawstring neck, hip length."""
    hem_z = B.hips - 0.03 * S
    sleeve_x = B.wrist_x - 0.035 * S
    bm = top_shell(0.05 * S, 0.6, hem_z, sleeve_x)

    def ease(p):
        e = 0.016 * S + 0.012 * S * sm(B.chest, B.waist - 0.04 * S, p.z)     # blouses over the belt line
        ax = abs(p.x)
        e += 0.018 * S * sm(B.shoulder_x + 0.05, B.elbow_x, ax) - 0.010 * S * sm(B.elbow_x + 0.05, sleeve_x, ax)
        return e
    K.fit(bm, B, ease, iters=30)
    loops = K.boundary_loops(bm)
    hem = find_loop(loops, lambda c: -c.z)
    sl_l = find_loop(loops, lambda c: c.x)
    sl_r = find_loop(loops, lambda c: -c.x)
    neck = find_loop(loops, lambda c: c.z)
    # short hem drop, trimmed
    c = K.loop_center(hem)
    h1, _ = K.extrude_ring(bm, hem, lambda v: v.co + Vector((0, 0, -0.035 * S)) + Vector((v.co.x - c.x, v.co.y - c.y, 0)) * 0.04)
    h2, _ = K.extrude_ring(bm, h1, lambda v: v.co + Vector((0, 0, -0.02 * S)), TRIM)
    K.fold_hem(bm, h2, Vector((0, 0, -1)), 0.02, 0.006, TRIM)
    # gathered cuffs: pull in to the wrist, then a band
    for ring, sx in ((sl_l, 1), (sl_r, -1)):
        c = K.loop_center(ring)
        wr = Vector((c.x, -0.019 * S, B.shoulder_z))
        g1, _ = K.extrude_ring(bm, ring, lambda v, c=c, wr=wr, sx=sx: wr + (v.co - c) * 0.72 + Vector((0.012 * S * sx, 0, 0)))
        g2, _ = K.extrude_ring(bm, g1, lambda v, sx=sx: v.co + Vector((0.03 * S * sx, 0, 0)), TRIM)
        K.fold_hem(bm, g2, Vector((sx, 0, 0)), 0.015, 0.005, TRIM)
    # neck band + drawstring bow
    c = K.loop_center(neck)
    nb, _ = K.extrude_ring(bm, neck, lambda v: v.co + Vector((0, 0, 0.014 * S)) + (v.co - c).normalized() * 0.003, TRIM)
    K.fold_hem(bm, nb, Vector((0, 0, 1)), 0.015, 0.005, TRIM)
    bm.normal_update()
    front = min(nb, key=lambda v: v.co.y - abs(v.co.x) * 3)
    k = front.co + Vector((0, -0.008, -0.004))
    w = weights_of(k)
    for dx in (-1, 1):
        loop = [k + Vector((dx * 0.018 * S * math.sin(t * math.pi), -0.006 - 0.004 * math.sin(t * math.pi), 0.012 * S * math.sin(2 * t * math.pi) * 0.5)) for t in [i / 8 for i in range(9)]]
        K.tube(bm, loop, 0.0028 * S, segs=5, mat=CORD, weights=[w] * len(loop))
        tail = [k + Vector((dx * 0.006 * i / 5, -0.007, -0.07 * S * i / 5)) for i in range(6)]
        K.tube(bm, tail, 0.0028 * S, segs=5, mat=CORD, weights=[weights_of(p) for p in tail])
    return finish(bm, "linen_shirt", "cream", "cream_trim")


# ---------------------------------------------------------------- sleeveless
def build_vest():
    """Sleeveless scoop-neck linen shirt to the hips, open laced sides look via trim."""
    hem_z = B.hips - 0.05 * S
    bm = B.bmesh_copy()
    K.cut(bm, (0, 0, B.neck + 0.04 * S), (0, 0, 1))
    K.cut(bm, (0, 0, B.neck - 0.06 * S), (0, -0.5, 1), region=lambda c: abs(c.x) < B.shoulder_x * 0.85 and c.z > B.chest)
    K.cut(bm, (0, 0, hem_z), (0, 0, -1))
    ax = B.shoulder_x - 0.045 * S
    K.cut(bm, (ax, 0, B.shoulder_z), (1, 0, 0.35))
    K.cut(bm, (-ax, 0, B.shoulder_z), (-1, 0, 0.35))
    K.keep_largest(bm)

    def ease(p):
        return 0.014 * S + 0.022 * S * sm(B.chest, B.hips, p.z)
    K.fit(bm, B, ease, iters=30)
    loops = K.boundary_loops(bm)
    hem = find_loop(loops, lambda c: -c.z)
    neck = find_loop(loops, lambda c: c.z - abs(c.x) * 4)
    arms = [r for r in loops if r is not hem and r is not neck]
    c = K.loop_center(hem)
    h1, _ = K.extrude_ring(bm, hem, lambda v: v.co + Vector((0, 0, -0.05 * S)) + Vector((v.co.x - c.x, v.co.y - c.y, 0)) * 0.06)
    h2, _ = K.extrude_ring(bm, h1, lambda v: v.co + Vector((0, 0, -0.022 * S)), TRIM)
    K.fold_hem(bm, h2, Vector((0, 0, -1)), 0.02, 0.006, TRIM)
    for ring in arms + [neck]:
        c = K.loop_center(ring)
        bm.normal_update()
        ax_dir = Vector((c.x, 0, 0.3)).normalized() if ring is not neck else Vector((0, 0, 1))
        r1, _ = K.extrude_ring(bm, ring, lambda v, d=ax_dir, c=c: v.co + d * 0.012 * S + (v.co - c).normalized() * 0.003, TRIM)
        K.fold_hem(bm, r1, ax_dir, 0.015, 0.005, TRIM)
    return finish(bm, "linen_vest", "russet", "russet_trim")


# ======================================================================= bottoms
def bottoms_shell(waist_z, leg_z):
    bm = B.bmesh_copy()
    K.cut(bm, (0, 0, waist_z), (0, 0.15, 1))       # waist, a touch higher at the back
    K.cut(bm, (0, 0, leg_z), (0, 0, -1))
    # drop the hands / arms that hang below the waist line? (T-pose: arms are high) none
    K.keep_largest(bm)
    return bm


def build_trousers(name="linen_trousers", length="full", base="flax", trim="flax_trim"):
    waist_z = B.hips + 0.075 * S
    if length == "full":
        leg_z = B.ankle + 0.06 * S
    elif length == "calf":
        leg_z = lp(B.ankle, B.knee, 0.45)
    else:  # shorts to just above the knee
        leg_z = B.knee + 0.06 * S
    bm = bottoms_shell(waist_z, leg_z)

    def ease(p):
        # tight at the waist, roomy seat and thighs, loose lower legs
        z = p.z
        e = lp(0.010 * S, 0.022 * S, sm(waist_z, B.crotch, z))
        if z < B.knee + 0.1:
            e += 0.018 * S * (1 - sm(B.ankle + 0.1, B.knee + 0.1, z))
        if length == "shorts":
            e += 0.014 * S * (1 - sm(leg_z, B.crotch - 0.05, z))
        return e
    K.fit(bm, B, ease, iters=30)
    loops = K.boundary_loops(bm)
    waist = find_loop(loops, lambda c: c.z)
    legs = [r for r in loops if r is not waist]
    # waistband: straight band up + fold, drawstring tie at the front
    c = K.loop_center(waist)
    wb, _ = K.extrude_ring(bm, waist, lambda v: v.co + Vector((0, 0, 0.03 * S)) + Vector((v.co.x - c.x, v.co.y - c.y, 0)).normalized() * 0.002, TRIM)
    K.fold_hem(bm, wb, Vector((0, 0, 1)), 0.02, 0.006, TRIM)
    for ring in legs:
        c = K.loop_center(ring)
        if length == "full":
            # gathered into a wrapped ankle band
            g1, _ = K.extrude_ring(bm, ring, lambda v, c=c: c + (v.co - c) * 0.82 + Vector((0, 0, -0.015 * S)))
            g2, _ = K.extrude_ring(bm, g1, lambda v: v.co + Vector((0, 0, -0.035 * S)), TRIM)
            K.fold_hem(bm, g2, Vector((0, 0, -1)), 0.015, 0.005, TRIM)
        else:
            # rolled cuff
            g1, _ = K.extrude_ring(bm, ring, lambda v, c=c: c + (v.co - c) * 1.10 + Vector((0, 0, 0.004)), TRIM)
            g2, _ = K.extrude_ring(bm, g1, lambda v: v.co + Vector((0, 0, -0.035 * S)), TRIM)
            K.fold_hem(bm, g2, Vector((0, 0, -1)), 0.02, 0.006, TRIM)
    bm.normal_update()
    # drawstring bow at the front of the waistband
    front = min(wb, key=lambda v: v.co.y + abs(v.co.x) * 3)
    k = front.co + Vector((0, -0.006, -0.012 * S))
    w = weights_of(k)
    for dx in (-1, 1):
        loop = [k + Vector((dx * 0.02 * S * math.sin(t * math.pi), -0.005 - 0.004 * math.sin(t * math.pi), 0.01 * S * math.sin(2 * t * math.pi) * 0.5)) for t in [i / 8 for i in range(9)]]
        K.tube(bm, loop, 0.003 * S, segs=5, mat=CORD, weights=[w] * len(loop))
        tail = [k + Vector((dx * 0.008 * i / 5, -0.006, -0.06 * S * i / 5)) for i in range(6)]
        K.tube(bm, tail, 0.003 * S, segs=5, mat=CORD, weights=[w] * len(tail))
    return finish(bm, name, base, trim)


BUILD = {
    "tunic": build_tunic,
    "shirt": build_shirt,
    "vest": build_vest,
    "trousers": lambda: build_trousers("linen_trousers", "full", "flax", "flax_trim"),
    "breeches": lambda: build_trousers("linen_breeches", "calf", "oat", "oat_trim"),
    "shorts": lambda: build_trousers("linen_shorts", "shorts", "cream", "cream_trim"),
    "cape_up": lambda: linen_cape.build_cape(B, True, CAPE_OVER),
    "cape_down": lambda: linen_cape.build_cape(B, False, CAPE_OVER),
}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    built = []
    CAPE_OVER = []
    for key, fn in BUILD.items():
        if ONLY and key not in ONLY:
            continue
        ob = fn()
        if key in ("tunic", "shirt", "vest"):
            CAPE_OVER.append(ob)
        print(f"{SEX} {ob.name}: {K.tri_count(ob)} tris")
        built.append(ob)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, f"linen_{SEX}.blend"), compress=True)
