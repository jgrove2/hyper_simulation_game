class_name DamageType
extends RefCounted
## Damage categories used by every source of damage (melee now; ranged and
## magic later).
##
## NORMAL: fists, swords, daggers. Fully reduced by armor.
## PIERCE: spears. Ignores the most armor (amount set per weapon).
## BLUNT: maces. Ignores some armor and stuns by default.

enum Kind { NORMAL, PIERCE, BLUNT }


static func get_display_name(kind: Kind) -> String:
	return String(Kind.keys()[kind]).capitalize()
