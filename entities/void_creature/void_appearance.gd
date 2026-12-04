class_name VoidAppearance
extends Resource
## How one void looks: its skin shade, its eye colour (pixel eyes and soft
## glow) and the body shapes it grows ("hair" on top, "beard" on the face).
##
## Set it on VoidData for every void of a kind (the player), or on one
## VoidCreature's [member VoidCreature.appearance] for a single NPC (what a
## spawner will do). Eye brightness stays on VoidData; this is only colour.

## Skin shades, lightest to darkest. Voids are purple through black only.
enum SkinShade { LILAC, AMETHYST, VIOLET, PLUM, INDIGO, AUBERGINE, NIGHT, VOID_BLACK }

## VIOLET is the old void_creature.glb skin; void_male/void_female import a
## darker violet (16062a) of their own, shown when no appearance is set.
const SKIN_COLORS := {
	SkinShade.LILAC: Color("6b4c9a"),
	SkinShade.AMETHYST: Color("553089"),
	SkinShade.VIOLET: Color("350a5a"),
	SkinShade.PLUM: Color("4a1250"),
	SkinShade.INDIGO: Color("2f1263"),
	SkinShade.AUBERGINE: Color("2c0f38"),
	SkinShade.NIGHT: Color("1b0c2a"),
	SkinShade.VOID_BLACK: Color("160e20"),
}

## The model's own eye colour (void blue).
const DEFAULT_EYE_COLOR := Color(0.12, 0.64, 1.0)

@export var skin_shade: SkinShade = SkinShade.VIOLET
## Hue of the eyes and their glow. Only the hue counts: brightness comes
## from VoidData.eye_glow, so dark picks still glow.
@export var eye_color: Color = DEFAULT_EYE_COLOR
## "Hair": a TOP body shape, or none.
@export var top_shape: VoidBodyShape
## "Beard": a FACE body shape, or none.
@export var face_shape: VoidBodyShape


static func skin_color_of(shade: SkinShade) -> Color:
	return SKIN_COLORS[shade]


func get_skin_color() -> Color:
	return skin_color_of(skin_shade)
