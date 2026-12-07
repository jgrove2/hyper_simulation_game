class_name LockOnMarker
extends CanvasLayer
## The lock-on dot: a small white dot with a dark rim, drawn over the centre of
## the creature a LockOnComponent is locked onto. It pops in a little larger
## when the lock lands on someone new. Hidden when nothing is locked or the
## target is behind the camera.

@export var lock_on: LockOnComponent
@export var color: Color = Color(1.0, 1.0, 1.0)
@export var rim_color: Color = Color(0.05, 0.02, 0.02, 0.85)
## Dot radius in pixels.
@export var radius: float = 2.5
## Rim width in pixels.
@export var rim: float = 1.0
## Seconds the pop-in takes.
@export var pop_time: float = 0.18

var dot: Control
var _pop: float = 0.0


func _ready() -> void:
	layer = 1
	dot = Control.new()
	dot.name = "Dot"
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.visible = false
	dot.draw.connect(_draw_dot)
	add_child(dot)
	if lock_on != null:
		lock_on.target_changed.connect(_on_target_changed)


func _process(delta: float) -> void:
	_pop = maxf(_pop - delta / maxf(pop_time, 0.001), 0.0)
	var target := lock_on.target if lock_on != null else null
	var camera := get_viewport().get_camera_3d()
	if target == null or not is_instance_valid(target) or camera == null:
		dot.visible = false
		return
	var center := LockOnComponent.center_of(target)
	if camera.is_position_behind(center):
		dot.visible = false
		return
	dot.position = camera.unproject_position(center)
	dot.visible = true
	dot.queue_redraw()


func _on_target_changed(target: Creature) -> void:
	if target != null:
		_pop = 1.0


func _draw_dot() -> void:
	var size := radius * (1.0 + 0.8 * _pop * _pop)
	dot.draw_circle(Vector2.ZERO, size + rim, rim_color)
	dot.draw_circle(Vector2.ZERO, size, color)
