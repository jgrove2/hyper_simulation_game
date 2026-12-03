class_name ItemScreen
extends CanvasLayer
## Base of the menus that show items in InventoryCells: the InventoryScreen
## and the ContainerScreen (looting). While one is open the scene tree is
## paused and the pause menu is kept shut; neither opens over another menu
## or for a dead owner.
##
## It keeps the selected cell and shows its item in the %NameLabel and
## %DescriptionLabel every such screen has. Subclasses wire their cells up
## with [method _connect_cell].

## Blocked while this is open. Optional.
@export var pause_menu: PauseMenu

## The creature whose items are shown (the player).
var owner_creature: Node3D
## The selected cell, or null.
var selected: InventoryCell

var _pause_was_allowed: bool = true

@onready var name_label: Label = %NameLabel
@onready var description_label: Label = %DescriptionLabel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()


func is_open() -> bool:
	return visible


func select_cell(cell: InventoryCell) -> void:
	if is_instance_valid(selected):
		selected.set_selected(false)
	selected = cell
	if selected != null:
		selected.set_selected(true)
	_refresh_details()


## Double-click or Enter on [param cell]. Subclasses say what it does.
func activate_cell(cell: InventoryCell) -> void:
	select_cell(cell)


## The item shown in [param cell], or null.
func get_cell_item(cell: InventoryCell) -> ItemData:
	return cell.item if is_instance_valid(cell) else null


## Whether [param data] may be dropped on [param target]. Subclasses decide.
func can_drop(_data: Variant, _target: InventoryCell) -> bool:
	return false


## Carries out a drop of [param data] on [param target]. Returns success.
func handle_drop(_data: Variant, _target: InventoryCell) -> bool:
	return false


## Text under the item name when nothing is selected.
func _get_hint() -> String:
	return ""


## Whether a menu or the owner's death keeps this screen from opening.
func _is_blocked() -> bool:
	if pause_menu != null and (pause_menu.is_open() or not pause_menu.can_pause):
		return true
	var creature := owner_creature as Creature
	return creature != null and creature.health != null and creature.health.is_dead()


## Pauses the game and keeps the pause menu shut.
func _pause_game() -> void:
	if pause_menu != null:
		_pause_was_allowed = pause_menu.can_pause
		pause_menu.can_pause = false
	get_tree().paused = true


func _resume_game() -> void:
	get_tree().paused = false
	if pause_menu != null:
		pause_menu.can_pause = _pause_was_allowed


## Selection, activation and drops of [param cell] go to this screen.
func _connect_cell(cell: InventoryCell) -> void:
	cell.select_requested.connect(select_cell)
	cell.activated.connect(activate_cell)
	cell.set_drag_forwarding(
		Callable(),
		func(_at: Vector2, data: Variant) -> bool: return can_drop(data, cell),
		func(_at: Vector2, data: Variant) -> void: handle_drop(data, cell)
	)


## "Weight 12.0 / 30.0", plus [param overloaded_note] when over capacity.
func _weight_text(bag: InventoryComponent, overloaded_note: String) -> String:
	if bag == null:
		return ""
	return (
		"Weight %.1f / %.1f%s"
		% [
			bag.get_total_weight(),
			bag.carry_capacity,
			("  (%s)" % overloaded_note) if bag.is_overloaded() else ""
		]
	)


func _refresh_details() -> void:
	if not is_node_ready():
		return
	var shown := selected if is_instance_valid(selected) else null
	var item := get_cell_item(shown) if shown != null else null
	if item == null:
		name_label.text = ""
		description_label.text = _get_hint()
		return
	name_label.text = item.display_name
	description_label.text = item.get_details()
