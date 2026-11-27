extends SceneTree
## Builds SpriteFrames for the generic human character from its layer sheets.
##
## Input: assets/characters/generic_human/sheets/<set>_<anim>_<layer>.png
##   set   = unarmed | sword
##   anim  = idle, walk, run, hurt, death, attack, walk_attack, run_attack
##   layer = shadow, sword_back, body, sword_front, head, red
## Sheets for retired layers (IGNORED_LAYERS: the old in-sprite swing
## swoosh, now drawn on the ground by SlashEffectComponent) are skipped.
## Each sheet: 64x64 frames, rows down, left, right, up; columns = frames.
## Output: frames/<set>_<layer>.tres, one SpriteFrames per layer holding every
## animation that layer has, named "<anim>_<view>" (e.g. walk_left).
## Run after importing the PNGs:
##   godot --headless --path . --script res://tools/build_character_frames.gd

const ROOT := "res://assets/characters/generic_human/"
const FRAME_SIZE := 64
const VIEWS: Array[String] = ["down", "left", "right", "up"]
const SETS: Array[String] = ["unarmed", "sword"]
const LAYERS: Array[String] = ["shadow", "sword_back", "sword_front", "body", "head", "red"]
const IGNORED_LAYERS: Array[String] = ["swing"]
## Frames per second per animation; looping ones are listed in LOOPING.
const FPS := {
	"idle": 8.0, "walk": 10.0, "run": 12.0, "hurt": 12.0, "death": 10.0,
	"attack": 14.0, "walk_attack": 14.0, "run_attack": 14.0,
}
const LOOPING: Array[String] = ["idle", "walk", "run"]


func _init() -> void:
	var by_target := {}
	# First pass: load sheets and group the layers of each set + animation.
	var groups := {}
	var sheets := []
	for file in DirAccess.get_files_at(ROOT + "sheets"):
		if not file.ends_with(".png"):
			continue
		if IGNORED_LAYERS.any(func(layer: String) -> bool: return file.get_basename().ends_with("_" + layer)):
			continue
		var parsed := parse_sheet_name(file.get_basename())
		if parsed.is_empty():
			push_warning("Skipping unrecognised sheet " + file)
			continue
		var sheet: Texture2D = load(ROOT + "sheets/" + file)
		var group: String = "%s_%s" % [parsed.set, parsed.anim]
		if not groups.has(group):
			groups[group] = []
		groups[group].append(sheet.get_image())
		sheets.append([parsed, sheet, group])
	# Columns used per row, shared by every layer of the group so layers keep
	# the same frame count.
	var used := {}
	for group in groups:
		used[group] = used_columns(groups[group])
	for entry in sheets:
		var parsed: Dictionary = entry[0]
		var key: String = "%s_%s" % [parsed.set, parsed.layer]
		if not by_target.has(key):
			by_target[key] = SpriteFrames.new()
			by_target[key].remove_animation(&"default")
		add_sheet(by_target[key], parsed.anim, entry[1], used[entry[2]])
	for key in by_target:
		var path: String = ROOT + "frames/%s.tres" % key
		ResourceSaver.save(by_target[key], path)
		print("Saved ", path)
	quit()


## Splits "<set>_<anim>_<layer>" using the known sets and layers.
static func parse_sheet_name(base: String) -> Dictionary:
	for set_name in SETS:
		if not base.begins_with(set_name + "_"):
			continue
		for layer in LAYERS:
			if base.ends_with("_" + layer):
				var anim := base.trim_prefix(set_name + "_").trim_suffix("_" + layer)
				if FPS.has(anim):
					return {"set": set_name, "anim": anim, "layer": layer}
	return {}


## For each row, the columns that are not blank in at least one of
## [param images] (all layers of one set + animation). Rows can be shorter
## than the sheet: idle facing up has 4 of 12 frames, and the blank cells
## made the character vanish two thirds of the time.
static func used_columns(images: Array) -> Array:
	var rows := []
	for row in VIEWS.size():
		var cols: Array[int] = []
		var width: int = images[0].get_width() / FRAME_SIZE
		for col in width:
			for image: Image in images:
				if not is_blank(image, Rect2i(col * FRAME_SIZE, row * FRAME_SIZE, FRAME_SIZE, FRAME_SIZE)):
					cols.append(col)
					break
		rows.append(cols)
	return rows


## Adds "<anim>_<view>" animations from [param sheet]. [param columns] lists
## the columns to use per row (from [method used_columns]); empty = all.
static func add_sheet(frames: SpriteFrames, anim: String, sheet: Texture2D, columns: Array = []) -> void:
	var width := sheet.get_width() / FRAME_SIZE
	for row in VIEWS.size():
		var anim_name := StringName("%s_%s" % [anim, VIEWS[row]])
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, FPS[anim])
		frames.set_animation_loop(anim_name, LOOPING.has(anim))
		var row_cols: Array = columns[row] if row < columns.size() else range(width)
		for col in row_cols:
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(col * FRAME_SIZE, row * FRAME_SIZE, FRAME_SIZE, FRAME_SIZE)
			frames.add_frame(anim_name, atlas)


## True when every pixel of [param rect] is fully transparent.
static func is_blank(image: Image, rect: Rect2i) -> bool:
	return image.get_region(rect).is_invisible()
