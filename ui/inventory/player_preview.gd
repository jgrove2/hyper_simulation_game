class_name PlayerPreview
extends SubViewportContainer
## A live preview of a void creature for the inventory screen: a copy of the
## void creature scene in its own little world, with the same data, look
## held weapon and shield, idling while the game is paused. Ctrl + drag on it to turn it.
##
## [method show_creature] builds the copy; [method clear] frees it (the
## screen does this when it closes, so the copy costs nothing in play).

const VOID_SCENE := preload("res://entities/void_creature/void_creature.tscn")

## Radians the copy turns per pixel dragged.
@export var turn_per_pixel: float = 0.012
@export var drag_requires_ctrl: bool = true
## Drawn behind the creature; matches the inventory panel. It is opaque
## because the eye glow is additive and vanishes over transparent pixels.
@export var background: Color = Color(0.09, 0.085, 0.115)
## Starting turn: a three-quarter view, so a holstered weapon on the hip
## shows.
@export var start_yaw: float = -0.7

var body: VoidCreature
var source: VoidCreature
var yaw: float = 0.0

var _viewport: SubViewport
var _camera: Camera3D


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_viewport = SubViewport.new()
	_viewport.name = "Viewport"
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 1.9
	_camera.position = Vector3(0, 1.6, 3.0)
	_camera.look_at_from_position(_camera.position, Vector3(0, 0.85, 0))
	# On the camera only, so the creature's own pixel capture stays transparent.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = background
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	_camera.environment = env
	_viewport.add_child(_camera)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-45, 30, 0)
	_viewport.add_child(sun)


func _gui_input(event: InputEvent) -> void:
	# Ctrl is read per event, so letting go of it mid-drag stops the turning.
	if (
		event is InputEventMouseMotion
		and (event.ctrl_pressed or not drag_requires_ctrl)
		and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		and not get_viewport().gui_is_dragging()
	):
		turn(event.relative.x * turn_per_pixel)
		accept_event()


## Shows a copy of [param creature] (data, appearance, weapon, shield).
func show_creature(creature: VoidCreature) -> void:
	clear()
	source = creature
	if creature == null:
		return
	# The screen resyncs the main hand. Follow the off-hand equipment here.
	creature.off_hand.shield_changed.connect(_on_source_shield_changed)
	creature.off_hand.weapon_changed.connect(_on_source_off_weapon_changed)
	_show_body(creature.data, creature.appearance, start_yaw)
	sync_weapon()
	sync_clothing()


## Shows a body and look without an inventory or a live creature to copy.
func show_body(data: CreatureData, appearance: VoidAppearance) -> void:
	var angle := yaw if body != null else start_yaw
	clear()
	_show_body(data, appearance, angle)


## Applies authored gear to a stand-alone preview without rolling inventory.
func show_loadout(loadout: Loadout) -> void:
	if body == null:
		return
	body.weapon.unequip()
	body.off_hand.unequip()
	body.off_hand.equip_weapon(null)
	for slot: int in EquipmentComponent.Slot.values():
		body.clothing.set_worn(slot, null)
	for item in loadout.equipped_items():
		if item is WeaponData:
			body.weapon.equip(item)
		elif item is ShieldData:
			body.off_hand.equip(item)
		else:
			body.clothing.set_worn(EquipmentComponent.slot_for(item), item)
	if loadout.start_drawn:
		body.weapon_visual.draw(false)
	else:
		body.weapon_visual.sheathe(false)


func frame(height: float, center: float) -> void:
	_camera.size = height
	_camera.look_at_from_position(Vector3(0, center + 0.25, 3.0), Vector3(0, center, 0))


func _show_body(data: CreatureData, appearance: VoidAppearance, angle: float) -> void:
	body = VOID_SCENE.instantiate() as VoidCreature
	body.name = "PreviewBody"
	body.data = data
	body.appearance = appearance
	_viewport.add_child(body)
	# A display copy: no physics, no grass trampling, no ring.
	body.set_physics_process(false)
	body.movement.set_physics_process(false)
	body.remove_from_group(&"grass_trampler")
	body.facing_indicator.visible = false
	body.collision_layer = 0
	body.hurtbox.collision_layer = 0
	yaw = angle
	_apply_yaw()
	body.visual.yaw = FacingComponent.yaw_of(body.facing.aim_vector)


## Copies the source's weapon, shield and whether the weapon is drawn, so
## the copy looks like the player: a holstered weapon (and a shield on the
## back) shows on the body.
func sync_weapon() -> void:
	if body == null or source == null:
		return
	body.weapon.equip(source.weapon.weapon)
	body.off_hand.equip(source.off_hand.shield)
	body.off_hand.equip_weapon(source.off_hand.weapon)
	if source.weapon_visual.drawn != body.weapon_visual.drawn:
		if source.weapon_visual.drawn:
			body.weapon_visual.draw(false)
		else:
			body.weapon_visual.sheathe(false)


## Dresses the copy in the source's worn clothing, hood up or down like it.
func sync_clothing() -> void:
	if body == null or source == null or source.clothing == null:
		return
	body.clothing.hood_up = source.clothing.hood_up
	for slot: int in EquipmentComponent.Slot.values():
		body.clothing.set_worn(slot, source.clothing.get_worn(slot))


func clear() -> void:
	if (
		is_instance_valid(source)
		and source.off_hand.shield_changed.is_connected(_on_source_shield_changed)
	):
		source.off_hand.shield_changed.disconnect(_on_source_shield_changed)
	if (
		is_instance_valid(source)
		and source.off_hand.weapon_changed.is_connected(_on_source_off_weapon_changed)
	):
		source.off_hand.weapon_changed.disconnect(_on_source_off_weapon_changed)
	if body != null:
		_viewport.remove_child(body)
		body.queue_free()
	body = null
	source = null


func turn(radians: float) -> void:
	yaw = wrapf(yaw + radians, -PI, PI)
	_apply_yaw()


func _on_source_shield_changed(_shield: ShieldData) -> void:
	sync_weapon()


func _on_source_off_weapon_changed(_weapon: WeaponData) -> void:
	sync_weapon()


func _apply_yaw() -> void:
	if body != null:
		# The camera looks down -Z, so +Z faces it.
		body.facing.face_towards(Vector3(sin(yaw), 0.0, cos(yaw)))
