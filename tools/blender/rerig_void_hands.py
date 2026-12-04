"""Moves the void models' finger bones to the knuckles and reweights the hands.

build_void_mh.py placed HandMiddle1 / HandMiddle4 from MakeHuman's "hand-3" joint, which sits
only a few centimetres past the wrist, and bone heat then gave most of the palm to the finger
bones. FistModifier curls those bones, so a fist folded the palm in half instead of closing
the fingers on the hilt. This puts the Hand bone from the wrist to the knuckles, HandMiddle1
from the knuckles to the middle joint and HandMiddle4 from there to the fingertips, and
reweights by distance along the hand: palm and thumb on Hand, the fingers on the finger bones.

It also brings the eyeballs forward until they stand EYE_PROUD (m) out of the closed lids
MakeHuman's skin draws over them (they sat 3.5 mm under it, so the game had to pull the eyes
towards the camera to show them, which showed them through the head from the side).

As a library: rerig(armature, body) on the real-size rig (build_void_mh.py calls it).
As a script, on a saved rig (saves the .blend and writes the game-scale .glb next to it):
    blender -b <void_x_rigged.blend> -P tools/blender/rerig_void_hands.py -- <out.glb> [game_male_h=1.5]
"""
import sys
import bpy
from mathutils import Vector

PFX = "mixamorig:"
KNUCKLE = 0.55      # share of the wrist -> fingertip length where the fingers start
MIDDLE = 0.75       # ... and where the middle finger joint is
BLEND = 0.012       # half width (m) of the weight blend across a joint
EYE_PROUD = 0.004   # how far (m, real size) the eyeballs stand out of the lids


def _ramp(x, edge):
    """0 before edge - BLEND, 1 after edge + BLEND, linear between."""
    return min(1.0, max(0.0, (x - edge + BLEND) / (2 * BLEND)))


def rerig(arm, body):
    groups = {g.name: g for g in body.vertex_groups}
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    layout = {}
    for side, sx in (("Left", 1.0), ("Right", -1.0)):
        hand = eb[PFX + side + "Hand"]
        wrist = hand.head.copy()
        tip = max((v.co.x * sx for v in body.data.vertices), default=0.0)
        length = tip - wrist.x * sx
        knuckle = wrist.x * sx + length * KNUCKLE
        middle = wrist.x * sx + length * MIDDLE
        at = lambda d: Vector((d * sx, wrist.y, wrist.z))
        m1, m4 = eb[PFX + side + "HandMiddle1"], eb[PFX + side + "HandMiddle4"]
        hand.tail = at(knuckle)
        m1.head, m1.tail = at(knuckle), at(middle)
        m4.head, m4.tail = at(middle), at(wrist.x * sx + length * 0.97)
        layout[side] = (sx, wrist.copy(), length, knuckle, middle)
    bpy.ops.object.mode_set(mode="OBJECT")

    hand_bones = ("Hand", "HandMiddle1", "HandMiddle4")
    for side, (sx, wrist, length, knuckle, middle) in layout.items():
        names = [PFX + side + b for b in hand_bones]
        g_hand, g_m1, g_m4 = (groups[n] for n in names)
        # Weights near the wrist (forearm blend) stay as bone heat made them.
        start = wrist.x * sx + length * 0.12
        # The thumb sticks out in front of the palm: it stays on the hand.
        thumb_front = wrist.y - length * 0.17
        for g in body.vertex_groups:      # thumb weights are redone by add_thumbs
            if g.name.startswith(PFX + side + "HandThumb"):
                old = [v.index for v in body.data.vertices
                       if any(e.group == g.index for e in v.groups)]
                g_hand.add(old, 1.0, "REPLACE")
                g.remove(old)
        moved = thumbs = fixed = 0
        for v in body.data.vertices:
            d = v.co.x * sx
            if abs(v.co.z - wrist.z) > length * 0.6:
                continue
            if d < start:
                # Wrist verts keep bone heat's forearm/hand blend, but any
                # finger weight there (from when the finger bones sat by the
                # wrist) goes to the hand: the fingers now curl from the
                # knuckles and would tear the wrist.
                extra = 0.0
                for g in list(v.groups):
                    name = body.vertex_groups[g.group].name
                    if name in names[1:] and g.weight > 0.0:
                        extra += g.weight
                        body.vertex_groups[g.group].remove([v.index])
                if extra > 0.0:
                    current = next((g.weight for g in v.groups if g.group == g_hand.index), 0.0)
                    g_hand.add([v.index], current + extra, "REPLACE")
                    fixed += 1
                continue
            for g in list(v.groups):
                if body.vertex_groups[g.group].name in names or g.weight <= 0.0:
                    body.vertex_groups[g.group].remove([v.index])
            if v.co.y < thumb_front:
                g_hand.add([v.index], 1.0, "REPLACE"); thumbs += 1
                continue
            a = _ramp(d, knuckle)          # 0 palm .. 1 finger
            b = _ramp(d, middle)           # 0 first half .. 1 outer half of the finger
            w = {g_hand: 1.0 - a, g_m1: a * (1.0 - b), g_m4: a * b}
            for g, weight in w.items():
                if weight > 1e-4:
                    g.add([v.index], weight, "REPLACE")
            moved += 1
        print(f"{side}: wrist {wrist.x:.3f} length {length:.3f} knuckle {knuckle * sx:.3f}"
              f" middle {middle * sx:.3f}; reweighted {moved} verts, {thumbs} thumb verts,"
              f" {fixed} wrist verts off the finger bones")


FINGER_SQUEEZE = 0.3  # how much of the finger spread to close up at the fingertips


def close_fingers(body, arm):
    """Draws the fingers in towards the middle finger, more towards the tips (MakeHuman's hand
    is splayed: gaps between the fingers). The thumb stays. Runs once per .blend (marks it)."""
    if body.get("fingers_closed"):
        return
    me = body.data
    for side, sx in (("Left", 1.0), ("Right", -1.0)):
        hand = arm.data.bones[PFX + side + "Hand"]
        wrist = hand.head_local
        knuckle = hand.tail_local.x * sx
        tip = max(v.co.x * sx for v in me.vertices)
        thumb_front = wrist.y - (tip - wrist.x * sx) * 0.17
        moved = 0
        for v in me.vertices:
            d = v.co.x * sx
            if d <= knuckle - 0.01 or abs(v.co.z - wrist.z) > 0.12 or v.co.y < thumb_front:
                continue
            t = min(1.0, max(0.0, (d - knuckle + 0.01) / (tip - knuckle + 0.01)))
            v.co.y = wrist.y + (v.co.y - wrist.y) * (1.0 - FINGER_SQUEEZE * t)
            moved += 1
        print(f"{side}: drew in {moved} finger verts")
    me.update()
    body["fingers_closed"] = True


def add_thumbs(body, arm):
    """Gives each thumb two bones (HandThumb1 base to middle joint, HandThumb2 to the tip), so
    FistModifier can wrap it round a hilt; it used to be part of the Hand and stick out.
    Run after rerig (which puts all thumb verts on the Hand). Safe to run again."""
    bpy.context.view_layer.objects.active = arm
    plan = {}
    for side, sx in (("Left", 1.0), ("Right", -1.0)):
        hand = arm.data.bones[PFX + side + "Hand"]
        wrist = hand.head_local.copy()
        length = max(v.co.x * sx for v in body.data.vertices) - wrist.x * sx
        front = wrist.y - length * 0.17
        thumb = [v for v in body.data.vertices
                 if v.co.x * sx > wrist.x * sx + length * 0.12 and v.co.y < front
                 and abs(v.co.z - wrist.z) < length * 0.6]
        tip = max((v.co for v in thumb), key=lambda c: (c - wrist).length).copy()
        base = wrist + Vector((sx * length * 0.14, -length * 0.11, -length * 0.04))
        plan[side] = (base, tip, [v.index for v in thumb])
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for side, (base, tip, _) in plan.items():
        mid = base.lerp(tip, 0.55)
        for name, head, tail, parent in (("HandThumb1", base, mid, "Hand"),
                                         ("HandThumb2", mid, tip, "HandThumb1")):
            b = eb.get(PFX + side + name) or eb.new(PFX + side + name)
            b.head, b.tail = head, tail
            b.parent = eb[PFX + side + parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for side, (base, tip, ids) in plan.items():
        groups = [body.vertex_groups.get(PFX + side + n) or body.vertex_groups.new(name=PFX + side + n)
                  for n in ("Hand", "HandThumb1", "HandThumb2")]
        g_hand, g_1, g_2 = groups
        axis = tip - base
        for i in ids:
            t = (body.data.vertices[i].co - base).dot(axis) / axis.length_squared
            a = min(1.0, max(0.0, t / 0.35))            # 0 palm .. 1 thumb
            b = min(1.0, max(0.0, (t - 0.45) / 0.2))    # 0 first bone .. 1 second
            for g in groups:
                g.remove([i])
            for g, weight in ((g_hand, 1.0 - a), (g_1, a * (1.0 - b)), (g_2, a * b)):
                if weight > 1e-4:
                    g.add([i], weight, "REPLACE")
        print(f"{side}: thumb bones, {len(ids)} verts")


def push_eyes_forward(body):
    """Moves each eyeball along the face's front (-Y) so its front stands EYE_PROUD out of the
    skin over it. Idempotent."""
    me = body.data
    slots = [i for i, s in enumerate(body.material_slots) if s.material and s.material.name.startswith("void_eye")]
    if not slots:
        return
    eye_v, skin_v = set(), set()
    for p in me.polygons:
        (eye_v if p.material_index in slots else skin_v).update(p.vertices)
    for side in (1, -1):
        ids = [i for i in eye_v if me.vertices[i].co.x * side > 0]
        if not ids:
            continue
        cos = [me.vertices[i].co for i in ids]
        cx = sum(c.x for c in cos) / len(cos); cy = sum(c.y for c in cos) / len(cos)
        cz = sum(c.z for c in cos) / len(cos)
        r = max(abs(c.x - cx) for c in cos)
        front = min(c.y for c in cos)
        over = [me.vertices[i].co.y for i in skin_v
                if abs(me.vertices[i].co.x - cx) < r * 0.5 and abs(me.vertices[i].co.z - cz) < r * 0.5
                and me.vertices[i].co.y < cy]
        if not over:
            continue
        shift = front - (min(over) - EYE_PROUD)   # > 0: move forward (-Y) by this much
        for i in ids:
            me.vertices[i].co.y -= shift
        print(f"eye {side:+d}: moved forward {shift * 1000:.1f} mm")
    me.update()


def export_game_glb(arm, body, path, game_male_h=1.5):
    s = game_male_h / 1.80
    arm.scale = (s, s, s)
    bpy.ops.object.select_all(action="DESELECT"); arm.select_set(True); body.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_skins=True, export_animations=False, export_apply=False,
                              export_yup=True)


if __name__ == "__main__" and "--" in sys.argv:
    argv = sys.argv[sys.argv.index("--") + 1:]
    arm, body = bpy.data.objects["Armature"], bpy.data.objects["Body"]
    rerig(arm, body)
    add_thumbs(body, arm)
    push_eyes_forward(body)
    close_fingers(body, arm)
    bpy.ops.wm.save_mainfile()
    export_game_glb(arm, body, argv[0], float(argv[1]) if len(argv) > 1 else 1.5)
