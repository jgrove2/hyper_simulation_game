@tool
extends EditorProperty

var _picker := OptionButton.new()


func _init() -> void:
	_picker.fit_to_longest_item = false
	_picker.get_popup().about_to_popup.connect(_update_property)
	_picker.item_selected.connect(func(index: int) -> void:
		emit_changed(get_edited_property(), _picker.get_item_metadata(index))
	)
	add_child(_picker)
	add_focusable(_picker)


func _update_property() -> void:
	var current: StringName = get_edited_object().get(get_edited_property())
	_picker.clear()
	_picker.add_item("None")
	_picker.set_item_metadata(0, &"")
	var selected := 0
	for weapon in WeaponCatalog.all():
		_picker.add_item("%s (%s)" % [weapon.display_name, weapon.id])
		var index := _picker.item_count - 1
		_picker.set_item_metadata(index, weapon.id)
		if weapon.id == current:
			selected = index
	if selected == 0 and current != &"":
		_picker.add_item("Unpublished · " + String(current))
		selected = _picker.item_count - 1
		_picker.set_item_disabled(selected, true)
	_picker.select(selected)


func _set_read_only(read_only: bool) -> void:
	_picker.disabled = read_only
