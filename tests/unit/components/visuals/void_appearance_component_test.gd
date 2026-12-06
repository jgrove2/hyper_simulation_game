extends GdUnitTestSuite
## Per-void looks: skin shade, eye colour and body shapes on the head.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const PLAYER := preload("res://entities/characters/player/player.tres")
const CREST := preload("res://entities/void_creature/body_shapes/crest.tres")
const BEARD := preload("res://entities/void_creature/body_shapes/full_beard.tres")
const CAP := preload("res://items/equipment/leather_cap.tres")
const SHAPE_DIR := "res://entities/void_creature/body_shapes/"


func _look(
	shade: VoidAppearance.SkinShade,
	eyes: Color,
	top: VoidBodyShape = null,
	face: VoidBodyShape = null
) -> VoidAppearance:
	var look := VoidAppearance.new()
	look.skin_shade = shade
	look.eye_color = eyes
	look.top_shape = top
	look.face_shape = face
	return look


## [param scene] is a PackedScene or a CharacterData (both instantiate).
func _spawn(scene: Resource = VOID, look: VoidAppearance = null) -> VoidCreature:
	var creature := scene.call(&"instantiate") as VoidCreature
	creature.appearance = look
	add_child(creature)
	return creature


func _head_world(creature: VoidCreature) -> Vector3:
	var skeleton := (
		creature.visual.get_model().find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	)
	return (
		skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
	)


func test_without_appearance_the_model_keeps_its_own_look() -> void:
	var creature := _spawn()
	var model := creature.visual
	assert_object(creature.get_appearance()).is_null()
	# The glb's own void_skin colour. Compared as hex: the imported colour
	# went through a linear/sRGB round trip.
	var body := model.get_model().find_child("Body", true, false) as MeshInstance3D
	var imported := (body.mesh.surface_get_material(0) as BaseMaterial3D).albedo_color
	assert_str(model.get_surface_color(&"void_skin").to_html(false)).is_equal(
		imported.to_html(false)
	)
	(
		assert_int(creature.appearance_component.get_shape_nodes(VoidBodyShape.Region.TOP).size())
		. is_equal(0)
	)
	creature.free()


func test_skin_shade_paints_the_skin_but_not_the_eyes() -> void:
	var creature := _spawn(
		VOID, _look(VoidAppearance.SkinShade.NIGHT, VoidAppearance.DEFAULT_EYE_COLOR)
	)
	var model := creature.visual
	assert_that(model.get_surface_color(&"void_skin")).is_equal(
		VoidAppearance.skin_color_of(VoidAppearance.SkinShade.NIGHT)
	)
	# The eyes are the Body mesh's second slot (void_eye) and keep their colour.
	assert_that(model.get_surface_color(&"void_eye")).is_not_equal(
		VoidAppearance.skin_color_of(VoidAppearance.SkinShade.NIGHT)
	)
	creature.free()


func test_eye_colour_sets_pixel_eyes_and_soft_glow_at_the_same_brightness() -> void:
	var creature := _spawn()
	var before := creature.visual.get_surface_glow(&"void_eye")
	creature.appearance = _look(VoidAppearance.SkinShade.VIOLET, Color(1.0, 0.5, 0.0))
	var after := creature.visual.get_surface_glow(&"void_eye")
	assert_float(maxf(after.r, maxf(after.g, after.b))).is_equal_approx(
		maxf(before.r, maxf(before.g, before.b)), 0.001
	)
	assert_float(after.g / after.r).is_equal_approx(0.5, 0.01)
	assert_float(after.b).is_equal_approx(0.0, 0.001)
	assert_that(creature.visual.get_glow_color()).is_equal(Color(1.0, 0.5, 0.0))
	# Clearing the look brings the void blue back.
	creature.appearance = null
	assert_that(creature.visual.get_surface_glow(&"void_eye")).is_equal(before)
	creature.free()


func test_data_appearance_applies_and_the_creature_own_wins() -> void:
	var data := VoidData.new()
	data.appearance = _look(VoidAppearance.SkinShade.LILAC, Color.GREEN)
	var creature := VOID.instantiate() as VoidCreature
	creature.data = data
	add_child(creature)
	assert_that(creature.visual.get_surface_color(&"void_skin")).is_equal(
		VoidAppearance.skin_color_of(VoidAppearance.SkinShade.LILAC)
	)
	creature.appearance = _look(VoidAppearance.SkinShade.INDIGO, Color.GREEN)
	assert_that(creature.visual.get_surface_color(&"void_skin")).is_equal(
		VoidAppearance.skin_color_of(VoidAppearance.SkinShade.INDIGO)
	)
	creature.free()


func test_shapes_hang_on_the_head_of_both_copies_in_the_skin_shade() -> void:
	var creature := _spawn(VOID, _look(VoidAppearance.SkinShade.PLUM, Color.WHITE, CREST, BEARD))
	var component := creature.appearance_component
	var tops := component.get_shape_nodes(VoidBodyShape.Region.TOP)
	var faces := component.get_shape_nodes(VoidBodyShape.Region.FACE)
	# One per copy: the drawn one and the shadow one.
	assert_int(tops.size()).is_equal(2)
	assert_int(faces.size()).is_equal(2)
	for node in tops + faces:
		assert_object(node).is_instanceof(BoneAttachment3D)
		assert_str((node as BoneAttachment3D).bone_name).is_equal("Head")
	# The drawn shape is toon shaded in the skin shade, like the body; the
	# beard a touch lighter (its tone) so it shows against the chest.
	var plum := VoidAppearance.skin_color_of(VoidAppearance.SkinShade.PLUM)
	# Without pixel art the game-world copy (the second) is the drawn one.
	var drawn := 1 if creature.visual.pixel_mode == PixelModel.PixelMode.OFF else 0
	var mesh := tops[drawn].find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var material := mesh.get_surface_override_material(0) as ShaderMaterial
	assert_object(material).is_not_null()
	assert_that(material.get_shader_parameter(&"albedo")).is_equal(plum)
	var beard_mesh := (
		faces[drawn].find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	)
	var beard_material := beard_mesh.get_surface_override_material(0) as ShaderMaterial
	assert_that(beard_material.get_shader_parameter(&"albedo")).is_equal(plum.lightened(BEARD.tone))
	creature.free()


func test_shapes_sit_on_the_head_and_follow_it() -> void:
	var creature := _spawn(VOID, _look(VoidAppearance.SkinShade.VIOLET, Color.WHITE, CREST, BEARD))
	var crest := creature.appearance_component.get_shape_nodes(VoidBodyShape.Region.TOP)[0]
	var crest_mesh := crest.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var top := crest_mesh.global_transform * crest_mesh.get_aabb().get_center()
	var root := creature.visual.get_model().global_position
	# Crest: above the eyes (1.40 m) and on the centre line.
	assert_float(top.y - root.y).is_between(1.40, 1.65)
	var beard := creature.appearance_component.get_shape_nodes(VoidBodyShape.Region.FACE)[0]
	var beard_mesh := beard.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var chin := beard_mesh.global_transform * beard_mesh.get_aabb().get_center()
	assert_float(chin.y - root.y).is_between(1.15, 1.38)
	# Played animations move the head; the shapes go with it.
	var head_before := _head_world(creature)
	var crest_before := crest.global_position
	for i in 30:
		creature.visual.move_velocity = Vector3(0, 0, 2.4)
		creature.visual._process(1.0 / 30.0)
	# The model advances its AnimationTrees itself (on its own clock); the
	# attachments catch up with the skeleton when the frame flushes it.
	await get_tree().process_frame
	var head_moved := _head_world(creature) - head_before
	assert_float((crest.global_position - crest_before - head_moved).length()).is_less(0.02)
	creature.free()


func test_changing_the_look_replaces_the_shapes() -> void:
	var creature := _spawn(VOID, _look(VoidAppearance.SkinShade.VIOLET, Color.WHITE, CREST))
	creature.appearance = _look(VoidAppearance.SkinShade.VIOLET, Color.WHITE, null, BEARD)
	(
		assert_int(creature.appearance_component.get_shape_nodes(VoidBodyShape.Region.TOP).size())
		. is_equal(0)
	)
	(
		assert_int(creature.appearance_component.get_shape_nodes(VoidBodyShape.Region.FACE).size())
		. is_equal(2)
	)
	creature.free()


func test_shapes_come_back_when_the_model_is_rebuilt() -> void:
	var creature := _spawn(VOID, _look(VoidAppearance.SkinShade.AMETHYST, Color.WHITE, CREST))
	creature.visual._rebuild_models()
	(
		assert_int(creature.appearance_component.get_shape_nodes(VoidBodyShape.Region.TOP).size())
		. is_equal(2)
	)
	assert_that(creature.visual.get_surface_color(&"void_skin")).is_equal(
		VoidAppearance.skin_color_of(VoidAppearance.SkinShade.AMETHYST)
	)
	creature.free()


func test_a_helmet_hides_the_top_shape_but_not_the_face() -> void:
	var player := _spawn(PLAYER, _look(VoidAppearance.SkinShade.VIOLET, Color.WHITE, CREST, BEARD))
	var component := player.appearance_component
	var equipment := player.get_node("EquipmentComponent") as EquipmentComponent
	assert_object(component.equipment).is_same(equipment)
	assert_bool(component.get_shape_nodes(VoidBodyShape.Region.TOP)[0].visible).is_true()
	equipment.equip(CAP)
	assert_bool(component.is_top_hidden()).is_true()
	for node in component.get_shape_nodes(VoidBodyShape.Region.TOP):
		assert_bool(node.visible).is_false()
	for node in component.get_shape_nodes(VoidBodyShape.Region.FACE):
		assert_bool(node.visible).is_true()
	equipment.unequip(EquipmentComponent.Slot.HEAD)
	assert_bool(component.get_shape_nodes(VoidBodyShape.Region.TOP)[0].visible).is_true()
	player.free()


func test_shape_library_loads_with_six_top_and_four_face_shapes() -> void:
	var counts := {VoidBodyShape.Region.TOP: 0, VoidBodyShape.Region.FACE: 0}
	for file in DirAccess.get_files_at(SHAPE_DIR):
		if not file.ends_with(".tres"):
			continue
		var shape := load(SHAPE_DIR + file) as VoidBodyShape
		assert_object(shape).is_not_null()
		assert_object(shape.scene).is_not_null()
		assert_str(String(shape.id)).is_equal(file.get_basename())
		counts[shape.region] += 1
	assert_int(counts[VoidBodyShape.Region.TOP]).is_equal(6)
	assert_int(counts[VoidBodyShape.Region.FACE]).is_equal(4)
