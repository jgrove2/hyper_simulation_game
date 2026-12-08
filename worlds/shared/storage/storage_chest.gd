extends StaticBody3D
## The chest's lid and interior animate alongside the paused loot screen.

@export var starting_weapon_ids: Array[StringName] = []

@onready var _lootable: LootableComponent = $LootableComponent
@onready var _lid: Node3D = $Lid
@onready var _interior: StandardMaterial3D = $Interior.material_override

var _closed_color: Color
var _motion: Tween


func _ready() -> void:
	for id in starting_weapon_ids:
		_lootable.inventory.add_item(WeaponCatalog.find(id))
	_closed_color = _interior.albedo_color
	_lootable.opened.connect(_animate.bind(true))
	_lootable.closed.connect(_animate.bind(false))


func _animate(open: bool) -> void:
	if _motion != null:
		_motion.kill()
	_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	_motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_property(_lid, "rotation:x", deg_to_rad(-105.0) if open else 0.0, 0.28)
	_motion.tween_property(_interior, "albedo_color", Color.BLACK if open else _closed_color, 0.24)
