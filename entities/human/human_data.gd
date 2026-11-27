class_name HumanData
extends CreatureData
## Tuning for one kind of human (the player, a generic soldier, a villager).
## Everything a creature has (speed, vitals, shadows) plus the human bits.

@export_group("Human")
## Ground ring with facing nub. On for the player, off for NPCs.
@export var show_facing_indicator: bool = false
## Folder of SpriteFrames named <set>_<layer>.tres, one per sprite layer.
## The set comes from the equipped weapon (unarmed, sword).
@export_dir var frames_path: String = "res://assets/characters/generic_human/frames/"
