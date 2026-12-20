extends SceneTree

## Generates Clean-Room PNG launcher icons and splash screen in res://assets/icons/.

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/icons"))
	_make_bg_432().save_png("res://assets/icons/icon_adaptive_bg_432.png")
	_make_fg_432(false).save_png("res://assets/icons/icon_adaptive_fg_432.png")
	_make_main_192().save_png("res://assets/icons/icon_main_192.png")
	_make_splash_1080().save_png("res://assets/icons/splash_1080.png")
	print("Generated Clean-Room icons in res://assets/icons/")
	quit(0)


func _make_bg_432() -> Image:
	var img: Image = Image.create(432, 432, false, Image.FORMAT_RGBA8)
	for y: int in range(432):
		var ty: float = float(y) / 431.0
		var base: Color = Color(0.08, 0.09, 0.11, 1.0).lerp(Color(0.20, 0.12, 0.07, 1.0), ty)
		for x: int in range(432):
			var stripe: bool = ((x + y) / 28) % 2 == 0 and (y < 46 or y > 386)
			img.set_pixel(x, y, Color(0.88, 0.42, 0.08, 1.0) if stripe else base)
	return img


func _make_fg_432(with_border: bool) -> Image:
	var img: Image = Image.create(432, 432, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var cx: float = 216.0
	var cy: float = 216.0
	for y: int in range(432):
		for x: int in range(432):
			var dx: float = float(x) - cx
			var dy: float = float(y) - cy
			var r: float = sqrt(dx * dx + dy * dy)
			if with_border and r > 194.0 and r <= 206.0:
				img.set_pixel(x, y, Color(0.95, 0.56, 0.12, 1.0))
			# Stylized armored muscle silhouette + crosshair
			if absf(dx) <= 112.0 and dy >= -18.0 and dy <= 52.0:
				img.set_pixel(x, y, Color(0.80, 0.22, 0.16, 1.0))
			if absf(dx) <= 74.0 and dy >= -68.0 and dy <= -16.0:
				img.set_pixel(x, y, Color(0.16, 0.19, 0.24, 1.0))
			if absf(dx) <= 58.0 and dy >= -56.0 and dy <= -26.0:
				img.set_pixel(x, y, Color(0.08, 0.12, 0.18, 1.0))
			# Twin headlights
			if ((dx >= -92.0 and dx <= -56.0) or (dx >= 56.0 and dx <= 92.0)) and dy >= 4.0 and dy <= 28.0:
				img.set_pixel(x, y, Color(1.0, 0.90, 0.42, 1.0))
			# Roof turret
			if absf(dx) <= 14.0 and dy >= -108.0 and dy <= -66.0:
				img.set_pixel(x, y, Color(0.94, 0.62, 0.14, 1.0))
			# Wheels
			if ((absf(dx + 78.0) <= 24.0 or absf(dx - 78.0) <= 24.0)) and dy >= 44.0 and dy <= 84.0:
				img.set_pixel(x, y, Color(0.09, 0.10, 0.12, 1.0))
	return img


func _make_main_192() -> Image:
	var bg: Image = _make_bg_432()
	var fg: Image = _make_fg_432(true)
	bg.blend_rect(fg, Rect2i(0, 0, 432, 432), Vector2i(0, 0))
	bg.resize(192, 192, Image.INTERPOLATE_BILINEAR)
	return bg


func _make_splash_1080() -> Image:
	var img: Image = Image.create(1280, 720, false, Image.FORMAT_RGBA8)
	for y: int in range(720):
		var ty: float = float(y) / 719.0
		var col: Color = Color(0.05, 0.06, 0.08, 1.0).lerp(Color(0.14, 0.09, 0.06, 1.0), ty)
		for x: int in range(1280):
			img.set_pixel(x, y, col)
	var badge: Image = _make_main_192()
	badge.resize(280, 280, Image.INTERPOLATE_BILINEAR)
	img.blend_rect(badge, Rect2i(0, 0, 280, 280), Vector2i(500, 220))
	return img
