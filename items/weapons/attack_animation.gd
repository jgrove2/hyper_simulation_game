class_name AttackAnimation
extends Resource
## How one attack plays a clip from the creature's action library, and where
## in the clip the blow lands. CombatAnimator stretches the clip so its
## contact frame lines up with the strike MeleeAttackComponent fires.
##
## All times are seconds into the clip.

## Clip name in VoidData.combat_animations (e.g. sword_slash).
@export var clip: StringName
## Seconds the clip blends in over the pose before it (-1 = the animator's
## default, a quick 0.08). A heavy whose clip starts at the top of the
## wind-up uses a long one: the blend is the raise.
@export var fade_in: float = -1.0
## Where playback starts (skips a slow lead-in).
@export var start_time: float = 0.0
## Heavy only: the wind-up pose held while charging (0 = contact_time).
## Charging plays start_time..hold_time over the weapon's heavy_charge_time.
@export var hold_time: float = 0.0
## The frame the blade (or fist) is across the target. Plays on the strike.
@export var contact_time: float = 0.5
## Where the follow-through ends; the clip fades out from here.
@export var end_time: float = 1.0
## Where the active frames begin: from here to contact_time is crushed into
## strike_frames frames (AttackTimingWarper). -1 = two thirds of the way from
## start_time to contact_time.
@export var strike_start_time: float = -1.0
## The weapon's active frames: from here to [member active_end_time] the
## blade (or fist) hurts what it touches (HitboxComponent sweeps it).
## -1 = from strike_start_time (the wind-up before it is harmless).
@export var active_start_time: float = -1.0
## Where the active frames end, in the follow-through. -1 = a third of the
## way from contact_time to end_time.
@export var active_end_time: float = -1.0
## Frames (at 60 fps) the strike from strike_start_time to contact takes.
@export_range(1, 3) var strike_frames: int = 2
## Share of the anticipation spent holding the cocked pose just before the
## strike (a beat of stillness sells the release).
@export_range(0.0, 0.9, 0.05) var anticipation_hold: float = 0.15
## How the follow-through settles: 1 = even pace, 2 = quick then slow and
## weighted, 3 = heavier still.
@export_range(1.0, 4.0, 0.1) var recovery_weight: float = 2.0
## Heavy only: playback speed from the held pose to contact after release
## (the hit itself lands on release).
@export var release_speed: float = 3.0
## Extra turn of the weapon in the hand during this attack, degrees (Godot YXZ
## order, weapon space: blade +Y). -90 on z points the blade along the forearm.
@export var grip_rotation_degrees: Vector3 = Vector3.ZERO
## Optional pair of striking points in weapon model space. Empty uses the
## weapon's default blade segment along +Y.
@export var blade_segment: PackedVector3Array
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
## Where on the target this blow lands: high (head: hooks, overhead chops),
## mid (body) or low (legs, gut). The victim's flinch follows it.
@export var hit_height: HitData.Height = HitData.Height.MID
## The swing crosses left to right (a backhand). Unused while the
## ground slash is switched off; kept for when it comes back.
@export var mirror_slash: bool = false


## Clip time where the weapon goes live (see [member active_start_time]).
func get_active_start() -> float:
	if active_start_time >= 0.0:
		return active_start_time
	return AttackTimingWarper.get_strike_start(self)


## Clip time where it stops hurting (see [member active_end_time]).
func get_active_end() -> float:
	if active_end_time >= 0.0:
		return maxf(active_end_time, get_active_start())
	return lerpf(contact_time, end_time, 1.0 / 3.0)
