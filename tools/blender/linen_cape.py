"""Hooded linen cape: hood + shoulder mantle (one piece) and a back cape panel.

Built against the body in the relaxed (arms-down) pose, where the cloth is
draped column by column (a tiny position-based drape: step down, push out of
the body, keep the step length), skinned, then moved back to the T-pose rest
by inverting the skinning, so it looks exactly as authored whenever the arms
are down. Two variants: hood up (sized for hair) and hood down (lying on the back).

Used by build_linen.py (build_cape(B, hood_up)).
"""
import math

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

import clothing_kit as K

PFX = K.PFX


def relaxed_pose(arm, on=True):
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"; pb.rotation_quaternion = (1, 0, 0, 0)
    if on:
        def rot(bone, axis, deg):
            pb = arm.pose.bones[PFX + bone]
            m = pb.bone.matrix_local.to_3x3().inverted()
            q = Quaternion(m @ Vector(axis), math.radians(deg))
            pb.rotation_quaternion = q @ pb.rotation_quaternion
        for side, sg in (("Left", 1), ("Right", -1)):
            rot(side + "Arm", (0, 1, 0), 68 * sg)
            rot(side + "ForeArm", (0, 1, 0), 6 * sg)
            rot(side + "UpLeg", (0, 1, 0), 3.5 * sg)
            rot(side + "Leg", (0, 1, 0), -1 * sg)
    bpy.context.view_layer.update()


class Posed:
    """The body's evaluated (posed) surface, with skin weights."""

    def __init__(self, B):
        dg = bpy.context.evaluated_depsgraph_get()
        ev = B.obj.evaluated_get(dg)
        me = ev.to_mesh()
        bm = bmesh.new(); bm.from_mesh(me)
        eye = [i for i, m in enumerate(B.obj.data.materials) if m and "eye" in m.name]
        self.bvh = BVHTree.FromBMesh(bm)
        self.co = np.array([v.co[:] for v in me.vertices])
        ev.to_mesh_clear(); bm.free()
        self.B = B

    def signed_dist(self, p):
        loc, n, i, d = self.bvh.find_nearest(p)
        v = p - loc
        s = 1.0 if v.dot(n) >= 0 else -1.0
        return s * d, (v.normalized() if d > 1e-6 and s > 0 else n), loc

    def weights_near(self, p):
        loc, n, fi, d = self.bvh.find_nearest(p)
        acc = {}; tot = 0.0
        for vi in self.B.polys[fi]:
            w = 1.0 / (max(1e-4, (Vector(self.co[vi]) - loc).length) ** 2)
            tot += w
            for g, x in self.B.vw[vi].items():
                acc[g] = acc.get(g, 0) + x * w
        return {g: x / tot for g, x in acc.items()}


class KeepOut:
    """Body + extra ellipsoids/capsules (hair volume) to drape over."""

    def __init__(self, posed, blobs=()):
        self.p = posed
        self.blobs = blobs   # (centre, radii, clearance_scale)

    clr_fn = None

    def resolve(self, p, clr):
        if self.clr_fn is not None:
            clr = self.clr_fn(p)
        d, n, loc = self.p.signed_dist(p)
        if d < clr:
            p = loc + n * clr
        for c, r in self.blobs:
            q = Vector(((p.x - c.x) / r.x, (p.y - c.y) / r.y, (p.z - c.z) / r.z))
            L = q.length
            if L < 1.0:
                q = q / max(L, 1e-6)
                p = Vector((c.x + q.x * r.x, c.y + q.y * r.y, c.z + q.z * r.z))
        return p


def drape_column(ko, start, out, steps, ds, clr, bias=0.0, iters=6):
    """Hang a strand from start: each step goes down (plus `bias` outward), then is
    pushed out of the body and renormalised to length ds."""
    pts = [start.copy()]
    for k in range(steps):
        b = bias(k / max(1, steps - 1)) if callable(bias) else bias
        d = (Vector((0, 0, -1)) + out * b).normalized()
        p = pts[-1] + d * ds
        for _ in range(iters):
            p = ko.resolve(p, clr)
            p = pts[-1] + (p - pts[-1]).normalized() * ds
        pts.append(p)
    return pts


def grid_faces(bm, rows, closed, mat=0, skip=None):
    faces = []
    n = len(rows[0])
    for i in range(len(rows) - 1):
        a, b = rows[i], rows[i + 1]
        for j in range(n if closed else n - 1):
            j2 = (j + 1) % n
            if skip and skip(i, j):
                continue
            f = bm.faces.new((a[j], b[j], b[j2], a[j2]))
            f.material_index = mat
            faces.append(f)
    return faces


def relax_grid(rows, ko, clr, closed, iters=6, lam=0.4, pin_first=True):
    for _ in range(iters):
        P = [[v.copy() for v in r] for r in rows]
        n = len(rows[0])
        for i in range(len(rows)):
            if pin_first and i == 0:
                continue
            for j in range(n):
                nb = []
                if closed or 0 < j:
                    nb.append(P[i][j - 1])
                if closed or j < n - 1:
                    nb.append(P[i][(j + 1) % n])
                if i > 0:
                    nb.append(P[i - 1][j])
                if i < len(rows) - 1:
                    nb.append(P[i + 1][j])
                avg = sum(nb, Vector()) / len(nb)
                rows[i][j] = ko.resolve(P[i][j].lerp(avg, lam), clr(i, j) if callable(clr) else clr)


def unpose(ob, arm):
    """Move a mesh authored on the posed body back to the rest pose (inverse LBS)."""
    mats = {}
    for pb in arm.pose.bones:
        mats[pb.name] = pb.matrix @ pb.bone.matrix_local.inverted()
    names = {g.index: g.name for g in ob.vertex_groups}
    for v in ob.data.vertices:
        M = Matrix(((0, 0, 0, 0),) * 4)
        tot = 0
        for g in v.groups:
            nm = names[g.group]
            if nm in mats and g.weight > 0:
                M = M + mats[nm] * g.weight
                tot += g.weight
        if tot > 0:
            M = M * (1.0 / tot)
            v.co = M.inverted() @ v.co


def posed_bvh(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    bm = bmesh.new(); bm.from_mesh(me)
    bvh = BVHTree.FromBMesh(bm)
    ev.to_mesh_clear(); bm.free()
    return bvh


class KeepOutAll(KeepOut):
    """Body, blobs and the posed garments it has to go over."""

    def __init__(self, posed, blobs, garments, gclr):
        super().__init__(posed, blobs)
        self.g = garments
        self.gclr = gclr

    def resolve(self, p, clr):
        p = super().resolve(p, clr)
        for bvh in self.g:
            loc, n, i, d = bvh.find_nearest(p)
            if loc is None:
                continue
            if d > 0.08:
                continue
            w = p - loc
            s = w.dot(n)
            if -0.02 < s < self.gclr:
                p = loc + n * self.gclr
        return p


def build_cape(B, hood_up=True, garments=(), base_rgb=None, trim_rgb=None, name=None):
    S = B.height / 1.80
    sm, lp = K.smoothstep, K.lerp
    relaxed_pose(B.arm, True)
    posed = Posed(B)
    gbvh = [posed_bvh(o) for o in garments]

    # ---- head measurements (the head is not posed)
    co = B.co
    head = co[co[:, 2] > B.neck + 0.09 * S]
    hx = float(np.abs(head[:, 0]).max())
    hy0, hy1 = float(head[:, 1].min()), float(head[:, 1].max())
    Hc = Vector((0.0, (hy0 + hy1) / 2 + 0.03 * S, B.top - 0.105 * S))
    clr_hair = 0.05 * S
    rx = hx + clr_hair
    rzt = (B.top - Hc.z) + clr_hair
    ryb = (hy1 - Hc.y) + clr_hair + 0.01
    ryf = (Hc.y - hy0) * 0.8

    # hair the hood must hold: the head inflated by the clearance, long hair down the back
    blobs = [
        (Hc + Vector((0, 0.005, 0)), Vector((rx - 0.008, ryb - 0.01, rzt - 0.008))),
        (Vector((0, hy1 + 0.005, B.neck - 0.03 * S)), Vector((0.09 * S, 0.07 * S, 0.17 * S))),
    ] if hood_up else [
        (Vector((0, hy1 - 0.01, B.neck - 0.01 * S)), Vector((0.07 * S, 0.05 * S, 0.10 * S))),
    ]
    ko = KeepOutAll(posed, blobs, [], 0.02 * S)
    ko.clr_fn = lambda p: 0.022 * S if p.z > neck_base else 0.045 * S

    N = 44
    thetas = [2 * math.pi * j / N for j in range(N)]       # 0 = front (-Y), + towards +X

    def dir_(t):
        return Vector((math.sin(t), -math.cos(t), 0))

    neck_base = B.neck - 0.03 * S
    chin_z = Hc.z - 0.12 * S
    mantle_hem = B.shoulder_z - 0.19 * S
    rows = []
    cap_phi = []
    if hood_up:
        cap_phi = [84, 72, 60, 48, 36, 24, 12]
        for ph in cap_phi:
            f = math.radians(ph)
            r = []
            for t in thetas:
                ry = ryf if math.cos(t) > 0 else ryb
                p = Hc + Vector((rx * math.cos(f) * math.sin(t), -ry * math.cos(f) * math.cos(t), rzt * math.sin(f)))
                back = max(0.0, -math.cos(t)) ** 6
                p += Vector((0, 0.03 * S, 0.012 * S)) * back * math.exp(-((ph - 42) / 20) ** 2)   # a slight point
                r.append(p)
            rows.append(r)
    else:
        # rolled collar around the neck
        for dz, extra in ((0.045, 0.028), (0.02, 0.036)):
            r = []
            for t in thetas:
                p = Vector((0, -0.01 * S, B.neck + dz * S)) + dir_(t) * (0.06 * S + extra * S)
                r.append(ko.resolve(p, 0.02 * S))
            rows.append(r)
    n_top = len(rows)
    steps = 13 if hood_up else 8
    cols = []
    for j, th in enumerate(thetas):
        start = rows[-1][j]
        out = dir_(th)
        front = max(0.0, math.cos(th)) ** 1.5
        L = (start.z - mantle_hem) * (1.25 if hood_up else 1.35) * lp(1.0, 0.9, abs(math.sin(th)) ** 2)
        ds = L / steps
        pts = [start.copy()]
        for k in range(steps):
            p0 = pts[-1]
            if p0.z > neck_base:
                b = 0.0
            else:
                b = 0.22
            d = (Vector((0, 0, -1)) + out * b).normalized()
            p = p0 + d * ds
            for _ in range(6):
                p = ko.resolve(p, 0.02 * S)
                p = p0 + (p - p0).normalized() * ds
            pts.append(p)
        if hood_up and front > 0:
            # the front of the hood runs in under the chin to the throat
            T = Vector((0, -0.005 * S, neck_base)) + out * (0.085 * S)
            for k, p in enumerate(pts):
                if p.z <= neck_base or start.z <= neck_base:
                    continue
                t = (start.z - p.z) / (start.z - neck_base)
                q = start.lerp(T, min(1.0, t))
                pts[k] = ko.resolve(p.lerp(q, min(1.0, front * 1.6)), 0.02 * S)
            # below the throat ease back into the drape
        cols.append(pts[1:])
    for k in range(steps):
        rows.append([cols[j][k] for j in range(N)])
    relax_grid(rows[max(0, n_top - 1):], ko, 0.02 * S, True, iters=24, lam=0.4)

    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    vrows = [[bm.verts.new(p) for p in r] for r in rows]

    def opening(i, j):
        if not hood_up:
            return False
        th = 2 * math.pi * (j + 0.5) / N
        c = math.cos(th)
        if i < len(cap_phi) - 1:
            ph = (cap_phi[i] + cap_phi[i + 1]) / 2
            if ph > 66:
                return False
            return c > lp(0.42, 0.82, (ph - 12) / 54)
        p = (rows[i][j] + rows[i + 1][(j + 1) % N]) / 2
        return c > 0.42 and p.z > chin_z
    grid_faces(bm, vrows, True, 0, opening)
    if hood_up:
        top = vrows[0]
        cap = bm.verts.new(sum((v.co for v in top), Vector()) / N + Vector((0, 0.004, 0.006 * S)))
        for j in range(N):
            bm.faces.new((cap, top[j], top[(j + 1) % N]))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.verts.ensure_lookup_table()

    hd, nk, sp2 = K.group_index(B, "Head"), K.group_index(B, "Neck"), K.group_index(B, "Spine2")
    for v in bm.verts:
        p = v.co
        v[dl].clear()
        a = sm(neck_base + 0.02 * S, chin_z + 0.03 * S, p.z) if hood_up else 0.0
        b = sm(neck_base - 0.10 * S, neck_base + 0.01, p.z)
        body = posed.weights_near(p)
        for gi, w in body.items():
            v[dl][gi] = w * (1 - a) * (1 - b)
        v[dl][nk] = v[dl].get(nk, 0) + (1 - a) * b * 0.5
        v[dl][sp2] = v[dl].get(sp2, 0) + (1 - a) * b * 0.5
        if a > 0:
            v[dl][hd] = v[dl].get(hd, 0) + a
    K.smooth_weights(bm, iters=6)

    loops = K.boundary_loops(bm)
    hem = min(loops, key=lambda r: K.loop_center(r).z)
    c = K.loop_center(hem)
    K.extrude_ring(bm, hem, lambda v: v.co + Vector((0, 0, -0.022 * S)) + Vector((v.co.x - c.x, v.co.y - c.y, 0)).normalized() * 0.005, 1)
    if hood_up:
        op = max(loops, key=lambda r: K.loop_center(r).z)
        n_op = len(op)
        for _ in range(25):
            P = [v.co.copy() for v in op]
            for i, v in enumerate(op):
                v.co = ko.resolve(P[i].lerp((P[i - 1] + P[(i + 1) % n_op]) / 2, 0.5), 0.02 * S)
        c2 = K.loop_center(op)
        K.extrude_ring(bm, op, lambda v: v.co + (v.co - c2).normalized() * 0.004 + Vector((0, -0.014 * S, 0)), 1)
    else:
        top = max(loops, key=lambda r: K.loop_center(r).z)
        c2 = K.loop_center(top)
        K.extrude_ring(bm, top, lambda v: v.co + Vector((0, 0, 0.01 * S)) - (v.co - c2).normalized() * 0.008, 1)
    mantle_faces = bm.faces[:]

    # ---- hood down: a flattened pouch lying on the back of the mantle
    if not hood_up:
        mbvh = BVHTree.FromBMesh(bm)
        ko_h = KeepOutAll(posed, [], gbvh + [mbvh], 0.012 * S)
        M = 22
        z0 = B.neck + 0.0 * S
        prow = []
        P = 10
        for k in range(P + 1):
            s_ = k / P
            r = []
            for j in range(M):
                u = (j / (M - 1)) * 2 - 1
                if s_ < 0.72:
                    w = 0.115 * S + 0.025 * S * math.sin(math.pi * s_ / 0.72)
                else:
                    w = 0.115 * S * math.sqrt(max(0.0, 1 - ((s_ - 0.72) / 0.28) ** 2))
                x = u * w
                z = z0 - 0.30 * S * s_
                o = Vector((x, 0.8, z))
                hit = mbvh.ray_cast(o, Vector((0, -1, 0)))
                yb = hit[0].y if hit[0] is not None else 0.15
                bul = 0.045 * S * math.sin(math.pi * min(1.0, s_ * 1.1)) * (1 - u * u) ** 0.5 + 0.012 * S
                if s_ == 0:
                    bul = 0.03 * S * (1 - u * u) ** 0.5 + 0.012 * S
                r.append(Vector((x, yb + bul, z)))
            prow.append(r)
        relax_grid(prow, ko_h, 0.015 * S, False, iters=6, lam=0.35)
        pv = [[bm.verts.new(p) for p in r] for r in prow]
        pf = grid_faces(bm, pv, False, 0)
        for f in pf[:M - 1]:
            f.material_index = 1
        for r in pv:
            for v in r:
                v[dl][sp2] = 0.85; v[dl][nk] = 0.15

    # ---- back cape panel, tucked under the mantle
    M2 = 30
    zs = B.shoulder_z - 0.05 * S
    hem_z = B.knee - 0.17 * S
    W = B.shoulder_x - 0.01 * S
    starts, cth = [], []
    for j in range(M2):
        u = j / (M2 - 1) * 2 - 1
        x = u * W
        o = Vector((x, 0.8, zs))
        hit = posed.bvh.ray_cast(o, Vector((0, -1, 0)))
        yb = hit[0].y if hit[0] is not None else 0.0
        y = max(yb, 0.03 * S) + 0.02 * S
        starts.append(Vector((x, y, zs)))
        cth.append(math.pi - u * math.radians(80))
    ko_c = KeepOutAll(posed, blobs[1:] if hood_up else [], gbvh, 0.015 * S)
    L = zs - hem_z
    cs = 18
    ccols = [drape_column(ko_c, s, dir_(th), cs, L / cs * 1.05, 0.03 * S,
                          bias=lambda t: 0.03 + 0.10 * t) for s, th in zip(starts, cth)]
    crow = [[ccols[j][k] for j in range(M2)] for k in range(cs + 1)]
    relax_grid(crow, ko_c, 0.03 * S, False, iters=12, lam=0.35)
    cv = [[bm.verts.new(p) for p in r] for r in crow]
    grid_faces(bm, cv, False, 0)
    hips, sp, sp1 = K.group_index(B, "Hips"), K.group_index(B, "Spine"), K.group_index(B, "Spine1")
    ll, rl = K.group_index(B, "LeftUpLeg"), K.group_index(B, "RightUpLeg")
    chain = [(B.chest + 0.08 * S, sp2), (B.waist + 0.04 * S, sp1), (B.bone("Spine").head_local.z, sp), (B.hips - 0.02, hips)]
    for r in cv:
        for v in r:
            z = v.co.z
            v[dl].clear()
            if z >= chain[0][0]:
                v[dl][sp2] = 1.0
            elif z <= chain[-1][0]:
                v[dl][hips] = 1.0
            else:
                for (z0, g0), (z1, g1) in zip(chain, chain[1:]):
                    if z1 <= z <= z0:
                        t = (z0 - z) / (z0 - z1)
                        v[dl][g0] = 1 - t; v[dl][g1] = t
                        break
            share = 0.22 * sm(B.hips, hem_z, z)
            if share > 0:
                side = sm(-0.14 * S, 0.14 * S, v.co.x)
                for gi in list(v[dl].keys()):
                    v[dl][gi] *= 1 - share
                v[dl][ll] = share * side; v[dl][rl] = share * (1 - side)
    bot = cv[-1]
    trim_row = [bm.verts.new(v.co + Vector((0, 0.002, -0.03 * S))) for v in bot]
    for a_, b_ in zip(bot, trim_row):
        K.copy_weights(bm, a_, b_)
    for j in range(M2 - 1):
        f = bm.faces.new((bot[j], trim_row[j], trim_row[j + 1], bot[j + 1])); f.material_index = 1

    # outward normals, then thickness
    bm.normal_update()
    for f in bm.faces:
        cc = f.calc_center_median()
        d, n, loc = posed.signed_dist(cc)
        if f.normal.dot(cc - loc) < 0:
            f.normal_flip()
    bm.normal_update()
    K.solidify_simple(bm, 0.006 * S)
    bm.normal_update()

    nm = name or ("linen_cape_hood_up" if hood_up else "linen_cape_hood_down")
    mats = [K.mat("linen_moss", base_rgb or K.srgb("#56603f")), K.mat("linen_moss_trim", trim_rgb or K.srgb("#3a4129")),
            K.mat("linen_cord", K.srgb("#4a3a28"))]
    ob = K.to_object(bm, nm, B, mats)
    K.normalize_weights(ob)
    unpose(ob, B.arm)
    relaxed_pose(B.arm, False)
    ob["garment"] = nm
    ob["hood_up"] = hood_up
    return ob
