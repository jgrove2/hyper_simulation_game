extends SceneTree
## One-off generator for the v0 weapon Resources. After this they're edited
## in the Inspector; rerunning overwrites them.
## Run: godot --headless --path . --script res://tools/generate_v0_weapons.gd


func _init() -> void:
	_save(_fists(), "res://items/weapons/fists.tres")
	_save(_sword(), "res://items/weapons/generic_sword.tres")
	_save(_dagger(), "res://items/weapons/generic_dagger.tres")
	_save(_spear(), "res://items/weapons/generic_spear.tres")
	quit()


## Not used by any weapon yet: on-hit modifiers (bleed etc.) are off for now.
## Add `w.abilities = [_bleed_ability(dps, total)]` to a weapon to turn it on.
func _bleed_ability(dps: float, total: float) -> ApplyStatusOnHitAbility:
	var bleed := BleedEffectData.new()
	bleed.damage_per_second = dps
	bleed.total_damage = total
	var ability := ApplyStatusOnHitAbility.new()
	ability.effect = bleed
	return ability


## Ground swoosh tinted [param tint] (light) and [param heavy_tint].
func _slash(tint: Color, heavy_tint: Color, band_width: float) -> SlashEffectData:
	var slash := SlashEffectData.new()
	slash.color = tint
	slash.heavy_color = heavy_tint
	slash.band_width = band_width
	return slash


func _fists() -> WeaponData:
	var w := WeaponData.new()
	w.id = &"fists"
	w.display_name = "Fists"
	w.base_damage = 4.0
	w.light_stamina_cost = 6.0
	w.heavy_stamina_cost = 15.0
	w.hit_radius = 0.9
	w.hit_arc_degrees = 90.0
	w.light_strike_time = 0.1
	w.light_recovery = 0.3
	w.heavy_charge_time = 0.45
	w.heavy_recovery = 0.4
	w.parry_mode = WeaponData.ParryMode.PERFECT_ONLY
	w.perfect_parry_window = 0.08
	return w


func _sword() -> WeaponData:
	var w := WeaponData.new()
	w.id = &"generic_sword"
	w.display_name = "Sword"
	w.description = "A plain arming sword."
	w.weight = 3.0
	w.base_damage = 14.0
	w.light_stamina_cost = 12.0
	w.heavy_stamina_cost = 28.0
	w.hit_radius = 1.4
	w.sprite_set = &"sword"
	w.slash_effect = _slash(Color(0.86, 0.93, 1.0, 0.85), Color(1.0, 0.96, 0.82, 0.95), 0.45)
	w.required_skill = &"swords"
	return w


func _dagger() -> WeaponData:
	var w := WeaponData.new()
	w.id = &"generic_dagger"
	w.display_name = "Dagger"
	w.description = "Short and quick."
	w.weight = 1.0
	w.base_damage = 8.0
	w.light_stamina_cost = 7.0
	w.heavy_stamina_cost = 18.0
	w.heavy_charge_time = 0.4
	w.hit_radius = 1.0
	w.hit_arc_degrees = 90.0
	w.light_strike_time = 0.1
	w.light_recovery = 0.3
	w.heavy_recovery = 0.4
	w.sprite_set = &"sword"  # placeholder until dagger art exists
	w.slash_effect = _slash(Color(1.0, 0.72, 0.72, 0.85), Color(1.0, 0.5, 0.5, 0.95), 0.3)
	w.required_skill = &"daggers"
	w.parry_window = 0.18
	w.perfect_parry_window = 0.07
	return w


func _spear() -> WeaponData:
	var w := WeaponData.new()
	w.id = &"generic_spear"
	w.display_name = "Spear"
	w.description = "Long reach. Pierces armor."
	w.weight = 4.0
	w.base_damage = 12.0
	w.damage_type = DamageType.Kind.PIERCE
	w.armor_penetration = 6.0
	w.light_stamina_cost = 14.0
	w.heavy_stamina_cost = 30.0
	w.heavy_charge_time = 0.75
	w.hit_radius = 2.0
	w.hit_arc_degrees = 60.0
	w.light_strike_time = 0.18
	w.light_recovery = 0.5
	w.heavy_recovery = 0.6
	w.sprite_set = &"sword"  # placeholder until spear art exists
	w.slash_effect = _slash(Color(0.96, 0.84, 0.58, 0.85), Color(1.0, 0.78, 0.4, 0.95), 0.5)
	w.required_skill = &"spears"
	w.parry_window = 0.2
	return w


func _save(res: Resource, path: String) -> void:
	var err := ResourceSaver.save(res, path)
	if err != OK:
		push_error("Failed to save %s: %s" % [path, error_string(err)])
	else:
		print("Saved ", path)
