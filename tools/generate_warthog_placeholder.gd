extends SceneTree
## Draws placeholder warthog sheets until the real art (Admurin's Top-Down
## Mobs: Warhog) is dropped in. Same layout the real sheets should have:
## assets/creatures/warthog/sheets/<anim>.png, 64x64 frames, rows down, left,
## right, up; columns = frames. Feet on row 44 (12 px below the centre).
## Run: godot --headless --path . --script res://tools/generate_warthog_placeholder.gd
## then import (open the editor) and run tools/build_creature_frames.gd.

const OUT := "res://assets/creatures/warthog/sheets/"
const SIZE := 64
const FRAMES := 4
const FUR := Color("6b4a32")
const DARK := Color("3b281b")
const SNOUT := Color("9a6d50")
const TUSK := Color("efe6cf")
const EYE := Color("1a1410")


func _init() -> void:
	for anim in ["idle", "walk", "attack", "death"]:
		var sheet := Image.create(SIZE * FRAMES, SIZE * 4, false, Image.FORMAT_RGBA8)
		for row in 4:
			for col in FRAMES:
				_draw_frame(sheet, Vector2i(col * SIZE, row * SIZE), anim, row, col)
		sheet.save_png(ProjectSettings.globalize_path(OUT + anim + ".png"))
		print("Saved ", OUT + anim + ".png")
	quit()


func _draw_frame(img: Image, origin: Vector2i, anim: String, view: int, frame: int) -> void:
	var side := view == 1 or view == 2
	var flip := view == 2
	var bob := 1 if anim == "idle" and frame % 2 == 1 else 0
	var lunge: int = [0, 1, 3, 1][frame] if anim == "attack" else 0
	if anim == "death":
		_draw_dead(img, origin, side, flip, frame)
		return
	var cx := 32
	var cy := 36 + bob
	var w := 11 if side else 8
	var h := 6 if side else 7
	# Legs (walk alternates pairs).
	var step := frame % 2 if anim == "walk" else -1
	var legs: Array = [-7, -3, 3, 7] if side else [-5, -2, 2, 5]
	for i in legs.size():
		var lift: int = 1 if step >= 0 and (i % 2) == step else 0
		_rect(img, origin, Vector2i(cx + int(legs[i]), cy + h - 1), Vector2i(2, 44 - (cy + h - 1) - lift + 1), DARK)
	_ellipse(img, origin, Vector2i(cx, cy), w, h, DARK)
	_ellipse(img, origin, Vector2i(cx, cy), w - 1, h - 1, FUR)
	# Mane stripe.
	_rect(img, origin, Vector2i(cx - (w - 3 if side else 1), cy - h + 1), Vector2i((w - 3) * 2 if side else 2, 1), DARK)
	if side:
		var dir := 1 if flip else -1
		var hx := cx + dir * (w + 1 + lunge)
		_ellipse(img, origin, Vector2i(hx, cy + 1), 4, 4, DARK)
		_ellipse(img, origin, Vector2i(hx, cy + 1), 3, 3, FUR)
		_rect(img, origin, Vector2i(hx + dir * 3 - (1 if dir < 0 else 0), cy + 1), Vector2i(2, 3), SNOUT)
		_px(img, origin, Vector2i(hx + dir * 2, cy + 4), TUSK)
		_px(img, origin, Vector2i(hx + dir * 2, cy + 3), TUSK)
		_px(img, origin, Vector2i(hx, cy - 1), EYE)
		_px(img, origin, Vector2i(cx - dir * w, cy - 2), DARK)  # tail
	elif view == 0:
		var hy := cy + 3 + lunge
		_ellipse(img, origin, Vector2i(cx, hy), 5, 4, DARK)
		_ellipse(img, origin, Vector2i(cx, hy), 4, 3, FUR)
		_rect(img, origin, Vector2i(cx - 2, hy + 1), Vector2i(4, 3), SNOUT)
		_px(img, origin, Vector2i(cx - 3, hy + 3), TUSK)
		_px(img, origin, Vector2i(cx + 2, hy + 3), TUSK)
		_px(img, origin, Vector2i(cx - 2, hy - 1), EYE)
		_px(img, origin, Vector2i(cx + 1, hy - 1), EYE)
	else:
		_rect(img, origin, Vector2i(cx, cy + h - 3), Vector2i(1, 3), DARK)  # tail


func _draw_dead(img: Image, origin: Vector2i, side: bool, flip: bool, frame: int) -> void:
	var cx := 32
	var drop: int = [0, 2, 4, 5][frame]
	var w := 11 if side else 8
	var h := maxi(6 - drop, 3)
	var cy := 38 + drop / 2
	var fur := FUR.darkened(0.12 * frame)
	_ellipse(img, origin, Vector2i(cx, cy + (6 - h)), w + drop / 2, h, DARK)
	_ellipse(img, origin, Vector2i(cx, cy + (6 - h)), w + drop / 2 - 1, h - 1, fur)
	if frame >= 2:
		for i in 4:
			_rect(img, origin, Vector2i(cx - 6 + i * 4, cy + (6 - h) - h - 1), Vector2i(1, 2), DARK)
	if side:
		var dir := 1 if flip else -1
		_px(img, origin, Vector2i(cx + dir * (w + drop / 2), cy + (6 - h)), TUSK)


func _px(img: Image, origin: Vector2i, p: Vector2i, c: Color) -> void:
	if p.x >= 0 and p.y >= 0 and p.x < SIZE and p.y < SIZE:
		img.set_pixelv(origin + p, c)


func _rect(img: Image, origin: Vector2i, p: Vector2i, size: Vector2i, c: Color) -> void:
	for y in size.y:
		for x in size.x:
			_px(img, origin, p + Vector2i(x, y), c)


func _ellipse(img: Image, origin: Vector2i, c: Vector2i, rx: int, ry: int, col: Color) -> void:
	for y in range(-ry, ry + 1):
		for x in range(-rx, rx + 1):
			if float(x * x) / float(rx * rx) + float(y * y) / float(ry * ry) <= 1.0:
				_px(img, origin, c + Vector2i(x, y), col)
