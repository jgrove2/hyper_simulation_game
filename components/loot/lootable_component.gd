class_name LootableComponent
extends Node
## Makes an [member inventory] something the player can open and take from:
## a corpse today, a chest later. It holds no items itself (the
## InventoryComponent does) and no UI (the ContainerScreen shows it); it says
## whether it can be opened, what it is called and where it is.
##
## With [member health] set it opens only once that creature is dead (a
## corpse). Without, it is always open to looting while [member enabled]
## (a chest). Joins the [code]lootable[/code] group; the player's
## LootComponent looks there for the nearest one.

## The ContainerScreen opened or closed this container.
signal opened
signal closed
## [method is_lootable] changed (the owner died, or [member enabled] flipped).
signal lootable_changed(lootable: bool)

## The items. Required.
@export var inventory: InventoryComponent
## Where it is. Defaults to the parent.
@export var body: Node3D
## Optional: lootable only once this is dead (corpses).
@export var health: HealthComponent
## Optional point to measure reach from and show the prompt at. Without it a
## creature uses its model's hips (a ragdoll lands away from the body's own
## origin), anything else [member body].
@export var anchor: Node3D
## Name shown in the prompt and the menu title. Empty = the body's
## get_display_name(), else "Container".
@export var display_name: String = ""
## Prompt verb, "Loot" (corpses) or "Open" (chests).
@export var verb: String = "Loot"
@export var enabled: bool = true:
	set(value):
		if value == enabled:
			return
		enabled = value
		lootable_changed.emit(is_lootable())

## The ContainerScreen has it open now.
var is_open: bool = false


func _ready() -> void:
	add_to_group(&"lootable")
	if body == null and get_parent() is Node3D:
		body = get_parent()
	if health != null:
		health.died.connect(func() -> void: lootable_changed.emit(is_lootable()))


func is_lootable() -> bool:
	return enabled and inventory != null and (health == null or health.is_dead())


func is_empty() -> bool:
	return inventory == null or inventory.is_empty()


func get_display_name() -> String:
	if not display_name.is_empty():
		return display_name
	if body != null and body.has_method(&"get_display_name"):
		var name_text: String = body.get_display_name()
		if not name_text.is_empty():
			return name_text
	return "Container"


## Where the container is now, in the world.
func get_world_position() -> Vector3:
	if anchor != null and anchor.is_inside_tree():
		return anchor.global_position
	var hips: Variant = _hips_position()
	if hips != null:
		return hips
	return body.global_position if body != null and body.is_inside_tree() else Vector3.ZERO


## Called by the ContainerScreen.
func notify_opened() -> void:
	is_open = true
	opened.emit()


func notify_closed() -> void:
	is_open = false
	closed.emit()


## The root bone of a creature's simulated skeleton (the one the ragdoll
## moves), or null.
func _hips_position() -> Variant:
	if body == null or not body.is_inside_tree() or not &"visual" in body:
		return null
	var visual: Variant = body.get(&"visual")
	if not visual is PixelModel:
		return null
	var skeleton := (visual as PixelModel).get_simulation_skeleton()
	if skeleton == null or skeleton.get_bone_count() == 0 or not skeleton.is_inside_tree():
		return null
	return (skeleton.global_transform * skeleton.get_bone_global_pose(0)).origin
