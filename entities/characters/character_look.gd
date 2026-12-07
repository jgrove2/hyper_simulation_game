class_name CharacterLook
extends Resource
## A character editor selection. Apply it to a profile to build a player or NPC.

enum Body { MALE, FEMALE }

@export var race: CharacterRace
@export var body: Body = Body.MALE
@export var appearance: VoidAppearance = VoidAppearance.new()


func copy() -> CharacterLook:
	var look := duplicate() as CharacterLook
	look.appearance = appearance.duplicate() as VoidAppearance
	return look


## Copies the base stats and changes only the chosen race's model and gait.
func make_body(base: VoidData) -> VoidData:
	var result := base.duplicate() as VoidData if base != null else VoidData.new()
	var variant := race.male if body == Body.MALE else race.female
	result.model_scene = variant.model_scene
	result.jog_animation_speed = variant.jog_animation_speed
	return result


func apply_to(profile: CharacterData) -> CharacterData:
	var result := profile.duplicate() as CharacterData
	result.body = make_body(profile.body as VoidData)
	result.appearance = appearance.duplicate() as VoidAppearance
	return result
