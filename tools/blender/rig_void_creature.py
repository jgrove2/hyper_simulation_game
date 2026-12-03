"""Rig the void creature T-pose with a Mixamo-named skeleton.

blender -b -P tools/blender/rig_void_creature.py -- <in.blend> <out_dir> [height_m]
Writes <out_dir>/void_creature_rigged.blend (source size) and
<out_dir>/void_creature.glb (scaled to height_m, default 1.5).
Bone names match Mixamo ("mixamorig:Hips" ...), so Mixamo clips retarget
onto it in Godot or Blender without a bone map.
"""
import bpy, sys, os
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
src, out_dir = argv[0], argv[1]
target_h = float(argv[2]) if len(argv) > 2 else 1.5
os.makedirs(out_dir, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=src)

body = bpy.data.objects["void_creature_body"]
shorts = bpy.data.objects["void_creature_shorts_leather"]
body.name, shorts.name = "Body", "Shorts"

P = "mixamorig:"
# (name, head, tail, parent). Character faces -Y, its left is +X.
spine = [
    ("Hips", (0, 0, 0.95), (0, 0, 1.05), None),
    ("Spine", (0, 0, 1.05), (0, 0, 1.18), "Hips"),
    ("Spine1", (0, 0, 1.18), (0, 0, 1.30), "Spine"),
    ("Spine2", (0, 0, 1.30), (0, 0, 1.49), "Spine1"),
    ("Neck", (0, 0, 1.49), (0, 0, 1.57), "Spine2"),
    ("Head", (0, 0, 1.57), (0, 0, 1.80), "Neck"),
    ("HeadTop_End", (0, 0, 1.80), (0, 0, 1.88), "Head"),
]
def side(s, sx):
    L = "Left" if sx > 0 else "Right"
    x = lambda v: v * sx
    return [
        (L + "Shoulder", (x(0.05), 0, 1.44), (x(0.19), 0, 1.44), "Spine2"),
        (L + "Arm", (x(0.19), 0, 1.44), (x(0.46), 0, 1.44), L + "Shoulder"),
        (L + "ForeArm", (x(0.46), 0, 1.44), (x(0.72), 0, 1.44), L + "Arm"),
        (L + "Hand", (x(0.72), 0, 1.44), (x(0.80), 0, 1.44), L + "ForeArm"),
        (L + "HandMiddle1", (x(0.80), 0, 1.44), (x(0.86), 0, 1.44), L + "Hand"),
        (L + "HandMiddle4", (x(0.86), 0, 1.44), (x(0.912), 0, 1.44), L + "HandMiddle1"),
        (L + "UpLeg", (x(0.095), 0, 0.92), (x(0.095), 0, 0.49), "Hips"),
        (L + "Leg", (x(0.095), 0, 0.49), (x(0.095), 0, 0.09), L + "UpLeg"),
        (L + "Foot", (x(0.095), 0, 0.09), (x(0.095), -0.10, 0.03), L + "Leg"),
        (L + "ToeBase", (x(0.095), -0.10, 0.03), (x(0.095), -0.17, 0.03), L + "Foot"),
        (L + "Toe_End", (x(0.095), -0.17, 0.03), (x(0.095), -0.20, 0.03), L + "ToeBase"),
    ]
bones = spine + side("L", 1) + side("R", -1)

arm_data = bpy.data.armatures.new("Armature")
arm = bpy.data.objects.new("Armature", arm_data)
bpy.context.scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
eb = arm_data.edit_bones
for name, h, t, parent in bones:
    b = eb.new(P + name)
    b.head, b.tail = Vector(h), Vector(t)
    b.roll = 0.0
    if parent:
        b.parent = eb[P + parent]
        b.use_connect = (b.parent.tail - b.head).length < 1e-4
bpy.ops.object.mode_set(mode="OBJECT")
for leaf in ("HeadTop_End", "LeftToe_End", "RightToe_End", "LeftHandMiddle4", "RightHandMiddle4"):
    arm_data.bones[P + leaf].use_deform = leaf.endswith("HandMiddle4")

def bind(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True); arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    empty = [g.name for g in obj.vertex_groups]
    return len(obj.vertex_groups)

print("body groups", bind(body))
# Shorts copy the body's weights (nearest face) so they follow the hips/legs exactly.
bpy.ops.object.select_all(action="DESELECT")
shorts.select_set(True); arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.parent_set(type="ARMATURE_NAME")
dt = shorts.modifiers.new("wt", "DATA_TRANSFER")
dt.object = body
dt.use_vert_data = True
dt.data_types_verts = {"VGROUP_WEIGHTS"}
dt.vert_mapping = "POLYINTERP_NEAREST"
dt.layers_vgroup_select_src = "ALL"
dt.layers_vgroup_select_dst = "NAME"
bpy.context.view_layer.objects.active = shorts
bpy.ops.object.datalayer_transfer(modifier="wt") if False else None
with bpy.context.temp_override(object=shorts):
    bpy.ops.object.modifier_move_to_index(modifier="wt", index=0)
    bpy.ops.object.modifier_apply(modifier="wt")

# Report vertices left without weights.
for obj in (body, shorts):
    bad = sum(1 for v in obj.data.vertices if sum(g.weight for g in v.groups) < 1e-4)
    print(obj.name, "unweighted verts:", bad, "/", len(obj.data.vertices))

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, "void_creature_rigged.blend"))

# Game copy: scale to target height and apply.
s = target_h / 1.80
arm.scale = (s, s, s)
bpy.ops.object.select_all(action="DESELECT")
arm.select_set(True); body.select_set(True); shorts.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "void_creature.glb"), export_format="GLB",
    use_selection=True, export_skins=True, export_animations=False, export_apply=False,
    export_yup=True)
bpy.ops.export_scene.fbx(filepath=os.path.join(out_dir, "void_creature_rigged_1.8m.fbx"), use_selection=False,
    add_leaf_bones=False, bake_anim=False, object_types={"ARMATURE", "MESH"}) if False else None
print("done")
