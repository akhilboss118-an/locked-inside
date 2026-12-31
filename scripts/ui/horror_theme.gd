extends Node
class_name HorrorTheme
## Builds and caches a unified dark thriller Godot Theme using the downloaded
## Godot Asset Library fonts (Oswald + Rajdhani) and crisp flat NinePatch-like borders.

static var _cached_theme: Theme = null

static func get_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme
	var t := Theme.new()

	var font_body := _load_font("res://assets/ui/fonts/Rajdhani-SemiBold.ttf")
	var font_bold := _load_font("res://assets/ui/fonts/Rajdhani-Bold.ttf")
	var font_title := _load_font("res://assets/ui/fonts/Oswald.ttf")
	if font_body:
		t.default_font = font_body
		t.default_font_size = 18

	# Panels — dark frosted slate with muted crimson trim
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.045, 0.052, 0.078, 0.90)
	panel_sb.border_width_left = 2
	panel_sb.border_width_top = 2
	panel_sb.border_width_right = 2
	panel_sb.border_width_bottom = 2
	panel_sb.border_color = Color(0.56, 0.20, 0.22, 0.85)
	panel_sb.corner_radius_top_left = 8
	panel_sb.corner_radius_top_right = 8
	panel_sb.corner_radius_bottom_right = 8
	panel_sb.corner_radius_bottom_left = 8
	panel_sb.content_margin_left = 20.0
	panel_sb.content_margin_top = 16.0
	panel_sb.content_margin_right = 20.0
	panel_sb.content_margin_bottom = 16.0
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	# Buttons — high-contrast tactile mobile states
	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.11, 0.125, 0.165, 0.92)
	btn_normal.border_width_left = 2
	btn_normal.border_width_top = 2
	btn_normal.border_width_right = 2
	btn_normal.border_width_bottom = 2
	btn_normal.border_color = Color(0.36, 0.38, 0.46, 0.85)
	btn_normal.corner_radius_top_left = 6
	btn_normal.corner_radius_top_right = 6
	btn_normal.corner_radius_bottom_right = 6
	btn_normal.corner_radius_bottom_left = 6
	btn_normal.content_margin_left = 12.0
	btn_normal.content_margin_top = 8.0
	btn_normal.content_margin_right = 12.0
	btn_normal.content_margin_bottom = 8.0

	var btn_hover := btn_normal.duplicate()
	btn_hover.bg_color = Color(0.18, 0.15, 0.19, 0.96)
	btn_hover.border_color = Color(0.82, 0.30, 0.30, 0.95)

	var btn_pressed := btn_normal.duplicate()
	btn_pressed.bg_color = Color(0.38, 0.12, 0.13, 0.98)
	btn_pressed.border_color = Color(0.95, 0.42, 0.36, 1.0)

	var btn_disabled := btn_normal.duplicate()
	btn_disabled.bg_color = Color(0.08, 0.08, 0.10, 0.65)
	btn_disabled.border_color = Color(0.22, 0.22, 0.25, 0.55)

	t.set_stylebox("normal", "Button", btn_normal)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("focus", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("disabled", "Button", btn_disabled)
	t.set_color("font_color", "Button", Color(0.93, 0.92, 0.89))
	t.set_color("font_hover_color", "Button", Color(1.0, 0.96, 0.90))
	t.set_color("font_pressed_color", "Button", Color(1.0, 0.88, 0.72))
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.46, 0.50))
	if font_bold:
		t.set_font("font", "Button", font_bold)

	# ProgressBars (Stamina / Battery)
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.08, 0.09, 0.12, 0.90)
	bar_bg.border_width_left = 1
	bar_bg.border_width_top = 1
	bar_bg.border_width_right = 1
	bar_bg.border_width_bottom = 1
	bar_bg.border_color = Color(0.35, 0.38, 0.44, 0.8)
	bar_bg.corner_radius_top_left = 3
	bar_bg.corner_radius_top_right = 3
	bar_bg.corner_radius_bottom_right = 3
	bar_bg.corner_radius_bottom_left = 3
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.86, 0.72, 0.28, 0.95)
	bar_fill.corner_radius_top_left = 3
	bar_fill.corner_radius_top_right = 3
	bar_fill.corner_radius_bottom_right = 3
	bar_fill.corner_radius_bottom_left = 3
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)

	# Labels
	t.set_color("font_color", "Label", Color(0.92, 0.91, 0.88))
	if font_title:
		t.set_font("font", "TitleLabel", font_title)

	_cached_theme = t
	return t

static func get_title_font() -> Font:
	return _load_font("res://assets/ui/fonts/Oswald.ttf")

static func get_bold_font() -> Font:
	return _load_font("res://assets/ui/fonts/Rajdhani-Bold.ttf")

static func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	return null
