"""Bake which body skin each garment covers into the void body's vertex colours,
then re-export the game body glb (bpy 4.2).

    python bake_clothing_mask.py -- <void_x_rigged.blend> <linen_x.blend> <out.glb> [game_male_h=1.5]

Every garment in MASK_BITS owns one bit. A body vertex gets a garment's bit
when, with both posed in the relaxed (arms-down) pose, a ray out along the
vertex normal meets the garment within MAX_GAP, and the covered patch is then
shrunk by a couple of vertex rings so skin always shows up to the hems, cuffs
and collars. The bits are stored inverted in a linear colour attribute
(channel byte = 255 - bits), so white (no colour, or a vertex no garment
covers) means "never hidden". void_skin.gdshader decodes it and discards the
skin a worn garment hides (EquipmentData.hides_body), so the body can't poke
through clothes as it animates.

The rigged blend keeps the attribute (saved back); the glb is written the same
way build_void_mh.py writes it (game scale, skinned, Y up).
"""
import os
import sys

import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import linen_cape  # noqa: E402

# garment object name prefix -> bit (keep in step with EquipmentData.hides_body)
MASK_BITS = {
    "linen_tunic": 0,
    "linen_shirt": 1,
    "linen_trousers": 2,
    "linen_breeches": 3,
    "linen_shorts": 4,
    "linen_cape": 5,    # both hood variants: skin covered by each of them
}
MAX_GAP = {"linen_cape": 0.045}
DEFAULT_GAP = 0.07
ERODE = 2
ATTR = "clothing_mask"

argv = sys.argv[sys.argv.index("--") + 1:]
RIG, CLOTHES, OUT = argv[0], argv[1], argv[2]
GAME_MALE_H = float(argv[3]) if len(argv) > 3 else 1.5

bpy.ops.wm.open_mainfile(filepath=RIG)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
body = next(o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() == arm)
with bpy.data.libraries.load(CLOTHES, link=False) as (src, dst):
    dst.objects = [n for n in src.objects if any(n.startswith(k) for k in MASK_BITS)]
garments = []
for ob in dst.objects:
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = arm
    for m in ob.modifiers:
        if m.type == "ARMATURE":
            m.object = arm
    garments.append(ob)

linen_cape.relaxed_pose(arm, True)
dg = bpy.context.evaluated_depsgraph_get()
ev = body.evaluated_get(dg)
me = ev.to_mesh()
pos = [v.co.copy() for v in me.vertices]
nor = [v.normal.copy() for v in me.vertices]
ev.to_mesh_clear()
eye_mats = {i for i, m in enumerate(body.data.materials) if m and "eye" in m.name.lower()}
eye_verts = set()
for p in body.data.polygons:
    if p.material_index in eye_mats:
        eye_verts.update(p.vertices)
nbrs = [[] for _ in body.data.vertices]
for e in body.data.edges:
    a, b = e.vertices
    nbrs[a].append(b)
    nbrs[b].append(a)


def covered_by(ob, gap):
    e = ob.evaluated_get(dg)
    m = e.to_mesh()
    bm = bmesh.new()
    bm.from_mesh(m)
    bvh = BVHTree.FromBMesh(bm)
    bm.free()
    e.to_mesh_clear()
    hit = set()
    for i, (p, n) in enumerate(zip(pos, nor)):
        if i in eye_verts:
            continue
        loc, _, _, d = bvh.ray_cast(p + n * 1e-4, n, gap)
        if loc is not None:
            hit.add(i)
    for _ in range(ERODE):
        hit = {i for i in hit if all(j in hit for j in nbrs[i])}
    return hit


bits = [0] * len(pos)
for key, bit in MASK_BITS.items():
    obs = [o for o in garments if o.name.startswith(key)]
    if not obs:
        print("no garment", key)
        continue
    sets = [covered_by(o, MAX_GAP.get(key, DEFAULT_GAP)) for o in obs]
    cov = set.intersection(*sets)
    for i in cov:
        bits[i] |= 1 << bit
    print(f"{key}: bit {bit}, {len(cov)} of {len(pos)} vertices")
linen_cape.relaxed_pose(arm, False)

for o in garments:
    me_ = o.data
    bpy.data.objects.remove(o)
    bpy.data.meshes.remove(me_)
for a in [a for a in bpy.data.armatures if a != arm.data]:
    for o in [o for o in bpy.data.objects if o.data == a]:
        bpy.data.objects.remove(o)
    bpy.data.armatures.remove(a)
bpy.data.orphans_purge(do_recursive=True)
mesh = body.data
if ATTR in mesh.color_attributes:
    mesh.color_attributes.remove(mesh.color_attributes[ATTR])
attr = mesh.color_attributes.new(ATTR, "FLOAT_COLOR", "POINT")
for i, b in enumerate(bits):
    attr.data[i].color = (1 - (b & 255) / 255, 1 - ((b >> 8) & 255) / 255, 1 - ((b >> 16) & 255) / 255, 1.0)
mesh.color_attributes.active_color = attr
mesh.color_attributes.render_color_index = mesh.color_attributes.find(ATTR)
bpy.ops.wm.save_as_mainfile(filepath=RIG)

s = GAME_MALE_H / 1.80
arm.scale = (s, s, s)
bpy.ops.object.select_all(action="DESELECT")
arm.select_set(True)
body.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True,
                          export_skins=True, export_animations=False, export_apply=False,
                          export_yup=True, export_vertex_color="ACTIVE",
                          export_active_vertex_color_when_no_material=True)
print("wrote", OUT, round(os.path.getsize(OUT) / 1024), "KB")
