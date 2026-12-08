extends RefCounted
## Existing weapon resources supply the Void clips and their authored active frames.

const SWORD := preload("res://items/weapons/generic_sword.tres")
const DAGGER := preload("res://items/weapons/generic_dagger.tres")
const SPEAR := preload("res://items/weapons/generic_spear.tres")
const GLAIVE := preload("res://items/weapons/generic_halberd.tres")
const TWO_HANDED_SWORD := preload("res://items/weapons/iron_longsword.tres")

const TYPES := {
	WeaponData.WeaponType.GLAIVE: "Glaive",
	WeaponData.WeaponType.SPEAR: "Spear",
	WeaponData.WeaponType.ONE_HANDED_SWORD: "One-handed sword",
	WeaponData.WeaponType.DAGGER: "Dagger",
	WeaponData.WeaponType.TWO_HANDED_SWORD: "Two-handed sword",
	WeaponData.WeaponType.AXE: "One-handed axe",
	WeaponData.WeaponType.TWO_HANDED_AXE: "Two-handed axe",
	WeaponData.WeaponType.BLUNT: "One-handed blunt",
	WeaponData.WeaponType.TWO_HANDED_BLUNT: "Two-handed blunt",
}

const PROFILES := {
	WeaponData.WeaponType.GLAIVE: GLAIVE,
	WeaponData.WeaponType.SPEAR: SPEAR,
	WeaponData.WeaponType.ONE_HANDED_SWORD: SWORD,
	WeaponData.WeaponType.DAGGER: DAGGER,
	WeaponData.WeaponType.TWO_HANDED_SWORD: TWO_HANDED_SWORD,
	WeaponData.WeaponType.AXE: SWORD,
	WeaponData.WeaponType.TWO_HANDED_AXE: TWO_HANDED_SWORD,
	WeaponData.WeaponType.BLUNT: SWORD,
	WeaponData.WeaponType.TWO_HANDED_BLUNT: TWO_HANDED_SWORD,
}


static func resolved_type(data: WeaponData) -> WeaponData.WeaponType:
	if TYPES.has(data.weapon_type):
		return data.weapon_type
	match data.armed_idle_clip:
		&"greatsword_ready":
			return WeaponData.WeaponType.TWO_HANDED_SWORD
		&"halberd_ready":
			return WeaponData.WeaponType.GLAIVE
		&"polearm_ready":
			return WeaponData.WeaponType.SPEAR
	if data.required_skill == &"daggers":
		return WeaponData.WeaponType.DAGGER
	return (
		WeaponData.WeaponType.TWO_HANDED_SWORD if data.two_handed
		else WeaponData.WeaponType.ONE_HANDED_SWORD
	)


static func apply_type(data: WeaponData, type: WeaponData.WeaponType) -> void:
	var profile: WeaponData = PROFILES[type].duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	data.weapon_type = type
	data.two_handed = profile.two_handed or type == WeaponData.WeaponType.SPEAR
	data.support_grip_offset = profile.support_grip_offset
	if type == WeaponData.WeaponType.SPEAR:
		data.support_grip_offset = GLAIVE.support_grip_offset
	data.draw_clip = profile.draw_clip
	data.sheathe_release_clip = profile.sheathe_release_clip
	data.draw_grab_time = profile.draw_grab_time
	data.draw_reach_time = profile.draw_reach_time
	data.armed_idle_clip = profile.armed_idle_clip
	data.armed_locomotion = profile.armed_locomotion
	data.parry_clip = profile.parry_clip
	data.required_skill = profile.required_skill
	data.light_attacks = profile.light_attacks
	data.heavy_attack = profile.heavy_attack
	data.heavy_attack_alt = profile.heavy_attack_alt
	data.dual_wield_light_attacks = profile.dual_wield_light_attacks
	data.dual_wield_heavy_attack = profile.dual_wield_heavy_attack
	data.use_off_hand_attacks = not data.two_handed and profile.use_off_hand_attacks
	data.light_strike_time = profile.light_strike_time
	data.light_recovery = profile.light_recovery
	data.heavy_charge_time = profile.heavy_charge_time
	data.heavy_release_time = profile.heavy_release_time
	data.heavy_recovery = profile.heavy_recovery
	data.damage_type = profile.damage_type
	# Template blade coordinates belong to the template's mesh.
	for attack in [data.heavy_attack, data.heavy_attack_alt] + data.light_attacks:
		if attack != null:
			attack.blade_segment = PackedVector3Array()
	if type in [
		WeaponData.WeaponType.TWO_HANDED_SWORD,
		WeaponData.WeaponType.TWO_HANDED_AXE,
		WeaponData.WeaponType.TWO_HANDED_BLUNT,
	]:
		_apply_two_handed_cuts(data)
		if type != WeaponData.WeaponType.TWO_HANDED_SWORD:
			# Bring the axe bit or hammer face into the overhead swing.
			data.heavy_attack.grip_rotation_degrees.y = 90.0
	elif type in [WeaponData.WeaponType.AXE, WeaponData.WeaponType.BLUNT]:
		_apply_one_handed_cuts(data)
	elif type == WeaponData.WeaponType.DAGGER:
		var stab := _timed_attack(&"dagger_stab", 0.28, 0.17, 0.36, 0.55)
		stab.start_time = 0.03
		stab.body_weight = 0.55
		data.light_attacks[0] = stab
	elif type == WeaponData.WeaponType.SPEAR:
		data.light_attacks[0] = GLAIVE.light_attacks[0].duplicate()
	if type in [WeaponData.WeaponType.BLUNT, WeaponData.WeaponType.TWO_HANDED_BLUNT]:
		data.damage_type = DamageType.Kind.BLUNT
	if type in [
		WeaponData.WeaponType.AXE, WeaponData.WeaponType.TWO_HANDED_AXE,
		WeaponData.WeaponType.BLUNT, WeaponData.WeaponType.TWO_HANDED_BLUNT,
	]:
		data.required_skill = &""


static func _apply_two_handed_cuts(data: WeaponData) -> void:
	data.armed_idle_clip = &"greatsword_ready"
	data.armed_locomotion = false
	data.parry_clip = &"greatsword_ready"
	data.light_attacks = [
		_timed_attack(&"greatsword_cut_right", 0.47, 0.35, 0.61, 0.90),
		_timed_attack(&"greatsword_cut_left", 0.45, 0.34, 0.60, 0.93),
	]
	data.light_attacks[1].mirror_slash = true
	data.heavy_attack = _timed_attack(&"greatsword_overhead", 0.65, 0.52, 0.80, 1.20)
	data.heavy_attack.hold_time = 0.37
	data.heavy_attack.hit_height = HitData.Height.HIGH


static func _apply_one_handed_cuts(data: WeaponData) -> void:
	data.armed_locomotion = false
	data.light_attacks = [
		_timed_attack(&"swipe_right_to_left", 0.28, 0.19, 0.40, 0.69),
		_timed_attack(&"swipe_left_to_right", 0.28, 0.19, 0.40, 0.69),
	]
	data.light_attacks[1].mirror_slash = true


static func _timed_attack(
	clip: StringName, contact: float, active_start: float, active_end: float, finish: float
) -> AttackAnimation:
	var attack := AttackAnimation.new()
	attack.clip = clip
	attack.contact_time = contact
	attack.strike_start_time = active_start
	attack.active_end_time = active_end
	attack.end_time = finish
	attack.strike_frames = 3
	attack.body_weight = 0.9
	attack.spine_weight = 1.0
	return attack
