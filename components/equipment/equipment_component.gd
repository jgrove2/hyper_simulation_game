class_name EquipmentComponent
extends Node
## What a creature wears and holds, one item per slot.
##
## MAIN_HAND is the WeaponComponent's weapon: equipping a WeaponData calls
## [method WeaponComponent.equip], and an empty main hand means fists.
## OFF_HAND is the OffHandComponent's shield the same way: a ShieldData goes
## through [method OffHandComponent.equip]. A newly equipped weapon or shield
## goes on holstered (the wearer's WeaponVisualComponent, when it has one, is
## sheathed first; the shield follows it onto the back). Every other slot
## holds an EquipmentData, and so does OFF_HAND on a wearer without an
## OffHandComponent. Worn armor is added to the hurtbox's
## armor. Equipping takes the item out of [member inventory] (when it is
## there) and puts whatever the slot held back in; unequipping puts the item
## in the inventory. Item abilities get on_equipped / on_unequipped.

signal equipment_changed(slot: Slot, item: ItemData)

## CLOAK (capes, cloaks) is last so saved slot numbers stay valid.
enum Slot { MAIN_HAND, OFF_HAND, HEAD, BODY, HANDS, LEGS, FEET, CLOAK }

@export var inventory: InventoryComponent
@export var weapon: WeaponComponent
## Holds the OFF_HAND shield. Optional: defaults to the wearer's
## OffHandComponent child, if it has one.
@export var off_hand: OffHandComponent
## Receives the armor of worn items. Optional.
@export var hurtbox: HurtboxComponent
## Passed to item abilities (a Creature). Defaults to the parent.
@export var wearer: Node

## Worn items by slot. MAIN_HAND is never stored here (see [member weapon]),
## nor OFF_HAND when there is an [member off_hand].
var _worn: Dictionary[int, ItemData] = {}
## The hurtbox's own armor before equipment (natural armor).
var _base_armor: float = 0.0
var _last_weapon: WeaponData
var _last_shield: ShieldData


static func slot_name(slot: Slot) -> String:
	return String(Slot.keys()[slot]).capitalize()


## The slot [param item] goes in, or -1 if it can't be equipped.
static func slot_for(item: ItemData) -> int:
	if item is WeaponData:
		return Slot.MAIN_HAND
	if item is ShieldData:
		return Slot.OFF_HAND
	if item is EquipmentData:
		return (item as EquipmentData).slot
	return -1


static func can_equip(item: ItemData) -> bool:
	return slot_for(item) != -1


func _ready() -> void:
	if wearer == null:
		wearer = get_parent()
	if hurtbox != null:
		_base_armor = hurtbox.armor
	if weapon != null:
		_last_weapon = weapon.weapon
		weapon.weapon_changed.connect(_on_weapon_changed)
	if off_hand == null and wearer != null:
		off_hand = wearer.get_node_or_null(^"OffHandComponent") as OffHandComponent
	if off_hand != null:
		_last_shield = off_hand.shield
		off_hand.shield_changed.connect(_on_shield_changed)


func get_equipped(slot: Slot) -> ItemData:
	if slot == Slot.MAIN_HAND:
		return weapon.weapon if weapon != null else null
	if slot == Slot.OFF_HAND and off_hand != null:
		return off_hand.shield
	return _worn.get(slot)


func is_equipped(item: ItemData) -> bool:
	var slot := slot_for(item)
	return slot != -1 and get_equipped(slot) == item


## Puts [param item] in its slot. Takes one from the inventory if it is
## there; the item it replaces goes into the inventory. Returns success.
func equip(item: ItemData) -> bool:
	var slot := slot_for(item)
	if slot == -1:
		return false
	if not _fits(slot, item):
		return false
	if get_equipped(slot) == item:
		return true
	if inventory != null and inventory.has_item(item):
		inventory.remove_item(item, 1)
	# A weapon or shield swap goes straight to the new one, never through an
	# empty hand.
	_take_off(slot, true, not _is_hand(slot))
	_put_on(slot, item)
	return true


## Equips the item in inventory cell [param index]. Whatever the slot held
## goes into that cell if it emptied, else anywhere in the bag (the
## inventory screen's drag from the grid onto a slot). Returns success.
func equip_from_slot(index: int) -> bool:
	if inventory == null:
		return false
	var stack := inventory.get_slot(index)
	if stack == null:
		return false
	var item := stack.item
	var slot := slot_for(item)
	if slot == -1 or not _fits(slot, item):
		return false
	inventory.remove_from_slot(index, 1)
	var old := _take_off(slot, false, not _is_hand(slot))
	_put_on(slot, item)
	if old != null:
		inventory.add_item_at(index, old, 1)
	return true


## Empties [param slot]; the item goes into the inventory. Returns the item.
func unequip(slot: Slot) -> ItemData:
	return _take_off(slot, true, true)


## Removes an equipped item directly, for a world pickup.
func remove_equipped(slot: Slot) -> ItemData:
	return _take_off(slot, false, true)


## Empties [param slot] into inventory cell [param index]. If that cell
## holds an item that fits the slot, the two swap. Returns the item taken
## off.
func unequip_to(slot: Slot, index: int) -> ItemData:
	if inventory == null:
		return null
	var target := inventory.get_slot(index)
	if target != null and slot_for(target.item) == slot:
		var worn := get_equipped(slot)
		equip_from_slot(index)
		return worn
	var item := _take_off(slot, false, true)
	if item != null:
		inventory.add_item_at(index, item, 1)
	return item


## Sum of worn armor (not counting the hurtbox's own armor).
func get_total_armor() -> float:
	var total := 0.0
	for item in _worn.values():
		if item is EquipmentData:
			total += (item as EquipmentData).armor
	return total


func get_equipped_weight() -> float:
	var total := 0.0
	for slot in Slot.values():
		var item := get_equipped(slot)
		if item != null:
			total += item.weight
	return total


func _put_on(slot: Slot, item: ItemData) -> void:
	if slot == Slot.MAIN_HAND:
		_last_weapon = item as WeaponData
		_sheathe_wearer()
		weapon.equip(item as WeaponData)
	elif _is_shield_hand(slot):
		_last_shield = item as ShieldData
		_sheathe_wearer()
		off_hand.equip(item as ShieldData)
	else:
		_worn[slot] = item
		_update_armor()
	for ability in item.abilities:
		if ability != null:
			ability.on_equipped(wearer)
	equipment_changed.emit(slot, item)


func _take_off(slot: Slot, to_inventory: bool, clear_hand: bool) -> ItemData:
	var item := get_equipped(slot)
	if item == null:
		return null
	if slot == Slot.MAIN_HAND:
		if clear_hand:
			_last_weapon = null
			weapon.unequip()
	elif _is_shield_hand(slot):
		if clear_hand:
			_last_shield = null
			off_hand.unequip()
	else:
		_worn.erase(slot)
		_update_armor()
	for ability in item.abilities:
		if ability != null:
			ability.on_unequipped(wearer)
	if to_inventory and inventory != null:
		inventory.add_item(item, 1)
	if clear_hand or not _is_hand(slot):
		equipment_changed.emit(slot, null)
	return item


## Whether [param slot] is held by a component (WeaponComponent or
## OffHandComponent) rather than stored here.
func _is_hand(slot: int) -> bool:
	return slot == Slot.MAIN_HAND or _is_shield_hand(slot)


func _is_shield_hand(slot: int) -> bool:
	return slot == Slot.OFF_HAND and off_hand != null


## Whether this wearer can put [param item] in [param slot]: the main hand
## needs a WeaponComponent; with an OffHandComponent the off hand takes only
## shields, without one only EquipmentData.
func _fits(slot: int, item: ItemData) -> bool:
	if slot == Slot.MAIN_HAND:
		return weapon != null
	if slot == Slot.OFF_HAND:
		return item is ShieldData if off_hand != null else item is EquipmentData
	return true


## A newly equipped weapon or shield goes on holstered.
func _sheathe_wearer() -> void:
	var visual := (
		wearer.get_node_or_null(^"WeaponVisualComponent") as WeaponVisualComponent
		if wearer != null
		else null
	)
	if visual != null and visual.drawn:
		visual.sheathe(false)


func _update_armor() -> void:
	if hurtbox != null:
		hurtbox.armor = _base_armor + get_total_armor()


## Someone set the weapon directly on the WeaponComponent (tests, old
## pickups). Report it so weight and the UI stay right.
func _on_weapon_changed(_active: WeaponData) -> void:
	if weapon.weapon == _last_weapon:
		return
	_last_weapon = weapon.weapon
	equipment_changed.emit(Slot.MAIN_HAND, weapon.weapon)


## Someone set the shield directly on the OffHandComponent. Report it like
## [method _on_weapon_changed].
func _on_shield_changed(_shield: ShieldData) -> void:
	if off_hand.shield == _last_shield:
		return
	_last_shield = off_hand.shield
	equipment_changed.emit(Slot.OFF_HAND, off_hand.shield)
