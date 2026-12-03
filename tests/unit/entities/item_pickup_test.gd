extends GdUnitTestSuite
## ItemPickup as a physics object (model, settling, scattering) and the
## PickupComponent: focus, cycling, interact, show pickups, auto-pickup, a full bag.

const PICKUP := preload("res://entities/pickups/item_pickup.tscn")
const PLAYER := preload("res://entities/characters/player/player.tres")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const SPEAR := preload("res://items/weapons/generic_spear.tres")
const POTION := preload("res://items/consumables/health_potion.tres")
const BREAD := preload("res://items/consumables/bread.tres")
const CAP := preload("res://items/equipment/leather_cap.tres")

var _player: VoidCreature
var _pickups: PickupComponent
var _inventory: InventoryComponent


func before_test() -> void:
	_player = PLAYER.instantiate() as VoidCreature
	add_child(_player)
	_player.set_physics_process(false)
	_pickups = _player.get_node("PickupComponent") as PickupComponent
	_pickups.set_physics_process(false)
	_inventory = _player.get_node("InventoryComponent") as InventoryComponent


func after_test() -> void:
	_player.free()
	for node in get_tree().get_nodes_in_group(&"item_pickup"):
		node.free()


## A pickup frozen in place so physics doesn't move it during the test.
func _spawn(item: ItemData, count: int, pos: Vector3) -> ItemPickup:
	var pickup := PICKUP.instantiate() as ItemPickup
	pickup.item = item
	pickup.count = count
	pickup.freeze = true
	add_child(pickup)
	pickup.global_position = pos
	return pickup


func _press() -> void:
	_player.controller.interact_override = true
	_pickups.update()
	_player.controller.interact_override = null


func test_is_a_physics_body_on_the_items_layer() -> void:
	var pickup := _spawn(POTION, 3, Vector3(10, 0, 0))
	assert_object(pickup).is_instanceof(RigidBody3D)
	assert_int(pickup.collision_layer).is_equal(ItemPickup.ITEMS_LAYER)
	assert_int(pickup.collision_mask & 1).is_equal(1)
	assert_int(pickup.collision_mask & ItemPickup.ITEMS_LAYER).is_equal(ItemPickup.ITEMS_LAYER)
	assert_vector(pickup.get_box_size()).is_greater(Vector3(0.05, 0.05, 0.05))
	assert_array(pickup.find_children("*", "Label3D", true, false)).is_empty()


func test_falls_and_settles_on_the_ground() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10, 1, 10)
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	add_child(ground)
	ground.global_position = Vector3(20, 0, 0)
	var pickup := PICKUP.instantiate() as ItemPickup
	pickup.item = CAP
	add_child(pickup)
	pickup.global_position = Vector3(20, 1.5, 0)
	for i in 120:
		await get_tree().physics_frame
	# Resting on top of the ground: its centre is about half its height up.
	assert_float(pickup.global_position.y).is_between(0.05, 0.3)
	assert_float(pickup.linear_velocity.length()).is_less(0.2)
	ground.free()


## What the player carries after each refusal is up to this bag: it takes at
## most [member room] items.
class SmallBag:
	extends InventoryComponent
	var room: int = 0

	func add_item(item: ItemData, amount: int = 1) -> int:
		var fits := mini(room, amount)
		room -= fits
		return super(item, fits) if fits > 0 else 0


## Presses interact and keeps it down for [param steps] steps.
func _hold(steps: int = 1) -> void:
	_player.controller.interact_held_override = true
	_player.controller.interact_override = true
	_pickups.update()
	_player.controller.interact_override = false
	for i in steps:
		_pickups.update()


func _release() -> void:
	_player.controller.interact_held_override = false
	_pickups.update()


## Holds or lets go of the show pickups button.
func _show_pickups(on: bool) -> void:
	_player.controller.show_pickups_override = on
	_pickups.update()


func _face(direction: Vector3) -> void:
	_player.facing.face_towards(direction)


func _use_bag(room: int) -> SmallBag:
	var bag := SmallBag.new()
	bag.room = room
	_player.add_child(bag)
	_pickups.inventory = bag
	return bag


func _make_ground(at: Vector3) -> StaticBody3D:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12, 1, 12)
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	add_child(ground)
	ground.global_position = at
	return ground


# --- look ---------------------------------------------------------------


func test_consumables_show_their_models() -> void:
	for item: ItemData in [POTION, BREAD]:
		assert_str(item.model.resource_path).is_equal(
			"res://assets/items/consumables/%s.glb" % item.id
		)
		var pickup := _spawn(item, 1, Vector3(10, 0, 0))
		var mesh := (
			pickup.get_model().find_children("*", "MeshInstance3D", true, false)[0]
			as MeshInstance3D
		)
		assert_object(mesh.mesh).is_instanceof(ArrayMesh)
		# The box fits the model and the model is centred in it.
		var bounds := ItemPickup.mesh_bounds(pickup.get_model())
		assert_vector(pickup.get_box_size()).is_equal_approx(
			bounds.size.max(Vector3.ONE * ItemPickup.MIN_MODEL_THICKNESS), Vector3.ONE * 0.001
		)
		assert_vector(pickup.get_model().position + bounds.get_center()).is_equal_approx(
			Vector3.ZERO, Vector3.ONE * 0.001
		)
		# Hand-sized next to the 1.5 m player.
		assert_float(pickup.get_box_size().y).is_between(0.1, 0.35)


func test_weapons_show_their_model_scene_and_others_a_placeholder() -> void:
	assert_object(ItemPickup.get_model_scene(SWORD)).is_same(SWORD.model_scene)
	var sword := _spawn(SWORD, 1, Vector3(10, 0, 0))
	(
		assert_object(
			(
				(
					sword.get_model().find_children("*", "MeshInstance3D", true, false)[0]
					as MeshInstance3D
				)
				. mesh
			)
		)
		. is_instanceof(ArrayMesh)
	)
	assert_object(ItemPickup.get_model_scene(CAP)).is_null()
	var cap := _spawn(CAP, 1, Vector3(10, 0, 0))
	assert_object((cap.get_model().get_child(0) as MeshInstance3D).mesh).is_instanceof(BoxMesh)


func test_highlight_outlines_without_touching_shared_materials() -> void:
	var potion := _spawn(POTION, 1, Vector3(10, 0, 0))
	potion.set_highlighted(true)
	var outline := potion.get_outline()
	assert_bool(outline.visible).is_true()
	# Rings the item's own picture.
	assert_object(outline.mesh).is_same(potion.get_display().mesh)
	potion.set_highlighted(false)
	assert_bool(outline.visible).is_false()


# --- pixel look ----------------------------------------------------------


func _get_capture() -> ItemCapture:
	return ItemCapture.of(get_viewport())


func test_items_share_one_capture_at_the_players_texel_size() -> void:
	var items: Array[ItemPickup] = []
	for item: ItemData in [POTION, BREAD, SWORD, SPEAR, CAP]:
		items.append(_spawn(item, 1, Vector3(10 + items.size(), 0, 0)))
	await get_tree().process_frame
	_get_capture().update()
	assert_int(_get_capture().get_item_count()).is_equal(5)
	assert_float(ItemCapture.PIXEL_SIZE).is_equal_approx(_player.model.pixel_size, 0.0001)
	var regions: Array[Rect2] = []
	for pickup in items:
		assert_array(pickup.find_children("*", "SubViewport", true, false)).is_empty()
		var uvs: PackedVector2Array = pickup.get_display().mesh.surface_get_arrays(0)[
			Mesh.ARRAY_TEX_UV
		]
		var region := Rect2(uvs[0], uvs[5] - uvs[0])
		assert_bool(Rect2(0, 0, 1, 1).encloses(region)).is_true()
		# Each has a part of the picture to itself, at the same texel size.
		for other in regions:
			assert_bool(region.intersects(other)).is_false()
		regions.append(region)
		var box := pickup.get_display().mesh.get_aabb().size
		assert_float(region.size.x * _get_capture().get_capture_viewport().size.x).is_equal_approx(
			box.x / ItemCapture.PIXEL_SIZE, 0.01
		)
		assert_float(box.x).is_greater(pickup.get_box_size().length())
	items[1].free()
	assert_int(_get_capture().get_item_count()).is_equal(4)


func test_still_items_are_not_drawn_again() -> void:
	var pickup := _spawn(BREAD, 1, Vector3(10, 0, 0))
	pickup.set_physics_process(false)
	await get_tree().process_frame
	_get_capture().update()
	var before := _get_capture().get_redraw_count()
	for i in 5:
		_get_capture().update()
	assert_int(_get_capture().get_redraw_count()).is_equal(before)
	pickup.global_position.x += 0.5
	_get_capture().update()
	assert_int(_get_capture().get_redraw_count()).is_equal(before + 1)
	# The quad follows, on the texel grid.
	assert_float(pickup.get_display().global_position.distance_to(pickup.global_position)).is_less(
		ItemCapture.PIXEL_SIZE
	)


func test_the_mesh_in_the_world_only_casts_the_shadow() -> void:
	for item: ItemData in [POTION, SWORD, CAP]:
		var pickup := _spawn(item, 1, Vector3(10, 0, 0))
		for node in pickup.get_model().find_children("*", "MeshInstance3D", true, false):
			assert_int((node as MeshInstance3D).cast_shadow).is_equal(
				GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			)


func test_captured_models_are_toon_shaded() -> void:
	for item: ItemData in [POTION, SWORD, CAP]:
		var pickup := _spawn(item, 1, Vector3(10, 0, 0))
		var meshes := _get_capture().get_capture_viewport().find_children(
			"*", "MeshInstance3D", true, false
		)
		assert_array(meshes).is_not_empty()
		for mesh: MeshInstance3D in meshes:
			var material := mesh.get_active_material(0) as ShaderMaterial
			assert_object(material).is_not_null()
			assert_str(material.shader.resource_path).ends_with("toon_model.gdshader")
		pickup.free()


func test_outline_survives_moving_to_another_parent() -> void:
	var pickup := _spawn(POTION, 1, Vector3(10, 0, 0))
	pickup.set_highlighted(true)
	var parent := Node3D.new()
	add_child(parent)
	pickup.reparent(parent)
	assert_bool(pickup.get_outline().visible).is_true()
	assert_object(pickup.get_outline().mesh).is_same(pickup.get_display().mesh)
	parent.free()


# --- settling and scattering ---------------------------------------------


func test_freezes_once_settled_and_a_toss_wakes_it() -> void:
	var ground := _make_ground(Vector3(20, 0, 0))
	for item: ItemData in [POTION, BREAD, SWORD]:
		var pickup := PICKUP.instantiate() as ItemPickup
		pickup.item = item
		add_child(pickup)
		pickup.global_position = Vector3(20, 0.6, 0)
		var got: Array = []
		pickup.landed.connect(func() -> void: got.append(true))
		for i in 270:
			await get_tree().physics_frame
			if pickup.is_settled():
				break
		assert_bool(pickup.is_settled() and pickup.freeze).is_true()
		assert_int(got.size()).is_equal(1)
		assert_float(pickup.global_position.y).is_between(0.005, 0.2)
		# Lying down, not balanced on its pommel or crust.
		assert_bool(pickup.is_balanced_on_end()).is_false()
		pickup.toss(Vector3.UP * 2.0)
		assert_bool(pickup.freeze).is_false()
		pickup.free()
	ground.free()


func test_scatter_lands_items_apart() -> void:
	var ground := _make_ground(Vector3(20, 0, 0))
	await get_tree().physics_frame
	var drops: Array[ItemPickup] = []
	for item: ItemData in [POTION, BREAD, SWORD, CAP, SPEAR]:
		var pickup := PICKUP.instantiate() as ItemPickup
		pickup.item = item
		add_child(pickup)
		drops.append(pickup)
	ItemPickup.scatter(drops, Vector3(20, 0.7, 0))
	await _wait_settled(drops)
	_assert_apart(drops)
	ground.free()


func test_repeated_drops_at_one_spot_land_apart() -> void:
	var ground := _make_ground(Vector3(20, 0, 0))
	await get_tree().physics_frame
	var drops: Array[ItemPickup] = []
	for item: ItemData in [POTION, BREAD, CAP, POTION]:
		var pickup := PICKUP.instantiate() as ItemPickup
		pickup.item = item
		add_child(pickup)
		pickup.global_position = Vector3(20, 0.7, 0)
		pickup.toss(Vector3(0.6, 1.0, 0.0))
		drops.append(pickup)
	await _wait_settled(drops)
	_assert_apart(drops)
	ground.free()


func test_a_count_of_five_becomes_five_singles() -> void:
	var ground := _make_ground(Vector3(20, 0, 0))
	await get_tree().physics_frame
	for tossed: bool in [true, false]:
		var pickup := PICKUP.instantiate() as ItemPickup
		pickup.item = POTION
		pickup.count = 5
		add_child(pickup)
		pickup.global_position = Vector3(20, 0.7, 0)
		if tossed:
			pickup.toss(Vector3(0.6, 1.0, 0.0))
		await get_tree().physics_frame
		var singles: Array[ItemPickup] = []
		for node in get_tree().get_nodes_in_group(&"item_pickup"):
			singles.append(node as ItemPickup)
		assert_int(singles.size()).is_equal(5)
		for single in singles:
			assert_int(single.count).is_equal(1)
			assert_object(single.item).is_same(POTION)
			# Dropped ones aren't vacuumed up again; placed ones may be.
			assert_bool(single.auto_pickup_blocked).is_equal(tossed)
		await _wait_settled(singles)
		_assert_apart(singles)
		for single in singles:
			single.free()
	ground.free()


func test_an_item_settling_against_another_hops_clear() -> void:
	var ground := _make_ground(Vector3(20, 0, 0))
	var first := PICKUP.instantiate() as ItemPickup
	var second := PICKUP.instantiate() as ItemPickup
	for pickup: ItemPickup in [first, second]:
		pickup.item = POTION
		add_child(pickup)
		# Dropped without a toss, the second right beside the first.
		pickup.global_position = Vector3(20.0 if pickup == first else 20.2, 0.3, 0)
		await _wait_settled([pickup])
	_assert_apart([first, second], ItemPickup.CROWDED_DISTANCE)
	ground.free()


func test_ring_offsets_keep_their_spacing() -> void:
	for amount in [1, 2, 5, 12]:
		var offsets := ItemPickup.ring_offsets(amount, 0.5)
		assert_int(offsets.size()).is_equal(amount)
		for i in amount:
			for j in range(i + 1, amount):
				assert_float(offsets[i].distance_to(offsets[j])).is_greater_equal(0.499)


func _wait_settled(drops: Array[ItemPickup]) -> void:
	for i in 300:
		await get_tree().physics_frame
		if drops.all(func(p: ItemPickup) -> bool: return p.is_settled()):
			break


func _assert_apart(drops: Array[ItemPickup], spacing: float = 0.5) -> void:
	for i in drops.size():
		assert_bool(drops[i].is_settled()).is_true()
		# On the ground, neither sunk in nor hovering.
		assert_float(drops[i].global_position.y - drops[i].get_drop_to_lowest()).is_between(
			-0.005, 0.02
		)
		for j in range(i + 1, drops.size()):
			var gap := drops[i].global_position - drops[j].global_position
			assert_float(Vector2(gap.x, gap.z).length()).is_greater_equal(spacing)


# --- focus ---------------------------------------------------------------


func test_focuses_the_best_item_in_reach() -> void:
	_face(Vector3.RIGHT)
	var far := _spawn(POTION, 1, Vector3(1.9, 0, 0))
	var near := _spawn(SWORD, 1, Vector3(0.6, 0, 0))
	var mid := _spawn(BREAD, 1, Vector3(1.7, 0, 0))
	var got: Array = []
	_pickups.focus_changed.connect(func(p: ItemPickup) -> void: got.append(p))
	_pickups.update()
	assert_array(_pickups.nearby).contains_exactly([near, mid])
	assert_bool(_pickups.nearby.has(far)).is_false()
	assert_object(_pickups.focused).is_same(near)
	assert_array(got).contains_exactly([near])
	_player.global_position = Vector3(10, 0, 0)
	_pickups.update()
	assert_array(_pickups.nearby).is_empty()
	assert_object(_pickups.focused).is_null()


func test_facing_beats_a_small_difference_in_distance() -> void:
	var west := _spawn(POTION, 1, Vector3(-0.8, 0, 0))
	var east := _spawn(BREAD, 1, Vector3(1.0, 0, 0))
	_face(Vector3.RIGHT)
	assert_float(_pickups.score(east)).is_equal_approx(1.0, 0.01)
	assert_float(_pickups.score(west)).is_equal_approx(0.8 + _pickups.facing_weight * PI, 0.01)
	_pickups.update()
	assert_object(_pickups.focused).is_same(east)
	# Turning towards the other one focuses it.
	_face(Vector3.LEFT)
	_pickups.update()
	assert_object(_pickups.focused).is_same(west)


func test_focus_is_sticky() -> void:
	_pickups.facing = null
	var a := _spawn(POTION, 1, Vector3(0.9, 0, 0))
	var b := _spawn(BREAD, 1, Vector3(-1.0, 0, 0))
	_pickups.update()
	assert_object(_pickups.focused).is_same(a)
	# b is a little nearer: not enough.
	_player.global_position = Vector3(-0.1, 0, 0)
	_pickups.update()
	assert_object(_pickups.focused).is_same(a)
	# More than 20% better: it takes the focus.
	_player.global_position = Vector3(-0.2, 0, 0)
	_pickups.update()
	assert_object(_pickups.focused).is_same(b)


func test_cycling_goes_round_the_items_in_reach() -> void:
	_face(Vector3.RIGHT)
	var a := _spawn(POTION, 1, Vector3(0.7, 0, 0))
	var b := _spawn(BREAD, 1, Vector3(0.9, 0, 0))
	var c := _spawn(CAP, 1, Vector3(1.2, 0, 0))
	_pickups.update()
	assert_object(_pickups.focused).is_same(a)
	assert_int(_pickups.get_focus_number()).is_equal(1)
	# Tab only works while the loot is shown.
	_player.controller.cycle_pickup_override = true
	_pickups.update()
	assert_object(_pickups.focused).is_same(a)
	_player.controller.cycle_pickup_override = null
	_show_pickups(true)
	for expected: ItemPickup in [b, c, a]:
		_player.controller.cycle_pickup_override = true
		_pickups.update()
		_player.controller.cycle_pickup_override = null
		# The choice holds while standing still.
		_pickups.update()
		assert_object(_pickups.focused).is_same(expected)
	_pickups.cycle_focus(-1)
	assert_object(_pickups.focused).is_same(c)


func test_cycled_choice_is_dropped_when_walking_or_turning_away() -> void:
	_face(Vector3.RIGHT)
	var a := _spawn(POTION, 1, Vector3(0.7, 0, 0))
	var b := _spawn(CAP, 1, Vector3(1.7, 0, 0.1))
	_pickups.update()
	_pickups.cycle_focus()
	assert_object(_pickups.focused).is_same(b)
	_player.global_position = Vector3(0.4, 0, 0)
	_pickups.update()
	assert_object(_pickups.focused).is_same(b)
	_player.global_position = Vector3(0.55, 0, 0)
	_pickups.update()
	assert_object(_pickups.focused).is_same(a)


func test_hover_focuses_an_item_in_reach_only() -> void:
	_face(Vector3.RIGHT)
	var a := _spawn(POTION, 1, Vector3(0.7, 0, 0))
	var b := _spawn(BREAD, 1, Vector3(-1.2, 0, 0))
	var far := _spawn(CAP, 1, Vector3(4, 0, 0))
	_pickups.update()
	_pickups.set_hovered(b)
	_pickups.update()
	assert_object(_pickups.focused).is_same(b)
	_pickups.set_hovered(far)
	_pickups.update()
	assert_object(_pickups.focused).is_same(a)


# --- taking ---------------------------------------------------------------


func test_nothing_happens_without_the_button() -> void:
	var pickup := _spawn(POTION, 2, Vector3(0.5, 0, 0))
	_pickups.update()
	assert_int(_inventory.count_of(POTION)).is_equal(0)
	assert_bool(pickup.is_queued_for_deletion()).is_false()


func test_single_pickup_goes_straight_into_inventory() -> void:
	var pickup := _spawn(POTION, 1, Vector3(0.5, 0, 0))
	var got: Array = []
	_pickups.picked_up.connect(func(i: ItemData, n: int) -> void: got.append([i, n]))
	_press()
	assert_int(_inventory.count_of(POTION)).is_equal(1)
	assert_bool(pickup.is_queued_for_deletion()).is_true()
	assert_array(_pickups.nearby).is_empty()
	assert_object(_pickups.focused).is_null()
	assert_array(got).contains_exactly([[POTION, 1]])


func test_weapon_pickup_goes_into_the_bag_and_leaves_the_hand_empty() -> void:
	var equipment := _player.get_node("EquipmentComponent") as EquipmentComponent
	var sword := _spawn(SWORD, 1, Vector3(0.5, 0, 0))
	_press()
	assert_bool(sword.is_queued_for_deletion()).is_true()
	assert_object(_player.weapon.weapon).is_null()
	assert_object(equipment.get_equipped(EquipmentComponent.Slot.MAIN_HAND)).is_null()
	assert_int(_inventory.count_of(SWORD)).is_equal(1)


func test_weapon_goes_into_bag_when_hand_is_full() -> void:
	_player.weapon.equip(SWORD)
	_spawn(SPEAR, 1, Vector3(0.5, 0, 0))
	_press()
	assert_object(_player.weapon.weapon).is_same(SWORD)
	assert_int(_inventory.count_of(SPEAR)).is_equal(1)


func test_weapons_are_never_taken_by_walking_over_them() -> void:
	var pickup := _spawn(SWORD, 1, Vector3(0.1, 0, 0))
	_pickups.update()
	assert_object(_player.weapon.weapon).is_null()
	assert_bool(pickup.is_queued_for_deletion()).is_false()
	assert_bool(SWORD.auto_pickup).is_false()


func test_tap_takes_only_the_focused_item_without_revealing() -> void:
	_face(Vector3.RIGHT)
	_spawn(POTION, 1, Vector3(0.7, 0, 0))
	var bread := _spawn(BREAD, 1, Vector3(1.0, 0, 0))
	_hold()
	assert_bool(_pickups.revealing).is_false()
	assert_int(_inventory.count_of(POTION)).is_equal(0)
	_release()
	assert_int(_inventory.count_of(POTION)).is_equal(1)
	_pickups.update()
	assert_int(_inventory.count_of(BREAD)).is_equal(0)
	assert_object(_pickups.focused).is_same(bread)


func test_holding_interact_never_reveals() -> void:
	_spawn(POTION, 1, Vector3(0.7, 0, 0))
	var got: Array = []
	_pickups.revealing_changed.connect(func(on: bool) -> void: got.append(on))
	_hold(120)
	assert_array(got).is_empty()
	_release()
	assert_int(_inventory.count_of(POTION)).is_equal(1)
	assert_array(got).is_empty()


func test_show_pickups_reveals_while_held_and_takes_nothing() -> void:
	_spawn(POTION, 1, Vector3(0.7, 0, 0))
	var got: Array = []
	_pickups.revealing_changed.connect(func(on: bool) -> void: got.append(on))
	_show_pickups(true)
	assert_bool(_pickups.revealing).is_true()
	_show_pickups(false)
	assert_bool(_pickups.revealing).is_false()
	assert_array(got).contains_exactly([true, false])
	assert_int(_inventory.count_of(POTION)).is_equal(0)


func test_interact_takes_the_chosen_item_while_revealing() -> void:
	_face(Vector3.RIGHT)
	_spawn(POTION, 1, Vector3(0.7, 0, 0))
	var cap := _spawn(CAP, 1, Vector3(1.0, 0, 0))
	_show_pickups(true)
	_pickups.cycle_focus()
	assert_object(_pickups.focused).is_same(cap)
	_hold()
	_release()
	assert_int(_inventory.count_of(CAP)).is_equal(1)
	assert_int(_inventory.count_of(POTION)).is_equal(0)
	# Ctrl is still down: the loot stays shown.
	assert_bool(_pickups.revealing).is_true()


## The real keys: PlayerController reading the input map.
func test_ctrl_key_reveals_and_f_key_only_picks_up() -> void:
	_spawn(POTION, 1, Vector3(0.7, 0, 0))
	_pickups.set_physics_process(true)
	_key(KEY_CTRL, true)
	await _ticks()
	assert_bool(_pickups.revealing).is_true()
	_key(KEY_CTRL, false)
	await _ticks()
	assert_bool(_pickups.revealing).is_false()
	_key(KEY_F, true)
	assert_bool(_player.controller.is_interact_held()).is_true()
	assert_bool(_player.controller.is_show_pickups_held()).is_false()
	await _ticks()
	assert_bool(_pickups.revealing).is_false()
	_key(KEY_F, false)
	await _ticks()
	assert_int(_inventory.count_of(POTION)).is_equal(1)


## Lets the component run two real physics steps.
func _ticks() -> void:
	for i in 3:
		await get_tree().physics_frame


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	event.ctrl_pressed = code == KEY_CTRL and down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func test_turning_while_holding_changes_what_is_taken() -> void:
	_face(Vector3.RIGHT)
	_spawn(POTION, 1, Vector3(1.0, 0, 0))
	_spawn(CAP, 1, Vector3(-1.0, 0, 0))
	_hold()
	_face(Vector3.LEFT)
	_pickups.update()
	_release()
	assert_int(_inventory.count_of(CAP)).is_equal(1)
	assert_int(_inventory.count_of(POTION)).is_equal(0)


func test_cancelling_takes_nothing_until_the_next_press() -> void:
	_spawn(POTION, 1, Vector3(0.7, 0, 0))
	_show_pickups(true)
	_hold()
	_pickups.cancel()
	assert_bool(_pickups.revealing).is_false()
	_pickups.update()
	assert_bool(_pickups.revealing).is_false()
	_release()
	assert_int(_inventory.count_of(POTION)).is_equal(0)
	_hold()
	_release()
	assert_int(_inventory.count_of(POTION)).is_equal(1)
	_show_pickups(false)
	_show_pickups(true)
	assert_bool(_pickups.revealing).is_true()


func test_releasing_with_nothing_in_reach_takes_nothing() -> void:
	_spawn(POTION, 1, Vector3(0.7, 0, 0))
	_hold()
	_player.global_position = Vector3(10, 0, 0)
	_release()
	assert_int(_inventory.count_of(POTION)).is_equal(0)


func test_dying_or_pausing_while_showing_cancels() -> void:
	_spawn(POTION, 1, Vector3(0.7, 0, 0))
	_show_pickups(true)
	assert_bool(_pickups.revealing).is_true()
	get_tree().paused = true
	get_tree().paused = false
	assert_bool(_pickups.revealing).is_false()
	_show_pickups(false)
	_show_pickups(true)
	assert_bool(_pickups.revealing).is_true()
	_player.health.take_damage(10000.0)
	_pickups.update()
	assert_bool(_pickups.revealing).is_false()


func test_full_bag_leaves_the_item() -> void:
	_use_bag(0)
	var pickup := _spawn(CAP, 1, Vector3(0.7, 0, 0))
	var got: Array = []
	_pickups.refused.connect(func(p: ItemPickup) -> void: got.append(p))
	_press()
	assert_array(got).contains_exactly([pickup])
	assert_bool(pickup.is_queued_for_deletion()).is_false()
	assert_object(_pickups.focused).is_same(pickup)


func test_give_to_takes_exactly_one() -> void:
	var pickup := _spawn(POTION, 3, Vector3(0.7, 0, 0))
	var got: Array = []
	pickup.picked_up.connect(func(_by: Node, _i: ItemData, n: int) -> void: got.append(n))
	assert_bool(pickup.give_to(_inventory)).is_true()
	assert_int(_inventory.count_of(POTION)).is_equal(1)
	assert_array(got).contains_exactly([1])
	assert_int(pickup.count).is_equal(2)


func test_singles_merge_into_one_bag_stack() -> void:
	for i in 3:
		_spawn(POTION, 1, Vector3(0.7, 0, 0))
	for i in 3:
		_press()
	assert_int(_inventory.get_stacks().size()).is_equal(1)
	assert_int(_inventory.get_stacks()[0].count).is_equal(3)


# --- auto-pickup -----------------------------------------------------------


func test_touching_a_carried_consumable_takes_it() -> void:
	assert_bool(POTION.auto_pickup and BREAD.auto_pickup).is_true()
	_inventory.add_item(POTION, 1)
	_spawn(POTION, 1, Vector3(0.5, 0, 0))
	var bread := _spawn(BREAD, 1, Vector3(0.4, 0, 0))
	var far := _spawn(POTION, 1, Vector3(1.0, 0, 0))
	_pickups.update()
	assert_int(_inventory.count_of(POTION)).is_equal(2)
	# None carried yet, and not touched yet.
	assert_int(_inventory.count_of(BREAD)).is_equal(0)
	assert_bool(bread.is_queued_for_deletion() or far.is_queued_for_deletion()).is_false()


func test_a_tossed_item_waits_until_the_player_steps_away() -> void:
	_inventory.add_item(POTION, 1)
	var pickup := _spawn(POTION, 1, Vector3(0.4, 0, 0))
	pickup.toss(Vector3.UP)
	pickup.freeze = true
	_pickups.update()
	assert_int(_inventory.count_of(POTION)).is_equal(1)
	_player.global_position = Vector3(5, 0, 0)
	_pickups.update()
	_player.global_position = Vector3.ZERO
	_pickups.update()
	assert_int(_inventory.count_of(POTION)).is_equal(2)


func test_dead_player_cannot_pick_up() -> void:
	var pickup := _spawn(POTION, 1, Vector3(0.5, 0, 0))
	_player.health.take_damage(10000.0)
	_press()
	assert_int(_inventory.count_of(POTION)).is_equal(0)
	assert_bool(pickup.is_queued_for_deletion()).is_false()
	assert_array(_pickups.nearby).is_empty()


func test_input_actions_are_mapped() -> void:
	assert_bool(InputMap.has_action(&"interact")).is_true()
	assert_bool(InputMap.has_action(&"inventory")).is_true()
	assert_str(PickupComponent.key_label(&"cycle_pickup")).is_equal("Tab")
	assert_str(PickupComponent.key_label(&"show_pickups")).is_equal("Ctrl")
	assert_int(InputMap.action_get_events(&"show_pickups").size()).is_equal(1)
	assert_str(PickupComponent.key_label(&"interact")).is_equal("F")
	assert_str(_pickups.get_key_label()).is_equal("F")
