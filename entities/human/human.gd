class_name Human
extends CharacterBody3D
## A human body: the shared base for the player and every human NPC or enemy.
##
## Holds all shared components (health, stamina, status effects, hurtbox,
## weapon, movement, facing, layered sprite, facing ring). Each physics step
## it asks its [member controller] where to go, moves, faces that way and
## sets the sprite state. Who is in control is the only difference between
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


func _ready() -> void:
	apply_data()
	health.died.connect(_on_died)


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


func _physics_process(delta: float) -> void:
	if health.is_dead():
		return
	var input := controller.get_move_input() if controller != null else Vector2.ZERO
	var view_yaw := controller.get_view_yaw() if controller != null else 0.0
	var world_dir := movement.move(input, view_yaw, delta)
	facing.face_towards(world_dir)
	sprite.set_state(&"walk" if movement.is_moving else &"idle")


func _on_died() -> void:
	velocity = Vector3.ZERO
	sprite.set_state(&"idle")
