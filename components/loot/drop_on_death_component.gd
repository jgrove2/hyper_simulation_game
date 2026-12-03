class_name DropOnDeathComponent
extends Node
## When its creature dies, what it held falls to the ground and what it wore
## goes into its bag, ready to be looted.
##
## The main-hand weapon and the off-hand shield are taken off and dropped as
## ItemPickups from where the model held them (in the hand, or on the back if
## holstered), so they tumble down beside the body. Other worn items (armour)
## go into [member inventory] when [member stow_worn_items] is on, so the
## corpse's LootableComponent shows them. Fists drop nothing.

## Pickups spawned for the dropped items.
signal dropped(pickups: Array[ItemPickup])

@export var health: HealthComponent
@export var equipment: EquipmentComponent
@export var inventory: InventoryComponent
## Optional: where the weapon is drawn on the model.
@export var weapon_visual: WeaponVisualComponent
## The creature. Defaults to the parent; dropped items are added to its parent.
@export var body: Node3D
@export var pickup_scene: PackedScene = preload("res://entities/pickups/item_pickup.tscn")
## Drop the weapon and shield to the ground.
@export var drop_hand_items: bool = true
## Put armour and other worn items in the bag.
@export var stow_worn_items: bool = true
## Sideways speed of a dropped item, m/s (plus a little lift).
@export var toss_speed: float = 1.0

## Where each hand item was when the creature died (taken at death, dropped
## at the end of the frame: deaths come in the middle of physics).
var _drop_points: Dictionary[int, Transform3D] = {}


func _ready() -> void:
	if body == null and get_parent() is Node3D:
		body = get_parent()
	if health != null:
		health.died.connect(_on_died)


## Drops the hand items and stows the rest now. Returns the pickups.
func drop_now() -> Array[ItemPickup]:
	var pickups: Array[ItemPickup] = []
	if equipment == null or body == null or not body.is_inside_tree():
		return pickups
	if drop_hand_items:
		for slot in [EquipmentComponent.Slot.MAIN_HAND, EquipmentComponent.Slot.OFF_HAND]:
			var item := equipment.get_equipped(slot)
			if (
				item == null
				or (slot == EquipmentComponent.Slot.OFF_HAND and not item is ShieldData)
			):
				continue
			var at: Transform3D = _drop_points.get(slot, _fallback_transform(1.0))
			# Off the body without passing through the bag.
			equipment.unequip(slot)
			if inventory != null:
				inventory.remove_item(item, 1)
			pickups.append(_spawn(item, at))
	if stow_worn_items:
		for slot in EquipmentComponent.Slot.values():
			if equipment.get_equipped(slot) != null:
				equipment.unequip(slot)
	_drop_points.clear()
	if not pickups.is_empty():
		dropped.emit(pickups)
	return pickups


func _on_died() -> void:
	_drop_points.clear()
	if equipment == null:
		return
	if equipment.get_equipped(EquipmentComponent.Slot.MAIN_HAND) != null:
		_drop_points[EquipmentComponent.Slot.MAIN_HAND] = _weapon_transform()
	if equipment.get_equipped(EquipmentComponent.Slot.OFF_HAND) is ShieldData:
		_drop_points[EquipmentComponent.Slot.OFF_HAND] = _fallback_transform(0.9)
	drop_now.call_deferred()


func _spawn(item: ItemData, at: Transform3D) -> ItemPickup:
	var pickup := pickup_scene.instantiate() as ItemPickup
	pickup.item = item
	body.get_parent().add_child(pickup)
	pickup.global_transform = at
	if body is PhysicsBody3D:
		pickup.add_collision_exception_with(body)
	# It falls to the ground, not onto the body (whose ragdoll bones are freed
	# once it settles, which would leave the item hanging in the air).
	var ragdoll := body.get_node_or_null(^"RagdollComponent") as RagdollComponent
	if ragdoll != null:
		for bone in ragdoll.get_bodies():
			pickup.add_collision_exception_with(bone)
			# Dropped again when the bone is freed: a stale exception breaks
			# the pickup's ground snap.
			bone.tree_exiting.connect(
				func() -> void:
					if is_instance_valid(pickup):
						pickup.remove_collision_exception_with(bone),
				CONNECT_ONE_SHOT
			)
	var side := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	pickup.toss(
		side * toss_speed + Vector3.UP * 1.2,
		Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	)
	return pickup


## The held weapon's place in the game world (its model in the world, not the
## pixel-art capture copy), else a point in front of the chest.
func _weapon_transform() -> Transform3D:
	if weapon_visual != null:
		for node in weapon_visual.get_weapon_nodes():
			if (
				is_instance_valid(node)
				and node.is_inside_tree()
				and node.get_viewport() == body.get_viewport()
			):
				var place := node.global_transform
				return Transform3D(place.basis.orthonormalized(), place.origin)
	return _fallback_transform(1.0)


func _fallback_transform(height: float) -> Transform3D:
	var forward := -body.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() * 0.3 if forward.length() > 0.01 else Vector3.ZERO
	return Transform3D(Basis.IDENTITY, body.global_position + forward + Vector3.UP * height)
