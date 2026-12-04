class_name AttackAnimation
extends Resource
## How one attack plays a clip from the creature's action library, and where
## in the clip the blow lands. CombatAnimator stretches the clip so its
## contact frame lines up with the strike MeleeAttackComponent fires.
##
## All times are seconds into the clip.

## Clip name in VoidData.combat_animations (e.g. sword_slash).
@export var clip: StringName
## Where playback starts (skips a slow lead-in).
@export var start_time: float = 0.0
## Heavy only: the wind-up pose held while charging (0 = contact_time).
## Charging plays start_time..hold_time over the weapon's heavy_charge_time.
@export var hold_time: float = 0.0
## The frame the blade (or fist) is across the target. Plays on the strike.
@export var contact_time: float = 0.5
## Where the follow-through ends; the clip fades out from here.
@export var end_time: float = 1.0
## Heavy only: playback speed from the held pose to contact after release
## (the hit itself lands on release).
@export var release_speed: float = 3.0
## Extra turn of the weapon in the hand during this attack, degrees (Godot YXZ
## order, weapon space: blade +Y). -90 on z points the blade along the forearm.
@export var grip_rotation_degrees: Vector3 = Vector3.ZERO
## How much of the clip's own spine bend plays over the locomotion (see
## PixelModel.action_spine_weight); -1 keeps the model's. 1 for blows that
## bend well forward (the hooks): at the usual 0.6 the chest stays too upright
## and the fist comes up at head height.
@export_range(-1.0, 1.0) var spine_weight: float = -1.0
## How much the clip moves the hips and legs while standing (see
## PixelModel.action_body_weight); -1 keeps the model's. Light strikes
## built from lunges set it low, so the feet only shift into the swing
## instead of dropping into the lunge.
@export_range(-1.0, 1.0) var body_weight: float = -1.0
## The swing crosses left to right (a backhand). Unused while the
## ground slash is switched off; kept for when it comes back.
@export var mirror_slash: bool = false
