class_name AttackTimingWarper
extends RefCounted
## Shapes an attack clip's pacing into anticipation, strike and recovery,
## whatever pace the source clip (mocap or hand keyed) had. Pure functions:
## CombatAnimator asks it where the clip should be now and plays it there.
##
## A swing has three parts in the clip (AttackAnimation times):
##   anticipation  start_time .. strike_start   the wind-up, at a pace that
##                 fills the weapon's strike time less the strike itself,
##                 ending in a short hold (anticipation_hold) before release
##   strike        strike_start .. contact_time   the active frames, crushed
##                 into strike_frames frames (1-3 at 60 fps): explosive
##   recovery      contact_time .. end_time       the follow-through, fast at
##                 first and settling slowly (recovery_weight), over the
##                 weapon's recovery
## The strike ends exactly when MeleeAttackComponent strikes, so the blade
## is across the target on the frame the hit lands.

const FRAME := 1.0 / 60.0


## Seconds the strike part takes for [param anim].
static func strike_seconds(anim: AttackAnimation) -> float:
	return clampi(anim.strike_frames, 1, 3) * FRAME


## Clip time where the strike part starts (the active frames).
static func get_strike_start(anim: AttackAnimation) -> float:
	if anim.strike_start_time >= 0.0:
		return clampf(anim.strike_start_time, anim.start_time, anim.contact_time)
	# Unset: the last third of the run to contact.
	return lerpf(anim.start_time, anim.contact_time, 2.0 / 3.0)


## Clip time for a light wind-up [param elapsed] seconds into a wind-up of
## [param windup] seconds (the weapon's light_strike_time, already paced).
static func windup_time(anim: AttackAnimation, elapsed: float, windup: float) -> float:
	var strike := minf(strike_seconds(anim), windup)
	var lead := maxf(windup - strike, 0.0)
	var strike_start := get_strike_start(anim)
	if elapsed < lead:
		var moving := lead * (1.0 - clampf(anim.anticipation_hold, 0.0, 0.9))
		var t := clampf(elapsed / maxf(moving, 0.0001), 0.0, 1.0)
		return lerpf(anim.start_time, strike_start, t)
	var s := clampf((elapsed - lead) / maxf(strike, 0.0001), 0.0, 1.0)
	return lerpf(strike_start, anim.contact_time, s)


## Clip time [param elapsed] seconds into a recovery of [param recovery]
## seconds: from contact to end, decelerating (recovery_weight 1 = even
## pace, 2 = fast follow-through that settles slowly).
static func recovery_time(anim: AttackAnimation, elapsed: float, recovery: float) -> float:
	var p := clampf(elapsed / maxf(recovery, 0.0001), 0.0, 1.0)
	var shaped := 1.0 - pow(1.0 - p, maxf(anim.recovery_weight, 0.1))
	return lerpf(anim.contact_time, anim.end_time, shaped)


## Playback speed that brings a clip at [param current] to [param target]
## over the next [param delta] seconds (0 or more: never plays backwards).
static func speed_to(current: float, target: float, delta: float) -> float:
	return maxf((target - current) / maxf(delta, 0.0001), 0.0)
