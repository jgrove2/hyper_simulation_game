"""Open-front hooded cloak, cloth-simulated: one olive linen circle cut, open
down the front and clasped at the throat, falling to the calves, with a
close-fitting hood.

The cut is a polar grid round the neck (open between the front edges). It
starts hung straight down round the posed body (arms down, elbows a little
forward) and is dropped with Blender's cloth solver, pinned round the neck
and along the top of the front edges. The cloth lies on a smooth "bell"
collider (each slice's convex hull of body, arms and clothes, widened below
so it never narrows going down) so it falls over the arms and hands in one
sweep instead of snagging on them; the head and shoulders collide with the
body itself. Soft vertical folds are added after the sim. The hood comes
from _hood (or a rolled collar when down).

All parts share one weight function of position (spine chain, the arms for
the cloth lying on them, the forearms near the hands, the legs near the
hem), then the mesh is moved back to the T-pose rest by inverting the
skinning (linen_cape.unpose). Tuning knobs are read from the environment
(ARM, ELBOW, FULL, FOLD, RIPPLE, BEND, ...); the defaults are the shipped cut.

Used by build_linen_clothing.py (build_cape(B, hood_up, garments)).
"""
import math
import os

import bpy
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import clothing_kit as K
import linen_cape as LC

# name, colour top -> hem (sRGB), hem length per direction (front, side, back) in m
# below the neck ring, tooth depth, layer lift
LAYERS = (
    ("cloak", ("#737c4c", "#4b5233"), (1.26, 1.26, 1.3), 0.012),
)
SIM_FRAMES = 80
# Half the gap at the throat (the cloak is open down the front).
OPEN = math.radians(13)
PIN_ROWS, PIN_COLS = 7, 6
DRIFT = float(__import__("os").environ.get("DRIFT", "0.2"))
FOLD = float(__import__("os").environ.get("FOLD", "0.25"))
FULLNESS = float(__import__("os").environ.get("FULL", "0.5"))   # 0 = no folds, 1 = as full as the flat circle cut


def _length(lengths, th, key):
    f, s, b = lengths
    c, si = math.cos(th), abs(math.sin(th))
    if key == "red":
        # a diamond: long points front and back, short over the shoulders
        base = (f if c > 0 else b) * abs(c) ** 0.9 + s * (1 - abs(c) ** 0.9)
        return base
    if key == "cloak":
        # a round hem, a little longer at the back
        return s + (f - s) * max(0.0, c) ** 2 + (b - s) * max(0.0, -c) ** 2
    # corners over the arms
    fb = f if c > 0 else b
    return fb + (s - fb) * si ** 3


def _tears(N, depth, seed):
    rng = np.random.default_rng(seed)
    out = np.zeros(N)
    j = int(rng.integers(0, N))
    left = N
    while left > 0:
        w = min(left, int(rng.integers(1, 3)))
        a = depth * rng.uniform(0.3, 1.0)
        sk = rng.uniform(0.25, 0.75)           # lopsided teeth
        for k in range(w):
            u = (k + 0.5) / w
            t = u / sk if u < sk else (1 - u) / (1 - sk)
            out[(j + k) % N] = a * (1 - t) ** 1.3
        j += w
        left -= w
    return out


def _static_copy(ob, name, decimate=None):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    me.transform(ob.matrix_world)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    if decimate:
        m = o.modifiers.new("dec", "DECIMATE")
        m.ratio = decimate
    return o


def _collider(o, outer, inner=0.02):
    o.modifiers.new("Collision", "COLLISION")
    o.collision.thickness_outer = outer
    o.collision.thickness_inner = inner
    o.collision.cloth_friction = float(__import__("os").environ.get("FRIC", "0.5"))
    o.collision.damping = 0.6
    return o


def _simulate(ob, pin_group):
    mod = ob.modifiers.new("Cloth", "CLOTH")
    st = mod.settings
    st.quality = int(os.environ.get("QUAL", "15"))
    st.mass = 0.4
    st.air_damping = float(os.environ.get("AIR", "5"))
    st.tension_stiffness = 15
    st.compression_stiffness = 0.5
    st.shear_stiffness = 0.5
    st.bending_stiffness = float(os.environ.get("BEND", "0.1"))
    st.tension_damping = float(os.environ.get("TDAMP", "5"))
    st.compression_damping = 1
    st.bending_damping = 0.5
    st.vertex_group_mass = pin_group
    st.pin_stiffness = 1.0

    if not os.environ.get("NO_REST"):
        st.rest_shape_key = ob.data.shape_keys.key_blocks["flat"]
    cs = mod.collision_settings
    cs.use_collision = True
    cs.distance_min = 0.005
    cs.collision_quality = 5
    cs.use_self_collision = bool(os.environ.get("SELF"))
    cs.self_distance_min = 0.004
    pc = mod.point_cache
    pc.frame_start = 1
    pc.frame_end = SIM_FRAMES
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, SIM_FRAMES
    for f in range(1, SIM_FRAMES + 1):
        sc.frame_set(f)
        if os.environ.get("SIM_TRACE") and f % 6 == 0:
            m = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
            n = len(m.vertices)
            print("frame", f, "col0 hem", tuple(round(x, 3) for x in m.vertices[n - 128].co), "row 12", tuple(round(x, 3) for x in m.vertices[12 * 128].co))
            ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh_clear()


def _arm_part(B, g, name):
    """The posed faces of garment g that sit on the arms (sleeves), as a static mesh."""
    o = _static_copy(g, name)
    names = {vg.index: vg.name for vg in g.vertex_groups}
    armw = []
    for v in g.data.vertices:
        armw.append(sum(x.weight for x in v.groups if any(k in names.get(x.group, "") for k in ("Arm", "Shoulder"))))
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    drop = [f for f in bm.faces if min(armw[v.index] for v in f.verts) < 0.5]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    if not bm.faces:
        bm.free()
        bpy.data.objects.remove(o)
        return None
    bm.to_mesh(o.data)
    bm.free()
    return o


def _ripple(me, N, ring_c, amp):
    """Soft vertical folds: the cloth swings in and out round the body, more
    toward the hem, as heavy linen does when it hangs from a gathered neck."""
    rows = len(me.vertices) // N
    rng = np.random.default_rng(3)
    ph = rng.uniform(0, 2 * math.pi, 3)
    for k in range(rows):
        t = k / max(1, rows - 1)
        for j in range(N):
            v = me.vertices[k * N + j]
            d = Vector((v.co.x - ring_c.x, v.co.y - ring_c.y, 0))
            if d.length < 1e-6:
                continue
            u = j / (N - 1)
            w = (math.sin(2 * math.pi * 11 * u + ph[0]) * 0.7 + math.sin(2 * math.pi * 17 * u + ph[1]) * 0.3)
            edge = min(1.0, min(j, N - 1 - j) / 4)
            v.co += d.normalized() * amp * w * t ** 1.3 * edge
    me.update()


def _torso_proxy(B, posed, garments, axis_y, z0, z1, S, bell=False):
    """A smooth closed loft round the torso, legs and the clothes on them (the
    arms left out), so the cloth drapes over skirts, belts and laces in one
    sweep instead of snagging on them."""
    dg = bpy.context.evaluated_depsgraph_get()
    arm_bones = {n for n in (g.name for g in B.obj.vertex_groups)
                 if any(k in n for k in ("Arm", "Hand", "Shoulder", "Thumb", "Index", "Middle", "Ring", "Pinky"))}
    pts = []

    def add(ob, mesh):
        names = {g.index: g.name for g in ob.vertex_groups}
        for v, ev in zip(ob.data.vertices, mesh.vertices):
            arm_w = sum(g.weight for g in v.groups if names.get(g.group) in arm_bones)
            if bell or arm_w < 0.3:
                pts.append(ev.co[:])
    m = B.obj.evaluated_get(dg).to_mesh()
    add(B.obj, m)
    B.obj.evaluated_get(dg).to_mesh_clear()
    for g in garments:
        m = g.evaluated_get(dg).to_mesh()
        add(g, m)
        g.evaluated_get(dg).to_mesh_clear()
    pts = np.array(pts)
    K_ = 48
    rings = []
    step = 0.02 * S
    z = z0
    while z <= z1:
        sel = pts[np.abs(pts[:, 2] - z) < step]
        hull = LC._hull2d([(round(float(x), 4), round(float(y), 4)) for x, y in sel[:, :2]]) if len(sel) else []
        if len(hull) >= 3:
            ring = []
            for k in range(K_):
                th = 2 * math.pi * k / K_
                ux, uy = math.sin(th), -math.cos(th)
                best = 0.0
                for a, b in zip(hull, hull[1:] + hull[:1]):
                    ex, ey = b[0] - a[0], b[1] - a[1]
                    den = ux * ey - uy * ex
                    if abs(den) < 1e-12:
                        continue
                    ax, ay = a[0], a[1] - axis_y
                    t = (ax * ey - ay * ex) / den
                    s_ = (ax * uy - ay * ux) / den
                    if 0.0 <= s_ <= 1.0 and t > best:
                        best = t
                ring.append((ux * best, axis_y + uy * best, z))
            rings.append(ring)
        z += step
    if bell:
        # a bell: below its widest point the cloth falls straight, so each
        # direction keeps the largest reach of the slices above it
        reach = [0.0] * K_
        for r in reversed(rings):
            for k in range(K_):
                d = math.hypot(r[k][0], r[k][1] - axis_y)
                reach[k] = max(reach[k], d)
                ux, uy = math.sin(2 * math.pi * k / K_), -math.cos(2 * math.pi * k / K_)
                r[k] = (ux * reach[k], axis_y + uy * reach[k], r[k][2])
    verts = [p for r in rings for p in r]
    faces = []
    for i in range(len(rings) - 1):
        for k in range(K_):
            a, b = i * K_ + k, i * K_ + (k + 1) % K_
            faces.append((a, b, b + K_, a + K_))
    me = bpy.data.meshes.new("col_proxy")
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new("col_proxy", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def _layer_pattern(key, lengths, depth, ring_c, r0, ring_z, N, M, seed, ko, clr):
    """Polar grid, open at the front: row 0 hugs the neck, the last row is the torn hem. The mesh
    starts hung round the body (each column draped down from the neck ring)
    and carries the flat cut as the "flat" shape key, which the cloth solver
    uses for its rest lengths, so the extra width falls into folds."""
    tear = _tears(N, depth, seed)
    flat, hung = [], []
    cols = []
    thetas = [OPEN + (2 * math.pi - 2 * OPEN) * j / (N - 1) for j in range(N)]
    for j in range(N):
        th = thetas[j]
        L = _length(lengths, th, key) - tear[j]
        out = Vector((math.sin(th), -math.cos(th), 0))
        start = Vector((ring_c.x, ring_c.y, ring_z)) + out * r0
        free = LC._drape_free(ko, start, out, ring_z - L - 0.15, clr, 0.01,
                              lambda t: DRIFT * (0.05 + 0.1 * t))
        cols.append((L, LC._resample(free, L, M)))
    for k in range(M + 1):
        t = k / M
        ring = [cols[j][1][k] for j in range(N)]
        circ = sum((ring[j + 1] - ring[j]).length for j in range(N - 1))
        dth = (2 * math.pi - 2 * OPEN) / (N - 1)
        want = sum(dth * (r0 + (cols[j][0] + cols[j + 1][0]) / 2 * t) for j in range(N - 1))
        # rest shape: the hung cloth widened toward the flat cut's width, so it
        # falls into folds but does not want to lie flat
        f = (max(1.0, want / max(circ, 1e-6))) ** (FULLNESS * t ** 0.7) * (1 + FOLD * t ** 0.8)
        for j in range(N):
            p = ring[j]
            hung.append(p[:])
            flat.append((ring_c.x + (p.x - ring_c.x) * f, ring_c.y + (p.y - ring_c.y) * f, p.z))
    faces = []
    for k in range(M):
        for j in range(N - 1):
            a, b = k * N + j, k * N + j + 1
            faces.append((a, a + N, b + N, b))
    me = bpy.data.meshes.new(f"pattern_{key}")
    me.from_pydata(hung, [], faces)
    me.update()
    ob = bpy.data.objects.new(f"pattern_{key}", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.shape_key_add(name="Basis")
    sk = ob.shape_key_add(name="flat")
    for i, c in enumerate(flat):
        sk.data[i].co = c
    sk.value = 0.0
    vg = ob.vertex_groups.new(name="pin")
    vg.add(list(range(N)), 1.0, "REPLACE")
    # the front edges hang from the clasp: hold their upper part in place so
    # they fall straight down the chest instead of sliding off to the sides
    for k in range(1, PIN_ROWS + 1):
        for j in list(range(PIN_COLS)) + list(range(N - PIN_COLS, N)):
            edge = min(j, N - 1 - j)
            w = (1 - k / (PIN_ROWS + 1)) * (1 - edge / PIN_COLS)
            vg.add([k * N + j], w, "REPLACE")
    return ob


def build_cape(B, hood_up=True, garments=(), name=None):
    S = B.height / 1.80
    sm = K.smoothstep
    LC.relaxed_pose(B.arm, True, float(os.environ.get("ARM", "68")), float(os.environ.get("ELBOW", "25")))
    posed = LC.Posed(B)

    # colliders: the posed body and the clothes the poncho has to go over
    # the body, thickened to clear the clothes under the cloak (thin garment
    # shells with laces and belts make the cloth snag and ride up)
    BELL = not os.environ.get("NO_BELL")
    body_col = _static_copy(B.obj, "col_body", 0.35)
    if BELL:
        # only the head, neck and shoulders: the bell below carries the rest
        bmc = bmesh.new(); bmc.from_mesh(body_col.data)
        bmesh.ops.delete(bmc, geom=[v for v in bmc.verts if v.co.z < B.chest], context="VERTS")
        bmc.to_mesh(body_col.data); bmc.free()
    cols = [_collider(body_col, 0.036 * S)]

    co = posed.co
    neck_base = B.neck - 0.03 * S
    ring = co[(np.abs(co[:, 2] - neck_base) < 0.012 * S) & (np.abs(co[:, 0]) < 0.1 * S)]
    axis_y = float(ring[:, 1].mean())
    r_neck = float(np.hypot(ring[:, 0], ring[:, 1] - axis_y).max())
    sh = co[(np.abs(co[:, 0]) > 0.08 * S) & (np.abs(co[:, 0]) < 0.17 * S) & (co[:, 2] > B.chest)]
    z_sh = float(sh[:, 2].max())
    ring_c = Vector((0, axis_y, 0))

    cols.append(_collider(_torso_proxy(B, posed, garments, axis_y, B.knee - 0.3 * S,
                                       B.shoulder_z - (0.02 if BELL else 0.04) * S, S, BELL), float(os.environ.get("POUT", "0.03")) * S, 0.05))
    pp = [posed.co]
    dg = bpy.context.evaluated_depsgraph_get()
    for g in garments:
        m_ = g.evaluated_get(dg).to_mesh()
        pp.append(np.array([v.co[:] for v in m_.vertices]))
        g.evaluated_get(dg).to_mesh_clear()
    hull = LC.Hull(np.concatenate(pp), B.knee - 0.3 * S, B.neck, 0.006 * S,
                   B.shoulder_z - 0.02 * S, 0.08 * S, cy=axis_y, win=0.02 * S)
    base = LC.KeepOut(posed)
    ko = LC._WithHull(base, hull)

    N, M = 128, 24
    layer_meshes = []
    for li, (key, colours, lengths, depth) in enumerate(LAYERS):
        L = tuple(x * S for x in lengths)
        r0 = r_neck + (0.025 + 0.008 * li) * S
        pat = _layer_pattern(key, L, depth * S, ring_c, r0, neck_base + 0.01 * S, N, M,
                             7 + 13 * li, ko, float(os.environ.get("CLR", "0.025")) * S)

        if not os.environ.get("NO_SIM"):
            _simulate(pat, "pin")
        me = bpy.data.meshes.new_from_object(pat.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(pat)
        _ripple(me, N, ring_c, float(os.environ.get("RIPPLE", "0.026")) * S)
        done = bpy.data.objects.new(f"sim_{key}", me)
        bpy.context.scene.collection.objects.link(done)
        _collider(done, 0.006 * S)
        cols.append(done)
        layer_meshes.append((key, colours, me))

    # ---- assemble
    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    col = bm.loops.layers.float_color.new("Col")
    mats = [K.mat(f"poncho_{k}", (1, 1, 1)) for k, _, _, _ in LAYERS]
    for mi, (key, colours, me) in enumerate(layer_meshes):
        top, hem = [Vector(K.srgb(c)) for c in colours]
        n = len(me.vertices)
        rows = n // N
        vmap = [bm.verts.new(v.co) for v in me.vertices]
        row_of = {vmap[i]: i // N for i in range(n)}
        for p in me.polygons:
            f = bm.faces.new([vmap[i] for i in p.vertices])
            f.material_index = mi
            f.smooth = True
            for lp in f.loops:
                t = row_of[lp.vert] / max(1, rows - 1)
                q = lp.vert.co
                nz = 0.5 + 0.5 * math.sin(q.x * 23.0 + q.z * 7.0) * math.cos(q.y * 19.0 - q.z * 5.0)
                c = top.lerp(hem, min(1.0, 0.6 * t ** 1.6 + 0.25 * nz))
                if t > 0.97:
                    c = c * 0.85
                lp[col] = (c.x, c.y, c.z, 1.0)
    for o in [o for o in bpy.data.objects if o.name.startswith(("col_", "sim_"))]:
        bpy.data.objects.remove(o)

    if hood_up:
        hood = _hood(B, posed, axis_y, neck_base, S, layer_meshes)
        off = len(bm.verts)
        hv = [bm.verts.new(p) for p in hood["verts"]]
        red = Vector(K.srgb(LAYERS[-1][1][0]))
        red_dark = Vector(K.srgb(LAYERS[-1][1][1]))
        for fi in hood["faces"]:
            f = bm.faces.new([hv[i] for i in fi])
            f.material_index = len(LAYERS) - 1
            f.smooth = True
            for lp in f.loops:
                z = lp.vert.co.z
                t = sm(B.top + 0.06 * S, neck_base - 0.08 * S, z)
                c = red.lerp(red_dark, 0.15 + 0.35 * t)
                lp[col] = (c.x, c.y, c.z, 1.0)
    else:
        _collar(bm, col, B, posed, axis_y, neck_base, S, layer_meshes)

    _clasp(bm, col, layer_meshes[-1][2], N, M, S)

    weights = _weight_fn(B, axis_y, neck_base, S, hood_up)
    for v in bm.verts:
        v[dl].clear()
        for g, w in weights(v.co).items():
            if w > 1e-4:
                v[dl][g] = w

    bm.normal_update()
    # the grid and the hood are each wound one way: turn each part outward as a whole
    for part in _parts(bm):
        score = 0.0
        for f in part:
            cc = f.calc_center_median()
            radial = Vector((cc.x, cc.y - axis_y, 0))
            if cc.z > neck_base + 0.03 * S:
                radial = cc - Vector((0, axis_y + 0.03 * S, B.top - 0.11 * S))
            score += f.normal.dot(radial.normalized()) * f.calc_area()
        if score < 0:
            for f in part:
                f.normal_flip()
    bm.normal_update()
    _solidify(bm, 0.004 * S, col)
    bm.normal_update()

    nm = name or ("linen_cape_hood_up" if hood_up else "linen_cape_hood_down")
    ob = K.to_object(bm, nm, B, mats)
    _color_materials(ob)
    K.normalize_weights(ob)
    LC.unpose(ob, B.arm)
    LC.relaxed_pose(B.arm, False)
    ob["garment"] = nm
    ob["hood_up"] = hood_up
    return ob


def _fringe(bm, col, layer_meshes, N, S):
    """Twisted-thread fringe hanging from the hem of the outer layer."""
    key, colours, me = layer_meshes[-1]
    hem = [me.vertices[i].co.copy() for i in range(len(me.vertices) - N, len(me.vertices))]
    dark = Vector(K.srgb(colours[1])) * 0.9
    rng = np.random.default_rng(3)
    for j in range(N):
        a, b = hem[j], hem[(j + 1) % N]
        for u in (0.25, 0.75):
            p = a.lerp(b, u)
            side = (b - a).normalized() * 0.004 * S
            L = 0.05 * S * rng.uniform(0.7, 1.1)
            sway = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * 0.006 * S
            ring = [p - side, p + side]
            mid = [q + Vector((0, 0, -L * 0.5)) + sway * 0.5 for q in ring]
            end = p + Vector((0, 0, -L)) + sway
            v0 = [bm.verts.new(q) for q in ring]
            v1 = [bm.verts.new(q) for q in mid]
            v2 = bm.verts.new(end)
            fs = [bm.faces.new((v0[0], v1[0], v1[1], v0[1])), bm.faces.new((v1[0], v2, v1[1]))]
            for f in fs:
                f.material_index = len(LAYERS) - 1
                f.smooth = True
                for lp in f.loops:
                    lp[col] = (dark.x, dark.y, dark.z, 1.0)


def _clasp(bm, col, me, N, M, S):
    """A leather tab across the throat joining the two front edges, with a
    round bronze button on it."""
    # the top two rows of each front edge
    a = (me.vertices[N].co + me.vertices[0].co) / 2
    b = (me.vertices[2 * N - 1].co + me.vertices[N - 1].co) / 2
    c = (a + b) / 2
    fwd = Vector((0, -1, 0))
    leather = Vector(K.srgb("#5a3a22"))
    bronze = Vector(K.srgb("#a5793a"))
    w = (b - a)
    half = w.length / 2 + 0.012 * S
    x = w.normalized()
    z = Vector((0, 0, 1))
    hh = 0.011 * S
    pts = [c - x * half - z * hh, c + x * half - z * hh, c + x * half + z * hh, c - x * half + z * hh]
    vs = [bm.verts.new(p + fwd * 0.006 * S) for p in pts]
    f = bm.faces.new(vs)
    f.material_index = len(LAYERS) - 1
    for lp in f.loops:
        lp[col] = (leather.x, leather.y, leather.z, 1.0)
    # button: a shallow cone
    n = 10
    r = 0.011 * S
    centre = bm.verts.new(c + fwd * 0.014 * S)
    rim = [bm.verts.new(c + fwd * 0.008 * S + (x * math.cos(2 * math.pi * i / n) + z * math.sin(2 * math.pi * i / n)) * r)
           for i in range(n)]
    for i in range(n):
        f = bm.faces.new((centre, rim[i], rim[(i + 1) % n]))
        f.material_index = len(LAYERS) - 1
        f.smooth = True
        for lp in f.loops:
            lp[col] = (bronze.x, bronze.y, bronze.z, 1.0)


def _parts(bm):
    seen, parts = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        stack, part = [f], []
        seen.add(f)
        while stack:
            g = stack.pop()
            part.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h)
                        stack.append(h)
        parts.append(part)
    return parts


def _solidify(bm, thickness, col):
    """K.solidify_simple, keeping the vertex colours on the new faces."""
    before = set(bm.faces)
    K.solidify_simple(bm, thickness)
    bm.verts.ensure_lookup_table()
    # inner faces and rims: colour of the nearest outer face corner
    src = {}
    for f in before:
        for lp in f.loops:
            src[lp.vert] = lp[col][:]
    kd_pts = list(src.keys())
    from mathutils.kdtree import KDTree
    kd = KDTree(len(kd_pts))
    for i, v in enumerate(kd_pts):
        kd.insert(v.co, i)
    kd.balance()
    for f in bm.faces:
        if f in before:
            continue
        for lp in f.loops:
            _, i, _ = kd.find(lp.vert.co)
            c = src[kd_pts[i]]
            lp[col] = (c[0] * 0.8, c[1] * 0.8, c[2] * 0.8, 1.0)


def _color_materials(ob):
    """Every material shows the vertex colours (exported as COLOR_0, which the
    toon shader multiplies in). For Blender renders the cloth also gets a
    woven bump and a soft sheen; glTF leaves those out."""
    for m in ob.data.materials:
        m.use_nodes = True
        nt = m.node_tree
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        attr = nt.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.95
        if "Sheen Weight" in bsdf.inputs:
            bsdf.inputs["Sheen Weight"].default_value = 0.6
            bsdf.inputs["Sheen Roughness"].default_value = 0.5
        weave_u = nt.nodes.new("ShaderNodeTexWave")
        weave_u.inputs["Scale"].default_value = 260
        weave_v = nt.nodes.new("ShaderNodeTexWave")
        weave_v.bands_direction = "Y"
        weave_v.inputs["Scale"].default_value = 260
        slub = nt.nodes.new("ShaderNodeTexNoise")
        slub.inputs["Scale"].default_value = 60
        mix = nt.nodes.new("ShaderNodeMath")
        mix.operation = "ADD"
        nt.links.new(weave_u.outputs["Fac"], mix.inputs[0])
        nt.links.new(weave_v.outputs["Fac"], mix.inputs[1])
        mix2 = nt.nodes.new("ShaderNodeMath")
        mix2.operation = "ADD"
        nt.links.new(mix.outputs[0], mix2.inputs[0])
        nt.links.new(slub.outputs["Fac"], mix2.inputs[1])
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.18
        bump.inputs["Distance"].default_value = 0.002
        nt.links.new(mix2.outputs[0], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    ob.data.color_attributes.active_color = ob.data.color_attributes["Col"]


def _weight_fn(B, axis_y, neck_base, S, hood_up):
    sm = K.smoothstep
    g = lambda n: K.group_index(B, n)
    hd, nk = g("Head"), g("Neck")
    sp2, sp1, sp, hips = g("Spine2"), g("Spine1"), g("Spine"), g("Hips")
    arms = {1: (g("LeftShoulder"), g("LeftArm"), g("LeftForeArm")),
            -1: (g("RightShoulder"), g("RightArm"), g("RightForeArm"))}
    legs = {1: g("LeftUpLeg"), -1: g("RightUpLeg")}
    chain = [(B.chest + 0.08 * S, sp2), (B.waist + 0.04 * S, sp1),
             (B.bone("Spine").head_local.z, sp), (B.hips - 0.02 * S, hips)]
    chin_z = B.top - 0.225 * S
    elbow_z = B.shoulder_z - 0.27 * S

    def fn(p):
        w = {}
        z = p.z
        if z >= chain[0][0]:
            w[sp2] = 1.0
        elif z <= chain[-1][0]:
            w[hips] = 1.0
        else:
            for (z0, g0), (z1, g1) in zip(chain, chain[1:]):
                if z1 <= z <= z0:
                    t = (z0 - z) / (z0 - z1)
                    w[g0], w[g1] = 1 - t, t
                    break
        r = math.hypot(p.x, p.y - axis_y)
        side = sm(0.12, 0.7, abs(p.x) / max(r, 1e-6))
        s = 1 if p.x > 0 else -1
        shoulder, upper, fore = arms[s]
        # the cloth lying on an arm goes with it: more the further out and down
        out = sm(B.shoulder_x * 0.6, B.shoulder_x + 0.12 * S, abs(p.x))
        a = side * out * sm(B.shoulder_z + 0.02 * S, B.shoulder_z - 0.05 * S, z)
        # below the elbow the cloth rides on the forearm and hand
        lo = sm(elbow_z, elbow_z - 0.22 * S, z)
        a_fore = a * (0.08 * sm(B.shoulder_z - 0.12 * S, elbow_z - 0.05 * S, z) + 0.6 * lo)
        a_up = 0.92 * a - 0.6 * a * lo
        a_sh = 0.25 * side * sm(B.chest + 0.05 * S, B.shoulder_z + 0.03 * S, z) * (1 - a)
        leg = 0.5 * sm(B.hips, B.knee + 0.05 * S, z) * (1 - side * 0.6)
        rest = max(0.0, 1 - a_up - a_fore - a_sh - leg)
        w = {k: x * rest for k, x in w.items()}
        w[upper] = w.get(upper, 0) + a_up
        w[fore] = w.get(fore, 0) + a_fore
        w[shoulder] = w.get(shoulder, 0) + a_sh
        if leg > 0:
            k = sm(-0.08 * S, 0.08 * S, p.x)
            w[legs[1]] = w.get(legs[1], 0) + leg * k
            w[legs[-1]] = w.get(legs[-1], 0) + leg * (1 - k)
        # neck and hood
        hz = sm(neck_base + 0.02 * S, chin_z + 0.03 * S, z) if hood_up else 0.0
        nb = sm(neck_base - 0.06 * S, neck_base + 0.02 * S, z)
        w = {k: x * (1 - hz) * (1 - nb) for k, x in w.items()}
        w[nk] = w.get(nk, 0) + (1 - hz) * nb * 0.5
        w[sp2] = w.get(sp2, 0) + (1 - hz) * nb * 0.5
        if hz > 0:
            w[hd] = w.get(hd, 0) + hz
        return w
    return fn


def _hood(B, posed, axis_y, neck_base, S, layer_meshes):
    """A deep, peaked hood with a cowl that falls over the top of the layers."""
    co = B.co
    head = co[co[:, 2] > B.neck + 0.09 * S]
    hx = float(np.abs(head[:, 0]).max())
    hy0, hy1 = float(head[:, 1].min()), float(head[:, 1].max())
    Hc = Vector((0.0, (hy0 + hy1) / 2 + 0.02 * S, B.top - 0.105 * S))
    clr = 0.03 * S
    rx = hx + clr
    rzt = (B.top - Hc.z) + clr
    ryb = (hy1 - Hc.y) + clr + 0.01
    ryf = (Hc.y - hy0) * 0.92
    blobs = [(Hc + Vector((0, 0.005, 0)), Vector((rx - 0.008, ryb - 0.01, rzt - 0.008))),
             (Vector((0, hy1 + 0.005, B.neck - 0.03 * S)), Vector((0.09 * S, 0.07 * S, 0.17 * S)))]
    lay_bvh = [BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices[:] for p in me.polygons])
               for _, _, me in layer_meshes]
    base = LC.KeepOut(posed, blobs)
    base.clr_fn = lambda p: 0.014 * S
    ko = LC._Layers(base, lay_bvh, axis_y, 0.008 * S)
    N = 48
    thetas = [2 * math.pi * j / N for j in range(N)]
    dir_ = lambda t: Vector((math.sin(t), -math.cos(t), 0))
    rows = []
    cap_phi = [84, 72, 60, 48, 36, 24, 12, 0]
    f0 = math.radians(50)
    P0 = Hc + Vector((0, ryb * math.cos(f0), rzt * math.sin(f0)))
    for ph in cap_phi:
        f = math.radians(ph)
        r = []
        for t in thetas:
            ry = ryf if math.cos(t) > 0 else ryb
            p = Hc + Vector((rx * math.cos(f) * math.sin(t), -ry * math.cos(f) * math.cos(t), rzt * math.sin(f)))
            k = math.exp(-((p - P0).length / (0.08 * S)) ** 2)
            p += Vector((0, 0.025 * S, 0.012 * S)) * k
            # soft vertical folds
            p += Vector((math.sin(t), -math.cos(t), 0)) * 0.006 * S * math.sin(7 * t) * math.cos(f)
            r.append(p)
        rows.append(r)
    chin_z = Hc.z - 0.12 * S
    # cowl: from the hood's base down over the shoulders, the front gathered under the chin
    steps = 9
    start = rows[-1]
    cowl_hem = neck_base - 0.05 * S
    cols = []
    for j, th in enumerate(thetas):
        s0 = start[j]
        out = dir_(th)
        front = max(0.0, math.cos(th)) ** 1.5
        L = max(0.05, s0.z - cowl_hem) * 1.15
        ds = L / steps
        pts = [s0.copy()]
        for k in range(steps):
            p0 = pts[-1]
            b = 0.0 if p0.z > neck_base else 0.15
            d = (Vector((0, 0, -1)) + out * b).normalized()
            p = p0 + d * ds
            for _ in range(6):
                p = ko.resolve(p, 0.02 * S)
                p = p0 + (p - p0).normalized() * ds
            pts.append(p)
        if front > 0:
            T = Vector((0, axis_y - 0.01 * S, neck_base)) + out * (0.10 * S)
            for k, p in enumerate(pts):
                t = (s0.z - p.z) / max(1e-6, s0.z - neck_base)
                q = s0.lerp(T, min(1.0, t))
                pts[k] = ko.resolve(p.lerp(q, min(1.0, front * 1.5)), 0.02 * S)
        # cowl folds
        for k, p in enumerate(pts):
            amp = 0.012 * S * (k / steps)
            pts[k] = ko.resolve(p + out * amp * math.sin(5 * th + 0.7), 0.02 * S)
        cols.append(pts[1:])
    for k in range(steps):
        rows.append([cols[j][k] for j in range(N)])
    LC.relax_grid(rows[len(cap_phi) - 1:], ko, 0.02 * S, True, iters=8, lam=0.35)

    def opening(i, j):
        th = 2 * math.pi * (j + 0.5) / N
        c = math.cos(th)
        if i < len(cap_phi) - 1:
            ph = (cap_phi[i] + cap_phi[i + 1]) / 2
            if ph > 68:
                return False
            return c > 0.38 + 0.40 * max(0.0, (ph - 6) / 60)
        p = (rows[i][j] + rows[i + 1][(j + 1) % N]) / 2
        return c > 0.38 and p.z > chin_z

    verts, faces = [], []
    idx = []
    for r in rows:
        idx.append([len(verts) + j for j in range(N)])
        verts.extend(r)
    for i in range(len(rows) - 1):
        for j in range(N):
            if opening(i, j):
                continue
            j2 = (j + 1) % N
            faces.append((idx[i][j], idx[i + 1][j], idx[i + 1][j2], idx[i][j2]))
    cap = len(verts)
    verts.append(sum(rows[0], Vector()) / N + Vector((0, 0.004, 0.004 * S)))
    for j in range(N):
        faces.append((cap, idx[0][j], idx[0][(j + 1) % N]))
    # drop unused, then round off the stepped edge of the face opening
    used = sorted({i for f in faces for i in f})
    remap = {o: n for n, o in enumerate(used)}
    verts = [verts[i].copy() for i in used]
    faces = [tuple(remap[i] for i in f) for f in faces]
    bm = bmesh.new()
    bv = [bm.verts.new(p) for p in verts]
    for f in faces:
        bm.faces.new([bv[i] for i in f])
    bm.verts.index_update()
    loops = K.boundary_loops(bm)
    op = max(loops, key=lambda r: K.loop_center(r).z)
    n_op = len(op)
    for _ in range(30):
        P = [v.co.copy() for v in op]
        for i, v in enumerate(op):
            v.co = ko.resolve(P[i].lerp((P[i - 1] + P[(i + 1) % n_op]) / 2, 0.5), 0.02 * S)
    # and the row just inside it, so the lip is not pinched
    ring2 = {e.other_vert(v) for v in op for e in v.link_edges} - set(op)
    for v in ring2:
        nb = [e.other_vert(v).co for e in v.link_edges]
        v.co = v.co.lerp(sum(nb, Vector()) / len(nb), 0.5)
    out = {"verts": [v.co.copy() for v in bm.verts], "faces": [tuple(v.index for v in f.verts) for f in bm.faces]}
    bm.free()
    return out


def _collar(bm, col, B, posed, axis_y, neck_base, S, layer_meshes):
    """Hood down: a soft rolled cowl round the neck and the hood lying on the back."""
    red = Vector(K.srgb(LAYERS[-1][1][0]))
    N = 48
    rows = []
    for dz, extra in ((0.03, 0.03), (0.005, 0.045), (-0.025, 0.06), (-0.05, 0.075)):
        r = []
        for j in range(N):
            t = 2 * math.pi * j / N
            p = Vector((0, axis_y, B.neck + dz * S)) + Vector((math.sin(t), -math.cos(t), 0)) * (0.055 * S + extra * S)
            p += Vector((math.sin(t), -math.cos(t), 0)) * 0.006 * S * math.sin(6 * t)
            r.append(p)
        rows.append(r)
    vr = [[bm.verts.new(p) for p in r] for r in rows]
    for i in range(len(vr) - 1):
        for j in range(N):
            j2 = (j + 1) % N
            f = bm.faces.new((vr[i][j], vr[i + 1][j], vr[i + 1][j2], vr[i][j2]))
            f.material_index = len(LAYERS) - 1
            f.smooth = True
            for lp in f.loops:
                lp[col] = (red.x * 0.9, red.y * 0.9, red.z * 0.9, 1.0)
    # the hood lying flat on the upper back
    M, P = 16, 9
    hy = float(posed.co[(posed.co[:, 2] > B.chest) & (np.abs(posed.co[:, 0]) < 0.05)][:, 1].max())
    me = layer_meshes[-1][2]
    cloth = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices[:] for p in me.polygons])
    pr = []
    for k in range(P + 1):
        s_ = k / P
        r = []
        for j in range(M):
            u = j / (M - 1) * 2 - 1
            w = 0.12 * S * (math.sin(math.pi * min(1.0, 0.25 + s_ * 0.9)) ** 0.6)
            x = u * w
            z = B.neck - 0.02 * S - 0.26 * S * s_
            hit = cloth.ray_cast(Vector((x, 1.0, z)), Vector((0, -1, 0)))
            yb = hit[0].y if hit[0] is not None else hy + 0.06 * S
            y = yb + 0.008 * S + 0.03 * S * math.sin(math.pi * s_) * (1 - u * u) ** 0.5
            r.append(Vector((x, y, z)))
        pr.append(r)
    pv = [[bm.verts.new(p) for p in r] for r in pr]
    for i in range(P):
        for j in range(M - 1):
            f = bm.faces.new((pv[i][j], pv[i + 1][j], pv[i + 1][j + 1], pv[i][j + 1]))
            f.material_index = len(LAYERS) - 1
            f.smooth = True
            for lp in f.loops:
                c = red * (0.75 + 0.2 * (i / P))
                lp[col] = (c.x, c.y, c.z, 1.0)
