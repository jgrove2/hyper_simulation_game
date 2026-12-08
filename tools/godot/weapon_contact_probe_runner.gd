extends Node
## See probe_weapon_contact.gd.

const VOID_SCENE := "res://entities/void_creature/void_creature.tscn"
const SHIELD := "res://items/shields/wooden_shield.tres"
const WEAPONS := {
	"sword": "res://items/weapons/generic_sword.tres",
	"dagger": "res://items/weapons/generic_dagger.tres",
	"spear": "res://items/weapons/generic_spear.tres",
	"halberd": "res://items/weapons/generic_halberd.tres",
	"longsword": "res://items/weapons/iron_longsword.tres",
	"fists": "res://items/weapons/fists.tres",
}

var args: Array = []

var _world: Node3D
var _attacker: CharacterBody3D
var _victim: CharacterBody3D
var _brain: EntityController
var _reach: float = 0.0
var _left: float = 0.0
var _right: float = 0.0
var _hits: Array[String] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var weapon_name: String = args[0] if args.size() > 0 else "sword"
	var distances: Array[float] = []
	var blocking := false
	# "full": live over the whole clip, to see where the blade goes.
	var full := false
	for value in args.slice(1):
		if value == "block":
			blocking = true
		elif value == "full":
			full = true
		else:
			distances.append(float(value))
	if distances.is_empty():
		distances = [0.8, 1.0, 1.2, 1.4, 1.6, 1.8]
	_build()
	if blocking:
		# The victim raises a sword and shield and holds the block.
		var guard: WeaponComponent = _victim.get(&"weapon")
		guard.known_skills = [&"swords"]
		guard.equip(load(WEAPONS["sword"]))
		(_victim.get(&"off_hand") as OffHandComponent).equip(load(SHIELD))
		await _wait(0.2)
		_victim.get(&"weapon_visual").draw(false)
		await _wait(0.3)
		(_victim.get(&"controller") as EntityController).block_override = true
	var weapon: WeaponComponent = _attacker.get(&"weapon")
	weapon.known_skills = [&"swords", &"spears", &"daggers"]
	weapon.equip(load(WEAPONS[weapon_name]))
	await _wait(0.2)
	_attacker.get(&"weapon_visual").draw(false)
	await _wait(0.5)
	var data := weapon.get_active_weapon()
	if full:
		var all: Array = data.light_attacks.duplicate()
		all.append(data.heavy_attack)
		for anim: AttackAnimation in all:
			if anim != null:
				anim.active_start_time = anim.start_time
				anim.active_end_time = anim.end_time
	var attacks: Array = []
	for i in data.light_attacks.size():
		attacks.append(["light %d %s" % [i, data.light_attacks[i].clip], false, i])
	if data.heavy_attack != null:
		attacks.append(["heavy %s" % data.heavy_attack.clip, true, 0])
	for attack: Array in attacks:
		var line := "%s:" % attack[0]
		var reach_text := ""
		for d in distances:
			_victim.global_position = Vector3(d, 0, 0)
			(_victim.get(&"movement") as MovementComponent).clear_knockback()
			_attacker.global_position = Vector3.ZERO
			await _wait(0.3)
			_reach = 0.0
			_left = 0.0
			_right = 0.0
			_hits.clear()
			var animator: CombatAnimator = _attacker.get_node("CombatAnimator")
			animator.light_index = attack[2]
			animator._idle_time = 0.0
			_brain.attack_override = true
			await _wait(data.heavy_charge_time + 0.3 if attack[1] else 0.05)
			_brain.attack_override = false
			await _wait(1.3)
			reach_text = "reach %.2f m, turn %+.0f..%+.0f deg" % [_reach, _right, _left]
			line += "  %.2f:%s" % [d, ",".join(_hits) if not _hits.is_empty() else "-"]
		print(attack[0], "  ", reach_text)
		print(line)
	get_tree().quit()


func _physics_process(_delta: float) -> void:
	if _attacker == null:
		return
	var hitbox: HitboxComponent = _attacker.get(&"hitbox")
	if not hitbox.is_swinging():
		return
	for segment in hitbox.get_segments():
		for point in segment:
			var flat := Vector2(point.x - _attacker.global_position.x, point.z - _attacker.global_position.z)
			_reach = maxf(_reach, flat.length())
			if flat.length() > 0.3:
				# Aim is +X; left of it is -Z.
				var angle := rad_to_deg(atan2(-flat.y, flat.x))
				_left = maxf(_left, angle)
				_right = minf(_right, angle)


func _build() -> void:
	_world = Node3D.new()
	add_child(_world)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(60, 1, 60)
	shape.position.y = -0.5
	floor_body.add_child(shape)
	_world.add_child(floor_body)
	_attacker = _spawn(Vector3.ZERO, Vector3.RIGHT)
	_brain = _attacker.get(&"controller")
	_victim = _spawn(Vector3(1.2, 0, 0), Vector3.LEFT)
	var health: HealthComponent = _victim.get(&"health")
	health.max_health = 100000.0
	health.reset()
	var hurtbox: HurtboxComponent = _victim.get(&"hurtbox")
	hurtbox.hit_received.connect(_on_hit)


func _on_hit(hit: HitData, _damage: float) -> void:
	var p := hit.contact_point - _victim.global_position
	_hits.append(
		"%s(%.2f,%.2f,%.2f)%s" % [
			["mid", "high", "low"][hit.height], p.x, p.y, p.z,
			("" if hit.has_contact else "AREA") + ("BLOCK" if hit.blocked else "")
		]
	)


func _spawn(at: Vector3, aim: Vector3) -> CharacterBody3D:
	var body: CharacterBody3D = (load(VOID_SCENE) as PackedScene).instantiate()
	var brain := EntityController.new()
	brain.name = "Controller"
	body.add_child(brain)
	body.set(&"controller", brain)
	brain.move_override = Vector2.ZERO
	brain.attack_override = false
	brain.block_override = false
	brain.toggle_weapon_override = false
	brain.aim_override = aim
	# Placed before it enters the world: spawned on top of another body the
	# physics would push one onto the other's head.
	body.position = at
	_world.add_child(body)
	return body


func _wait(seconds: float) -> void:
	for i in maxi(roundi(seconds * 60.0), 1):
		await get_tree().physics_frame
