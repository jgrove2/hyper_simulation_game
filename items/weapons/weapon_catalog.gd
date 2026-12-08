@tool
class_name WeaponCatalog
extends RefCounted
## Published WeaponData resources are indexed by their stable item ID.
## ResourceLoader also lists and loads these resources from exported PCKs.

const DIRECTORY := "res://data/weapons"
const DRAFT_DIRECTORY := DIRECTORY + "/drafts"


static func valid_id(id: StringName) -> bool:
	if id == &"" or id == &"fists":
		return false
	for character in String(id):
		if character not in "abcdefghijklmnopqrstuvwxyz0123456789_-":
			return false
	return true


static func published_path(id: StringName) -> String:
	return DIRECTORY.path_join(String(id) + ".tres")


static func find(id: StringName) -> WeaponData:
	if not valid_id(id):
		return null
	if not DirAccess.dir_exists_absolute(DIRECTORY):
		return null
	if not ResourceLoader.list_directory(DIRECTORY).has(String(id) + ".tres"):
		return null
	return _load_publication(id)


static func all() -> Array[WeaponData]:
	var weapons: Array[WeaponData] = []
	if not DirAccess.dir_exists_absolute(DIRECTORY):
		return weapons
	for file in ResourceLoader.list_directory(DIRECTORY):
		if file.get_extension() != "tres":
			continue
		var id := StringName(file.get_basename())
		var weapon := _load_publication(id) if valid_id(id) else null
		if weapon != null:
			weapons.append(weapon)
	weapons.sort_custom(func(a: WeaponData, b: WeaponData) -> bool:
		var comparison := a.display_name.naturalnocasecmp_to(b.display_name)
		return comparison < 0 if comparison != 0 else String(a.id) < String(b.id)
	)
	return weapons


static func _load_publication(id: StringName) -> WeaponData:
	var weapon := ResourceLoader.load(published_path(id)) as WeaponData
	if weapon == null or weapon.id != id or not weapon.intake_published:
		return null
	return weapon


## Resolves older direct references by ID, returning the canonical published
## object so inventory identity and the latest tuning agree everywhere.
static func resolve_item(item: ItemData) -> ItemData:
	if item is WeaponData:
		return find(item.id)
	return item
