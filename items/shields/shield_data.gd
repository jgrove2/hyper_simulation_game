class_name ShieldData
extends ItemData
## A shield: carried in the off hand, worn on the back while the weapon is
## sheathed. Held up, it takes most of the damage out of hits from the front
## and pays for it in stamina (see OffHandComponent).

@export_group("Model")
## glTF: handle at the origin along +Y, face toward +Z.
@export var model_scene: PackedScene
@export var hand_bone: StringName = &"LeftHand"
## Handle position in hand space (see WeaponData.hand_position: x along the
## hand, y the thumb side, z = x cross y, which is down in the T-pose).
@export var hand_position: Vector3 = Vector3(0.076, 0.0, 0.031)
@export var hand_rotation_degrees: Vector3 = Vector3(0.0, 180.0, 0.0)
@export var holster_bone: StringName = &"UpperChest"
## From the holster bone in the character's axes: x left, y up, z front.
@export var holster_position: Vector3 = Vector3(0.0, 0.0, -0.12)
@export var holster_rotation_degrees: Vector3 = Vector3(0.0, 180.0, 0.0)

@export_group("Block")
## Share of the damage a blocked hit loses.
@export_range(0.0, 1.0) var damage_reduction: float = 0.7
## Width of the protected arc in front of the wielder, for blows without a
## contact point (area strikes). A tracked blade is blocked only by meeting
## the shield itself (ShieldGuard).
@export_range(0.0, 360.0) var block_arc_degrees: float = 120.0
## Stamina spent per point of damage taken out of a hit. What stamina can't
## pay for gets through as damage.
@export var stamina_per_blocked_damage: float = 1.0
## Movement speed while blocking.
@export_range(0.0, 1.0) var move_multiplier: float = 0.6
## Seconds the wielder is stunned when a blocked hit empties their stamina.
@export var guard_break_stun: float = 0.6

## Metres the struck face (ShieldGuard) reaches past the model on every side:
## a blade glancing off the rim counts as blocked.
@export var guard_padding: float = 0.1

@export_group("Animation")
## Guard pose held while blocking (a looping clip).
@export var block_idle_clip: StringName
## Flinch when a hit is blocked. Starts in the guard pose.
@export var block_clip: StringName
## Seconds of block_clip shown before the guard pose comes back.
@export var block_clip_time: float = 0.3
## Heavy attack played instead of the main weapon's while this shield is on
## the arm (the weapon's own heavy may fling the shield arm out). Null keeps
## the weapon's.
@export var heavy_attack: AttackAnimation


func get_world_model() -> PackedScene:
	return model if model != null else model_scene
