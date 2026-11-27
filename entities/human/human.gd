class_name Human
extends Creature
## A human body: the shared base for the player and every human NPC or enemy.
##
## Everything a Creature has, plus a hitbox, weapon (fists when nothing is
## equipped), melee attack and a facing ring. Each step it also feeds the
## controller's attack button to the MeleeAttackComponent. The sprite set
## follows the equipped weapon. Who is in control is the only difference
## between the player (PlayerController) and an NPC (an AI controller, later).

@onready var weapon: WeaponComponent = $WeaponComponent
@onready var facing_indicator: FacingIndicator = $FacingIndicator
@onready var hitbox: HitboxComponent = $HitboxComponent
@onready var attack: MeleeAttackComponent = $MeleeAttackComponent

## Sprite set in use (from the equipped weapon), e.g. &"unarmed" or &"sword".
var sprite_set: StringName = &""


func _ready() -> void:
	super()
	weapon.weapon_changed.connect(_on_weapon_changed)
	_on_weapon_changed(weapon.get_active_weapon())


func apply_data() -> void:
	super()
	if data is HumanData:
		facing_indicator.visible = (data as HumanData).show_facing_indicator


## Loads <frames_path>/<set>_<layer>.tres into every sprite layer (layer
## node SwordFront -> sword_front). Layers the set has no art for are empty
## and stay hidden.
func apply_sprite_set(set_name: StringName) -> void:
	sprite_set = set_name
	var human_data := data as HumanData
	if human_data == null:
		return
	for layer in sprite.get_layers():
		var path := human_data.frames_path.path_join("%s_%s.tres" % [set_name, String(layer.name).to_snake_case()])
		layer.sprite_frames = load(path) if ResourceLoader.exists(path) else null
	sprite.refresh()


func _apply_frames() -> void:
	if sprite_set != &"":
		apply_sprite_set(sprite_set)


func _update_actions(delta: float) -> void:
	var held := controller.is_attack_held() if controller != null else false
	attack.update(held, delta)


func _cancel_actions() -> void:
	attack.cancel()


## attack > hurt > walk > idle. Sets without attack art (unarmed) keep
## walking or idling while they swing.
func _update_sprite_state() -> void:
	if attack.is_attacking() and sprite.has_state(&"attack"):
		sprite.set_state(&"attack", attack.get_animation_speed())
	else:
		super()


func _on_weapon_changed(new_weapon: WeaponData) -> void:
	attack.cancel()
	apply_sprite_set(new_weapon.sprite_set if new_weapon != null else &"unarmed")
