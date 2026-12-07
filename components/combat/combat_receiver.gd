class_name CombatReceiver
extends Node
## How a body takes a blow: the impact freeze, the flinch, the recoil and the
## knock-back. Shared by the
## player and every humanoid NPC, wired the same way in the one VoidCreature
## scene; HitboxComponent deals, HurtboxComponent resolves damage, this one
## reacts.
##
## On every hit the hurtbox takes (blocked ones too: a shield still jars)
## the body's CombatHitStop freezes for the HitData's hit_stop_duration, the
## same freeze the attacker takes, so both stop together.
## Everything follows where the blow landed, set against the body's facing:
## for a tracked blow the point the weapon touched (HitData.contact_point),
## else the line from the attacker. A blow from behind throws the body
## forward and one landing on its left throws it to the right, player and
## NPC alike:
## - the flinch (unless blocked, swinging, stunned or dead), from the shared
##   humanoid AnimationLibrary, picked by the side the blow lands on, where
##   on the body ([member HitData.height]) and how hard it was:
##     hit_<side>_<high|low>_<light|heavy>   when the library has it,
##     hit_<side>_<light|heavy>               else,
##     hit_<light|heavy>                      else (the front ones);
## - the recoil (PixelModel.recoil, HitRecoilModifier): the spine and head
##   jolt from the contact into the body at the blow's height (HitData.height,
##   measured at the contact by HitboxComponent), on every hit (less when blocked,
##   swinging or stunned), so the direction shows even over a swing;
## - the knock-back: MovementComponent.push along the attacker's line, by the
##   hurtbox's knocked_back strength (a raised shield already shrank it).
## The hit-stop freeze holds all of it until it ends. No slow motion.

signal flinched(direction: Direction, heavy: bool, clip: StringName)

enum Direction { FRONT, BACK, LEFT, RIGHT }

const DIRECTION_NAMES: Array[String] = ["front", "back", "left", "right"]
## Clip name part per HitData.Height ("" for mid: the plain clips).
const HEIGHT_NAMES: Array[String] = ["", "high", "low"]

@export var hurtbox: HurtboxComponent
@export var hit_stop: CombatHitStop
@export var model: PixelModel
## The body's facing; without it every blow counts as from the front.
@export var facing: FacingComponent
## The body itself (where the blow is measured from).
@export var body: Node3D
## Optional: no flinch over a swing.
@export var attack: MeleeAttackComponent
## Optional: the stagger already shows the hit.
@export var stun: StunComponent
## Optional: dead bodies don't flinch.
@export var health: HealthComponent
## Optional: carries the knock-back.
@export var movement: MovementComponent
## Clip name prefix and the fallbacks without a direction.
@export var clip_prefix: String = "hit_"
@export var light_clip: StringName = &"hit_light"
@export var heavy_clip: StringName = &"hit_heavy"
## Playback speed of flinches (the source clips are slow for game use).
@export var reaction_speed: float = 1.6
@export var fade_in: float = 0.05
@export var fade_out: float = 0.2
@export_group("Knock-back")
## Push speed (m/s) per point of knockback (HitData.knockback after the
## hurtbox's shield cut). MovementComponent.knockback_decay sets how far it
## carries: 2.2 m/s at a decay of 9 is about a quarter of a metre.
@export var knockback_speed: float = 2.2
@export_group("Recoil")
## Recoil strength 0..1 of a light, a heavy and a blocked blow, and the share
## kept while swinging or stunned (the body is busy but still feels it).
@export_range(0.0, 1.0) var light_recoil: float = 0.6
@export_range(0.0, 1.0) var heavy_recoil: float = 1.0
@export_range(0.0, 1.0) var blocked_recoil: float = 0.3
@export_range(0.0, 1.0) var busy_recoil: float = 0.6

## The last flinch's clip ("" when none played).
var last_clip: StringName = &""


func _ready() -> void:
	if hurtbox != null:
		hurtbox.hit_received.connect(_on_hit_received)
		hurtbox.knocked_back.connect(_on_knocked_back)


## Which side of a body at [param origin] facing [param forward] a blow from
## [param source_position] lands on. Ties go to the front and back.
static func direction_of(origin: Vector3, forward: Vector3, source_position: Vector3) -> Direction:
	var to_source := Vector3(source_position.x - origin.x, 0.0, source_position.z - origin.z)
	var ahead := Vector3(forward.x, 0.0, forward.z)
	if to_source.length_squared() < 0.0001 or ahead.length_squared() < 0.0001:
		return Direction.FRONT
	to_source = to_source.normalized()
	ahead = ahead.normalized()
	var along := ahead.dot(to_source)
	# Left of a body facing -Z is -X: forward rotated a quarter turn left.
	var left := Vector3.UP.cross(ahead)
	var side := left.dot(to_source)
	if absf(along) >= absf(side):
		return Direction.FRONT if along >= 0.0 else Direction.BACK
	return Direction.LEFT if side > 0.0 else Direction.RIGHT


## The flinch clip for a blow from [param direction] landing at
## [param height], or "" when the model has none.
func pick_clip(
	direction: Direction, heavy: bool, height: HitData.Height = HitData.Height.MID
) -> StringName:
	if model == null:
		return &""
	var weight := "heavy" if heavy else "light"
	var side := clip_prefix + DIRECTION_NAMES[direction] + "_"
	var names: Array[StringName] = []
	if HEIGHT_NAMES[height] != "":
		names.append(StringName(side + HEIGHT_NAMES[height] + "_" + weight))
	names.append(StringName(side + weight))
	names.append(heavy_clip if heavy else light_clip)
	for clip in names:
		if model.has_action(clip):
			return clip
	return &""


## Flat unit line the blow [param hit] travels along, from its source into
## the body (zero without a source or body).
func get_push_direction(hit: HitData) -> Vector3:
	var source := hit.source as Node3D if hit != null else null
	if source == null or body == null or not source.is_inside_tree() or not body.is_inside_tree():
		return Vector3.ZERO
	var into := body.global_position - source.global_position
	into.y = 0.0
	return into.normalized() if into.length_squared() > 0.0001 else Vector3.ZERO


## Side the blow [param hit] lands on: where the weapon touched the body
## (HitData.contact_point) for a tracked blow, else the side the attacker
## stands on. FRONT without either, or without a facing.
func get_direction(hit: HitData) -> Direction:
	if hit == null or body == null or facing == null:
		return Direction.FRONT
	if hit.has_contact:
		return direction_of(body.global_position, facing.aim_vector, hit.contact_point)
	var source := hit.source as Node3D
	if source == null:
		return Direction.FRONT
	return direction_of(body.global_position, facing.aim_vector, source.global_position)


## Flat unit line the recoil follows: from where the weapon touched into
## the body for a tracked blow, else the push line.
func get_recoil_direction(hit: HitData) -> Vector3:
	if hit != null and hit.has_contact and body != null and body.is_inside_tree():
		var into := body.global_position - hit.contact_point
		into.y = 0.0
		if into.length_squared() > 0.0001:
			return into.normalized()
	return get_push_direction(hit)


func _on_hit_received(hit: HitData, _damage: float) -> void:
	if hit == null:
		return
	if hit_stop != null:
		hit_stop.freeze(hit.hit_stop_duration, hit.hit_stop_scale)
	if model == null:
		return
	if health != null and health.is_dead():
		return
	var busy := (attack != null and attack.is_busy()) or (stun != null and stun.is_stunned())
	_recoil(hit, busy)
	if hit.blocked or busy:
		return
	var direction := get_direction(hit)
	var clip := pick_clip(direction, hit.is_heavy, hit.height)
	if clip == &"":
		return
	model.play_action(clip, 0.0, reaction_speed, false, fade_in, fade_out)
	last_clip = clip
	flinched.emit(direction, hit.is_heavy, clip)


func _recoil(hit: HitData, busy: bool) -> void:
	var push := get_recoil_direction(hit)
	if push == Vector3.ZERO and facing != null:
		# No source: as if from the front.
		push = -Vector3(facing.aim_vector.x, 0.0, facing.aim_vector.z).normalized()
	var strength := heavy_recoil if hit.is_heavy else light_recoil
	if hit.blocked:
		strength = blocked_recoil
	elif busy:
		strength *= busy_recoil
	model.recoil(push, hit.height, strength)


func _on_knocked_back(strength: float, source: Node) -> void:
	if movement == null or strength <= 0.0:
		return
	if health != null and health.is_dead():
		return
	var hit := HitData.new()
	hit.source = source
	movement.push(get_push_direction(hit) * strength * knockback_speed)
