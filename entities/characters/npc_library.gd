@tool
class_name NpcLibrary
extends RefCounted
## Local NPC Creator saves, shared by the Creator and the map inspector.

const SAVE_DIRECTORY := "user://npc_library"


static func saved_profiles() -> Dictionary[String, CharacterData]:
	var profiles: Dictionary[String, CharacterData] = {}
	if not DirAccess.dir_exists_absolute(SAVE_DIRECTORY):
		return profiles
	for file in DirAccess.get_files_at(SAVE_DIRECTORY):
		if file.get_extension() != "tres" or file.ends_with(".pending.tres"):
			continue
		var path := SAVE_DIRECTORY.path_join(file)
		var profile := load_saved_profile(path)
		if profile != null:
			profiles[path] = profile
	return profiles


static func load_saved_profile(path: String) -> CharacterData:
	var profile := ResourceLoader.load(
		path, "Resource", ResourceLoader.CACHE_MODE_IGNORE
	) as CharacterData
	return profile if profile != null and profile.loadout != null else null
