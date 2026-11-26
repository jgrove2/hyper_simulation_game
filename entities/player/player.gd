class_name Player
extends CharacterBody3D
## The player: a thin glue script over shared components.
##
## Each physics step: read input, move relative to the camera, face the
## movement direction, and tell the sprite whether it is walking. All the
## logic lives in components so enemies can reuse it with AI input.

@export var camera_rig: CameraRig

@onready var health: HealthComponent = $HealthComponent
@onready var stamina: StaminaComponent = $StaminaComponent
@onready var status_effects: StatusEffectComponent = $StatusEffectComponent
@onready var hurtbox: HurtboxComponent = $HurtboxComponent
@onready var weapon: WeaponComponent = $WeaponComponent
@onready var movement: MovementComponent = $MovementComponent
@onready var facing: FacingComponent = $FacingComponent
@onready var player_input: PlayerInputComponent = $PlayerInputComponent
@onready var sprite: DirectionalSprite = $DirectionalSprite


func _ready() -> void:
	health.died.connect(_on_died)


func _physics_process(delta: float) -> void:
	if health.is_dead():
		return
	var camera_yaw := get_camera_yaw()
	var world_dir := movement.move(player_input.get_move_input(), camera_yaw, delta)
	facing.face_towards(world_dir)
	sprite.set_state(&"walk" if movement.is_moving else &"idle")


func get_camera_yaw() -> float:
	if camera_rig != null:
		return camera_rig.get_target_yaw()
	var camera := get_viewport().get_camera_3d()
	return camera.global_rotation.y if camera != null else 0.0


func _on_died() -> void:
	velocity = Vector3.ZERO
	sprite.set_state(&"idle")
