class_name EquipmentComponent
extends Node
## What a creature wears and holds, one item per slot.
##
## MAIN_HAND is the WeaponComponent's weapon: equipping a WeaponData calls
## [method WeaponComponent.equip], and an empty main hand means fists.
## OFF_HAND holds a shield or an off-hand weapon. Equipping a two-handed
## weapon reserves both hands and returns off-hand gear to the bag.
## A newly equipped weapon or shield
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
## Holds the off-hand gear. Optional: defaults to the wearer's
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
var _last_off_hand: ItemData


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
		_last_off_hand = get_equipped(Slot.OFF_HAND)
		off_hand.shield_changed.connect(func(_shield: ShieldData) -> void: _on_off_hand_changed())
		off_hand.weapon_changed.connect(func(_weapon: WeaponData) -> void: _on_off_hand_changed())


func get_equipped(slot: Slot) -> ItemData:
	if slot == Slot.MAIN_HAND:
		return weapon.weapon if weapon != null else null
	if slot == Slot.OFF_HAND and off_hand != null:
		return off_hand.shield if off_hand.shield != null else off_hand.weapon
	return _worn.get(slot)


func is_equipped(item: ItemData) -> bool:
	var slot := slot_for(item)
	return slot != -1 and (get_equipped(slot) == item or get_equipped(Slot.OFF_HAND) == item)


func is_off_hand_locked() -> bool:
	return weapon != null and _requires_both_hands(weapon.weapon)


## Daggers can be dragged to the off hand. Equipping one without a target
## uses its usual main-hand slot.
func can_equip_into(item: ItemData, slot: int) -> bool:
	if slot == Slot.OFF_HAND and is_off_hand_locked():
		return false
	if slot == Slot.OFF_HAND and off_hand != null and item is WeaponData:
		var blade := item as WeaponData
		return not blade.two_handed and not blade.dual_wield_light_attacks.is_empty()
	return slot != -1 and slot_for(item) == slot and _fits(slot, item)


## Puts [param item] in its slot. Takes one from the inventory if it is
## there; the item it replaces goes into the inventory. Returns success.
func equip(item: ItemData) -> bool:
	var slot := slot_for(item)
	if not can_equip_into(item, slot):
		return false
	if get_equipped(slot) == item:
		return true
	if _requires_both_hands(item) and not _can_stow_hands(_last_bag_slot(item)):
		return false
	if inventory != null and inventory.has_item(item):
		inventory.remove_item(item, 1)
	# A weapon or shield swap goes straight to the new one, never through an
	# empty hand.
	_take_off(slot, true, not _is_hand(slot))
	if _requires_both_hands(item):
		_take_off(Slot.OFF_HAND, true, true)
	_put_on(slot, item)
	return true


## Equips the item in inventory cell [param index]. Whatever the slot held
## goes into that cell if it emptied, else anywhere in the bag (the
## inventory screen's drag from the grid onto a slot). Returns success.
func equip_from_slot(index: int, target_slot: int = -1) -> bool:
	if inventory == null:
		return false
	var stack := inventory.get_slot(index)
	if stack == null:
		return false
	var item := stack.item
	var slot := slot_for(item) if target_slot == -1 else target_slot
	if not can_equip_into(item, slot):
		return false
	if _requires_both_hands(item) and not _can_stow_hands(index):
		return false
	inventory.remove_from_slot(index, 1)
	var old := _take_off(slot, false, not _is_hand(slot))
	_put_on(slot, item)
	if old != null:
		inventory.add_item_at(index, old, 1)
	if _requires_both_hands(item):
		_take_off(Slot.OFF_HAND, true, true)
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
	if target != null and can_equip_into(target.item, slot):
		var worn := get_equipped(slot)
		return worn if equip_from_slot(index, slot) else null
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
	elif _uses_off_hand_component(slot):
		_last_off_hand = item
		_sheathe_wearer()
		if item is ShieldData:
			off_hand.equip(item as ShieldData)
		else:
			off_hand.equip_weapon(item as WeaponData)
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
	elif _uses_off_hand_component(slot):
		if clear_hand:
			_last_off_hand = null
			if item is ShieldData:
				off_hand.unequip()
			else:
				off_hand.equip_weapon(null)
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
	return slot == Slot.MAIN_HAND or _uses_off_hand_component(slot)


func _uses_off_hand_component(slot: int) -> bool:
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


func _requires_both_hands(item: ItemData) -> bool:
	return item is WeaponData and (item as WeaponData).two_handed


func _last_bag_slot(item: ItemData) -> int:
	if inventory != null:
		for index in range(inventory.get_slot_count() - 1, -1, -1):
			var stack := inventory.get_slot(index)
			if stack != null and stack.holds(item):
				return index
	return -1


## Reserve space for the displaced gear before changing equipment. Weapons
## and shields occupy a cell each, and bags without a fixed size can grow.
func _can_stow_hands(vacating_index: int, include_main_hand: bool = true) -> bool:
	var held := get_equipped(Slot.OFF_HAND)
	if held == null:
		return true
	if inventory == null or not inventory.accepts_item(held):
		return false
	var main := get_equipped(Slot.MAIN_HAND) if include_main_hand else null
	if main != null and not inventory.accepts_item(main):
		return false
	if not inventory.fixed_size:
		return true
	var free_cells := 0
	for index in inventory.get_slot_count():
		var stack := inventory.get_slot(index)
		if stack == null or (index == vacating_index and stack.count == 1):
			free_cells += 1
	return free_cells >= (2 if main != null else 1)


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
	if is_off_hand_locked() and _can_stow_hands(-1, false):
		_take_off(Slot.OFF_HAND, true, true)
	equipment_changed.emit(Slot.MAIN_HAND, weapon.weapon)


## Someone set off-hand gear directly on the OffHandComponent.
func _on_off_hand_changed() -> void:
	var equipped := get_equipped(Slot.OFF_HAND)
	if equipped == _last_off_hand:
		return
	_last_off_hand = equipped
	equipment_changed.emit(Slot.OFF_HAND, equipped)
