extends GdUnitTestSuite
## Worn linen clothing drawn on the void's skeleton: in both model copies,
## fitted per body, hood up or down, and gone again when taken off. The linen
## cloak is cloth simulated at runtime (see cloth_cloak_test.gd).

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const FEMALE := preload("res://entities/void_creature/generic_void_female.tres")
const TUNIC := preload("res://items/equipment/linen_tunic.tres")
const TROUSERS := preload("res://items/equipment/linen_trousers.tres")
const CAPE := preload("res://items/equipment/linen_hooded_cape.tres")
const VEST := preload("res://items/equipment/leather_vest.tres")
const CLOTHING_DIR := "res://assets/characters/void_creature/clothing/"
const BODIES := {
	"male": "res://assets/characters/void_creature/void_male.glb",
	"female": "res://assets/characters/void_creature/void_female.glb",
}

const BODY := EquipmentComponent.Slot.BODY
const LEGS := EquipmentComponent.Slot.LEGS
const CLOAK := EquipmentComponent.Slot.CLOAK


func _spawn(female: bool = false) -> VoidCreature:
	var creature := VOID.instantiate() as VoidCreature
	if female:
		creature.data = FEMALE
	add_child(creature)
	return creature


func _mesh_of(node: Node) -> Mesh:
	return (node as MeshInstance3D).mesh


func test_worn_tunic_is_skinned_to_the_body_skeleton_in_both_copies() -> void:
	var creature := _spawn()
	creature.clothing.set_worn(BODY, TUNIC)
	var nodes := creature.clothing.get_slot_nodes(BODY)
	assert_int(nodes.size()).is_equal(2)
	for node: MeshInstance3D in nodes:
		var skeleton := node.get_parent() as Skeleton3D
		assert_object(skeleton).is_not_null()
		assert_object(node.get_node(node.skeleton)).is_same(skeleton)
		for bind in node.skin.get_bind_count():
			var bone := node.skin.get_bind_bone(bind)
			assert_int(bone).is_not_equal(-1)
			assert_str(String(skeleton.get_bone_name(bone))).is_equal(String(node.skin.get_bind_name(bind)))
	creature.free()


func test_clothing_skeletons_match_the_body_rest() -> void:
	# The garments are rebound by bone name, so their skin binds only line up
	# if each clothing glb imports to the same rest as its body.
	for body: String in BODIES:
		var model := (load(BODIES[body]) as PackedScene).instantiate()
		var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		for file in DirAccess.get_files_at(CLOTHING_DIR + body):
			if not file.ends_with(".glb"):
				continue
			var garment := (load(CLOTHING_DIR + body + "/" + file) as PackedScene).instantiate()
			var own := garment.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
			for bone in own.get_bone_count():
				var index := skeleton.find_bone(own.get_bone_name(bone))
				assert_int(index).is_not_equal(-1)
				var a := own.get_bone_global_rest(bone).origin
				var b := skeleton.get_bone_global_rest(index).origin
				assert_float(a.distance_to(b)).override_failure_message(
					"%s %s %s" % [body, file, own.get_bone_name(bone)]
				).is_less(0.001)
			garment.free()
		model.free()


func test_female_body_wears_the_female_fit() -> void:
	var creature := _spawn(true)
	assert_bool(creature.clothing.is_female_body()).is_true()
	creature.clothing.set_worn(LEGS, TROUSERS)
	var female := (TROUSERS.female_mesh_scene.instantiate() as Node)
	var expected := (female.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	for node in creature.clothing.get_slot_nodes(LEGS):
		assert_object(_mesh_of(node)).is_same(expected)
	female.free()
	creature.free()


func test_hood_goes_up_and_hides_hair() -> void:
	var hooded := _hooded()
	var creature := _spawn()
	creature.clothing.set_worn(CLOAK, hooded)
	assert_bool(creature.clothing.has_hood()).is_true()
	assert_bool(creature.clothing.covers_hair()).is_false()
	var down := _mesh_of(creature.clothing.get_slot_nodes(CLOAK)[0])
	creature.clothing.toggle_hood()
	assert_bool(creature.clothing.covers_hair()).is_true()
	var nodes := creature.clothing.get_slot_nodes(CLOAK)
	assert_int(nodes.size()).is_equal(2)
	assert_object(_mesh_of(nodes[0])).is_not_same(down)
	creature.clothing.toggle_hood()
	assert_object(_mesh_of(creature.clothing.get_slot_nodes(CLOAK)[0])).is_same(down)
	creature.free()


## A hooded garment made of two linen meshes (no hooded cloak ships now).
func _hooded() -> EquipmentData:
	var hooded := EquipmentData.new()
	hooded.slot = CLOAK
	hooded.id = &"test_hood"
	hooded.mesh_scene = TUNIC.mesh_scene
	hooded.hood_up_mesh_scene = TROUSERS.mesh_scene
	return hooded


func test_the_linen_cloak_is_cloth_with_its_hood_always_up() -> void:
	var creature := _spawn()
	var hood_signals := []
	creature.clothing.hood_changed.connect(func(up: bool) -> void: hood_signals.append(up))
	creature.clothing.set_worn(CLOAK, CAPE)
	# Nothing to toggle, but the hood covers the hair as soon as it goes on.
	assert_bool(creature.clothing.has_hood()).is_false()
	assert_bool(creature.clothing.covers_hair()).is_true()
	assert_int(hood_signals.size()).is_equal(1)
	var nodes := creature.clothing.get_slot_nodes(CLOAK)
	# The cape once (game world), the hood and the clasp on both model copies.
	assert_int(nodes.size()).is_equal(5)
	assert_int(creature.find_children("Clothing_*_clasp", "", true, false).size()).is_equal(2)
	var cloaks := nodes.filter(func(node: Node) -> bool: return node is ClothCloak)
	assert_int(cloaks.size()).is_equal(1)
	var material := (cloaks[0] as ClothCloak).material_override as ShaderMaterial
	assert_object(material.shader).is_same(ClothingVisualComponent.CLOTH_SHADER)
	creature.clothing.toggle_hood()
	assert_bool(creature.clothing.covers_hair()).is_true()
	creature.clothing.set_worn(CLOAK, null)
	assert_bool(creature.clothing.covers_hair()).is_false()
	assert_int(hood_signals.size()).is_equal(3)
	assert_int(creature.find_children("Clothing_*_cloth", "", true, false).size()).is_equal(0)
	assert_int(creature.find_children("Clothing_*_hood", "", true, false).size()).is_equal(0)
	assert_int(creature.find_children("Clothing_*_clasp", "", true, false).size()).is_equal(0)
	creature.free()


func test_raising_the_cloth_hood_keeps_the_cape_swinging() -> void:
	# A cloth cape whose hood can go up and down (the linen cloak's can't).
	var cape := CAPE.duplicate() as EquipmentData
	cape.cloth = CAPE.cloth.duplicate() as ClothCloakData
	cape.cloth.hood_always_up = false
	var creature := _spawn()
	creature.clothing.set_worn(CLOAK, cape)
	assert_bool(creature.clothing.has_hood()).is_true()
	assert_bool(creature.clothing.covers_hair()).is_false()
	var cloth := _cloth_of(creature)
	var hoods := _hoods_of(creature)
	assert_int(hoods.size()).is_equal(2)
	creature.clothing.toggle_hood()
	assert_bool(creature.clothing.covers_hair()).is_true()
	assert_object(_cloth_of(creature)).is_same(cloth)
	var raised := _hoods_of(creature)
	assert_int(raised.size()).is_equal(2)
	for hood: MeshInstance3D in raised:
		assert_bool(hood in hoods).is_false()
		var skeleton := hood.get_node(hood.skeleton) as Skeleton3D
		assert_object(skeleton).is_same(hood.get_parent())
	for hood in hoods:
		assert_bool(is_instance_valid(hood)).is_false()
	creature.clothing.toggle_hood()
	assert_object(_cloth_of(creature)).is_same(cloth)
	assert_int(_hoods_of(creature).size()).is_equal(2)
	creature.free()


func _cloth_of(creature: VoidCreature) -> ClothCloak:
	for node in creature.clothing.get_slot_nodes(CLOAK):
		if node is ClothCloak:
			return node
	return null


func _hoods_of(creature: VoidCreature) -> Array:
	return creature.clothing.get_slot_nodes(CLOAK).filter(
		func(node: Node) -> bool: return node.has_meta(&"cloth_hood") and node.name.ends_with("_hood")
	)


func test_taking_clothes_off_removes_them() -> void:
	var creature := _spawn()
	creature.clothing.set_worn(BODY, TUNIC)
	creature.clothing.set_worn(BODY, null)
	assert_int(creature.clothing.get_slot_nodes(BODY).size()).is_equal(0)
	assert_int(creature.find_children("Clothing_*", "MeshInstance3D", true, false).size()).is_equal(0)
	creature.free()


func test_armor_without_a_mesh_draws_nothing() -> void:
	var creature := _spawn()
	creature.clothing.set_worn(BODY, VEST)
	assert_int(creature.clothing.get_slot_nodes(BODY).size()).is_equal(0)
	creature.free()


func test_clothing_comes_back_when_the_model_is_rebuilt() -> void:
	var creature := _spawn()
	creature.clothing.set_worn(BODY, TUNIC)
	creature.data = FEMALE
	creature.apply_data()
	var nodes := creature.clothing.get_slot_nodes(BODY)
	assert_int(nodes.size()).is_equal(2)
	var female := TUNIC.female_mesh_scene.instantiate()
	var expected := (female.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	assert_object(_mesh_of(nodes[0])).is_same(expected)
	female.free()
	creature.free()


func test_mesh_scene_falls_back_to_the_male_fit() -> void:
	var item := EquipmentData.new()
	item.mesh_scene = TUNIC.mesh_scene
	assert_object(item.get_mesh_scene(true)).is_same(TUNIC.mesh_scene)
	assert_object(item.get_mesh_scene(false, true)).is_same(TUNIC.mesh_scene)
	assert_bool(item.has_hood()).is_false()
	var hooded := _hooded()
	hooded.female_hood_up_mesh_scene = TUNIC.female_mesh_scene
	assert_object(hooded.get_mesh_scene(true, true)).is_same(hooded.female_hood_up_mesh_scene)
	assert_object(hooded.get_mesh_scene(false, true)).is_same(hooded.hood_up_mesh_scene)
	assert_object(hooded.get_mesh_scene(false, false)).is_same(hooded.mesh_scene)


func test_equipping_through_the_equipment_component_dresses_the_character() -> void:
	var character := (load("res://entities/characters/character.tscn") as PackedScene).instantiate()
	add_child(character)
	var equipment := character.get_node("EquipmentComponent") as EquipmentComponent
	var clothing := character.get_node("ClothingVisualComponent") as ClothingVisualComponent
	assert_bool(equipment.equip(CAPE)).is_true()
	assert_object(equipment.get_equipped(CLOAK)).is_same(CAPE)
	assert_int(clothing.get_slot_nodes(CLOAK).size()).is_equal(5)
	equipment.unequip(CLOAK)
	assert_int(clothing.get_slot_nodes(CLOAK).size()).is_equal(0)
	character.free()


func test_worn_clothes_hide_the_skin_under_them() -> void:
	var creature := _spawn()
	var materials := creature.clothing.model.get_void_materials()
	assert_bool(materials.is_empty()).is_false()
	creature.clothing.set_worn(BODY, TUNIC)
	creature.clothing.set_worn(LEGS, TROUSERS)
	var mask := TUNIC.hides_body | TROUSERS.hides_body
	assert_int(creature.clothing.get_body_mask()).is_equal(mask)
	for material in materials:
		assert_int(material.get_shader_parameter(&"clothing_mask")).is_equal(mask)
	creature.clothing.set_worn(BODY, null)
	creature.clothing.set_worn(LEGS, null)
	for material in creature.clothing.model.get_void_materials():
		assert_int(material.get_shader_parameter(&"clothing_mask")).is_equal(0)
	creature.free()


func test_void_bodies_carry_the_garment_bits() -> void:
	# bake_clothing_mask.py stores each garment's bit (inverted) in the body's
	# vertex colours; every linen garment must hide some skin on both bodies.
	for body: String in BODIES:
		var model := (load(BODIES[body]) as PackedScene).instantiate()
		var mesh := (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var seen := 0
		for c in colors:
			seen |= int(round((1.0 - c.r) * 255.0))
		for item: EquipmentData in [TUNIC, TROUSERS]:
			assert_int(seen & item.hides_body).override_failure_message(body).is_equal(item.hides_body)
		model.free()


func test_a_cloak_hides_the_clothes_under_it() -> void:
	var cloak := _hooded()
	cloak.hides_clothes_under = true
	var creature := _spawn()
	creature.clothing.set_worn(BODY, TUNIC)
	creature.clothing.set_worn(CLOAK, cloak)
	for node: MeshInstance3D in creature.clothing.get_slot_nodes(BODY):
		var material := node.get_surface_override_material(0) as ShaderMaterial
		if material == null:
			continue  # the shadow-only copy keeps its imported material
		assert_bool(material.get_shader_parameter(&"hide_under_cloak")).is_true()
	for node: MeshInstance3D in creature.clothing.get_slot_nodes(CLOAK):
		var material := node.get_surface_override_material(0) as ShaderMaterial
		if material == null:
			continue  # the shadow-only copy keeps its imported material
		assert_bool(material.get_shader_parameter(&"hide_under_cloak") == true).is_false()
	creature.clothing.set_worn(CLOAK, null)
	for node: MeshInstance3D in creature.clothing.get_slot_nodes(BODY):
		var material := node.get_surface_override_material(0) as ShaderMaterial
		if material == null:
			continue  # the shadow-only copy keeps its imported material
		assert_bool(material.get_shader_parameter(&"hide_under_cloak")).is_false()
	creature.free()


func test_the_cloth_cloak_hides_nothing_under_it() -> void:
	# The cape swings away from the back, so nothing may be cut out under it.
	assert_bool(CAPE.hides_clothes_under).is_false()
	assert_int(CAPE.hides_body).is_equal(0)


func test_the_cloak_is_thrown_back_while_a_weapon_is_equipped() -> void:
	var character := (load("res://entities/characters/character.tscn") as PackedScene).instantiate()
	add_child(character)
	var equipment := character.get_node("EquipmentComponent") as EquipmentComponent
	var clothing := character.get_node("ClothingVisualComponent") as ClothingVisualComponent
	equipment.unequip(EquipmentComponent.Slot.MAIN_HAND)
	equipment.unequip(EquipmentComponent.Slot.OFF_HAND)
	assert_bool(equipment.equip(CAPE)).is_true()
	var cloak: ClothCloak = null
	for node in clothing.get_slot_nodes(CLOAK):
		if node is ClothCloak:
			cloak = node
	cloak.simulate_off_screen = true
	cloak.set_physics_process(false)
	assert_float(cloak.get_part()).is_equal_approx(0.0, 0.001)
	assert_bool(equipment.equip(load("res://items/weapons/generic_sword.tres"))).is_true()
	assert_bool(clothing.is_armed()).is_true()
	for i in 60:
		cloak.step(1.0 / 60.0)
	assert_float(cloak.get_part()).is_equal_approx(1.0, 0.001)
	equipment.unequip(EquipmentComponent.Slot.MAIN_HAND)
	for i in 60:
		cloak.step(1.0 / 60.0)
	assert_float(cloak.get_part()).is_equal_approx(0.0, 0.001)
	character.free()
