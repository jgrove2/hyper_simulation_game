class_name Human
extends CharacterBody3D
## A human body: the shared base for the player and every human NPC or enemy.
##
## Holds all shared components (health, stamina, status effects, hurtbox,
## hitbox, weapon, melee attack, movement, facing, layered sprite, facing
## ring). Each physics step
## it asks its [member controller] where to go and where to aim, moves, faces
## the aim (or the walking direction when there is no aim), feeds the attack
## button to the MeleeAttackComponent and sets the sprite state. The sprite
## set follows the equipped weapon. Who is in control is the only difference between
## the player (PlayerController) and an NPC (an AI controller, later).

@export var data: HumanData
## The brain. Null = stands still.
@export var controller: HumanController

@onready var health: HealthComponent = $HealthComponent
@onready var stamina: StaminaComponent = $StaminaComponent
@onready var status_effects: StatusEffectComponent = $StatusEffectComponent
@onready var hurtbox: HurtboxComponent = $HurtboxComponent
@onready var weapon: WeaponComponent = $WeaponComponent
@onready var movement: MovementComponent = $MovementComponent
@onready var facing: FacingComponent = $FacingComponent
@onready var sprite: DirectionalSprite = $DirectionalSprite
@onready var facing_indicator: FacingIndicator = $FacingIndicator
@onready var hitbox: HitboxComponent = $HitboxComponent
@onready var attack: MeleeAttackComponent = $MeleeAttackComponent

## Sprite set in use (from the equipped weapon), e.g. &"unarmed" or &"sword".
var sprite_set: StringName = &""

var _hurt_left: float = 0.0


func _ready() -> void:
	add_to_group(&"grass_trampler")
	apply_data()
	health.died.connect(_on_died)
	hurtbox.hit_received.connect(_on_hit_received)
	weapon.weapon_changed.connect(_on_weapon_changed)
	_on_weapon_changed(weapon.get_active_weapon())


## Pushes [member data] into the components. Call again after swapping data.
func apply_data() -> void:
	if data == null:
		return
	movement.walk_speed = data.walk_speed
	movement.acceleration_time = data.acceleration_time
	health.max_health = data.max_health
	health.reset()
	stamina.max_stamina = data.max_stamina
	stamina.regen_per_second = data.stamina_regen_per_second
	stamina.reset()
	facing_indicator.visible = data.show_facing_indicator
	for layer in sprite.get_layers():
		layer.pixel_size = data.sprite_pixel_size
	sprite.shadow_mode = data.shadow_mode
	if sprite_set != &"":
		apply_sprite_set(sprite_set)


## Loads <frames_path>/<set>_<layer>.tres into every sprite layer (layer
## node SwordFront -> sword_front). Layers the set has no art for are empty
## and stay hidden.
func apply_sprite_set(set_name: StringName) -> void:
	sprite_set = set_name
	if data == null:
		return
	for layer in sprite.get_layers():
		var path := data.frames_path.path_join("%s_%s.tres" % [set_name, String(layer.name).to_snake_case()])
		layer.sprite_frames = load(path) if ResourceLoader.exists(path) else null
	sprite.refresh()


## Brings a dead human back at full health (training dummies, retries).
func revive() -> void:
	attack.cancel()
	status_effects.clear_all()
	health.reset()
	stamina.reset()
	_hurt_left = 0.0
	sprite.set_state(&"idle")


func _physics_process(delta: float) -> void:
	if health.is_dead():
		return
	var input := controller.get_move_input() if controller != null else Vector2.ZERO
	var view_yaw := controller.get_view_yaw() if controller != null else 0.0
	var aim: Variant = controller.get_aim() if controller != null else null
	var world_dir := movement.move(input, view_yaw, delta)
	# Aim (mouse, stick, NPC target) wins; otherwise face where we walk.
	# Ignored while an attack has facing locked.
	facing.face_towards(aim if aim != null else world_dir)
	var held := controller.is_attack_held() if controller != null else false
	attack.update(held, delta)
	_hurt_left = maxf(_hurt_left - delta, 0.0)
	_update_sprite_state()


## Picks the animation: attack > hurt > walk > idle. Sets without attack art
## (unarmed) keep walking or idling while they swing.
func _update_sprite_state() -> void:
	if attack.is_attacking() and sprite.has_state(&"attack"):
		sprite.set_state(&"attack", attack.get_animation_speed())
	elif _hurt_left > 0.0 and sprite.has_state(&"hurt"):
		sprite.set_state(&"hurt")
	else:
		sprite.set_state(&"walk" if movement.is_moving else &"idle")


func _on_hit_received(_hit: HitData, _damage: float) -> void:
	if data != null and not health.is_dead():
		_hurt_left = data.hurt_duration


func _on_weapon_changed(new_weapon: WeaponData) -> void:
	attack.cancel()
	apply_sprite_set(new_weapon.sprite_set if new_weapon != null else &"unarmed")


func _on_died() -> void:
	velocity = Vector3.ZERO
	attack.cancel()
	sprite.set_state(&"death" if sprite.has_state(&"death") else &"idle")
