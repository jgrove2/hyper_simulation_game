extends StaticBody3D
## Each inventory cell controls the weapon on its matching mount.

@export_storage var starting_weapons: Array[WeaponData] = []
@export var starting_weapon_ids: Array[StringName] = []

@onready var _inventory: InventoryComponent = $InventoryComponent
@onready var _mounts: Array[Node] = $Mounts.get_children()

var _displayed: Array[ItemData] = []


func _ready() -> void:
	_displayed.resize(_mounts.size())
	var ids := starting_weapon_ids.duplicate()
	if ids.is_empty():
		for weapon in starting_weapons:
			if weapon != null:
				ids.append(weapon.id)
	for id in ids:
		_inventory.add_item(WeaponCatalog.find(id))
	_inventory.changed.connect(_refresh_display, CONNECT_DEFERRED)
	_refresh_display()


func _refresh_display() -> void:
	for index in _mounts.size():
		var stack := _inventory.get_slot(index)
		var item := stack.item if stack != null else null
		if item == _displayed[index]:
			continue
		_displayed[index] = item
		var mount := _mounts[index] as Marker3D
		for child in mount.get_children():
			mount.remove_child(child)
			child.queue_free()
		if item == null:
			continue
		var model := PickupModel.build(item)
		var bounds := PickupModel.mesh_bounds(model)
		# Center short weapons on the crossbar and keep long poles off the floor.
		model.position.y = maxf(-bounds.get_center().y, 0.08 - mount.position.y - bounds.position.y)
		mount.add_child(model)
