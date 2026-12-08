class_name DayNightCycle
extends Node
## Runs the sky of a Sky3D (addons/sky_3d) on an uneven day and night: the
## sun is up from 06:00 to 18:00 for [member day_minutes] real minutes, then
## the moon is up from 18:00 to 06:00 for [member night_minutes].
##
## This places the sun, moon and stars on the SkyDome itself rather than
## through Sky3D's TimeOfDay, whose simple mode sends the sun straight
## overhead at noon (no shadows) and whose realistic mode follows the real
## calendar (sunrise drifts, the moon has its own month). Here the sun rises
## due east at 06:00, crosses the southern sky [member noon_altitude_degrees]
## up at noon and sets due west at 18:00; the moon follows the same arc twelve
## hours behind, so it rises as the sun sets and sets as it rises. The
## SkyDome fades the sun and moon lights, their colours and the ambient
## light from those positions.

signal day_started
signal night_started

const SUNRISE_HOUR := 6.0
const SUNSET_HOUR := 18.0

## Real minutes from sunrise to sunset.
@export var day_minutes: float = 20.0
## Real minutes from sunset to the next sunrise.
@export var night_minutes: float = 6.0
## Sky3D clock hour the world starts at (0 to 24).
@export_range(0.0, 24.0, 0.05) var start_hour: float = 9.0
## Speeds the whole cycle up (debugging, captures). 1 = real time.
@export var time_scale: float = 1.0
## Seconds between clock pushes to Sky3D. The sun moves about 0.6 degrees a
## second by day, so a few updates a second look smooth and keep shadow maps
## from re-rendering every frame for nothing.
@export var update_interval: float = 0.1
## Height of the sun above the southern horizon at noon (and of the moon at
## midnight). Below 90 so shadows never vanish.
@export_range(10.0, 90.0, 0.5) var noon_altitude_degrees: float = 55.0
## Ambient light energy while the sun is up, and while it is down. The night
## value is higher so the moonlit (and moonless dusk) world stays readable.
@export var day_ambient_energy: float = 1.0
@export var night_ambient_energy: float = 2.6
## Stop the clock (cutscenes, menus).
@export var paused: bool = false

## The Sky3D this drives. Defaults to the parent.
@export var sky: Sky3D

var _elapsed: float = 0.0
var _since_update: float = 0.0
var _was_day: bool = true


func _ready() -> void:
	add_to_group(&"day_night_cycle")
	if sky == null:
		sky = get_parent() as Sky3D
	if sky != null:
		# This node owns the clock; Sky3D's own would fight it.
		sky.game_time_enabled = false
	set_hour(start_hour)


func _process(delta: float) -> void:
	if paused:
		return
	_elapsed = fmod(_elapsed + delta * time_scale, get_cycle_seconds())
	_since_update += delta
	if _since_update >= update_interval:
		_since_update = 0.0
		_push()


## Length of a whole day and night in real seconds.
func get_cycle_seconds() -> float:
	return (day_minutes + night_minutes) * 60.0


## Real seconds since the last sunrise.
func get_elapsed() -> float:
	return _elapsed


## Jumps to a Sky3D clock hour (0 to 24).
func set_hour(hour: float) -> void:
	_elapsed = elapsed_for_hour(hour, day_minutes, night_minutes)
	_push()


## The Sky3D clock hour now (0 to 24).
func get_hour() -> float:
	return hour_for_elapsed(_elapsed, day_minutes, night_minutes)


func is_day() -> bool:
	return is_day_at(_elapsed, day_minutes)


## How far through the current day (or night) this is, 0 to 1.
func get_phase_progress() -> float:
	if is_day():
		return _elapsed / (day_minutes * 60.0)
	return (_elapsed - day_minutes * 60.0) / (night_minutes * 60.0)


func _push() -> void:
	if sky != null and sky.sky != null:
		_place_celestials(sky.sky, get_hour())
	var day := is_day()
	if day != _was_day:
		_was_day = day
		if day:
			day_started.emit()
		else:
			night_started.emit()


func _place_celestials(dome: SkyDome, hour: float) -> void:
	var latitude := deg_to_rad(90.0 - noon_altitude_degrees)
	var sun := sun_direction(hour, noon_altitude_degrees)
	var moon := -sun
	dome.celestial_north_pole = Vector3(0.0, sin(latitude), -cos(latitude))
	dome.sun_altitude = acos(sun.y)
	dome.sun_azimuth = atan2(sun.x, sun.z)
	dome.moon_altitude = acos(moon.y)
	dome.moon_azimuth = atan2(moon.x, moon.z)
	dome.update_moon_coords()
	if sky.environment != null:
		# Full day ambient once the sun is a few degrees up, full night
		# ambient once it is a few degrees down.
		var daylight := smoothstep(-0.1, 0.1, sun.y)
		sky.environment.ambient_light_energy = lerpf(night_ambient_energy, day_ambient_energy, daylight)
	# The stars wheel about the celestial pole with the sun.
	dome.star_tilt = latitude - PI / 2.0
	dome.star_rotation = -_hour_angle(hour)


## Unit vector from the ground towards the sun at a clock [param hour]: +X
## east, +Y up, +Z south. Rises due east at 06:00, highest (due south,
## [param noon_altitude] degrees up) at 12:00, sets due west at 18:00.
static func sun_direction(hour: float, noon_altitude: float) -> Vector3:
	var noon_alt := deg_to_rad(noon_altitude)
	var meridian := Vector3(0.0, sin(noon_alt), cos(noon_alt))
	var hour_angle := _hour_angle(hour)
	return (meridian * cos(hour_angle) + Vector3.LEFT * sin(hour_angle)).normalized()


static func _hour_angle(hour: float) -> float:
	return (hour - 12.0) / 24.0 * TAU


## True while the sun is up, [param elapsed] real seconds after sunrise.
static func is_day_at(elapsed: float, day_min: float) -> bool:
	return elapsed < day_min * 60.0


## Sky3D clock hour [param elapsed] real seconds after sunrise.
static func hour_for_elapsed(elapsed: float, day_min: float, night_min: float) -> float:
	var day_s := day_min * 60.0
	var night_s := night_min * 60.0
	var t := fposmod(elapsed, day_s + night_s)
	var half := SUNSET_HOUR - SUNRISE_HOUR
	var hour: float
	if t < day_s:
		hour = SUNRISE_HOUR + half * t / day_s
	else:
		hour = SUNSET_HOUR + (24.0 - half) * (t - day_s) / night_s
	return fposmod(hour, 24.0)


## Real seconds after sunrise at which the clock shows [param hour].
static func elapsed_for_hour(hour: float, day_min: float, night_min: float) -> float:
	var day_s := day_min * 60.0
	var night_s := night_min * 60.0
	var since_sunrise := fposmod(hour - SUNRISE_HOUR, 24.0)
	var half := SUNSET_HOUR - SUNRISE_HOUR
	if since_sunrise < half:
		return day_s * since_sunrise / half
	return day_s + night_s * (since_sunrise - half) / (24.0 - half)
