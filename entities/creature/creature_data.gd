class_name CreatureData
extends Resource
## Tuning for one kind of creature (warthog, wolf) and the base of HumanData.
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
## Animations named <state>_<view> (idle_down, death_left...). Goes on the
## Body layer. Humans leave this empty and load sprite sets instead.
@export var sprite_frames: SpriteFrames
## World size of one sprite pixel in metres (0.06 for everything so far).
@export var sprite_pixel_size: float = 0.06
## Sprite offset in pixels; (0, 12) puts the feet of a 64x64 frame whose
## feet sit 12 px below the centre on the ground.
@export var sprite_offset: Vector2 = Vector2(0, 12)
## CAST = real cutout shadows from the sprite (needs a light with shadows),
## BLOB = the drawn shadow under the feet, BOTH = both.
@export var shadow_mode: DirectionalSprite.ShadowMode = DirectionalSprite.ShadowMode.CAST
## Playback speed of the idle animation (1 = the sheet's frame rate; humans
## are drawn at 8 fps, the warthog at 6). Lower = a slower, calmer idle.
@export_range(0.1, 2.0, 0.05) var idle_animation_speed: float = 0.5
## Seconds the hurt reaction lasts after a hit: the hurt animation if the art
## has one, otherwise a red flash.
@export var hurt_duration: float = 0.25
## Flash colour for creatures without hurt art.
@export var hurt_flash_color: Color = Color(1.0, 0.45, 0.45)
