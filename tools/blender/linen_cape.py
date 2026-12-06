"""Hooded linen cape: a pointed hood over three ragged, layered poncho capes.

Layers, inside out: a long teal one to the knee, a purple one to the hips and
the red one that runs on from the hood to the waist. Each hem is cut into
uneven points.

Built against the body in the relaxed (arms-down) pose, where the cloth is
draped column by column (a tiny position-based drape: step down, push out of
the body, keep the step length), skinned, then moved back to the T-pose rest
by inverting the skinning, so it looks exactly as authored whenever the arms
are down. Two variants: hood up (sized for hair) and hood down (lying on the back).

Used by build_linen_clothing.py (build_cape(B, hood_up, garments)).
"""
import math
import os

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

import clothing_kit as K

PFX = K.PFX


def relaxed_pose(arm, on=True, arm_deg=68, elbow_fwd=0.0):
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"; pb.rotation_quaternion = (1, 0, 0, 0)
    if on:
        def rot(bone, axis, deg):
            pb = arm.pose.bones[PFX + bone]
            m = pb.bone.matrix_local.to_3x3().inverted()
            q = Quaternion(m @ Vector(axis), math.radians(deg))
            pb.rotation_quaternion = q @ pb.rotation_quaternion
        for side, sg in (("Left", 1), ("Right", -1)):
            rot(side + "Arm", (0, 1, 0), arm_deg * sg)
            rot(side + "ForeArm", (0, 1, 0), 6 * sg)
            if elbow_fwd:
                rot(side + "ForeArm", (1, 0, 0), elbow_fwd)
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

    zmax = 1e9

    def resolve(self, p, clr):
        p = super().resolve(p, clr)
        if p.z > self.zmax:
            return p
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



LAYERS = (   # name, colour, hem drop (fraction of the way from the waist to the knee), point depth
    ("teal", "#5f9c9a", 0.92, 0.15),
    ("purple", "#5b4270", 0.30, 0.12),
    ("red", "#a54a3b", -0.28, 0.10),
)


def _resample(pts, length, n):
    """n+1 points spaced evenly along the polyline pts, up to arc length `length`."""
    cum = [0.0]
    for a, b in zip(pts, pts[1:]):
        cum.append(cum[-1] + (b - a).length)
    length = min(length, cum[-1])
    out = []
    k = 0
    for i in range(n + 1):
        s = length * i / n
        while k < len(cum) - 2 and cum[k + 1] < s:
            k += 1
        seg = max(1e-9, cum[k + 1] - cum[k])
        out.append(pts[k].lerp(pts[k + 1], min(1.0, max(0.0, (s - cum[k]) / seg))))
    return out


def _even_loop(pts):
    """The same closed loop with its points spread evenly along it (point 0 kept)."""
    n = len(pts)
    seg = [(pts[(i + 1) % n] - pts[i]).length for i in range(n)]
    total = sum(seg)
    out, k, acc = [], 0, 0.0
    for i in range(n):
        s = total * i / n
        while acc + seg[k] < s and k < n - 1:
            acc += seg[k]
            k += 1
        t = (s - acc) / max(1e-9, seg[k])
        out.append(pts[k].lerp(pts[(k + 1) % n], min(1.0, max(0.0, t))))
    return out


def _arc_to(pts, z):
    """Arc length along pts to where it first drops below height z."""
    acc = 0.0
    for a, b in zip(pts, pts[1:]):
        if b.z <= z:
            t = (a.z - z) / max(1e-9, a.z - b.z)
            return acc + (b - a).length * t
        acc += (b - a).length
    return acc


def _drape_free(ko, start, out, hem_z, clr, ds, bias):
    """Hang a strand from start until it is below hem_z (fine steps)."""
    pts = [start.copy()]
    drop = max(1e-6, start.z - hem_z)
    for _ in range(600):
        p0 = pts[-1]
        t = min(1.0, max(0.0, (start.z - p0.z) / drop))
        d = (Vector((0, 0, -1)) + out * bias(t)).normalized()
        p = p0 + d * ds
        for _ in range(5):
            p = ko.resolve(p, clr)
            p = p0 + (p - p0).normalized() * ds
        if p.z > p0.z - 0.25 * ds:
            # caught on something (a shoulder, a belt): slide outwards over it
            esc = (out * 0.9 + Vector((0, 0, -0.3))).normalized()
            for _ in range(5):
                p = ko.resolve(p0 + esc * ds, clr)
                p = p0 + (p - p0).normalized() * ds
                if p.z <= p0.z - 0.1 * ds:
                    break
                esc = (esc + out * 0.5).normalized()
        pts.append(p)
        if p.z < hem_z:
            break
    return pts


def _jag(N, depth, seed):
    """Per column extra length: uneven triangular points round the hem."""
    rng = np.random.default_rng(seed)
    widths = []
    while sum(widths) < N:
        widths.append(int(rng.integers(2, 6)))
    widths[-1] -= sum(widths) - N
    if widths[-1] < 2:
        widths[-2] += widths.pop()
    out = np.zeros(N)
    j = int(rng.integers(0, N))
    for w in widths:
        a = depth * rng.uniform(0.4, 1.2)
        for k in range(w):
            u = (k + 0.5) / w
            out[(j + k) % N] = a * (1 - abs(2 * u - 1)) ** 1.4
        j += w
    return out


def _grid_bvh(rows, closed):
    verts, polys, idx = [], [], []
    for r in rows:
        idx.append([len(verts) + j for j in range(len(r))])
        verts.extend(r)
    n = len(rows[0])
    for i in range(len(rows) - 1):
        for j in range(n if closed else n - 1):
            j2 = (j + 1) % n
            polys.append((idx[i][j], idx[i][j2], idx[i + 1][j2], idx[i + 1][j]))
    return BVHTree.FromPolygons(verts, polys)


def _hull2d(pts):
    pts = sorted(set(pts))
    if len(pts) < 3:
        return pts

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo, hi = [], []
    for p in pts:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0:
            lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(hi) >= 2 and cross(hi[-2], hi[-1], p) <= 0:
            hi.pop()
        hi.append(p)
    return lo[:-1] + hi[:-1]      # counter-clockwise


class Hull:
    """Horizontal convex hulls of the posed body (and garments) slice by slice, so
    the cloth hangs outside the arms and legs instead of falling between them."""

    def __init__(self, pts, z0, z1, step, top, fade, cy=0.0, win=0.02):
        self.z0, self.step, self.top, self.fade, self.cy = z0, step, top, fade, cy
        self.slices = []
        z = z0
        while z <= z1 + 1e-9:
            sel = pts[np.abs(pts[:, 2] - z) < win]
            h = _hull2d([(round(float(x), 4), round(float(y), 4)) for x, y in sel[:, :2]]) if len(sel) else []
            self.slices.append(h)
            z += step

    def resolve(self, p, clr):
        if p.z > self.top:
            return p
        i = int(round((p.z - self.z0) / self.step))
        if i < 0 or i >= len(self.slices):
            return p
        h = self.slices[i]
        if len(h) < 3:
            return p
        k = K.smoothstep(self.top, self.top - self.fade, p.z)
        # push out along the ray from the body's axis, so columns keep their order
        cx, cy = 0.0, self.cy
        ux, uy = p.x - cx, p.y - cy
        r = math.hypot(ux, uy)
        if r < 1e-6:
            return p
        ux, uy = ux / r, uy / r
        best = 0.0
        for a, b in zip(h, h[1:] + h[:1]):
            ex, ey = b[0] - a[0], b[1] - a[1]
            den = ux * ey - uy * ex
            if abs(den) < 1e-12:
                continue
            ax, ay = a[0] - cx, a[1] - cy
            t = (ax * ey - ay * ex) / den
            s_ = (ax * uy - ay * ux) / den
            if 0.0 <= s_ <= 1.0 and t > best:
                best = t
        if r >= best + clr:
            return p
        target = Vector((cx + ux * (best + clr), cy + uy * (best + clr), p.z))
        return p.lerp(target, k)


class _WithHull:
    def __init__(self, ko, hull):
        self.ko, self.hull = ko, hull

    def resolve(self, p, clr):
        return self.hull.resolve(self.ko.resolve(p, clr), clr + self.margin)

    margin = 0.0


class _Layers:
    """Keeps a point outside the layers already built: pushed out along the ray from
    the body's axis past the outermost crossing of each inner layer."""

    def __init__(self, base, bvhs, axis_y, clr):
        self.base, self.bvhs, self.y, self.clr = base, bvhs, axis_y, clr

    def resolve(self, p, clr):
        p = self.base.resolve(p, clr)
        o = Vector((0, self.y, p.z))
        d = p - o
        r = d.length
        if r < 1e-6 or not self.bvhs:
            return p
        d /= r
        far = 0.0
        for bvh in self.bvhs:
            start = o
            for _ in range(6):
                loc, n, i, dist = bvh.ray_cast(start, d, 2.0)
                if loc is None:
                    break
                t = (loc - o).dot(d)
                far = max(far, t)
                start = loc + d * 1e-4
        if far > 0 and r < far + self.clr:
            p = o + d * (far + self.clr)
        return p


def build_cape(B, hood_up=True, garments=(), name=None):
    S = B.height / 1.80
    sm, lp = K.smoothstep, K.lerp
    relaxed_pose(B.arm, True)
    posed = Posed(B)
    gbvh = [posed_bvh(o) for o in garments]
    pp = [posed.co]
    dg = bpy.context.evaluated_depsgraph_get()
    for o in garments:
        me = o.evaluated_get(dg).to_mesh()
        pp.append(np.array([v.co[:] for v in me.vertices]))
        o.evaluated_get(dg).to_mesh_clear()
    hull = Hull(np.concatenate(pp), B.knee - 0.25 * S, B.neck, 0.006 * S,
                B.shoulder_z - 0.02 * S, 0.08 * S, cy=float(posed.co[:, 1].mean()), win=0.02 * S)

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
    ryf = (Hc.y - hy0) * 0.95

    blobs = [
        (Hc + Vector((0, 0.005, 0)), Vector((rx - 0.008, ryb - 0.01, rzt - 0.008))),
        (Vector((0, hy1 + 0.005, B.neck - 0.03 * S)), Vector((0.09 * S, 0.07 * S, 0.17 * S))),
    ] if hood_up else [
        (Vector((0, hy1 - 0.01, B.neck - 0.01 * S)), Vector((0.07 * S, 0.05 * S, 0.10 * S))),
    ]
    neck_base = B.neck - 0.03 * S
    chin_z = Hc.z - 0.12 * S
    base = KeepOutAll(posed, blobs, gbvh, 0.02 * S)
    base.clr_fn = lambda p: 0.022 * S if p.z > neck_base else 0.03 * S
    base.zmax = -1e9      # garments are kept out by the hull (their laces and belts would snag)
    neck_ring = co[(np.abs(co[:, 2] - neck_base) < 0.012 * S) & (np.abs(co[:, 0]) < 0.1 * S)]
    ny = float(neck_ring[:, 1].mean())
    axis_y = ny

    N = 48
    thetas = [2 * math.pi * j / N for j in range(N)]       # 0 = front (-Y), + towards +X

    def dir_(t):
        return Vector((math.sin(t), -math.cos(t), 0))

    def hem_z(frac):
        return lp(B.waist, B.knee, frac)

    bm = bmesh.new()
    dl = bm.verts.layers.deform.verify()
    built = []          # BVHs of finished layers (inner first)
    layer_rows = {}
    STEPS = {"teal": 24, "purple": 16, "red": 12}

    def drape_layer(key, starts, frac, depth, seed, ko, clr, bias, flare=0.10):
        hz = hem_z(frac)
        free = [_drape_free(ko, s, dir_(th), hz - depth * S - 0.15 * S, clr, 0.008 * S,
                            lambda t, w=0.3 + 0.7 * abs(math.sin(th)): bias(t) * w)
                for s, th in zip(starts, thetas)]
        # relax the long strands as a grid first (common length), then cut the points
        n0 = 30
        Lmax = [sum((b - a).length for a, b in zip(f, f[1:])) for f in free]
        grid = [_resample(f, L, n0) for f, L in zip(free, Lmax)]
        rows = [[grid[j][k] for j in range(N)] for k in range(n0 + 1)]
        relax_grid(rows, ko, clr, True, iters=10, lam=0.35)
        for _ in range(3):
            rows = [rows[0]] + [[ko.resolve(q, clr) for q in _even_loop(r)] for r in rows[1:]]
            relax_grid(rows, ko, clr, True, iters=3, lam=0.3)
        # hanging cloth never swings back in under the widest point above it
        zlim = B.shoulder_z - 0.06 * S
        for _ in range(2):
            for k in range(1, len(rows)):
                for j in range(N):
                    q, pr = rows[k][j], rows[k - 1][j]
                    if q.z > zlim:
                        continue
                    rq = math.hypot(q.x, q.y - axis_y)
                    need = math.hypot(pr.x, pr.y - axis_y) + flare * (0.25 + 0.75 * abs(math.sin(thetas[j]))) * max(0.0, pr.z - q.z)
                    if rq < need and rq > 1e-6:
                        f = need / rq
                        rows[k][j] = Vector((q.x * f, axis_y + (q.y - axis_y) * f, q.z))
            relax_grid(rows, ko, clr, True, iters=2, lam=0.25)
        cols = [[rows[k][j] for k in range(n0 + 1)] for j in range(N)]
        jag = _jag(N, depth * S, seed)
        steps = STEPS[key]
        out = []
        for j, c in enumerate(cols):
            side = abs(math.sin(thetas[j]))
            z = hz + 0.03 * S * side - jag[j]
            out.append(_resample(c, _arc_to(c, z), steps))
        if os.environ.get("CAPE_DEBUG") == "2":
            for j in range(0, N, 3):
                f = free[j]
                print(key, j, "free", len(f), "end", tuple(round(x, 2) for x in f[-1]), "hem", tuple(round(x, 2) for x in out[j][-1]))
        rows = [[out[j][k] for j in range(N)] for k in range(steps + 1)]
        return rows

    # ---- inner layers start on a ring round the base of the neck
    def neck_starts(clr):
        r = []
        for t in thetas:
            p = Vector((0, axis_y, neck_base)) + dir_(t) * 0.03 * S
            r.append(base.resolve(p, clr))
        return r

    for li, (key, hexc, frac, depth) in enumerate(LAYERS[:2]):
        ko = _WithHull(_Layers(base, list(built), axis_y, 0.012 * S), hull)
        ko.margin = 0.006 * S
        clr = 0.024 * S + 0.012 * S * li
        rows = drape_layer(key, neck_starts(clr), frac, depth, 11 + li, ko, clr,
                           lambda t: 0.04 + 0.12 * t)
        if os.environ.get("CAPE_DEBUG") and built:
            bad = 0
            for row in rows:
                for q in row:
                    q2 = ko.ko.resolve(q, clr)
                    if (q2 - q).length > 0.005:
                        bad += 1
            print(key, "points inside the layer below:", bad, "of", len(rows) * N)
        built.append(_grid_bvh(rows, True))
        layer_rows[key] = rows

    # ---- red: the hood (or a rolled collar) running on into the outer cape
    ko = _WithHull(_Layers(base, list(built), axis_y, 0.014 * S), hull)
    ko.margin = 0.006 * S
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
                # a pointed hood: the crown pulled up and back
                f0 = math.radians(48)
                P0 = Hc + Vector((0, ryb * math.cos(f0), rzt * math.sin(f0)))
                k = math.exp(-((p - P0).length / (0.075 * S)) ** 2)
                p += Vector((0, 0.07 * S, 0.075 * S)) * k
                r.append(p)
            rows.append(r)
    else:
        for dz, extra in ((0.045, 0.034), (0.02, 0.046)):
            r = []
            for t in thetas:
                p = Vector((0, -0.01 * S, B.neck + dz * S)) + dir_(t) * (0.06 * S + extra * S)
                r.append(ko.resolve(p, 0.02 * S))
            rows.append(r)
    n_top = len(rows)
    # the hood's sides come down to the neck, the front in under the chin
    hood_steps = 7 if hood_up else 2
    starts = rows[-1]
    hood_cols = []
    for j, th in enumerate(thetas):
        start = starts[j]
        out = dir_(th)
        front = max(0.0, math.cos(th)) ** 1.5
        L = max(0.02, start.z - (neck_base - 0.02 * S))
        ds = L / hood_steps
        pts = [start.copy()]
        for k in range(hood_steps):
            p0 = pts[-1]
            p = p0 + Vector((0, 0, -1)) * ds
            for _ in range(6):
                p = ko.resolve(p, 0.02 * S)
                p = p0 + (p - p0).normalized() * ds
            pts.append(p)
        if hood_up and front > 0:
            T = Vector((0, -0.005 * S, neck_base)) + out * (0.09 * S)
            for k, p in enumerate(pts):
                t = (start.z - p.z) / max(1e-6, start.z - neck_base)
                q = start.lerp(T, min(1.0, t))
                pts[k] = ko.resolve(p.lerp(q, min(1.0, front * 1.6)), 0.02 * S)
        hood_cols.append(pts[1:])
    for k in range(hood_steps):
        rows.append([hood_cols[j][k] for j in range(N)])
    relax_grid(rows[max(0, n_top - 1):], ko, 0.02 * S, True, iters=16, lam=0.4)
    key, hexc, frac, depth = LAYERS[2]
    red = drape_layer(key, rows[-1], frac, depth, 29, ko, 0.046 * S, lambda t: 0.08 + 0.14 * t)
    rows = rows[:-1] + red
    layer_rows["red"] = rows

    def opening(i, j):
        if not hood_up:
            return False
        th = 2 * math.pi * (j + 0.5) / N
        c = math.cos(th)
        if i < len(cap_phi) - 1:
            ph = (cap_phi[i] + cap_phi[i + 1]) / 2
            if ph > 66:
                return False
            return c > lp(0.40, 0.80, (ph - 12) / 54)
        p = (rows[i][j] + rows[i + 1][(j + 1) % N]) / 2
        return c > 0.40 and p.z > chin_z

    mats = [K.mat(f"linen_{k}", K.srgb(h)) for k, h, _, _ in LAYERS]
    mat_of = {k: i for i, (k, _, _, _) in enumerate(LAYERS)}
    for key in ("teal", "purple", "red"):
        r = layer_rows[key]
        vrows = [[bm.verts.new(p) for p in row] for row in r]
        faces = grid_faces(bm, vrows, True, mat_of[key], opening if key == "red" else None)
        if key == "red" and hood_up:
            top = vrows[0]
            cap = bm.verts.new(sum((v.co for v in top), Vector()) / N + Vector((0, 0.004, 0.004 * S)))
            for j in range(N):
                f = bm.faces.new((cap, top[j], top[(j + 1) % N])); f.material_index = mat_of["red"]
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.verts.ensure_lookup_table()

    if hood_up:
        loops = K.boundary_loops(bm)
        op = max(loops, key=lambda r: K.loop_center(r).z)
        n_op = len(op)
        for _ in range(25):
            P = [v.co.copy() for v in op]
            for i, v in enumerate(op):
                v.co = ko.resolve(P[i].lerp((P[i - 1] + P[(i + 1) % n_op]) / 2, 0.5), 0.02 * S)
        c2 = K.loop_center(op)
        K.extrude_ring(bm, op, lambda v: v.co + (v.co - c2).normalized() * 0.004 + Vector((0, -0.02 * S, 0)), mat_of["red"])

    # ---- weights: one smooth function of where a point is, the same for every
    # layer so the layers move together and never cross. Down the spine chain,
    # the shoulders lifting a little with the upper arms, a share of the legs
    # near the hem; the hood follows the head.
    hd, nk, sp2 = K.group_index(B, "Head"), K.group_index(B, "Neck"), K.group_index(B, "Spine2")
    sp1, sp, hips = K.group_index(B, "Spine1"), K.group_index(B, "Spine"), K.group_index(B, "Hips")
    la, ra = K.group_index(B, "LeftArm"), K.group_index(B, "RightArm")
    lsh, rsh = K.group_index(B, "LeftShoulder"), K.group_index(B, "RightShoulder")
    ll, rl = K.group_index(B, "LeftUpLeg"), K.group_index(B, "RightUpLeg")
    chain = [(B.chest + 0.08 * S, sp2), (B.waist + 0.04 * S, sp1),
             (B.bone("Spine").head_local.z, sp), (B.hips - 0.02 * S, hips)]
    knee_hem = hem_z(LAYERS[0][2])

    def cape_weights(p):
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
                    w[g0] = 1 - t
                    w[g1] = t
                    break
        r = math.hypot(p.x, p.y - axis_y)
        side = sm(0.35, 0.9, abs(p.x) / max(r, 1e-6))
        arm_w = 0.45 * side * sm(B.chest - 0.02 * S, B.shoulder_z - 0.02 * S, z)
        sh_w = 0.25 * side * sm(B.chest + 0.06 * S, B.shoulder_z + 0.03 * S, z)
        leg = 0.6 * sm(B.hips, knee_hem, z)
        rest = 1 - arm_w - sh_w - leg
        w = {g: x * rest for g, x in w.items()}
        right = p.x < 0
        if arm_w > 0:
            w[ra if right else la] = arm_w
        if sh_w > 0:
            w[rsh if right else lsh] = sh_w
        if leg > 0:
            k = sm(-0.08 * S, 0.08 * S, p.x)
            w[ll] = w.get(ll, 0) + leg * k
            w[rl] = w.get(rl, 0) + leg * (1 - k)
        return w

    for v in bm.verts:
        p = v.co
        v[dl].clear()
        a = sm(neck_base + 0.02 * S, chin_z + 0.03 * S, p.z) if hood_up else 0.0
        b = sm(neck_base - 0.08 * S, neck_base + 0.01, p.z)
        for gi, w in cape_weights(p).items():
            v[dl][gi] = w * (1 - a) * (1 - b)
        v[dl][nk] = v[dl].get(nk, 0) + (1 - a) * b * 0.5
        v[dl][sp2] = v[dl].get(sp2, 0) + (1 - a) * b * 0.5
        if a > 0:
            v[dl][hd] = v[dl].get(hd, 0) + a

    # ---- hood down: a flattened pouch lying on the back
    if not hood_up:
        mbvh = BVHTree.FromBMesh(bm)
        ko_h = KeepOutAll(posed, [], [mbvh], 0.012 * S)
        M = 22
        z0 = B.neck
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
                hit = mbvh.ray_cast(Vector((x, 0.8, z)), Vector((0, -1, 0)))
                yb = hit[0].y if hit[0] is not None else 0.15
                bul = 0.045 * S * math.sin(math.pi * min(1.0, s_ * 1.1)) * (1 - u * u) ** 0.5 + 0.012 * S
                if s_ == 0:
                    bul = 0.03 * S * (1 - u * u) ** 0.5 + 0.012 * S
                r.append(Vector((x, yb + bul, z)))
            prow.append(r)
        relax_grid(prow, ko_h, 0.015 * S, False, iters=6, lam=0.35)
        pv = [[bm.verts.new(p) for p in r] for r in prow]
        grid_faces(bm, pv, False, mat_of["red"])
        for r in pv:
            for v in r:
                v[dl][sp2] = 0.85; v[dl][nk] = 0.15

    # outward normals, then thickness
    bm.normal_update()
    for f in bm.faces:
        cc = f.calc_center_median()
        radial = Vector((cc.x, cc.y - axis_y, 0))
        if cc.z > neck_base + 0.02 * S:
            radial = cc - Hc
        if f.normal.dot(radial) < 0:
            f.normal_flip()
    bm.normal_update()
    K.solidify_simple(bm, 0.005 * S)
    bm.normal_update()

    nm = name or ("linen_cape_hood_up" if hood_up else "linen_cape_hood_down")
    ob = K.to_object(bm, nm, B, mats)
    K.normalize_weights(ob)
    unpose(ob, B.arm)
    relaxed_pose(B.arm, False)
    ob["garment"] = nm
    ob["hood_up"] = hood_up
    return ob
