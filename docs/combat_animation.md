# Grounded combat animation

How attacks, hits and flinches are made to feel heavy and planted, and how to
bring new mocap clips in. The player and every humanoid NPC are the same
`VoidCreature` scene: one skeleton (`%GeneralSkeleton`, Godot's humanoid
profile), one shared `AnimationLibrary`
(`assets/characters/void_creature/animations/combat.tres`), and the same
components. Only the brain (`PlayerController` or `NpcController`) differs,
and a brain only presses buttons.

## The systems

| System | Where | What it does |
| --- | --- | --- |
| Root motion | `PixelModel` (extraction), `RootMotionComponent`, `MovementComponent` | A clip's ground travel moves the body instead of sliding the hips off the collider |
| Hit-stop | `CombatHitStop` (one per body), `CombatReceiver`, `MeleeAttackComponent.impact` | A blow that connects freezes attacker and victim alone for 60-100 ms |
| Timing warper | `AttackTimingWarper`, used by `CombatAnimator` | Anticipation, a 1-3 frame strike, a weighted recovery, whatever the clip's own pace |
| Buffer and cancel | `MeleeAttackComponent` | Committed blows, presses buffered, next attack or dodge in the late recovery |
| Hit reactions | `CombatReceiver` | Directional flinches from the shared library |

### Root motion

- Clips carry their ground travel in one `RootMotion` position track
  (`RootMotionBaker.TRACK`), in the humanoid profile's units (hips height = 1,
  the same units as every retargeted position track).
- `PixelModel` builds a second, tiny `AnimationTree` on the game-world copy of
  the model (`RootMotionTree`) whose library holds the action clips cut down to
  that track, with `root_motion_track = ^"RootMotion"`. It follows
  `play_action` (seek, speed) and is advanced with the other trees. After each
  advance `AnimationTree.get_root_motion_position()` is scaled by the skeleton's
  `motion_scale` and turned by the skeleton's global basis into world metres.
  The model faces where `FacingComponent` aims, so the motion goes where the
  player aims (camera, mouse, stick) or where the NPC's brain aims (its
  target). Nothing in the motion path knows which brain it is.
- Weight: all of it while a full-body action plays standing, none while the
  legs jog or for an upper-body-only action (`hit_knockback`), and
  `AttackAnimation.body_weight` scales it (sword light strikes use 0: their
  feet stay put).
- `RootMotionComponent.apply()` runs at the top of every physics step and
  hands the motion to `MovementComponent` as a velocity; `move_and_slide()`
  moves the body, so walls stop a step like any move. With `stop_at_ledges`
  a step whose landing (plus `ledge_margin`, about the capsule radius) has
  no floor within `ledge_drop` is dropped.
- All AnimationTrees on a `PixelModel` are now advanced by hand
  (`callback_mode_process = MANUAL`, `_advance_trees`) so the model runs on
  its own clock (see hit-stop).

### Hit-stop

- `CombatHitStop.freeze(duration, scale)` sets the body's clock to
  `scale` (clamped 0.02-0.05) for `duration` (capped at 0.15 s), counted in
  real time by the owning `Creature` each physics step. A second freeze only
  lengthens.
- `Creature` reads `get_time_scale()` every step and runs the whole body on
  it: `PixelModel.local_time_scale` (every animation, turn and fade),
  `MovementComponent.time_scale` (the move, root motion included), the attack
  phases and the `CombatAnimator` and `WeaponVisualComponent` timers.
  Nothing touches `Engine.time_scale` or `SceneTree.paused`, so other bodies,
  physics, particles and the camera are unaffected.
- Triggers: `MeleeAttackComponent.impact` (the strike connected and was not
  parried) freezes the attacker; `CombatReceiver` freezes the victim on
  `hit_received`. Both use the HitData's `hit_stop_duration` and
  `hit_stop_scale`, from `WeaponData.light_hit_stop` (0.07 s),
  `heavy_hit_stop` (0.1 s) and `hit_stop_scale` (0.03). Parries freeze both
  duelists (`CombatHitStop.PARRY` 0.08 s, `PERFECT_PARRY` 0.12 s). This
  replaces the old `HitPause`, which slowed the whole game.

### Timing warper

`AttackAnimation` gained `strike_start_time` (where the active frames begin;
-1 = two thirds of the way to contact), `strike_frames` (1-3 at 60 fps),
`anticipation_hold` (share of the wind-up spent holding the cocked pose,
0.15) and `recovery_weight` (2: quick follow-through that settles slowly).
Every frame `CombatAnimator` asks `AttackTimingWarper` where the clip should
be for the attack's phase and plays it there:

- wind-up: `start_time → strike_start_time` over `light_strike_time` minus
  the strike, ending in the hold; then `strike_start_time → contact_time` in
  `strike_frames` frames, landing on contact exactly when the hit lands;
- heavy: charge as before (held pose), then on release to contact in the
  strike frames (at least `release_speed`);
- recovery: `contact_time → end_time` eased by `recovery_weight` over the
  weapon's recovery, never so fast that the action layer starts fading out
  before `end_time`.

### Active frames (weapon contact)

Damage comes from the weapon itself touching a body. Each `AttackAnimation`
marks its active frames in clip time: `active_start_time` (-1 = the strike
start, where the warper's crushed strike begins) to `active_end_time` (-1 =
a third of the way from contact to the end). CombatAnimator watches the
clip and calls `MeleeAttackComponent.begin_active` / `end_active`; the
HitboxComponent sweeps the blade in between (see architecture.md,
HitboxComponent). So the clip, not a timer, decides when the blade hurts,
and a hit lands on the frame the blade reaches the body, which may be a
frame or two before the strike moment. Clips that should hurt earlier or
later (a long follow-through, a lunge) set the two times. The clip also
decides where: the sword's swing A and C sweep the wielder's right half and
end near the aim, so they catch a body at its right flank;
`tools/godot/probe_weapon_contact.gd` prints the reach and sweep of every
attack.

### Buffering and cancel windows

- `MeleeAttackComponent.is_committed()`: a light wind-up and strike, and the
  recovery until `WeaponData.cancel_window` (0.55 of it). A committed blow
  holds the body still (`lock_movement_while_committed`; VoidCreature zeroes
  the move input), so momentum comes from the clip, not the stick.
- Presses during a swing are buffered for `buffer_time` (0.35 s). When the
  cancel window opens a buffered press cuts the rest of the recovery
  (`recovery_canceled`, `chained`) and starts the next attack: a released
  tap is the next light in the combo, a held press charges a heavy. The old
  clip keeps playing until the new one covers it, so blow follows blow
  without passing through idle.
- `try_cancel_recovery()` is the hook for a dodge: true in the window (or
  when idle), false while committed. There is no dodge move in the game yet.

### Hit reactions

`CombatReceiver` (on the hurtbox's `hit_received`) works out which side the
blow came from (`direction_of`, from the source's position against the
facing) and plays `hit_<side>_<high|low>_<light|heavy>`, then
`hit_<side>_<light|heavy>`, then `hit_light` / `hit_heavy`, whichever the
shared library has first. No flinch while blocked, swinging, stunned or
dead. On top of the flinch, `HitRecoilModifier` jolts the spine and head
along the exact line of the blow (and at its height) on every hit, and the
hurtbox's knock-back pushes the body along the same line
(`MovementComponent.push`). `hit_light` and `hit_heavy` carry root motion;
the side and back clips don't (their hips sway out and back), the push moves
the body. `tools/godot/build_hit_react_clips.gd` builds them; review captures
come from `tools/godot/capture_hit_directions.gd`.

## Clips in the library now

| Clip | Root motion | Source |
| --- | --- | --- |
| `hook_punch`, `hook_punch_left` | baked from the hips | UAL2 (CC0) |
| `hook_right`, `hook_left`, `jab_right`, `jab_left`, `fists_guard` | none | authored on the Void rig |
| `sword_heavy` | baked from the hips | UAL2 (CC0) |
| `hit_light`, `hit_heavy` | baked from the hips | Mixamo |
| `hit_<back|left|right>_<light|heavy>` | none | Paragon Crunch (light), Greystone (heavy) (Epic, Unreal EULA) |
| `swipe_*`, `thrust` (no weapon uses them now) | none (`body_weight` 0, feet planted) | hand built |
| `polearm_ready`, `polearm_thrust`, `spear_heavy_thrust`, `halberd_ready`, `halberd_thrust`, `halberd_heavy_sweep` | none | authored on the Void rig by `build_strike_clips.gd` (`-- polearms`): keys place the shaft, then the arms are solved to it and the body is pushed until the shaft clears the torso capsules |
| draw, sheathe, idles, blocks, `hit_knockback` | none | Mixamo / UAL2 |
| `sword_swing_a/b/c`, `sword_shield_heavy`, `shield_guard`, `shield_impact`, `dual_slash/rising/cross`, `stun_wobble` | none | Paragon (Epic, Unreal EULA; see `animations/paragon/license.txt`) |
| `shield_brace`, `shield_brace_impact` | none | Paragon (Greystone); recoil starts and ends in the held brace |
| `sword_overhead`, `fist_hook`, `fist_hook_left` (forward only), `fist_bash` | baked from the hips | Paragon (Epic, Unreal EULA; see `animations/paragon/license.txt`) |

No clip in the repo is from the mocap sets below yet: they need the steps in
the next section, which need a desktop.

## Bringing in mocap (Bandai Namco, CMU, Cascadeur)

### Licences, first

- **Bandai Namco Research Motiondataset** (github.com/BandaiNamcoResearchInc/Bandai-Namco-Research-Motiondataset):
  CC BY-NC 4.0. Fine for a free, non-commercial game with credit; not for a
  game that is sold or monetised. Dataset 1 has the fighting styles.
- **CMU Graphics Lab Motion Capture Database** (and the cgspeed BVH
  conversions): free for any use, including commercial; crediting CMU is
  asked for.
- **Cascadeur**: check the current plan's export terms before shipping.

### CMU clips without Cascadeur (already done)

`tools/mocap/bvh_to_glb.py` turns cgspeed BVH takes straight into a .glb
that Godot imports and retargets with `assets/characters/shared/cmu_bone_map.tres`.
It folds the hip links and `Neck1` into their children and drops the
fingers. Six attacks are in `assets/characters/void_creature/animations/cmu/`:
`cross`, `jab`, `power_cross`, `lunge_punch`, `front_kick` and `roundhouse`
(sources and time spans are in `license.txt` there). They are raw takes: the
hips still travel and each faces where the performer faced. They are not in
the combat library yet. Wiring one in means a `build_ual2_clips.gd`-style
pass: drop the travel into root motion (`RootMotionBaker` HIPS), turn the
clip to face forward, and set `strike_start_time` on its `AttackAnimation`.

    python3 tools/mocap/bvh_to_glb.py --report 135_07.bvh   # find strikes
    python3 tools/mocap/bvh_to_glb.py out.glb kick=135_07.bvh@5.4-7.4

### Bandai Namco clips (non-commercial)

`bvh_to_glb.py --source=bandai` reads dataset 1. Its BVH rest pose is not a
T-pose (every bone lies along its own X axis), so the script rebuilds the rest
as a T-pose from the first frame of each take (`to_tpose`). Forearms, shins,
hands and the head keep their parent's axes, so twist carries through. Six
two-handed sword slashes and a kick are in
`assets/characters/void_creature/animations/bandai/`, retargeted with
`assets/characters/shared/bandai_bone_map.tres`. They are raw takes, like the
CMU ones, and are not in the combat library yet. CC BY-NC 4.0: keep them out
of any commercial build.

### Steps (desktop)

1. Get the BVH files: Bandai Namco dataset 1 (fighting), CMU subjects
   131-135 and 140-144 (cgspeed's BVH conversion).
2. In Cascadeur: import the BVH, retarget it onto the void T-pose rig
   (`characters/void_creature/tpose/void_creature_tpose_body.fbx` in the
   project files, Mixamo bone names), keep one root bone at the floor under
   the hips.
3. Turn on AutoPhysics, let it fix the centre of mass, foot contacts and
   angular momentum, and lock the planted feet. Trim each clip to one action
   (one strike, one flinch); leave the travel in the root bone, not the hips.
4. Export FBX (or glTF), Bake animation on, 30 fps, only the rig, one clip
   per file.
5. Drop the files in `assets/characters/void_creature/animations/mocap/`.
   In each file's import settings: the skeleton's Retarget bone map =
   `assets/characters/shared/humanoid_bone_map.tres` with **Root mapped to
   the exported root bone's name** (Root is empty in the map today: either
   set it in a copy of the map for mocap, or name the root `Root` in
   Cascadeur), Remove Unmapped Bones on, and Save To File for the clip
   (`<name>.res` next to it), loop off. The clip's tracks then target
   `%GeneralSkeleton:<bone>`, `%GeneralSkeleton:Root` included.
6. Bake the root motion (moves the Root bone's ground travel to the
   `RootMotion` track and drops the Root bone, which the void skeleton
   doesn't have):

   ```
   godot --headless --path . -s tools/godot/bake_root_motion.gd -- \
       res://assets/characters/void_creature/animations/mocap/<name>.res --mode=root_bone
   ```

   It prints the net travel and the peak speed; a peak far over 6 (hips
   heights a second) means a jump in the root track.
7. Add the clip to `combat.tres` and point an `AttackAnimation` at it
   (`start_time`, `strike_start_time`, `contact_time`, `end_time`; leave
   `body_weight` at -1 so the legs and the travel play). For flinches, name
   them `hit_<front|back|left|right>_<light|heavy>` and CombatReceiver
   picks them up.
8. Run the tests: `GODOT_BIN=... tools/run_tests.sh`
   (`tests/integration/grounded_combat_test.gd` covers the checks below).

Clips without a root bone whose hips carry the travel (UAL2, Mixamo without
"In Place") bake with `--mode=hips`; `build_ual2_clips.gd` does this for the
clips it builds (`ROOT_MOTION`).

## Verification (tests/integration/grounded_combat_test.gd)

1. Weapon socket: through a charged heavy into a victim (strike, hit-stop and
   root motion) the sword's BoneAttachment3D matches the drawn hand bone every
   frame (2 mm, axes within 2.5°) and the grip never shifts in the hand.
2. Grounded: a heavy flinch with root motion puts every foot (and the hips)
   within 1 cm of where the unbaked clip puts them on the spot, while the
   body really travels; a root-motion lunge stops at a wall (capsule against
   its face) and at a ledge (still on the floor); a committed sword strike
   doesn't slide under walking input.
3. Hit-stop isolation: attacker and victim freeze together at 2-5% for 60-100
   ms; a third body walking past keeps full speed every step; Engine.time_scale
   stays 1 and the tree is never paused. Parries freeze both duelists.
4. Parity: the same light swing from the real `attack` input action on a
   PlayerController body and from an NpcController's brain plays the same
   clip, clip time and travel on every step. The NPC lets go of its move
   input while root motion drives and chases on from where the step left it
   without a jump in speed.
5. Buffering: a press during the active frames doesn't cut the blow, chains
   only once the recovery's cancel window opens, and the next swing blends
   over the last.
