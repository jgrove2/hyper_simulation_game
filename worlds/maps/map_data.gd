class_name MapData
extends Resource
## One playable map shown on the map select screen (the zoo now; the real
## world and dungeons later).

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
## The World scene the Game loads.
@export_file("*.tscn") var scene_path: String = ""
@export var preview: Texture2D
