extends SceneTree
## Builds one SpriteFrames per creature from its sheets.
##
## Input: assets/creatures/<creature>/sheets/<anim>.png
##   64x64 frames, rows down, left, right, up (see ROW_VIEWS); columns = frames.
## Output: assets/creatures/<creature>/frames/<creature>.tres with animations
## "<anim>_<view>" (idle_down, death_left...). idle and walk loop.
## If a pack orders its rows differently, change ROW_VIEWS.
## Run after importing the PNGs:
##   godot --headless --path . --script res://tools/build_creature_frames.gd

const ROOT := "res://assets/creatures/"
const FRAME_SIZE := 64
const ROW_VIEWS: Array[String] = ["down", "left", "right", "up"]
const FPS := {"idle": 6.0, "walk": 8.0, "run": 10.0, "attack": 10.0, "hurt": 10.0, "death": 8.0}
const LOOPING: Array[String] = ["idle", "walk", "run"]


func _init() -> void:
	for creature in DirAccess.get_directories_at(ROOT):
		var frames := build(ROOT + creature)
		if frames == null:
			continue
		var path := ROOT + creature + "/frames/" + creature + ".tres"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT + creature + "/frames"))
		ResourceSaver.save(frames, path)
		print("Saved ", path)
	quit()


## SpriteFrames from every <anim>.png in <dir>/sheets, or null if none.
static func build(dir: String) -> SpriteFrames:
	var sheets_dir := dir + "/sheets"
	if not DirAccess.dir_exists_absolute(sheets_dir):
		return null
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	var found := false
	for file in DirAccess.get_files_at(sheets_dir):
		if not file.ends_with(".png"):
			continue
		var anim := file.get_basename()
		add_sheet(frames, anim, load(sheets_dir + "/" + file))
		found = true
	return frames if found else null


static func add_sheet(frames: SpriteFrames, anim: String, sheet: Texture2D) -> void:
	var columns := sheet.get_width() / FRAME_SIZE
	var image := sheet.get_image()
	for row in mini(ROW_VIEWS.size(), sheet.get_height() / FRAME_SIZE):
		var anim_name := StringName("%s_%s" % [anim, ROW_VIEWS[row]])
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, FPS.get(anim, 8.0))
		frames.set_animation_loop(anim_name, LOOPING.has(anim))
		for col in columns:
			# Rows can be shorter than the sheet; blank cells would make the
			# creature vanish, so skip them.
			if is_blank(image, Rect2i(col * FRAME_SIZE, row * FRAME_SIZE, FRAME_SIZE, FRAME_SIZE)):
				continue
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(col * FRAME_SIZE, row * FRAME_SIZE, FRAME_SIZE, FRAME_SIZE)
			frames.add_frame(anim_name, atlas)


## True when every pixel of [param rect] is fully transparent.
static func is_blank(image: Image, rect: Rect2i) -> bool:
	return image.get_region(rect).is_invisible()
