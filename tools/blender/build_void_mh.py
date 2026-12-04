"""Generic void male / female from the MakeHuman CC0 base mesh.

The body shape comes from MakeHuman's own CC0 macro targets (gender / muscle / weight / ethnic blend),
so proportions are anatomically correct. We keep only the skin ('body' group) plus the eyeball
helpers (turned into glowing violet eyes), build a Mixamo-named skeleton from MakeHuman's joint
helpers, bind with bone heat, then straighten the arms into a T-pose and make that the rest pose,
matching tools/blender/rig_void_creature.py.

python build_void_mh.py -- <makehuman/data dir> <out_dir> <male|female> [muscle=0.5] [weight=0.5] [game_male_h=1.5]

Writes: void_<sex>.glb (rigged, game scale), void_<sex>_tpose.fbx (unrigged T-pose for Mixamo),
        void_<sex>_rigged.blend (source, real size: male 1.80 m, female 1.70 m).
"""
import sys, os, math, re
import bpy, bmesh
import numpy as np
from mathutils import Vector, Matrix, Quaternion

argv = sys.argv[sys.argv.index("--") + 1:]
MH, OUT, SEX = argv[0], argv[1], argv[2]
MUSCLE = float(argv[3]) if len(argv) > 3 else 0.5
WEIGHT = float(argv[4]) if len(argv) > 4 else 0.5
GAME_MALE_H = float(argv[5]) if len(argv) > 5 else 1.5
F = SEX == "female"; NAME = f"void_{SEX}"
REAL_H = 1.70 if F else 1.80
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ---------------------------------------------------------------- base mesh
verts, groups, cur = [], {}, None
for line in open(os.path.join(MH, "3dobjs", "base.obj")):
    if line.startswith("v "):
        verts.append([float(t) for t in line.split()[1:4]])
    elif line.startswith("g "):
        cur = line.split()[1]; groups.setdefault(cur, [])
    elif line.startswith("f "):
        groups[cur].append([int(t.split("/")[0]) - 1 for t in line.split()[1:]])
V = np.array(verts, dtype=np.float64)

def target(rel, w):
    if w <= 0: return
    p = os.path.join(MH, "targets", rel)
    for line in open(p):
        if line[:1].isdigit():
            i, dx, dy, dz = line.split(); V[int(i)] += w * np.array([float(dx), float(dy), float(dz)])

# MakeHuman macro model: young adult, chosen gender; muscle/weight interpolate min-average-max.
g = "female" if F else "male"
def tri(v):   # value 0..1 -> weights of (min, average, max)
    return {"min": max(0, 1 - v * 2), "average": 1 - abs(v - 0.5) * 2, "max": max(0, v * 2 - 1)}
mw, ww = tri(MUSCLE), tri(WEIGHT)
for m, a in mw.items():
    for w, b in ww.items():
        target(f"macrodetails/universal-{g}-young-{m}muscle-{w}weight.target", a * b)
        target(f"macrodetails/proportions/{g}-young-{m}muscle-{w}weight-idealproportions.target", a * b * 0.6)
for race in ("african", "asian", "caucasian"):
    target(f"macrodetails/{race}-{g}-young.target", 1 / 3)

def centroid(grp):
    idx = sorted({i for f in groups[grp] for i in f}); return V[idx].mean(axis=0)

# MakeHuman: decimetres, Y up, facing +Z.  Blender: metres, Z up, facing -Y.
def conv(p): return Vector((p[0], -p[2], p[1]))
body_faces = groups["body"]
used = sorted({i for f in body_faces for i in f})
remap = {o: n for n, o in enumerate(used)}
pts = [conv(V[i]) for i in used]
zmin = min(p.z for p in pts); zmax = max(p.z for p in pts)
S = REAL_H / (zmax - zmin)
def W(p): v = conv(p) if not isinstance(p, Vector) else p; return Vector((v.x * S, v.y * S, (v.z - zmin) * S))

me = bpy.data.meshes.new("Body")
me.from_pydata([W(conv(V[i])) for i in used], [], [[remap[i] for i in f] for f in body_faces]); me.update()
body = bpy.data.objects.new("Body", me); scene.collection.objects.link(body)
for p in me.polygons: p.use_smooth = True

# glowing eyes from the eyeball helpers
eyes = []
for side in ("l", "r"):
    fs = groups[f"helper-{side}-eye"]; u = sorted({i for f in fs for i in f}); rm = {o: n for n, o in enumerate(u)}
    em = bpy.data.meshes.new(f"eye_{side}")
    em.from_pydata([W(conv(V[i])) for i in u], [], [[rm[i] for i in f] for f in fs]); em.update()
    eo = bpy.data.objects.new(f"eye_{side}", em); scene.collection.objects.link(eo)
    for p in em.polygons: p.use_smooth = True
    eyes.append(eo)

J = {k[6:]: W(conv(centroid(k))) for k in groups if k.startswith("joint-")}

# ---------------------------------------------------------------- materials
def srgb(h):
    h = h.lstrip("#"); c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple([((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c] + [1])
def pbr(name, color, rough, emit=None, strength=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = srgb(color); b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = 0.35
    if emit:
        b.inputs["Emission Color"].default_value = srgb(emit); b.inputs["Emission Strength"].default_value = strength
    m.diffuse_color = srgb(color); return m
body.data.materials.append(pbr("void_skin", "#16062a", 0.55))
eye_mat = pbr("void_eye", "#c870ff", 0.2, "#b44dff", 4.0)
for e in eyes: e.data.materials.append(eye_mat)

# ---------------------------------------------------------------- skeleton from the joint helpers
PFX = "mixamorig:"
def mid(a, b, t=0.5): return J[a].lerp(J[b], t)
hips = J["pelvis"]; s1, s2, s3, s4 = J["spine-4"], J["spine-3"], J["spine-2"], J["spine-1"]   # spine-4 lowest
neck, head = J["neck"], J["head"]
top_z = REAL_H
bones = [
    ("Hips", hips, s1, None),
    ("Spine", s1, s2, "Hips"),
    ("Spine1", s2, s3, "Spine"),
    ("Spine2", s3, neck, "Spine1"),
    ("Neck", neck, head, "Spine2"),
    ("Head", head, Vector((head.x, head.y, top_z)), "Neck"),
    ("HeadTop_End", Vector((head.x, head.y, top_z)), Vector((head.x, head.y, top_z + 0.08)), "Head"),
]
for side, L in (("l", "Left"), ("r", "Right")):
    j = lambda n: J[f"{side}-{n}"]
    hand_end = j("hand").lerp(j("hand-3"), 1.0)
    fing = j("hand-3") + (j("hand-3") - j("hand")).normalized() * 0.07
    bones += [
        (L + "Shoulder", j("clavicle"), j("shoulder"), "Spine2"),
        (L + "Arm", j("shoulder"), j("elbow"), L + "Shoulder"),
        (L + "ForeArm", j("elbow"), j("hand"), L + "Arm"),
        (L + "Hand", j("hand"), j("hand-3"), L + "ForeArm"),
        (L + "HandMiddle1", j("hand-3"), j("hand-3").lerp(fing, 0.5), L + "Hand"),
        (L + "HandMiddle4", j("hand-3").lerp(fing, 0.5), fing, L + "HandMiddle1"),
        (L + "UpLeg", j("upper-leg"), j("knee"), "Hips"),
        (L + "Leg", j("knee"), j("ankle"), L + "UpLeg"),
        (L + "Foot", j("ankle"), j("foot-1"), L + "Leg"),
        (L + "ToeBase", j("foot-1"), j("foot-2"), L + "Foot"),
        (L + "Toe_End", j("foot-2"), j("foot-2") + (j("foot-2") - j("foot-1")).normalized() * 0.03, L + "ToeBase"),
    ]
arm_data = bpy.data.armatures.new("Armature")
arm = bpy.data.objects.new("Armature", arm_data); scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
eb = arm_data.edit_bones
for name, h, t, parent in bones:
    b = eb.new(PFX + name); b.head, b.tail = h, t
    b.align_roll(Vector((0, -1, 0)) if "Hand" in name or "Arm" in name or "Shoulder" in name else Vector((0, -1, 0)) if abs((t - h).normalized().z) < 0.7 else Vector((0, -1, 0)))
    if parent:
        b.parent = eb[PFX + parent]; b.use_connect = (b.parent.tail - b.head).length < 1e-4
bpy.ops.object.mode_set(mode="OBJECT")
for leaf in ("HeadTop_End", "LeftToe_End", "RightToe_End"):
    arm_data.bones[PFX + leaf].use_deform = False

bpy.ops.object.select_all(action="DESELECT")
body.select_set(True); arm.select_set(True); bpy.context.view_layer.objects.active = arm
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
for e in eyes:
    vg = e.vertex_groups.new(name=PFX + "Head"); vg.add(range(len(e.data.vertices)), 1.0, "REPLACE")
    e.parent = arm; md = e.modifiers.new("Armature", "ARMATURE"); md.object = arm
bad = sum(1 for v in body.data.vertices if sum(gg.weight for gg in v.groups) < 1e-4)
print(NAME, "unweighted verts:", bad, "/", len(body.data.vertices))

# ---------------------------------------------------------------- A-pose -> T-pose, then make it the rest pose
def aim(pb, target):
    bpy.context.view_layer.update()
    cur = (pb.tail - pb.head).normalized()
    w = cur.rotation_difference(Vector(target))
    m3 = pb.matrix.to_3x3().normalized()
    axis_local = (m3.inverted() @ w.axis).normalized()
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = pb.rotation_quaternion @ Quaternion(axis_local, w.angle)
    bpy.context.view_layer.update()
for L, sx in (("Left", 1), ("Right", -1)):
    for b in ("Arm", "ForeArm", "Hand", "HandMiddle1", "HandMiddle4"):
        aim(arm.pose.bones[PFX + L + b], (sx, 0, 0))
dg = bpy.context.evaluated_depsgraph_get()
for o in [body] + eyes:
    ev = o.evaluated_get(dg)
    nm = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
    o.modifiers.clear(); o.data = nm; nm.name = o.name
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="POSE"); bpy.ops.pose.armature_apply(selected=False); bpy.ops.object.mode_set(mode="OBJECT")
for o in [body] + eyes:
    md = o.modifiers.new("Armature", "ARMATURE"); md.object = arm

# unrigged T-pose FBX (Mixamo route)
bpy.ops.object.select_all(action="DESELECT")
for o in [body] + eyes: o.select_set(True)
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, f"{NAME}_tpose.fbx"), use_selection=True, object_types={"MESH"},
                         use_armature_deform_only=True, apply_scale_options="FBX_SCALE_ALL", mesh_smooth_type="FACE")

# join eyes into Body (material slot 1)
bpy.ops.object.select_all(action="DESELECT")
for o in [body] + eyes: o.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()

# finger bones onto the knuckles, hands reweighted (so FistModifier closes the fingers)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rerig_void_hands
rerig_void_hands.rerig(arm, body)
rerig_void_hands.add_thumbs(body, arm)
rerig_void_hands.push_eyes_forward(body)
rerig_void_hands.close_fingers(body, arm)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, f"{NAME}_rigged.blend"))

s = GAME_MALE_H / 1.80
arm.scale = (s, s, s)
bpy.ops.object.select_all(action="DESELECT"); arm.select_set(True); body.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f"{NAME}.glb"), export_format="GLB", use_selection=True,
                          export_skins=True, export_animations=False, export_apply=False, export_yup=True)
print(NAME, "tris", sum(len(p.vertices) - 2 for p in body.data.polygons), "game dims", tuple(round(d, 3) for d in body.dimensions))
