"""Mark which parts of the other clothes lie under the cloak (bpy 4.2).

    python bake_cloak_cover.py -- <linen_x.blend>

For every garment that is not a cape, a vertex gets alpha 0 in its "Col"
colour attribute (RGB stays white, so the colours are untouched) when, with
the rig in the relaxed (arms-down) pose, a ray out along its normal meets both
cape variants within MAX_GAP. Arm-weighted vertices (sleeves) are left out,
since an arm can swing out from under the cloak, and the patch is shrunk by a
couple of rings so nothing opens at the cloak's edges. toon_model.gdshader
skips those vertices while a cloak is worn (EquipmentData.hides_clothes_under),
so shirts, belts and skirts can't poke through it. Saves the blend in place.
"""
import os
import sys

import bpy
import bmesh
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import linen_cape  # noqa: E402

MAX_GAP = 0.10
ERODE = 2
ARM_KEYS = ("Arm", "Hand", "Shoulder", "Thumb", "Index", "Middle", "Ring", "Pinky")

argv = sys.argv[sys.argv.index("--") + 1:]
SRC = argv[0]
bpy.ops.wm.open_mainfile(filepath=SRC)
arm = bpy.data.objects["Armature"]
garments = [o for o in bpy.data.objects if o.get("garment")]
capes = [o for o in garments if o.name.startswith("linen_cape")]
linen_cape.relaxed_pose(arm, True)
dg = bpy.context.evaluated_depsgraph_get()


def bvh_of(ob):
    """BVH of the posed cape, and per face whether it moves with an arm (cloth
    there lifts away when the arm does, so nothing under it may be hidden)."""
    m = ob.evaluated_get(dg).to_mesh()
    names = {vg.index: vg.name for vg in ob.vertex_groups}
    # the shoulder bone barely moves: only cloth on the arm itself lifts away
    swing = [k for k in ARM_KEYS if k != "Shoulder"]
    armw = [sum(x.weight for x in v.groups if any(k in names.get(x.group, "") for k in swing))
            for v in ob.data.vertices]
    bm = bmesh.new()
    bm.from_mesh(m)
    t = BVHTree.FromBMesh(bm)
    bm.faces.ensure_lookup_table()
    moves = [max(armw[v.index] for v in f.verts) > 0.1 for f in bm.faces]
    bm.free()
    ob.evaluated_get(dg).to_mesh_clear()
    return t, moves


def covered(p, n):
    for t, moves in cape_bvh:
        loc, _, fi, _ = t.ray_cast(p + n * 1e-4, n, MAX_GAP)
        if loc is None or moves[fi]:
            return False
    return True


cape_bvh = [bvh_of(c) for c in capes]
for g in garments:
    if g in capes:
        continue
    m = g.evaluated_get(dg).to_mesh()
    pos = [(v.co.copy(), v.normal.copy()) for v in m.vertices]
    g.evaluated_get(dg).to_mesh_clear()
    names = {vg.index: vg.name for vg in g.vertex_groups}
    nbrs = [[] for _ in g.data.vertices]
    for e in g.data.edges:
        a, b = e.vertices
        nbrs[a].append(b)
        nbrs[b].append(a)
    hit = set()
    for i, (p, n) in enumerate(pos):
        armw = sum(x.weight for x in g.data.vertices[i].groups if any(k in names.get(x.group, "") for k in ARM_KEYS))
        if armw >= 0.4:
            continue
        if covered(p, n):
            hit.add(i)
    for _ in range(ERODE):
        hit = {i for i in hit if all(j in hit for j in nbrs[i])}
    me = g.data
    if "Col" in me.color_attributes:
        me.color_attributes.remove(me.color_attributes["Col"])
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i in range(len(me.vertices)):
        attr.data[i].color = (1.0, 1.0, 1.0, 0.0 if i in hit else 1.0)
    me.color_attributes.active_color = attr
    print(f"{g.name}: {len(hit)} of {len(me.vertices)} vertices under the cloak")
linen_cape.relaxed_pose(arm, False)
bpy.ops.wm.save_as_mainfile(filepath=SRC, compress=True)
