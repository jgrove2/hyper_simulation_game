class_name BloodStain
extends Decal
## A splat of blood projected onto whatever is under it: the ground below a
## hit, or a creature's body where the blow landed. Tinted [member modulate]
## (the species' blood colour), it stays for [member lifetime] seconds and
## fades out over the last [member fade_time].
##
## Ground stains are capped world-wide (oldest go first) so a long fight
## can't pile up decals: see [method track_ground].

## Most ground stains alive at once.
const MAX_GROUND_STAINS := 48
## Splat shapes generated (picked by variant).
const VARIANTS := 4
const TEXTURE_SIZE := 64

static var _textures: Array[Texture2D] = []
static var _ground: Array[BloodStain] = []

## Seconds before it is gone (0 = stays for good).
@export var lifetime: float = 30.0
## Seconds of fading at the end of the lifetime.
@export var fade_time: float = 4.0

var _age: float = 0.0
var _base_alpha: float = 1.0


## Builds a stain of [param color] and [param size] metres across. Not in
## the tree yet. [param depth] is how far it projects (along its -Y).
static func create(color: Color, size: float, depth: float, variant: int = -1) -> BloodStain:
	var stain := BloodStain.new()
	stain.name = "BloodStain"
	if variant < 0:
		variant = randi() % VARIANTS
	stain.texture_albedo = get_splat_texture(variant)
	stain.modulate = color
	stain.size = Vector3(size, depth, size)
	stain.albedo_mix = 0.92
	stain.upper_fade = 0.15
	stain.lower_fade = 0.15
	stain._base_alpha = color.a
	return stain


## The splat texture for [param variant] (white with alpha; the decal's
## modulate colours it). Generated once and shared.
static func get_splat_texture(variant: int) -> Texture2D:
	if _textures.is_empty():
		for i in VARIANTS:
			_textures.append(ImageTexture.create_from_image(_make_splat(i)))
	return _textures[posmod(variant, VARIANTS)]


## Counts [param stain] among the ground stains; past the cap the oldest one
## is removed.
static func track_ground(stain: BloodStain) -> void:
	_ground = alive(_ground)
	_ground.append(stain)
	while _ground.size() > MAX_GROUND_STAINS:
		var oldest: BloodStain = _ground.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()


## Ground stains alive now.
static func get_ground_count() -> int:
	_ground = alive(_ground)
	return _ground.size()


## The stains of [param stains] not freed or about to be.
static func alive(stains: Array[BloodStain]) -> Array[BloodStain]:
	var kept: Array[BloodStain] = []
	for stain in stains:
		if is_instance_valid(stain) and not stain.is_queued_for_deletion():
			kept.append(stain)
	return kept


static func _make_splat(seed_value: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 + seed_value * 104729
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0))
	var centre := Vector2.ONE * TEXTURE_SIZE * 0.5
	# One main blob, a few lobes around it and some droplets further out.
	var blobs: Array[Vector3] = [Vector3(centre.x, centre.y, TEXTURE_SIZE * 0.22)]
	for i in rng.randi_range(4, 7):
		var angle := rng.randf() * TAU
		var reach := rng.randf_range(0.08, 0.2) * TEXTURE_SIZE
		var p := centre + Vector2.from_angle(angle) * reach
		blobs.append(Vector3(p.x, p.y, rng.randf_range(0.07, 0.14) * TEXTURE_SIZE))
	for i in rng.randi_range(5, 9):
		var angle := rng.randf() * TAU
		var reach := rng.randf_range(0.28, 0.45) * TEXTURE_SIZE
		var p := centre + Vector2.from_angle(angle) * reach
		blobs.append(Vector3(p.x, p.y, rng.randf_range(0.015, 0.045) * TEXTURE_SIZE))
	for y in TEXTURE_SIZE:
		for x in TEXTURE_SIZE:
			var p := Vector2(x + 0.5, y + 0.5)
			var cover := 0.0
			for blob in blobs:
				var d := p.distance_to(Vector2(blob.x, blob.y))
				cover = maxf(cover, clampf((blob.z - d) / 1.5 + 0.5, 0.0, 1.0))
			if cover > 0.0:
				# Darker, thicker middle; thinner edges.
				var shade := lerpf(1.0, 0.75, clampf(1.0 - p.distance_to(centre) / (TEXTURE_SIZE * 0.3), 0.0, 1.0))
				image.set_pixel(x, y, Color(shade, shade, shade, cover))
	return image


func _process(delta: float) -> void:
	if lifetime <= 0.0:
		return
	_age += delta
	var left := lifetime - _age
	if left <= 0.0:
		queue_free()
	elif left < fade_time:
		modulate.a = _base_alpha * left / maxf(fade_time, 0.001)


## Seconds this stain has been there.
func get_age() -> float:
	return _age
