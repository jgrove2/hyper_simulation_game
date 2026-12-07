class_name CreatureData
extends Resource
## Tuning for one kind of creature (the wolf) and the base of VoidData.
## Applied to the Creature's components when it is ready.

@export var display_name: String = "Creature"

@export_group("Movement")
## Walking speed in metres per second. No running in v0.
@export var walk_speed: float = 3.5
## Seconds to reach full speed and to stop.
@export var acceleration_time: float = 0.1

@export_group("Vitals")
@export var max_health: float = 100.0
@export var max_stamina: float = 100.0
@export var stamina_regen_per_second: float = 20.0

@export_group("Visuals")
## World size of one captured pixel in metres (the PixelModel's pixel_size).
@export var sprite_pixel_size: float = 0.06
## Playback speed of the idle animation (1 = the clip's own speed). Lower = a
## slower, calmer idle.
@export_range(0.1, 2.0, 0.05) var idle_animation_speed: float = 0.5
## Seconds the hurt animation lasts after a hit (art with a "hurt" state).
@export var hurt_duration: float = 0.25

@export_group("Blood")
## This species bleeds when struck (HitEffectsComponent). Off for bodies
## with no blood in them.
@export var bleeds: bool = true
## Colour of the blood burst and the stains it leaves on the body and the
## ground. Each species sets its own (voids: dark purple, see VoidData).
@export var blood_color: Color = Color(0.55, 0.03, 0.03)

@export_group("Death")
## Bodies and tuning of the ragdoll. Null (or a model with no skeleton) = the
## body tumbles in one piece.
@export var ragdoll_profile: RagdollProfile
