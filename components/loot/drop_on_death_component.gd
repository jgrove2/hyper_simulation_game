class_name DropOnDeathComponent
extends Node
## When its creature dies, what it held falls to the ground and what it wore
## or had stowed goes into its bag, ready to be looted.
##
## Drawn weapons and shields become ItemPickups beside the body. Stowed and worn items
## go into [member inventory] when [member stow_worn_items] is on, so the
## corpse's LootableComponent shows them. Fists drop nothing.

## Pickups spawned for the dropped items.
signal dropped(pickups: Array[ItemPickup])

@export var health: HealthComponent
@export var equipment: EquipmentComponent
@export var inventory: InventoryComponent
## Optional: where the weapon is drawn on the model.
@export var weapon_visual: WeaponVisualComponent
@export var shield_visual: ShieldVisualComponent
## The creature. Defaults to the parent; dropped items are added to its parent.
@export var body: Node3D
@export var pickup_scene: PackedScene = preload("res://entities/pickups/item_pickup.tscn")
## Drop the weapon and shield to the ground.
@export var drop_hand_items: bool = true
## Put stowed and worn items in the bag.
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
	_capture_hand_items()
	return _drop_captured_items()


func _drop_captured_items() -> Array[ItemPickup]:
	var pickups: Array[ItemPickup] = []
	if equipment == null or body == null or not body.is_inside_tree():
		return pickups
	if drop_hand_items:
		for slot: int in _drop_points:
			var item := equipment.remove_equipped(slot)
			if item != null:
				pickups.append(_spawn(item, _drop_points[slot]))
	if stow_worn_items:
		for slot in EquipmentComponent.Slot.values():
			if equipment.get_equipped(slot) != null:
				equipment.unequip(slot)
	_drop_points.clear()
	if not pickups.is_empty():
		dropped.emit(pickups)
	return pickups


func _on_died() -> void:
	_capture_hand_items()
	_drop_captured_items.call_deferred()


func _capture_hand_items() -> void:
	_drop_points.clear()
	if equipment == null or weapon_visual == null:
		return
	if weapon_visual.drawn and equipment.get_equipped(EquipmentComponent.Slot.MAIN_HAND) != null:
		_drop_points[EquipmentComponent.Slot.MAIN_HAND] = _held_transform(weapon_visual.get_weapon_nodes(), 1.0)
	if (
		weapon_visual.drawn
		and equipment.get_equipped(EquipmentComponent.Slot.OFF_HAND) is ShieldData
	):
		var nodes: Array[Node3D] = shield_visual.get_shield_nodes() if shield_visual != null else []
		_drop_points[EquipmentComponent.Slot.OFF_HAND] = _held_transform(nodes, 0.9)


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
func _held_transform(nodes: Array[Node3D], height: float) -> Transform3D:
	for node in nodes:
		if (
			is_instance_valid(node)
			and node.is_inside_tree()
			and node.get_viewport() == body.get_viewport()
		):
			var place := node.global_transform
			return Transform3D(place.basis.orthonormalized(), place.origin)
	return _fallback_transform(height)


func _fallback_transform(height: float) -> Transform3D:
	var forward := -body.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() * 0.3 if forward.length() > 0.01 else Vector3.ZERO
	return Transform3D(Basis.IDENTITY, body.global_position + forward + Vector3.UP * height)
