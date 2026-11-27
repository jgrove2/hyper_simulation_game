class_name Creature
extends CharacterBody3D
## A living body: the shared base for humans, animals and monsters.
##
## Holds the components every creature has: health, stamina, status effects,
## hurtbox, movement, facing and a DirectionalSprite. Each physics step it
## asks its [member controller] (the brain slot) where to go and aim, moves,
## faces the aim or the walking direction, runs [method _update_actions] (a
## Human attacks there) and picks the sprite state. With no controller it
## just stands there. Hits show the hurt animation or, without hurt art, a
## red flash; death plays the death animation and stops everything.

@export var data: CreatureData
## The brain. Null = stands still (animals until their AI exists).
@export var controller: EntityController

@onready var health: HealthComponent = $HealthComponent
@onready var stamina: StaminaComponent = $StaminaComponent
@onready var status_effects: StatusEffectComponent = $StatusEffectComponent
@onready var hurtbox: HurtboxComponent = $HurtboxComponent
@onready var movement: MovementComponent = $MovementComponent
@onready var facing: FacingComponent = $FacingComponent
@onready var sprite: DirectionalSprite = $DirectionalSprite

var _hurt_left: float = 0.0


func _ready() -> void:
	add_to_group(&"grass_trampler")
	apply_data()
	health.died.connect(_on_died)
	hurtbox.hit_received.connect(_on_hit_received)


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
	for layer in sprite.get_layers():
		layer.pixel_size = data.sprite_pixel_size
		layer.offset = data.sprite_offset
	sprite.shadow_mode = data.shadow_mode
	_apply_frames()


## Brings a dead creature back at full health (training dummies, retries).
func revive() -> void:
	_cancel_actions()
	status_effects.clear_all()
	health.reset()
	stamina.reset()
	_hurt_left = 0.0
	sprite.stop_flash()
	sprite.set_state(&"idle", get_idle_speed())


## Idle animation speed from the data (1 when there is no data).
func get_idle_speed() -> float:
	return data.idle_animation_speed if data != null else 1.0


func is_hurt() -> bool:
	return _hurt_left > 0.0


func _physics_process(delta: float) -> void:
	if health.is_dead():
		return
	var input := controller.get_move_input() if controller != null else Vector2.ZERO
	var view_yaw := controller.get_view_yaw() if controller != null else 0.0
	var aim: Variant = controller.get_aim() if controller != null else null
	var world_dir := movement.move(input, view_yaw, delta)
	# Aim (mouse, stick, AI target) wins; otherwise face where we walk.
	# Ignored while an attack has facing locked.
	facing.face_towards(aim if aim != null else world_dir)
	_update_actions(delta)
	_hurt_left = maxf(_hurt_left - delta, 0.0)
	_update_sprite_state()


## Puts the creature's art on its layers. Base: data.sprite_frames on Body.
func _apply_frames() -> void:
	if data.sprite_frames == null:
		return
	var body := sprite.get_node_or_null(^"Body") as AnimatedSprite3D
	if body != null:
		body.sprite_frames = data.sprite_frames
	sprite.refresh()


## Hook for subclasses that act each step (Human: attacks).
func _update_actions(_delta: float) -> void:
	pass


## Hook to drop whatever the creature is doing (death, revive).
func _cancel_actions() -> void:
	pass


## Base states: hurt > walk > idle. Missing art falls back to idle.
func _update_sprite_state() -> void:
	if is_hurt() and sprite.has_state(&"hurt"):
		sprite.set_state(&"hurt")
	elif movement.is_moving and sprite.has_state(&"walk"):
		sprite.set_state(&"walk")
	else:
		sprite.set_state(&"idle", get_idle_speed())


func _on_hit_received(_hit: HitData, _damage: float) -> void:
	if data == null or health.is_dead():
		return
	_hurt_left = data.hurt_duration
	if not sprite.has_state(&"hurt"):
		sprite.flash(data.hurt_flash_color, data.hurt_duration)


func _on_died() -> void:
	velocity = Vector3.ZERO
	_cancel_actions()
	sprite.stop_flash()
	sprite.set_state(&"death" if sprite.has_state(&"death") else &"idle")
