extends GdUnitTestSuite
## The NPC scene and its profile.

const NPC := preload("res://entities/npc/npc.tscn")
const BRUTE := preload("res://entities/npc/unique/void_brute.tres")


func _npc(profile: NpcProfile) -> Npc:
	var npc := NPC.instantiate() as Npc
	npc.profile = profile
	add_child(auto_free(npc))
	return npc


func test_scene_is_a_void_creature_with_brain_and_bag_but_no_pickups() -> void:
	var npc := _npc(null)
	assert_object(npc).is_instanceof(VoidCreature)
	assert_object(npc.visual).is_same(npc.model)
	assert_object(npc.controller).is_instanceof(NpcController)
	assert_bool(npc.is_in_group(&"npc")).is_true()
	assert_bool(npc.is_in_group(&"player")).is_false()
	assert_object(npc.get_node_or_null("PickupComponent")).is_null()
	var brain := npc.controller as NpcController
	for part in [
		brain.body,
		brain.agent,
		brain.health,
		brain.stamina,
		brain.movement,
		brain.facing,
		brain.weapon,
		brain.weapon_visual,
		brain.attack
	]:
		assert_object(part).is_not_null()
	assert_object(npc.weapon.get_active_weapon()).is_same(npc.weapon.unarmed)


func test_profile_applies_body_look_and_gear() -> void:
	var npc := _npc(BRUTE)
	assert_object(npc.data).is_same(BRUTE.body)
	assert_float(npc.health.current_health).is_equal(150.0)
	assert_float(npc.health.max_health).is_equal(150.0)
	assert_str(npc.get_display_name()).is_equal("Void Brute")
	assert_object(npc.get_appearance()).is_same(BRUTE.appearance)
	assert_object(npc.appearance_component.appearance).is_same(BRUTE.appearance)
	(
		assert_int(npc.appearance_component.get_shape_nodes(VoidBodyShape.Region.FACE).size())
		. is_greater(0)
	)
	assert_str(String(npc.equipment.get_equipped(EquipmentComponent.Slot.MAIN_HAND).id)).is_equal(
		"generic_sword"
	)
	assert_str(String(npc.equipment.get_equipped(EquipmentComponent.Slot.BODY).id)).is_equal(
		"leather_vest"
	)
	assert_str(String(npc.equipment.get_equipped(EquipmentComponent.Slot.HEAD).id)).is_equal(
		"leather_cap"
	)
	assert_float(npc.hurtbox.armor).is_equal(npc.equipment.get_total_armor())
	assert_bool(npc.weapon_visual.drawn).is_false()


func test_brute_looks_unlike_the_player() -> void:
	assert_bool(BRUTE.unique).is_true()
	assert_int(BRUTE.appearance.skin_shade).is_equal(VoidAppearance.SkinShade.NIGHT)
	assert_float(BRUTE.appearance.eye_color.r).is_greater(BRUTE.appearance.eye_color.b)
	assert_int(BRUTE.appearance.face_shape.region).is_equal(VoidBodyShape.Region.FACE)


func test_profile_body_can_be_applied_to_a_ready_creature() -> void:
	var npc := _npc(null)
	BRUTE.apply_body(npc)
	assert_float(npc.health.current_health).is_equal(150.0)
	assert_object(npc.appearance_component.appearance).is_same(BRUTE.appearance)


func test_empty_profile_keeps_the_scene_defaults() -> void:
	var npc := _npc(NpcProfile.new())
	assert_object(npc.data).is_not_null()
	assert_object(npc.weapon.weapon).is_null()
	assert_bool(npc.inventory.is_empty()).is_true()


func test_spawner_places_an_npc_made_from_the_profile() -> void:
	var parent := auto_free(Node3D.new()) as Node3D
	add_child(parent)
	var npc := NpcSpawner.spawn(BRUTE, Transform3D(Basis.IDENTITY, Vector3(3, 0, 4)), parent)
	assert_object(npc.get_parent()).is_same(parent)
	assert_vector(npc.global_position).is_equal(Vector3(3, 0, 4))
	assert_float(npc.health.max_health).is_equal(150.0)
	(npc.controller as NpcController).tick(0.016)
	assert_vector((npc.controller as NpcController).home_position).is_equal(Vector3(3, 0, 4))


func test_two_npcs_share_a_profile_but_not_state() -> void:
	var first := _npc(BRUTE)
	var second := _npc(BRUTE)
	first.health.take_damage(50.0)
	first.equipment.unequip(EquipmentComponent.Slot.BODY)
	assert_float(second.health.current_health).is_equal(150.0)
	assert_object(second.equipment.get_equipped(EquipmentComponent.Slot.BODY)).is_not_null()
