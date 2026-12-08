class_name WeaponData
extends ItemData
## Stats for one weapon (fists, sword, dagger, spear, and later maces).
##
## Pure data, edited in the Inspector. WeaponComponent turns it into hits.
## Damage type: NORMAL for fists/swords/daggers, PIERCE for spears, BLUNT for
## maces. Blunt weapons stun by default, so set stun_duration above 0.

enum ParryMode {
	## Only a perfect parry works (fists).
	PERFECT_ONLY,
	## Normal and perfect parries both work.
	NORMAL_AND_PERFECT,
}

enum WeaponType {
	LEGACY = -1,
	GLAIVE = 0,
	SPEAR,
	ONE_HANDED_SWORD,
	DAGGER,
	TWO_HANDED_SWORD,
	AXE,
	TWO_HANDED_AXE,
	BLUNT,
	TWO_HANDED_BLUNT,
}

const MIN_MODEL_SCALE := 0.001
const MAX_MODEL_SCALE := 100.0

## Legacy resources keep their authored combat setup until explicitly retyped.
@export var weapon_type: WeaponType = WeaponType.LEGACY

## Set by Weapon Intake when this resource is published to the catalog.
@export_storage var intake_published: bool = false

@export_group("Damage")
@export var base_damage: float = 10.0
@export var damage_type: DamageType.Kind = DamageType.Kind.NORMAL
@export var armor_penetration: float = 0.0
@export var heavy_damage_multiplier: float = 1.75
@export var stun_duration: float = 0.0
@export var heavy_stun_duration: float = 0.0
@export var knockback: float = 1.0
@export var heavy_knockback: float = 3.0
## Reach (metres from the wielder's centre): how close NPCs close in before
## swinging, and the radius of an area strike when the weapon can't be
## tracked (no model or strike_bones). A tracked swing hurts only what its
## blade touches; keep this near the distance its attacks connect at
## (tools/godot/probe_weapon_contact.gd measures it).
@export var hit_radius: float = 1.2
## Width of the swing in front of the wielder, in degrees: the NPCs' aim
## and the area strike's arc.
@export_range(10.0, 360.0) var hit_arc_degrees: float = 120.0

@export_group("Contact")
## Where the striking part of the blade begins, metres along the model's +Y
## from the grip (the guard of a sword, the head of a spear). Only this part
## to the tip hurts (HitboxComponent sweeps it every physics frame).
@export var blade_start: float = 0.12
## Where it ends (the tip), metres along +Y. 0 = the top of the model.
@export var blade_end: float = 0.0
## Without a model (fists): the bones that strike, each from its joint
## [member bone_strike_length] metres along the bone (knuckles past the hand).
## Empty with no model: nothing to track, the swing is an area strike
## (hit_radius and hit_arc_degrees).
@export var strike_bones: Array[StringName] = []
@export var bone_strike_length: float = 0.12

@export_group("Impact")
## Seconds both bodies freeze when a light / heavy blow connects
## (CombatHitStop: only attacker and victim, 60-100 ms reads as weight).
@export_range(0.0, 0.15, 0.005) var light_hit_stop: float = 0.07
@export_range(0.0, 0.15, 0.005) var heavy_hit_stop: float = 0.1
## Clock speed of the two bodies during the freeze.
@export_range(0.02, 0.05, 0.005) var hit_stop_scale: float = 0.03

@export_group("Stamina")
@export var light_stamina_cost: float = 10.0
@export var heavy_stamina_cost: float = 25.0
## Cost multiplier when the wielder lacks this weapon's skill.
@export var unskilled_stamina_multiplier: float = 2.0
## Skill that removes the unskilled penalty (skills arrive after v0).
@export var required_skill: StringName = &""

@export_group("Timing")
## Seconds from a light attack starting to its strike. Short: thrown at once.
@export var light_strike_time: float = 0.14
## Seconds after a light strike before the next attack.
@export var light_recovery: float = 0.4
## Seconds of holding (from the moment the hold turns into a heavy) to reach
## full charge. The heavy can be released at any point and held as long as
## the wielder likes; charge stops growing here (the max charge).
@export var heavy_charge_time: float = 0.6
## How much of the heavy bonus (extra damage, stun, extra knockback) a heavy
## released at zero charge gets; it grows to all of it at full charge.
@export_range(0.0, 1.0) var heavy_min_power: float = 0.4
## Seconds from letting go of a charged heavy to its strike: the swing
## itself, played at the clip's own pace so the blade travels its whole arc
## (0 = strike on release). The blow is committed for that time.
@export var heavy_release_time: float = 0.0
## Seconds after a heavy strike before the next attack.
@export var heavy_recovery: float = 0.5
## Share of the recovery (0..1) after which the next attack (or a dodge)
## may cancel it. Before it the blow's momentum plays out; presses then are
## buffered and fire the moment the window opens.
@export_range(0.0, 1.0, 0.05) var cancel_window: float = 0.55

@export_group("Visuals")
## Ground swoosh drawn over the hit area. Null = no swoosh (fists).
@export var slash_effect: SlashEffectData

@export_group("Model")
## 3D model held in the hand and worn on the body (glTF: grip at the origin,
## blade along +Y, flat of the blade facing +-Z). Null = nothing drawn (fists).
## Set this, not ItemData.model: that one is only the model on the ground or
## a rack, and falls back to this one when left empty.
@export var model_scene: PackedScene
## Uniform size multiplier for the model and its model-space contact points.
@export_range(0.001, 100.0, 0.001, "suffix:×") var model_scale: float = 1.0:
	set(value):
		model_scale = clampf(value, MIN_MODEL_SCALE, MAX_MODEL_SCALE) if is_finite(value) else 1.0
## Scabbard that stays on the body while the weapon is drawn. Optional.
@export var sheath_scene: PackedScene
## Held in both hands, leaving the off hand unavailable for other equipment.
@export var two_handed: bool = false
## Metres along the model's +Y from the main grip to the left hand's grip.
## A nonzero offset locks the left hand to that point on the grip.
@export var support_grip_offset: float = 0.0
## Metres along the model's +Y from its origin to where the main hand holds
## it. Negative slides the hand toward the butt: a halberd is held near its
## end, so the shaft behind the hand stays short and clear of the body.
@export var grip_offset: float = 0.0
## Bone the weapon is held by (Godot humanoid bone name).
@export var hand_bone: StringName = &"RightHand"
## Grip position in hand space, metres: x along the hand toward the fingers,
## y toward the character's front (the thumb side in the T-pose), z = x cross
## y (up in the T-pose). The weapon's +Y points along hand-space y.
@export var hand_position: Vector3 = Vector3(0.06, 0.0, -0.008)
## Extra turn of the weapon in hand space, degrees (Godot YXZ order).
@export var hand_rotation_degrees: Vector3 = Vector3.ZERO
## Bone the scabbard (or the bare weapon, when there is no scabbard) hangs from.
@export var holster_bone: StringName = &"Hips"
## Scabbard position from the holster bone, metres, in the character's own
## axes: x to its left, y up, z to its front.
@export var holster_position: Vector3 = Vector3.ZERO
## Scabbard turn in the character's axes, degrees (Godot YXZ order).
@export var holster_rotation_degrees: Vector3 = Vector3.ZERO
## Where the sheathed weapon sits relative to the scabbard (or to the holster
## point when there is no scabbard).
@export var sheathed_position: Vector3 = Vector3.ZERO
@export var sheathed_rotation_degrees: Vector3 = Vector3.ZERO

@export_group("Animation")
## Clips from VoidData.combat_animations. Empty = no clip (the weapon just
## snaps between body and hand).
@export var draw_clip: StringName
## Seconds into draw_clip when the hand has the weapon off the body. The
## sheathe plays draw_clip backwards, so the weapon goes back on the body at
## (length - draw_grab_time) of the reversed clip.
@export var draw_grab_time: float = 0.12
## Seconds the hand takes to reach the hilt: draw_clip waits on its first
## pose this long while it blends in.
@export var draw_reach_time: float = 0.12
## Played after the reversed draw: the hand letting go of the hilt.
@export var sheathe_release_clip: StringName
## Weapon-arm pose while drawn (looped, over the locomotion).
@export var armed_idle_clip: StringName
## Use the idle clip for the whole body while standing still.
@export var armed_idle_full_body: bool = false
## Drawn, the whole body plays the locomotion's armed set instead (idles and
## jogs made with a one-handed blade in hand: armed_idle, combat_idle,
## armed_jog_*), and armed_idle_clip only marks the weapon as held.
@export var armed_locomotion: bool = false
## Light attacks in order; each press plays the next (the list restarts after
## a short pause).
@export var light_attacks: Array[AttackAnimation] = []
@export var heavy_attack: AttackAnimation
## Optional second heavy, played in turn with heavy_attack (a left hook
## after a right one).
@export var heavy_attack_alt: AttackAnimation
## Whether an off-hand weapon or shield can supply attacks for this weapon.
@export var use_off_hand_attacks: bool = true
## Dual wielding: the attacks played when this weapon is held in the off
## hand alongside a main-hand weapon (both hands strike). Data only for now:
## nothing equips an off-hand weapon or picks these yet.
@export var dual_wield_light_attacks: Array[AttackAnimation] = []
## Off hand (dual wielding): the hand that holds it, the grip there (same
## hand space as hand_position; the right-hand grip mirrored across the
## body) and the scabbard on the other side from the main-hand one. The draw
## plays draw_clip and sheathe_release_clip with "_left" added (mirrored
## copies) when the library has them.
@export var off_hand_bone: StringName = &"LeftHand"
@export var off_hand_position: Vector3 = Vector3(0.077, 0.0, 0.031)
@export var off_hand_rotation_degrees: Vector3 = Vector3(10.0, 180.0, 25.0)
@export var off_hand_holster_position: Vector3 = Vector3.ZERO
@export var off_hand_holster_rotation_degrees: Vector3 = Vector3.ZERO
@export var dual_wield_heavy_attack: AttackAnimation

@export_group("Parry")
@export var parry_mode: ParryMode = ParryMode.NORMAL_AND_PERFECT
## Guard played on a parry press with no shield (empty = the animator's
## default), and the seconds into it where the guard is fully up and held.
@export var parry_clip: StringName
@export var parry_guard_time: float = 0.15
## Seconds after raising the block in which a normal parry counts.
@export var parry_window: float = 0.25
## Seconds after raising the block in which a perfect parry counts.
@export var perfect_parry_window: float = 0.1
## Seconds after a window that parried nothing: open to hits, no attacking
## or parrying. A parry skips it.
@export var parry_recovery: float = 0.35
## Width of the arc in front of the wielder that parries cover, in degrees.
@export_range(10.0, 360.0) var parry_arc_degrees: float = 120.0
## Seconds an attacker stays stunned after this weapon's wielder perfect-
## parries it.
@export var perfect_parry_stun_duration: float = 1.5


func get_world_model() -> PackedScene:
	return model if model != null else model_scene


func get_model_scale_transform() -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE * model_scale), Vector3.ZERO)


func _get_summary() -> String:
	return "Weapon, damage %.0f" % base_damage
