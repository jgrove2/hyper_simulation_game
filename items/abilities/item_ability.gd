class_name ItemAbility
extends Resource
## Base for modular item abilities. Override only the hooks you need.
##
## Hooks are called by the component using the item: WeaponComponent calls
## [method modify_hit] for every hit it builds, EquipmentComponent calls
## [method on_equipped] / [method on_unequipped], and ConsumableData calls
## [method on_consumed]. New hooks get added here as systems need them.


## Lets the ability change a hit before it leaves the weapon.
func modify_hit(_hit: HitData) -> void:
	pass


## The item was put on [param wearer] (a Creature).
func on_equipped(_wearer: Node) -> void:
	pass


## The item was taken off [param wearer].
func on_unequipped(_wearer: Node) -> void:
	pass


## The item was eaten or drunk by [param user] (a Creature).
func on_consumed(_user: Node) -> void:
	pass
