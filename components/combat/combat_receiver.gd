class_name CombatReceiver
extends Node
## How a body takes a blow: the impact freeze and the flinch. Shared by the
## player and every humanoid NPC, wired the same way in the one VoidCreature
## scene; HitboxComponent deals, HurtboxComponent resolves damage, this one
## reacts.
##
## On every hit the hurtbox takes (blocked ones too: a shield still jars)
## the body's CombatHitStop freezes for the HitData's hit_stop_duration, the
## same freeze the attacker takes, so both stop together.
## Unless blocked, swinging, stunned or dead it then plays a flinch from the
## shared humanoid AnimationLibrary, picked by where the blow came from
## (the source's position against the body's facing) and how hard it was:
##   hit_<front|back|left|right>_<light|heavy>   when the library has it,
##   hit_<light|heavy>                            otherwise.
## The flinch clips carry root motion (RootMotionBaker), so a heavy blow
## staggers the body back on its own feet rather than sliding it.

signal flinched(direction: Direction, heavy: bool, clip: StringName)

enum Direction { FRONT, BACK, LEFT, RIGHT }

const DIRECTION_NAMES: Array[String] = ["front", "back", "left", "right"]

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
## Clip name prefix and the fallbacks without a direction.
@export var clip_prefix: String = "hit_"
@export var light_clip: StringName = &"hit_light"
@export var heavy_clip: StringName = &"hit_heavy"
## Playback speed of flinches (the source clips are slow for game use).
@export var reaction_speed: float = 1.6
@export var fade_in: float = 0.05
@export var fade_out: float = 0.2

## The last flinch's clip ("" when none played).
var last_clip: StringName = &""


func _ready() -> void:
	if hurtbox != null:
		hurtbox.hit_received.connect(_on_hit_received)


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


## The flinch clip for a blow from [param direction], or "" when the model
## has none.
func pick_clip(direction: Direction, heavy: bool) -> StringName:
	if model == null:
		return &""
	var weight := "heavy" if heavy else "light"
	var directional := StringName(clip_prefix + DIRECTION_NAMES[direction] + "_" + weight)
	if model.has_action(directional):
		return directional
	var plain := heavy_clip if heavy else light_clip
	return plain if model.has_action(plain) else &""


## Side the blow [param hit] lands on (FRONT without a source or facing).
func get_direction(hit: HitData) -> Direction:
	var source := hit.source as Node3D if hit != null else null
	if source == null or body == null or facing == null:
		return Direction.FRONT
	return direction_of(body.global_position, facing.aim_vector, source.global_position)


func _on_hit_received(hit: HitData, _damage: float) -> void:
	if hit == null:
		return
	if hit_stop != null:
		hit_stop.freeze(hit.hit_stop_duration, hit.hit_stop_scale)
	if model == null or hit.blocked:
		return
	if health != null and health.is_dead():
		return
	if attack != null and attack.is_busy():
		return
	if stun != null and stun.is_stunned():
		return
	var direction := get_direction(hit)
	var clip := pick_clip(direction, hit.is_heavy)
	if clip == &"":
		return
	model.play_action(clip, 0.0, reaction_speed, false, fade_in, fade_out)
	last_clip = clip
	flinched.emit(direction, hit.is_heavy, clip)
