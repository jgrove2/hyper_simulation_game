@tool
class_name CharacterPreview
extends Node3D
## Stand-in look for a creature while editing a level: the real model is
## live pixel art that only exists in the running game, so without this a
## placed creature (or a Spawner's placeholder) is invisible in the editor.
## Shows the body's 3D model in its idle pose (the config's body, else the
## scene's; else the model on the scene's PixelModel, as on the wolf) with
## the config's name above it (else the body's). A Character warns when no
## config is set. Frees itself when the game runs.

const DEFAULT_MODEL := preload("res://assets/characters/void_creature/void_creature.glb")
const DEFAULT_LOCOMOTION := preload(
	"res://assets/characters/void_creature/animations/locomotion.tres"
)

## Height of the name above the feet, in metres.
@export var label_height: float = 1.8

var _label: Label3D
var _model: Node3D
var _shown_scene: PackedScene
var _shown_name: String = ""
var _shown_data: Resource


func _ready() -> void:
	if not Engine.is_editor_hint():
		queue_free()
		return
	_label = Label3D.new()
	_label.name = "Name"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.pixel_size = 0.004
	_label.outline_size = 8
	_label.position.y = label_height
	add_child(_label)
	_refresh()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		_refresh()


func _get_configuration_warnings() -> PackedStringArray:
	if _get_data() == null and _wants_data():
		var parent := get_parent()
		if parent.get_parent() is Spawner:
			return PackedStringArray(["Choose an NPC Profile to customize this spawn template."])
		return PackedStringArray(["Set character_data on the parent to choose who this is."])
	return PackedStringArray()


## The parent's character_data. Properties are read by name: the parent's
## script does not run in the editor.
func _get_data() -> Resource:
	var parent := get_parent()
	return parent.get(&"character_data") as Resource if parent != null else null


## True when the parent is a Character (it has a character_data slot).
func _wants_data() -> bool:
	var parent := get_parent()
	if parent == null:
		return false
	for property in parent.get_property_list():
		if property["name"] == "character_data":
			return true
	return false


## The model the parent's PixelModel draws (scenes without a body model).
func _get_visual_model() -> PackedScene:
	var model := get_parent().get_node_or_null(^"Model") if get_parent() != null else null
	return model.get(&"model_scene") as PackedScene if model != null else null


## The body to show: the config's, else the one set on the scene.
func _get_body() -> Resource:
	var data := _get_data()
	var body: Resource = data.get(&"body") if data != null else null
	if body == null and get_parent() != null:
		body = get_parent().get(&"data")
	return body


## Updates the model and name when the parent's data changes.
func _refresh() -> void:
	var data := _get_data()
	var body := _get_body()
	var scene: PackedScene = body.get(&"model_scene") if body != null else null
	if scene == null:
		scene = _get_visual_model()
	if scene == null:
		scene = DEFAULT_MODEL
	var shown := "(no character_data)"
	if data != null:
		var data_name: String = data.get(&"display_name")
		shown = data_name if not data_name.is_empty() else data.resource_path.get_file()
	elif not _wants_data() and body != null:
		shown = body.get(&"display_name")
	if scene != _shown_scene:
		_shown_scene = scene
		_show_model(scene, body)
	if data != _shown_data or shown != _shown_name:
		_shown_data = data
		_shown_name = shown
		_label.text = shown
		update_configuration_warnings()


func _show_model(scene: PackedScene, body: Resource) -> void:
	if _model != null:
		_model.free()
	_model = scene.instantiate() as Node3D
	_model.name = "Model"
	add_child(_model)
	# Pose it like the game does at rest instead of the bind pose.
	var library: AnimationLibrary = body.get(&"locomotion") if body != null else null
	# The default idle only fits the default (void) skeleton.
	if library == null and scene == DEFAULT_MODEL:
		library = DEFAULT_LOCOMOTION
	if library == null or not library.has_animation(&"idle"):
		return
	var player := AnimationPlayer.new()
	player.name = "Pose"
	_model.add_child(player)
	player.root_node = NodePath("..")
	player.add_animation_library(&"", library)
	player.play(&"idle")
	player.seek(0.0, true)
	player.pause()
