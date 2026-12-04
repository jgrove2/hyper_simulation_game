@tool
class_name SpawnerPreview
extends Node3D
## Shows a Spawner while editing a level: a ring for where its creatures
## can appear (its spread_radius, or a small one on the marker) and a label
## with its rules. Warns when nothing is placed under the spawner. Frees
## itself when the game runs. The Spawner's script does not run in the
## editor, so its settings are read by name.

const RING_SEGMENTS := 48
## Ring size when the spawner puts everyone on the marker.
const MARKER_RADIUS := 0.4
const RING_COLOR := Color(1.0, 0.55, 0.1)

## Height of the label above the marker, in metres.
@export var label_height: float = 2.4

var _ring: MeshInstance3D
var _label: Label3D
var _shown_radius: float = -1.0
var _shown_text: String = ""
var _shown_templates: int = -1


func _ready() -> void:
	if not Engine.is_editor_hint():
		queue_free()
		return
	_ring = MeshInstance3D.new()
	_ring.name = "Ring"
	_ring.mesh = ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = RING_COLOR
	material.no_depth_test = true
	_ring.material_override = material
	add_child(_ring)
	_label = Label3D.new()
	_label.name = "Rules"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.pixel_size = 0.004
	_label.outline_size = 8
	_label.modulate = RING_COLOR
	_label.position.y = label_height
	add_child(_label)
	_refresh()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		_refresh()


func _get_configuration_warnings() -> PackedStringArray:
	if count_templates(get_parent()) == 0:
		return PackedStringArray(
			["Drag creature scenes (a void NPC, a wolf...) under the spawner to choose who it makes."]
		)
	return PackedStringArray()


## How many creatures are placed under [param spawner] (CharacterBody3D
## children), plus its character_data when set.
static func count_templates(spawner: Node) -> int:
	if spawner == null:
		return 0
	var count := 0
	for child in spawner.get_children():
		if child is CharacterBody3D:
			count += 1
	if spawner.get(&"character_data") != null:
		count += 1
	return count


## One line about the spawner's rules, from its settings.
static func describe(spawner: Node) -> String:
	if spawner == null:
		return ""
	var max_alive: int = _setting(spawner, &"max_alive", 1)
	var max_spawned: int = _setting(spawner, &"max_spawned", 0)
	var parts: Array[String] = ["%d at a time" % max_alive]
	parts.append("%d in all" % max_spawned if max_spawned > 0 else "no limit")
	if _setting(spawner, &"respawn_on_death", false):
		parts.append("respawn %ss" % _seconds(_setting(spawner, &"spawn_delay", 0.0)))
	if _setting(spawner, &"stagger_initial", false):
		parts.append("staggered")
	if count_templates(spawner) > 1:
		parts.append("random" if _setting(spawner, &"order", 0) == 1 else "in order")
	return "%s\n%s" % [spawner.name, " · ".join(parts)]


static func _setting(spawner: Node, property: StringName, fallback: Variant) -> Variant:
	var value: Variant = spawner.get(property)
	return fallback if value == null else value


static func _seconds(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else "%.1f" % value


func _refresh() -> void:
	var spawner := get_parent()
	var radius: float = _setting(spawner, &"spread_radius", 0.0) if spawner != null else 0.0
	if radius <= 0.0:
		radius = MARKER_RADIUS
	if not is_equal_approx(radius, _shown_radius):
		_shown_radius = radius
		_draw_ring(radius)
	var text := describe(spawner)
	if text != _shown_text:
		_shown_text = text
		_label.text = text
	var templates := count_templates(spawner)
	if templates != _shown_templates:
		_shown_templates = templates
		update_configuration_warnings()


func _draw_ring(radius: float) -> void:
	var mesh := _ring.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in RING_SEGMENTS + 1:
		var angle := TAU * i / RING_SEGMENTS
		mesh.surface_add_vertex(Vector3(cos(angle) * radius, 0.05, sin(angle) * radius))
	mesh.surface_end()
