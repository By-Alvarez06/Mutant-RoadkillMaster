class_name UiLayoutHelper
extends RefCounted

## Applies mobile display safe-area insets to root MarginContainers cleanly.

static func apply_safe_area(margin: MarginContainer, min_horiz: int = 16, min_vert: int = 12) -> void:
	if margin == null or DisplayServer.get_name() == "headless":
		return
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var win_size: Vector2i = DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0:
		return
	margin.add_theme_constant_override("margin_left", maxi(min_horiz, safe.position.x))
	margin.add_theme_constant_override("margin_top", maxi(min_vert, safe.position.y))
	margin.add_theme_constant_override("margin_right", maxi(min_horiz, win_size.x - (safe.position.x + safe.size.x)))
	margin.add_theme_constant_override("margin_bottom", maxi(min_vert, win_size.y - (safe.position.y + safe.size.y)))
