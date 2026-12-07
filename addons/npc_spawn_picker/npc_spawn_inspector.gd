@tool
extends EditorInspectorPlugin

const Picker := preload("res://addons/npc_spawn_picker/npc_profile_property.gd")


func _can_handle(object: Object) -> bool:
	return object is Spawner or (object is Character and object.get_parent() is Spawner)


func _parse_property(
	object: Object,
	_type: Variant.Type,
	property: String,
	_hint: PropertyHint,
	_hint_string: String,
	_usage: int,
	_wide: bool
) -> bool:
	if property == "character_data":
		var label := "Additional NPC Profile" if object is Spawner else "NPC Profile"
		add_property_editor(property, Picker.new(object is Spawner), false, label)
	return false
