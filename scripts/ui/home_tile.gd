class_name HomeTile
extends Button
## One tile of the home menu board: a large condensed English title over a Chinese caption, drawn as a flat slab.
## kind: "light" (pale slab, dark ink), "dark", "cyan" (the highlighted tile). A tile may carry a big count on its
## left (the battle tile shows the deck size), a top strip and a bottom bar in orange, and a faint line icon.
var en := ""
var zh := ""
var note := ""
var kind := "light"
var count := ""
var count_caption := ""
var chip := ""
var strip := false
var bar := false
var glyph := ""
var title_size := 60
## Small tiles (EMOTE, SCENE, ...) pack title and caption tightly.
var compact := false
## Optional illustration (a card's art) shown on the right of the tile and fading into the slab.
var art: Texture2D:
	set(value): art = value; queue_redraw()
## 0..1, eased on hover: the slab rises a little and its shadow grows.
var lift := 0.0:
	set(value): lift = value; queue_redraw()
var _lift_tween: Tween

func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus", "disabled"]: add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(_hover.bind(true))
	mouse_exited.connect(_hover.bind(false))
	button_down.connect(_press.bind(true))
	button_up.connect(_press.bind(false))

func _hover(on: bool) -> void:
	if is_instance_valid(_lift_tween): _lift_tween.kill()
	_lift_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_lift_tween.tween_property(self, "lift", 1.0 if on else 0.0, 0.18 if on else 0.24)

## Scale set by the layout (a perspective page fits tiles with it); the press animation works relative to it.
var _rest_scale := Vector2.ONE
var _pressing := false

func _press(down: bool) -> void:
	if down and not _pressing: _rest_scale = scale
	_pressing = down
	pivot_offset = size / 2.0
	var tween := create_tween().set_trans(Tween.TRANS_BACK if not down else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", _rest_scale * (0.975 if down else 1.0), 0.08 if down else 0.22)
	queue_redraw()

func _fill() -> Color:
	var colour: Color = {"light": ChaoUI.SLAB_LIGHT, "dark": Color("25282d"), "cyan": ChaoUI.CYAN}.get(kind, ChaoUI.SLAB_LIGHT)
	if is_pressed() or button_pressed: return colour.darkened(0.12)
	if is_hovered(): return colour.lightened(0.08) if kind != "light" else Color.WHITE
	return colour

func _draw() -> void:
	var rise := -4.0 * lift
	var rect := Rect2(Vector2(0, rise), size)
	# Layered soft shadow; it spreads as the tile rises.
	for i in 4:
		var spread := 2.0 + i * 3.0 + lift * 3.0
		_soft_rect(Rect2(Vector2(4 - spread * 0.3, 6 + spread * 0.5), size + Vector2(spread * 0.6, 0)), Color(0, 0, 0, 0.11 - i * 0.02))
	draw_set_transform(Vector2(0, rise))
	rect = Rect2(Vector2.ZERO, size)
	_soft_rect(rect, _fill())
	if art != null: _draw_art()
	var ink := ChaoUI.INK if kind == "light" else ChaoUI.TEXT
	var sub := ChaoUI.INK_MUTED if kind == "light" else (Color("d7f0ff") if kind == "cyan" else ChaoUI.MUTED)
	var font := ChaoUI.display_font()
	var body := get_theme_default_font()
	# Titles in Source Han Serif Heavy (思源宋体 Heavy), as on the reference menu.
	var heavy := ChaoUI.serif_font(900)
	var left := 14.0 if compact else 24.0
	if not count.is_empty():
		var block := Rect2(0, 0, minf(230.0, size.x * 0.33), size.y)
		_soft_rect(block, Color("2b2e33"))
		draw_string(font, Vector2(26, size.y * 0.62), count, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size.y * 0.52), ChaoUI.TEXT)
		draw_line(Vector2(26, size.y * 0.72), Vector2(block.size.x - 40, size.y * 0.72), Color("8a8e94"), 1.0)
		draw_string(font, Vector2(26, size.y * 0.72 + 24), count_caption, HORIZONTAL_ALIGNMENT_LEFT, block.size.x - 40, 18, Color("c9cdd2"))
		left = block.size.x + 30.0
	_draw_dots()
	if not glyph.is_empty():
		var texture := _glyph_texture(glyph)
		if texture != null:
			var side := minf(size.y * (0.5 if compact else 0.56), 112.0)
			var margin := 10.0 if compact else 16.0
			var tone := Color(0.42, 0.44, 0.47, 0.75) if kind == "light" else Color(1, 1, 1, 0.32)
			draw_texture_rect(texture, Rect2(Vector2(size.x - side - margin, size.y - side - margin), Vector2(side, side)), false, tone)
	var top := 9.0 if compact else 22.0
	if strip:
		_soft_rect(Rect2(0, 0, size.x, 5), ChaoUI.ORANGE)
	# The Chinese name is the title; the English name sits small under it.
	var title_px := mini(int(title_size * 0.78), int(size.y * (0.4 if compact else 0.3)))
	# Narrow tiles shrink the title so it clears the icon.
	var room := size.x - left - 16.0 - (minf(size.y * 0.56, 112.0) * 0.7 if not glyph.is_empty() else 0.0)
	while title_px > 14 and heavy.get_string_size(zh, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px).x > room: title_px -= 2
	draw_string(heavy, Vector2(left, top + title_px * 0.9), zh, HORIZONTAL_ALIGNMENT_LEFT, size.x - left - 16, title_px, ink)
	draw_string(font, Vector2(left + 2, top + title_px + (12 if compact else 20)), en, HORIZONTAL_ALIGNMENT_LEFT, size.x - left - 16, 11 if compact else 14, sub)
	if not chip.is_empty():
		var chip_y := top + title_px + 40
		var chip_width := body.get_string_size(chip, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 18
		_soft_rect(Rect2(left + 2, chip_y, chip_width, 22), Color("222222") if kind == "light" else Color("ffffff"))
		draw_string(body, Vector2(left + 11, chip_y + 16), chip, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ChaoUI.TEXT if kind == "light" else ChaoUI.INK)
		draw_string(body, Vector2(left + chip_width + 12, chip_y + 16), note, HORIZONTAL_ALIGNMENT_LEFT, size.x - left - chip_width - 30, 13, sub)
	elif not note.is_empty():
		draw_string(body, Vector2(left + 2, top + title_px + 44), note, HORIZONTAL_ALIGNMENT_LEFT, size.x - left - 16, 13, sub)
	if bar:
		var start := 0.0 if count.is_empty() else minf(230.0, size.x * 0.33)
		_soft_rect(Rect2(start, size.y - 7, size.x - start, 7), ChaoUI.ORANGE)
	# Gloss over the top, bevel edges and, on hover, an accent line along the bottom.
	var gloss := 0.16 if kind == "light" else 0.09
	var top_band := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, size.y * 0.45), Vector2(0, size.y * 0.45)])
	draw_polygon(top_band, PackedColorArray([Color(1, 1, 1, gloss), Color(1, 1, 1, gloss), Color(1, 1, 1, 0), Color(1, 1, 1, 0)]))
	draw_line(Vector2(0, 0.5), Vector2(size.x, 0.5), Color(1, 1, 1, 0.55 if kind == "light" else 0.18), 1.0)
	draw_line(Vector2(0, size.y - 0.5), Vector2(size.x, size.y - 0.5), Color(0, 0, 0, 0.25), 1.0)
	if lift > 0.01:
		var accent := ChaoUI.CYAN if kind != "cyan" else Color.WHITE
		_soft_rect(Rect2(0, size.y - 3, size.x * lift, 3), accent)
	if has_focus():
		draw_rect(rect.grow(-2), ChaoUI.CYAN, false, 2.0)
	draw_set_transform(Vector2.ZERO)

## A filled rectangle with a one-pixel anti-aliased edge: the menu is drawn in perspective, and without it the
## slanted edges show stair steps (2D multisampling is not available in this renderer).
func _soft_rect(area: Rect2, colour: Color) -> void:
	draw_rect(area, colour)
	draw_rect(area, colour, false, 1.0, true)

## High-resolution icons (assets/icons_hd, rendered from the Lucide SVGs at 256 px); others fall back to ChaoUI.icon.
static var _glyphs: Dictionary = {}
static func _glyph_texture(name: String) -> Texture2D:
	if not _glyphs.has(name):
		var path := "res://assets/icons_hd/%s.png" % name
		_glyphs[name] = load(path) if ResourceLoader.exists(path) else ChaoUI.icon(name)
	return _glyphs[name]

## Grey halftone dots in the bottom-right corner, growing towards the corner.
func _draw_dots() -> void:
	var step := 9.0 if not compact else 7.0
	var area := Vector2(minf(size.x * 0.5, 260.0), size.y * 0.75)
	var tone := Color(0, 0, 0, 0.16) if kind == "light" else Color(1, 1, 1, 0.1)
	var y := size.y - step * 0.5
	while y > size.y - area.y:
		var x := size.x - step * 0.5
		while x > size.x - area.x:
			var near := 1.0 - maxf((size.x - x) / area.x, (size.y - y) / area.y)
			if near > 0.05: draw_circle(Vector2(x, y), step * 0.42 * near, tone)
			x -= step
		y -= step

## The art fills the right part of the tile, cropped to fit, and fades into the slab towards the text.
func _draw_art() -> void:
	var area := Rect2(size.x * 0.42, 0, size.x * 0.58, size.y)
	var tex_size := art.get_size()
	if tex_size.x <= 0 or tex_size.y <= 0: return
	var scale_to := maxf(area.size.x / tex_size.x, area.size.y / tex_size.y)
	var shown := area.size / scale_to
	var source := Rect2((tex_size - shown) * Vector2(0.5, 0.35), shown)
	var tint := Color(1, 1, 1, 0.92) if kind == "light" else Color(0.85, 0.85, 0.88, 0.8)
	draw_texture_rect_region(art, area, source, tint)
	var fill := _fill()
	var fade := Rect2(area.position, Vector2(area.size.x * 0.55, area.size.y))
	draw_polygon(PackedVector2Array([fade.position, Vector2(fade.end.x, fade.position.y), fade.end, Vector2(fade.position.x, fade.end.y)]),
		PackedColorArray([fill, Color(fill, 0.0), Color(fill, 0.0), fill]))
	draw_rect(Rect2(area.position.x, area.end.y - area.size.y * 0.35, area.size.x, area.size.y * 0.35), Color(fill, 0.0))
	draw_polygon(PackedVector2Array([Vector2(area.position.x, area.end.y - area.size.y * 0.4), Vector2(area.end.x, area.end.y - area.size.y * 0.4), area.end, Vector2(area.position.x, area.end.y)]),
		PackedColorArray([Color(fill, 0.0), Color(fill, 0.0), Color(fill, 0.55), Color(fill, 0.55)]))
