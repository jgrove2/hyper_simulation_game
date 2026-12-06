class_name Creature
extends CharacterBody3D
## A living body: the shared base for voids, animals and monsters.
##
## Holds the components every creature has: health, stamina, hurtbox,
## movement, facing and a [member visual]. Each physics step it asks its
## [member controller] (the brain slot) where to go and aim, moves,
## faces the aim or the walking direction, runs [method _update_actions] (a
## VoidCreature attacks there) and picks the visual state. With no controller it
## just stands there. Hits show the hurt animation or, without hurt art, a
## red flash. Death stops everything and is for good: the capsule and hurtbox
## go and the body falls as a ragdoll (without a RagdollComponent it plays the
## death animation).
## Optional CombatHitStop: while it freezes, this body's whole step (moves,
## actions, animation) runs on its slowed clock; nobody else's does.
## Optional RootMotionComponent: an action's root motion moves the body.

@export var data: CreatureData
## The brain. Null = stands still (animals until their AI exists).
@export var controller: EntityController
## What draws the creature: a 3D model drawn as live pixel art.
@export var visual: PixelModel

var _hurt_left: float = 0.0
## The last hit taken, and whether it is being applied right now (a death
## during it was caused by it and pushes the ragdoll; any other death has no
## hit behind it).
var _last_hit: HitData
var _taking_hit: bool = false

@onready var health: HealthComponent = $HealthComponent
@onready var stamina: StaminaComponent = $StaminaComponent
@onready var hurtbox: HurtboxComponent = $HurtboxComponent
@onready var movement: MovementComponent = $MovementComponent
@onready var facing: FacingComponent = $FacingComponent
## Optional.
@onready var ragdoll: RagdollComponent = get_node_or_null(^"RagdollComponent")
## Optional: without one the creature is never stunned.
@onready var stun: StunComponent = get_node_or_null(^"StunComponent")
## Optional: impact micro-freezes of this body alone.
@onready var hit_stop: CombatHitStop = get_node_or_null(^"CombatHitStop")
## Optional: actions with root motion move the body.
@onready var root_motion: RootMotionComponent = get_node_or_null(^"RootMotionComponent")
@onready var collision: CollisionShape3D = $Collision
@onready var hurtbox_shape: CollisionShape3D = $HurtboxComponent/Shape


func _ready() -> void:
	add_to_group(&"grass_trampler")
	add_to_group(&"creature")
	apply_data()
	health.died.connect(_on_died)
	hurtbox.hit_incoming.connect(_on_hit_incoming)
	hurtbox.hit_received.connect(_on_hit_received)
	if stun != null:
		hurtbox.stunned.connect(stun.stun)
	if hit_stop != null:
		# A freeze starts mid-step (a blow lands): slow the model that frame.
		hit_stop.freeze_started.connect(func(_d: float, _s: float) -> void: _sync_clock())
		hit_stop.freeze_ended.connect(_sync_clock)


func _physics_process(delta: float) -> void:
	if health.is_dead():
		return
	# A stunned body ignores its controller: it slows to a stop and can't turn.
	# This body's own clock: a hit-stop slows it and nothing else.
	var time_scale := get_time_scale()
	if visual != null:
		visual.local_time_scale = time_scale
	movement.time_scale = time_scale
	var real_delta := delta
	var stunned := is_stunned()
	var has_brain := controller != null and not stunned
	var input := controller.get_move_input() if has_brain else Vector2.ZERO
	input = _filter_move_input(input)
	var view_yaw := controller.get_view_yaw() if controller != null else 0.0
	var aim: Variant = controller.get_aim() if has_brain else null
	if root_motion != null:
		root_motion.apply(delta)
	var world_dir := movement.move(input, view_yaw, delta * time_scale)
	delta *= time_scale
	# Aim (mouse, stick, AI target) wins; otherwise face where we walk.
	# Ignored while an attack has facing locked.
	if not stunned:
		facing.face_towards(aim if aim != null else world_dir)
	_update_actions(delta)
	_hurt_left = maxf(_hurt_left - delta, 0.0)
	_update_sprite_state()
	if hit_stop != null:
		hit_stop.tick(real_delta)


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
	if ragdoll != null:
		ragdoll.profile = data.ragdoll_profile
	if visual != null:
		visual.pixel_size = data.sprite_pixel_size


## Brings a dead creature back on its feet at full health. For debugging and
## tests only: in the game the dead stay dead.
func revive() -> void:
	if ragdoll != null:
		ragdoll.reset()
	_set_solid(true)
	_cancel_actions()
	if stun != null:
		stun.clear()
	if hit_stop != null:
		hit_stop.clear()
	if root_motion != null:
		root_motion.clear()
	_last_hit = null
	health.reset()
	stamina.reset()
	_hurt_left = 0.0
	visual.stop_flash()
	visual.set_state(&"idle", get_idle_speed())


## Hands the clock's speed to the model now.
func _sync_clock() -> void:
	if visual != null:
		visual.local_time_scale = get_time_scale()
	movement.time_scale = get_time_scale()


## Speed of this body's own clock now (a hit-stop slows it), 1 normally.
func get_time_scale() -> float:
	return hit_stop.get_time_scale() if hit_stop != null else 1.0


## Hook: the move input the body acts on (VoidCreature holds still while a
## blow is committed).
func _filter_move_input(input: Vector2) -> Vector2:
	return input


## Idle animation speed from the data (1 when there is no data).
func get_idle_speed() -> float:
	return data.idle_animation_speed if data != null else 1.0


func is_hurt() -> bool:
	return _hurt_left > 0.0


func is_stunned() -> bool:
	return stun != null and stun.is_stunned()


## Hook for subclasses that act each step (VoidCreature: attacks).
func _update_actions(_delta: float) -> void:
	pass


## Hook to drop whatever the creature is doing (death, revive).
func _cancel_actions() -> void:
	pass


## Base states: stun > hurt > walk > idle. Missing art falls back to idle
## (a stunned body without stun art stands in its idle).
func _update_sprite_state() -> void:
	if is_stunned():
		visual.set_state(&"stun" if visual.has_state(&"stun") else &"idle", get_idle_speed())
	elif is_hurt() and visual.has_state(&"hurt"):
		visual.set_state(&"hurt")
	elif movement.is_moving and visual.has_state(&"walk"):
		visual.set_state(&"walk")
	else:
		visual.set_state(&"idle", get_idle_speed())


func _on_hit_incoming(hit: HitData) -> void:
	_last_hit = hit
	_taking_hit = true


func _on_hit_received(_hit: HitData, _damage: float) -> void:
	_taking_hit = false
	if data == null or health.is_dead():
		return
	_hurt_left = data.hurt_duration
	if not visual.has_state(&"hurt"):
		visual.flash(data.hurt_flash_color, data.hurt_duration)


func _on_died() -> void:
	velocity = Vector3.ZERO
	_cancel_actions()
	if hit_stop != null:
		hit_stop.clear()
	if root_motion != null:
		root_motion.clear()
	visual.stop_flash()
	_set_solid(false)
	# The state also fades the glow and stops the turning.
	visual.set_state(&"death" if visual.has_state(&"death") else &"idle")
	if ragdoll != null:
		ragdoll.activate(ragdoll.impulse_from_hit(_last_hit if _taking_hit else null))


## Turns the capsule and the hurtbox on or off. Deferred: deaths come in the
## middle of physics.
func _set_solid(solid: bool) -> void:
	collision.set_deferred(&"disabled", not solid)
	hurtbox_shape.set_deferred(&"disabled", not solid)
