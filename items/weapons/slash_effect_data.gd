class_name SlashEffectData
extends Resource
## How a weapon's swing looks on the ground. Drawn by SlashEffectComponent.
##
## Referenced from WeaponData.slash_effect; null means the weapon draws no
## swoosh (fists, bites). The swoosh always covers the area the hitbox tests
## (the weapon's hit_radius and hit_arc_degrees), so it never lies about
## reach. Swings sweep right to left (one-handed, right-handed swing).

@export_group("Look")
## Tint of the light swing. Alpha is the strongest opacity.
@export var color: Color = Color(0.86, 0.93, 1.0, 0.85)
## Metres in front of the body where the swoosh starts.
@export var inner_radius: float = 0.3
## Thickness of the swoosh band, in metres in from the hit radius.
@export var band_width: float = 0.4
## Metres above the ground the swoosh floats (raise it to sit over the
## grass more; 0 = flat on the ground).
@export var height: float = 0.12
## Length of the fading tail behind the leading edge, as a fraction of the arc.
@export_range(0.05, 1.0) var trail: float = 0.5

@export_group("Timing")
## Seconds the edge takes to cross the whole arc. It crosses the aim line on
## the strike frame.
@export var sweep_time: float = 0.14
## Seconds the swoosh takes to fade after the sweep.
@export var fade_time: float = 0.15

@export_group("Heavy")
## A fully charged heavy uses a band this many times wider (an uncharged one
## starts at the light width and grows with charge).
@export var heavy_width_scale: float = 1.6
@export var heavy_color: Color = Color(1.0, 0.96, 0.82, 0.95)
@export var heavy_sweep_time: float = 0.2
## Outline the hit area on the ground during a heavy wind-up.
@export var heavy_telegraph: bool = true
@export var telegraph_color: Color = Color(1.0, 1.0, 1.0, 0.45)

@export_group("Grass")
## Flatten the grass inside the hit area on the strike.
@export var flatten_grass: bool = true


func get_color(heavy: bool) -> Color:
	return heavy_color if heavy else color


func get_band_width(heavy: bool, charge: float = 1.0) -> float:
	return (
		band_width * lerpf(1.0, heavy_width_scale, clampf(charge, 0.0, 1.0))
		if heavy
		else band_width
	)


func get_sweep_time(heavy: bool) -> float:
	return heavy_sweep_time if heavy else sweep_time
