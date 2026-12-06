"""Helpers for fitting clothing to the void male / female rigs (bpy 4.2, headless).

Garments are cut from a copy of the body ("shell"), so they inherit the body's
skin weights, then pushed out by an ease field and relaxed (Laplacian smoothing
with a keep-out distance from the body) so anatomy smooths into cloth. Hems,
cuffs and skirts are rings extruded from the shell's open edges.

Body faces -Y (front), +Z up, feet at z=0, real size (male 1.80 m).
"""
import math

import bpy
import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

PFX = "mixamorig:"


# ---------------------------------------------------------------- body
class Body:
    def __init__(self, blend):
        bpy.ops.wm.open_mainfile(filepath=blend)
        self.arm = bpy.data.objects["Armature"]
        self.obj = bpy.data.objects["Body"]
        me = self.obj.data
        bm = bmesh.new(); bm.from_mesh(me)
        self.bvh = BVHTree.FromBMesh(bm)
        bm.free()
        co = np.array([v.co[:] for v in me.vertices])
        self.co = co
        b = lambda n: self.arm.data.bones[PFX + n]
        self.bone = b
        mid = (np.abs(co[:, 0]) < 0.015) & (co[:, 2] > 0.4) & (co[:, 2] < 1.1)
        self.crotch = float(co[mid][:, 2].min())
        self.hips = b("Hips").head_local.z
        self.waist = b("Spine1").head_local.z
        self.chest = b("Spine2").head_local.z
        self.neck = b("Neck").head_local.z
        self.head = b("Head").head_local.z
        self.top = float(co[:, 2].max())
        self.knee = b("LeftLeg").head_local.z
        self.ankle = b("LeftFoot").head_local.z
        self.shoulder_x = b("LeftArm").head_local.x
        self.shoulder_z = b("LeftArm").head_local.z
        self.elbow_x = b("LeftForeArm").head_local.x
        self.wrist_x = b("LeftHand").head_local.x
        self.height = self.top
        self.female = self.top < 1.75

        self.vw = [{g.group: g.weight for g in v.groups if g.weight > 0} for v in me.vertices]
        self.polys = [tuple(pl.vertices) for pl in me.polygons]

    def face_weights(self, fi, loc):
        """Skin weights at loc on body face fi (inverse-distance mix of its corners)."""
        acc = {}; tot = 0.0
        for vi in self.polys[fi]:
            w = 1.0 / (max(1e-4, (Vector(self.co[vi]) - loc).length) ** 2)
            tot += w
            for g, x in self.vw[vi].items():
                acc[g] = acc.get(g, 0) + x * w
        return {g: x / tot for g, x in acc.items()}

    def weights_near(self, p):
        loc, n, fi, d = self.bvh.find_nearest(p)
        return self.face_weights(fi, loc)

    def nearest(self, p):
        return self.bvh.find_nearest(p)

    def signed_dist(self, p):
        loc, n, i, d = self.bvh.find_nearest(p)
        if loc is None:
            return 1.0, Vector((0, 0, 1)), p
        v = p - loc
        s = 1.0 if v.dot(n) >= 0 else -1.0
        return s * d, (v.normalized() if d > 1e-6 and s > 0 else n), loc

    def bmesh_copy(self):
        """Body mesh as bmesh without the eyes (keeps the deform layer)."""
        me = self.obj.data
        bm = bmesh.new(); bm.from_mesh(me)
        eye = [i for i, m in enumerate(me.materials) if m and "eye" in m.name]
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in eye], context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        for f in bm.faces:
            f.material_index = 0
        return bm


def group_index(body, name):
    return body.obj.vertex_groups[PFX + name].index


# ---------------------------------------------------------------- cutting
def cut(bm, co, no, region=None):
    """Remove everything on the +no side of the plane through co.

    region(face_centre) -> bool limits the cut to those faces."""
    if region is None:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    else:
        fs = [f for f in bm.faces if region(f.calc_center_median())]
        vs = {v for f in fs for v in f.verts}; es = {e for f in fs for e in f.edges}
        geom = list(vs) + list(es) + fs
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=Vector(co), plane_no=Vector(no).normalized(),
                           clear_outer=True, dist=1e-5)
    clean(bm)


def clean(bm):
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    # keep the biggest connected piece(s) only above a size
    bm.verts.ensure_lookup_table()


def keep_largest(bm, min_share=0.08):
    seen = set(); parts = []
    for v in bm.verts:
        if v in seen:
            continue
        stack = [v]; part = []
        seen.add(v)
        while stack:
            x = stack.pop(); part.append(x)
            for e in x.link_edges:
                o = e.other_vert(x)
                if o not in seen:
                    seen.add(o); stack.append(o)
        parts.append(part)
    total = sum(len(p) for p in parts)
    kill = [v for p in parts if len(p) < min_share * total for v in p]
    bmesh.ops.delete(bm, geom=kill, context="VERTS")


def delete_faces(bm, pred):
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if pred(f.calc_center_median())], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")


# ---------------------------------------------------------------- fitting
def neighbors(bm):
    bm.verts.ensure_lookup_table()
    nb = []
    for v in bm.verts:
        if v.is_boundary:
            nb.append([e.other_vert(v).index for e in v.link_edges if e.is_boundary])
        else:
            nb.append([e.other_vert(v).index for e in v.link_edges])
    return nb


def fit(bm, body, ease, iters=25, lam=0.55, offset_first=True, pinned=None, keep_out=None):
    """Push the shell out to ease(p) from the body and relax it.

    ease(p) -> metres of clearance wanted at point p (rest position).
    keep_out: extra BVHs to stay outside of (list of (bvh, clearance)).
    """
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    pinned = pinned or set()
    if offset_first:
        for v in bm.verts:
            if v.index not in pinned:
                v.co += v.normal * ease(v.co)
    nb = neighbors(bm)
    for it in range(iters):
        co = [v.co.copy() for v in bm.verts]
        for v in bm.verts:
            if v.index in pinned or not nb[v.index]:
                continue
            avg = sum((co[j] for j in nb[v.index]), Vector()) / len(nb[v.index])
            v.co = co[v.index].lerp(avg, lam)
        push_out(bm, body, ease, pinned)
        if keep_out:
            for bvh, clr in keep_out:
                push_out_bvh(bm, bvh, clr, pinned)
    bm.normal_update()


def push_out(bm, body, ease, pinned=()):
    for v in bm.verts:
        if v.index in pinned:
            continue
        want = ease(v.co)
        d, n, loc = body.signed_dist(v.co)
        if d < want:
            v.co = loc + n * want


def push_out_bvh(bm, bvh, clr, pinned=()):
    for v in bm.verts:
        if v.index in pinned:
            continue
        loc, n, i, d = bvh.find_nearest(v.co)
        if loc is None:
            continue
        w = v.co - loc
        s = w.dot(n)
        if s < clr:
            v.co = loc + n * clr if s < 0 or d < 1e-6 else loc + w.normalized() * clr


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def lerp(a, b, t):
    return a + (b - a) * t


# ---------------------------------------------------------------- loops / rings
def boundary_loops(bm):
    """Ordered boundary vertex loops, each with the winding of its faces."""
    used = set(); loops = []
    for e in bm.edges:
        if not e.is_boundary or e in used:
            continue
        # orient: the face's loop on this edge goes a->b
        l = e.link_loops[0]
        start = l.vert
        ring = [start]
        cur_e = e; cur_v = l.link_loop_next.vert
        used.add(e)
        while cur_v != start:
            ring.append(cur_v)
            nxt = None
            for e2 in cur_v.link_edges:
                if e2.is_boundary and e2 not in used:
                    l2 = e2.link_loops[0]
                    if l2.vert == cur_v:
                        nxt = e2; break
            if nxt is None:
                break
            used.add(nxt)
            cur_v = nxt.other_vert(cur_v)
        loops.append(ring)
    return loops


def loop_center(ring):
    return sum((v.co for v in ring), Vector()) / len(ring)


def copy_weights(bm, src, dst, scale=1.0):
    dl = bm.verts.layers.deform.active
    if dl is None:
        return
    for k, w in src[dl].items():
        dst[dl][k] = w * scale


def extrude_ring(bm, ring, fn, mat=None):
    """New ring of verts fn(old_vert) -> co, joined to `ring` by quads.

    `ring` must be ordered as boundary_loops returns it (face winding a->b),
    so new faces get the same orientation as the shell.
    """
    new = []
    for v in ring:
        nv = bm.verts.new(fn(v))
        copy_weights(bm, v, nv)
        new.append(nv)
    n = len(ring)
    faces = []
    for i in range(n):
        j = (i + 1) % n
        try:
            f = bm.faces.new((ring[j], ring[i], new[i], new[j]))
        except ValueError:
            continue
        if mat is not None:
            f.material_index = mat
        faces.append(f)
    return new, faces


def ring_normals(ring, axis):
    """Outward direction of each ring vertex in the plane perpendicular to axis."""
    c = loop_center(ring)
    out = []
    for v in ring:
        d = v.co - c
        d = d - axis * d.dot(axis)
        out.append(d.normalized() if d.length > 1e-6 else Vector((1, 0, 0)))
    return c, out


def fold_hem(bm, ring, axis, depth=0.025, thick=0.006, mat=None):
    """Turn the edge inward to give the cloth a visible thickness at the opening.

    axis points out of the opening (e.g. -Z for a hem)."""
    c, outs = ring_normals(ring, axis)
    idx = {v: i for i, v in enumerate(ring)}
    lip, _ = extrude_ring(bm, ring, lambda v: v.co - outs[idx[v]] * thick + axis * 0.002, mat)
    idx2 = {v: i for i, v in enumerate(lip)}
    inner, _ = extrude_ring(bm, lip, lambda v: v.co - axis * depth, mat)
    return inner


def assign_band(bm, ring_faces, mat):
    for f in ring_faces:
        f.material_index = mat


# ---------------------------------------------------------------- tubes (cords, belts)
def tube(bm, path, radius, segs=6, closed=False, mat=0, weights=None):
    """Sweep a circle along path (list of Vector). weights: list of {group: w} per point."""
    dl = bm.verts.layers.deform.verify()
    n = len(path)
    rings = []
    for i, p in enumerate(path):
        if closed:
            t = (path[(i + 1) % n] - path[i - 1]).normalized()
        else:
            t = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
        up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
        a = t.cross(up).normalized(); b = t.cross(a).normalized()
        r = radius(i / max(1, n - 1)) if callable(radius) else radius
        ring = []
        for k in range(segs):
            ang = 2 * math.pi * k / segs
            v = bm.verts.new(p + (a * math.cos(ang) + b * math.sin(ang)) * r)
            if weights:
                for g, w in weights[i].items():
                    v[dl][g] = w
            ring.append(v)
        rings.append(ring)
    m = n if closed else n - 1
    for i in range(m):
        r0, r1 = rings[i], rings[(i + 1) % n]
        for k in range(segs):
            k2 = (k + 1) % segs
            f = bm.faces.new((r0[k], r0[k2], r1[k2], r1[k]))
            f.material_index = mat
    if not closed:
        for r, rev in ((rings[0], True), (rings[-1], False)):
            f = bm.faces.new(list(reversed(r)) if rev else r)
            f.material_index = mat
    return rings


# ---------------------------------------------------------------- materials / objects
def mat(name, rgb, rough=0.9):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    m.diffuse_color = (*rgb, 1)
    return m


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def to_object(bm, name, body, mats):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for m in mats:
        me.materials.append(m)
    for g in body.obj.vertex_groups:
        ob.vertex_groups.new(name=g.name)
    for p in me.polygons:
        p.use_smooth = True
    ob.parent = body.arm
    mod = ob.modifiers.new("Armature", "ARMATURE"); mod.object = body.arm
    return ob


def normalize_weights(ob, limit=4):
    me = ob.data
    names = {g.index: g.name for g in ob.vertex_groups}
    for v in me.vertices:
        ws = sorted(((g.group, g.weight) for g in v.groups), key=lambda x: -x[1])
        keep = [x for x in ws[:limit] if x[1] > 0.01]
        s = sum(w for _, w in keep) or 1.0
        for g in list(v.groups):
            ob.vertex_groups[g.group].remove([v.index])
        for gi, w in keep:
            ob.vertex_groups[gi].add([v.index], w / s, "REPLACE")
        if not keep:
            ob.vertex_groups[PFX + "Hips"].add([v.index], 1.0, "REPLACE")


def smooth_weights(bm, iters=3, mask=None, lam=0.5):
    """Laplacian smoothing of the deform layer (optionally on a vertex subset)."""
    dl = bm.verts.layers.deform.active
    bm.verts.ensure_lookup_table()
    for _ in range(iters):
        cur = [dict(v[dl]) for v in bm.verts]
        for v in bm.verts:
            if mask is not None and v.index not in mask:
                continue
            nbs = [e.other_vert(v).index for e in v.link_edges]
            if not nbs:
                continue
            acc = {}
            for j in nbs:
                for k, w in cur[j].items():
                    acc[k] = acc.get(k, 0) + w / len(nbs)
            keys = set(acc) | set(cur[v.index])
            new = {k: (1 - lam) * cur[v.index].get(k, 0) + lam * acc.get(k, 0) for k in keys}
            v[dl].clear()
            for k, w in new.items():
                if w > 1e-4:
                    v[dl][k] = w


def tri_count(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def solidify_simple(bm, thickness, faces=None):
    """Give a sheet thickness: an inner copy offset along -normal, reversed, plus rims.
    No angle compensation, so folds never blow up."""
    bm.normal_update()
    faces = faces or bm.faces[:]
    dl = bm.verts.layers.deform.active
    verts = {v for f in faces for v in f.verts}
    inner = {}
    for v in verts:
        n = v.normal if v.normal.length > 1e-6 else Vector((0, 0, 1))
        nv = bm.verts.new(v.co - n * thickness)
        if dl is not None:
            for k, w in v[dl].items():
                nv[dl][k] = w
        inner[v] = nv
    fset = set(faces)
    for f in faces:
        nf = bm.faces.new([inner[v] for v in reversed(f.verts)])
        nf.material_index = f.material_index
    for e in list(bm.edges):
        lf = [f for f in e.link_faces if f in fset]
        if len(lf) != 1 or e.verts[0] not in inner:
            continue
        f = lf[0]
        # orient the rim like the outer face's edge
        for l in f.loops:
            if l.edge == e:
                a, b = l.vert, l.link_loop_next.vert
                break
        try:
            rf = bm.faces.new((b, a, inner[a], inner[b]))
            rf.material_index = f.material_index
        except ValueError:
            pass
