class_name ItemAbility
extends Resource
## Base for modular item abilities. Override only the hooks you need.
##
## Hooks are called by the component using the item (WeaponComponent calls
## [method modify_hit] for every hit it builds). New hooks get added here
## as systems need them (on_equipped, on_consumed, ...).


## Lets the ability change a hit before it leaves the weapon.
func modify_hit(_hit: HitData) -> void:
	pass
