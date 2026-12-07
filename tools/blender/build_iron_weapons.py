"""Low-poly iron longsword (+ scabbard) and iron spear for the void creatures (scripted, headless Blender).

Same conventions as build_sword.py: origin at the grip (where the right hand closes), blade or spear head
along +Z (glTF/Godot +Y), flat of the blade facing +-Y (Godot +-Z), edges along +-X. The scabbard's origin
is at its mouth with the body running down -Z; sheathed, the longsword sits in it rotated 180 deg about Y
with its origin at scabbard z=+L_GUARD_BOTTOM*SCALE. The spear has no scabbard: it hangs bare on the back.
Laid out against the 1.85 m mock-up, then scaled by SCALE (0.81) to fit the 1.5 m in-game void creature.
Flat-shaded, one material per colour (PixelModel's toon shader keeps albedo; roughness < 0.4 = glossy).
Iron is a darker, rougher grey than build_sword.py's steel so the two read apart at 128 px.

blender -b -P tools/blender/build_iron_weapons.py -- <longsword_dir> <spear_dir>
  -> <longsword_dir>/iron_longsword.glb, iron_longsword_sheath.glb, source/iron_longsword.blend
  -> <spear_dir>/iron_spear.glb, source/iron_spear.blend
"""
import sys, os, math
import bpy, bmesh
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mesh_kit import script_args, mat, new_obj, loft, ngon, diamond, box, blade_section, tube, export  # noqa: E402

argv = script_args()
LONGSWORD_OUT, SPEAR_OUT = argv[0], argv[1]
SCALE = 0.81

# Longsword layout (mock-up metres, before SCALE): a hand-and-a-half grip, so the origin (the right
# hand) sits near the guard and the grip runs on below it for the left hand.
L_GRIP_TOP = 0.075          # grip from -0.165 to +0.075 below the guard
L_GRIP_BOTTOM = -0.165
L_GUARD_BOTTOM = 0.08       # guard spans 0.08 .. 0.11
L_GUARD_TOP = 0.11
L_BLADE_HALF_W = 0.034
L_BLADE_HALF_T = 0.0085
L_TIP = 1.0

# Spear layout: the origin is where the hand holds it, about 40% up from the butt.
S_BUTT = -0.72
S_SOCKET = 0.86             # socket from 0.86 to 1.0, head from 1.0 to S_TIP
S_TIP = 1.36
S_SHAFT_R = 0.0155


def materials():
    return {
        "iron": mat("iron", (0.36, 0.37, 0.39), 0.38),
        "dark_iron": mat("dark_iron", (0.13, 0.12, 0.15), 0.55),
        "fuller": mat("iron_fuller", (0.17, 0.17, 0.19), 0.42),
        "grip": mat("grip_leather", (0.46, 0.14, 0.025), 0.75),
        "wrap": mat("grip_wrap", (0.1, 0.04, 0.008), 0.8),
        "sheath": mat("sheath_leather", (0.055, 0.03, 0.012), 0.8),
        "ash": mat("ash_wood", (0.42, 0.27, 0.12), 0.85),
    }


def finish(o):
    o.data.transform(Matrix.Scale(SCALE, 4))
    print(o.name, "tris:", sum(len(p.vertices) - 2 for p in o.data.polygons),
          "dims:", tuple(round(v, 3) for v in o.dimensions))


# ---------------------------------------------------------------- longsword
def build_longsword():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    M = materials()
    bm = bmesh.new()
    # blade (iron 0, fuller 3): long, gently tapering lens, fuller down the first two-thirds, then a
    # sharper taper into the point
    loft(bm, [
        (L_GUARD_TOP - 0.005, blade_section(L_BLADE_HALF_W, L_BLADE_HALF_T, 1.0)),
        (0.62, blade_section(L_BLADE_HALF_W * 0.86, L_BLADE_HALF_T, 1.0)),
        (L_TIP - 0.2, blade_section(L_BLADE_HALF_W * 0.7, L_BLADE_HALF_T * 0.95, 0.0)),
        (L_TIP - 0.07, blade_section(L_BLADE_HALF_W * 0.36, L_BLADE_HALF_T * 0.8, 0.0)),
    ], 0, tip=(0, 0, L_TIP))
    for f in bm.faces:
        if all(abs(v.co.x) <= L_BLADE_HALF_W * 0.23 for v in f.verts) and f.calc_center_median().z < 0.72 \
                and all(abs(v.co.y) < L_BLADE_HALF_T * 0.999 for v in f.verts if abs(v.co.x) < L_BLADE_HALF_W * 0.15):
            f.material_index = 3
    # guard (dark iron 1): long straight cross with flared, slightly down-turned ends
    gz = (L_GUARD_BOTTOM + L_GUARD_TOP) / 2
    tube(bm, [(-0.14, 0, gz - 0.01), (-0.12, 0, gz), (0.12, 0, gz), (0.14, 0, gz - 0.01)], 0.0105, 1)
    box(bm, (-0.026, -0.015, L_GUARD_BOTTOM - 0.006), (0.026, 0.015, L_GUARD_TOP + 0.01), 1)
    # grip (leather 2), waisted for two hands, with three dark wrap rings (4)
    loft(bm, [
        (L_GRIP_BOTTOM, ngon(0.017, 0.015, 6)),
        (-0.06, ngon(0.0155, 0.0135, 6)),
        (0.0, ngon(0.018, 0.016, 6)),
        (L_GUARD_BOTTOM - 0.004, ngon(0.016, 0.014, 6)),
    ], 2)
    for zc in (-0.12, -0.045, 0.04):
        loft(bm, [(zc - 0.007, ngon(0.0195, 0.0175, 6)), (zc + 0.007, ngon(0.0195, 0.0175, 6))], 4)
    # wheel pommel (dark iron 1): a flat octagonal disc in the plane of the blade, on a short neck
    loft(bm, [(L_GRIP_BOTTOM - 0.012, ngon(0.012, 0.012, 6)), (L_GRIP_BOTTOM + 0.004, ngon(0.018, 0.016, 6))], 1)
    pz = L_GRIP_BOTTOM - 0.045
    disc = [bm.verts.new((0.036 * math.cos(a), y, pz + 0.036 * math.sin(a)))
            for y in (-0.014, 0.014) for a in (2 * math.pi * (i + 0.5) / 8 for i in range(8))]
    back, front = disc[:8], disc[8:]
    fs = [bm.faces.new(back), bm.faces.new(list(reversed(front)))]
    for i in range(8):
        j = (i + 1) % 8
        fs.append(bm.faces.new((back[i], back[j], front[j], front[i])))
    for f in fs:
        f.material_index = 1
    bm.normal_update()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    sword = new_obj("IronLongsword", bm, [M["iron"], M["dark_iron"], M["grip"], M["fuller"], M["wrap"]])

    # scabbard (origin at the mouth): leather body, iron throat band, a mid band and the chape
    sheath_len = 0.95
    bm = bmesh.new()
    sec = lambda hw, ht: ngon(hw, ht, 6, math.pi / 6)
    loft(bm, [(-0.055, sec(0.048, 0.019)), (0.0, sec(0.05, 0.02))], 1)
    loft(bm, [(-sheath_len + 0.09, sec(0.035, 0.016)), (-0.055, sec(0.046, 0.018))], 0)
    loft(bm, [(-0.3, sec(0.045, 0.0185)), (-0.26, sec(0.046, 0.0188))], 1)
    loft(bm, [(-sheath_len + 0.09, sec(0.038, 0.018))], 1, cap_bottom=False, tip=(0, 0, -sheath_len))
    bm.normal_update()
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    sheath = new_obj("IronLongswordSheath", bm, [M["sheath"], M["dark_iron"]])

    for o in (sword, sheath):
        finish(o)
    os.makedirs(os.path.join(LONGSWORD_OUT, "source"), exist_ok=True)
    export(sword, os.path.join(LONGSWORD_OUT, "iron_longsword.glb"))
    export(sheath, os.path.join(LONGSWORD_OUT, "iron_longsword_sheath.glb"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(LONGSWORD_OUT, "source", "iron_longsword.blend"))


# ---------------------------------------------------------------- spear
def build_spear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    M = materials()
    bm = bmesh.new()
    # shaft (ash 0): octagonal, a touch thicker toward the butt
    loft(bm, [
        (S_BUTT + 0.05, ngon(S_SHAFT_R * 1.1, S_SHAFT_R * 1.1, 8)),
        (0.0, ngon(S_SHAFT_R, S_SHAFT_R, 8)),
        (S_SOCKET + 0.01, ngon(S_SHAFT_R * 0.92, S_SHAFT_R * 0.92, 8)),
    ], 0)
    # leather grip wrap (2) round the hand, edged with two dark rings (4)
    loft(bm, [(-0.11, ngon(0.0185, 0.0185, 8)), (0.11, ngon(0.0185, 0.0185, 8))], 2)
    for zc in (-0.115, 0.115):
        loft(bm, [(zc - 0.008, ngon(0.0205, 0.0205, 8)), (zc + 0.008, ngon(0.0205, 0.0205, 8))], 4)
    # butt spike (dark iron 1): short ferrule closing to a blunt point
    loft(bm, [(S_BUTT + 0.06, ngon(0.019, 0.019, 8)), (S_BUTT + 0.02, ngon(0.018, 0.018, 8))], 1,
         tip=(0, 0, S_BUTT))
    # socket (dark iron 1): a flared cone up from the shaft, with a binding ring at its foot
    loft(bm, [
        (S_SOCKET, ngon(0.02, 0.02, 8)),
        (S_SOCKET + 0.02, ngon(0.019, 0.019, 8)),
        (1.0, ngon(0.013, 0.013, 8)),
    ], 1)
    # head (iron 3): leaf blade, widest a third of the way up, diamond section with a raised midrib
    loft(bm, [
        (0.995, diamond(0.016, 0.012)),
        (1.1, diamond(0.056, 0.013)),
        (1.21, diamond(0.042, 0.011)),
        (S_TIP - 0.04, diamond(0.012, 0.007)),
    ], 3, tip=(0, 0, S_TIP))
    bm.normal_update()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    spear = new_obj("IronSpear", bm, [M["ash"], M["dark_iron"], M["grip"], M["iron"], M["wrap"]])

    finish(spear)
    os.makedirs(os.path.join(SPEAR_OUT, "source"), exist_ok=True)
    export(spear, os.path.join(SPEAR_OUT, "iron_spear.glb"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SPEAR_OUT, "source", "iron_spear.blend"))


build_longsword()
build_spear()
print("done")
