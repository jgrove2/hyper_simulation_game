class_name VoidData
extends CreatureData
## Tuning for one kind of void creature (the player, a training dummy, later
## enemies). Everything a creature has plus the void bits.

@export_group("Void")
## Ground ring with facing nub. On for the player, off for NPCs.
@export var show_facing_indicator: bool = false
## Rigged model (Mixamo bone names). Every void uses the same rig, so
## animations made for one play on all of them. Default void_male.glb;
## void_female.glb is the female body (generic_void_female.tres).
@export
var model_scene: PackedScene = preload("res://assets/characters/void_creature/void_male.glb")
## Idle and jog clips (Mixamo, retargeted to Godot's humanoid skeleton).
## Keys: idle, jog_forward, jog_backward, jog_left, jog_right.
@export var locomotion: AnimationLibrary = preload(
	"res://assets/characters/void_creature/animations/locomotion.tres"
)
## One-off clips over the locomotion: weapon draws, attacks, hit reactions
## (Mixamo, same retargeting). Weapons name their clips from here.
@export var combat_animations: AnimationLibrary = preload(
	"res://assets/characters/void_creature/animations/combat.tres"
)
## Ground speed (m/s) the jog clips show at normal playback; moving faster or
## slower speeds them up or down to keep the feet planted.
@export var jog_animation_speed: float = 2.4
## Resolution of the square pixel-art capture around the character, in
## pixels per side. The capture box is 2.4 m, so 128 px is about 53 px per
## metre (the creature is about 80 px tall). Overrides sprite_pixel_size.
@export_range(16, 512) var capture_pixels: int = 128
## How bright the glowing eyes are (multiplies the model's emission).
@export_range(0.0, 8.0, 0.1) var eye_glow: float = 2.5
## Pixel-art glow that bleeds from the eyes onto the pixels around them
## (0 = none). Off by default: the soft glow below looks cleaner.
@export_range(0.0, 1.0, 0.05) var eye_halo: float = 0.0
## Smooth full-resolution glow drawn over the eyes, outside the pixel art.
@export_range(0.0, 3.0, 0.05) var eye_soft_glow: float = 1.0
## Radius of the soft glow around each eye, in metres.
@export var eye_soft_glow_radius: float = 0.08
## Pixel art or not: OFF (drawn straight into the scene, the default),
## FULL (pixel art) or SILHOUETTE (pixel-art outline, the void skin's mist
## at full resolution). See PixelModel.PixelMode.
@export var pixel_mode: PixelModel.PixelMode = PixelModel.PixelMode.OFF
## How far past white the eyes go so the scene's glow blooms them (1 = none).
@export_range(1.0, 8.0, 0.1) var eye_bloom: float = 2.0

@export_subgroup("Void skin")
## The skin reflects no light: near black, a thin rim glow on the
## silhouette, and inside a drifting mist with specks fixed on screen.
## An appearance's skin shade tints the rim.
@export var void_rim_color: Color = Color("8a3cff")
@export_range(0.0, 4.0, 0.05) var void_rim_strength: float = 1.6
## How far in from the silhouette the rim reaches (0..1).
@export_range(0.01, 1.0, 0.01) var void_rim_width: float = 0.5
## Dark violet mist inside the body (0 = none).
@export_range(0.0, 4.0, 0.05) var void_mist_strength: float = 1.0
## Pinprick specks inside the body (0 = none).
@export_range(0.0, 4.0, 0.05) var void_star_density: float = 1.0
## Speed of the mist, specks and rim pulse.
@export_range(0.0, 4.0, 0.05) var void_drift_speed: float = 1.0

@export_group("Void")
## This kind's look: skin shade, eye colour and body shapes ("hair",
## "beard"). Null = the model's own look. A VoidCreature's own
## appearance (one NPC) wins over this.
@export var appearance: VoidAppearance


## Every void has the humanoid skeleton, so they share its ragdoll.
func _init() -> void:
	ragdoll_profile = preload("res://assets/characters/shared/humanoid_ragdoll.tres")
