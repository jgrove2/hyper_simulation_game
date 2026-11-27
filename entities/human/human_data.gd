class_name HumanData
extends Resource
## Tuning for one kind of human (the player, a generic soldier, a villager).
## Applied to the Human's components when it is ready.

@export var display_name: String = "Human"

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
## World size of one sprite pixel in metres. The generic human art is about
## 22 px from feet to head, so 0.06 makes a 1.3 m tall human (crates are 1 m).
@export var sprite_pixel_size: float = 0.06
## CAST = real cutout shadows from the sprite (needs a light with shadows),
## BLOB = the drawn shadow under the feet, BOTH = both.
@export var shadow_mode: DirectionalSprite.ShadowMode = DirectionalSprite.ShadowMode.CAST
## Folder of SpriteFrames named <set>_<layer>.tres, one per sprite layer.
## The set comes from the equipped weapon (unarmed, sword).
@export_dir var frames_path: String = "res://assets/characters/generic_human/frames/"
## Seconds the hurt animation plays after taking a hit.
@export var hurt_duration: float = 0.25
## Ground ring with facing nub. On for the player, off for NPCs.
@export var show_facing_indicator: bool = false
