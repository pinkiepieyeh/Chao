class_name HomeScenePicker
extends VBoxContainer
## Home-screen scene chooser used by Settings (显示与场景) and the home page's 场景 dialog: the 3D stages first, then
## the pictures of the scene pack. Picking a picture that is not downloaded yet selects it and downloads it; the tile
## shows the progress and the home screen switches (picture and song) when the download is done.

## Emitted after the selection changed; main refreshes the backdrop and the page.
signal changed
const TILE := Vector2(208, 117)
const PREFIX := "stage:"
var mobile := false
var _grid: GridContainer
var _tiles: Dictionary = {}
var _info_name: Label
var _info_song: Label
var _info_text: Label
var _cache: Label
var _download_all: Button
var _hover := ""
var _elapsed := 0.0
var _all_running := false
var _last_active := ""

func _ready() -> void:
	add_theme_constant_override("separation", 14)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 4)
	add_child(info)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 12)
	info.add_child(title_row)
	_info_name = _make_label(title_row, "", 22)
	_info_name.name = "SceneInfoName"
	_info_song = _make_label(title_row, "", 14, ChaoUI.MUTED)
	_info_song.name = "SceneInfoSong"
	_info_song.size_flags_vertical = Control.SIZE_SHRINK_END
	_info_text = _make_label(info, "", 14, Color("cfd3d8"))
	_info_text.name = "SceneInfoText"
	_info_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_text.custom_minimum_size.y = 40
	_grid = GridContainer.new()
	_grid.name = "SceneGrid"
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	add_child(_grid)
	for preset in BattleSceneCatalog.entries(): _add_tile(PREFIX + str(preset.id), preset)
	for item in HomeScenePack.entries(): _add_tile(str(item.id), item)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	add_child(footer)
	_cache = _make_label(footer, "", 13, ChaoUI.MUTED)
	_cache.name = "SceneCache"
	_cache.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cache.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_download_all = _make_button(footer, "全部下载", _download_everything)
	_download_all.name = "SceneDownloadAll"
	_make_button(footer, "清除缓存", func():
		HomeScenePack.clear_cache()
		_refresh())
	var note := _make_label(self, HomeScenePack.source_note() + "\n场景包按需下载，存在本机档案目录里，不随安装包分发。选中场景的曲子是全局背景音乐：卡库、对战页、设置、工坊和正式对局里都继续播放（场地卡自带音乐时暂时换成场地音乐）。3D 场景和暂无配乐的场景播放登录曲。", 12, ChaoUI.MUTED)
	note.name = "SceneSource"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	resized.connect(_layout)
	_layout()
	_refresh()

func _make_label(parent: Node, value: String, font_size: int, color: Color = ChaoUI.TEXT) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", maxi(15, font_size) if mobile else font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _make_button(parent: Node, value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = value
	ChaoUI.skin_button(button)
	button.custom_minimum_size.y = 44 if mobile else 38
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _layout() -> void:
	var width := size.x if size.x > 0 else 720.0
	_grid.columns = maxi(2, int((width + 10) / (TILE.x + 10)))
	var tile_width := floorf((width - 10 * (_grid.columns - 1)) / _grid.columns)
	for id in _tiles:
		var tile: Dictionary = _tiles[id]
		tile.button.custom_minimum_size = Vector2(0, tile_width * TILE.y / TILE.x + 46)

func _add_tile(id: String, data: Dictionary) -> void:
	var button := Button.new()
	button.name = "Scene_" + id.replace(":", "_")
	button.custom_minimum_size = Vector2(0, TILE.y + 46)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = str(data.get("description", data.get("subtitle", "")))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, ChaoUI.style(Color("101215e6"), Color.TRANSPARENT, 0, 0))
	_grid.add_child(button)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(box)
	var frame := Control.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(frame)
	var fill := ColorRect.new()
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.color = Color(str(data.get("sky", "#1d2229")))
	frame.add_child(fill)
	var thumb := TextureRect.new()
	thumb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(thumb)
	if id.begins_with(PREFIX):
		# 3D stages have no picture: a sky-to-horizon wash with the scene's subtitle.
		var wash := GradientTexture2D.new()
		wash.gradient = Gradient.new()
		wash.gradient.set_color(0, Color(str(data.get("sky", "#172b3a"))))
		wash.gradient.set_color(1, Color(str(data.get("horizon", "#6d8f9e"))))
		wash.fill_to = Vector2(0, 1)
		thumb.texture = wash
		var tag := ChaoUI.tag("3D 场景", ChaoUI.INK, ChaoUI.TEXT)
		tag.position = Vector2(8, 8)
		frame.add_child(tag)
	else:
		_load_thumb(id, thumb)
	var badge := ChaoUI.tag("使用中", ChaoUI.CYAN, ChaoUI.TEXT)
	badge.name = "Active"
	badge.position = Vector2(8, 8)
	badge.visible = false
	frame.add_child(badge)
	var bar := ProgressBar.new()
	bar.name = "Progress"
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.custom_minimum_size.y = 5
	bar.anchor_left = 0; bar.anchor_right = 1; bar.anchor_top = 1; bar.anchor_bottom = 1
	bar.offset_top = -5
	bar.add_theme_stylebox_override("background", ChaoUI.style(Color("00000099"), Color.TRANSPARENT, 0, 0))
	bar.add_theme_stylebox_override("fill", ChaoUI.style(ChaoUI.CYAN, Color.TRANSPARENT, 0, 0))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.visible = false
	frame.add_child(bar)
	var caption := VBoxContainer.new()
	caption.add_theme_constant_override("separation", 0)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 10)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 6)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(margin)
	margin.add_child(caption)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_child(row)
	var title := _make_label(row, str(data.name), 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var state := _make_label(row, "", 12, ChaoUI.MUTED)
	state.name = "State"
	var song := _make_label(caption, str(data.get("subtitle", "")) if id.begins_with(PREFIX) else "♪ " + HomeScenePack.song_text(data) if data.has("music") else "暂无配乐", 12, ChaoUI.MUTED)
	song.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	song.clip_text = true
	button.pressed.connect(_pick.bind(id))
	button.mouse_entered.connect(func(): _hover = id; _show_info())
	button.mouse_exited.connect(func(): if _hover == id: _hover = ""; _show_info())
	_tiles[id] = {"button": button, "badge": badge, "bar": bar, "state": state}

func _load_thumb(id: String, rect: TextureRect) -> void:
	var texture := await HomeScenePack.load_thumb(id, get_tree())
	if is_instance_valid(rect) and texture != null: rect.texture = texture

## Id of the tile that is in use: a pack scene, or stage:<id> while the home screen follows the 3D scene.
func active_id() -> String:
	var id := HomeScenePack.selected()
	return id if not id.is_empty() else PREFIX + BattleSceneCatalog.selected()

func _pick(id: String) -> void:
	if id.begins_with(PREFIX):
		HomeScenePack.choose("")
		BattleSceneCatalog.choose(id.trim_prefix(PREFIX))
	else:
		HomeScenePack.choose(id)
	_refresh(true)
	changed.emit()

func _download_everything() -> void:
	if _all_running: return
	_all_running = true
	_refresh()
	for item in HomeScenePack.entries():
		if not is_inside_tree(): break
		var id := str(item.id)
		if not HomeScenePack.error(id).is_empty(): HomeScenePack.jobs.erase(id)
		if not HomeScenePack.is_cached(id) and not await HomeScenePack.download(id, get_tree()): break
	_all_running = false
	if is_inside_tree(): _refresh()

func _show_info() -> void:
	var id := _hover if not _hover.is_empty() else active_id()
	if id.begins_with(PREFIX):
		var preset := BattleSceneCatalog.preset(id.trim_prefix(PREFIX))
		_info_name.text = str(preset.name)
		_info_song.text = "3D 场景  ·  播放登录曲"
		_info_text.text = str(preset.get("subtitle", "")) + "。实时渲染的立体场景，也用作对战场景。"
	else:
		var item := HomeScenePack.entry(id)
		_info_name.text = str(item.get("name", ""))
		_info_song.text = ("BGM  " + HomeScenePack.song_text(item)) if item.has("music") else "暂无配乐 · 播放登录曲"
		_info_text.text = str(item.get("description", ""))

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < 0.2: return
	_elapsed = 0.0
	_refresh()

## Updates badges, borders and download states. Cheap enough for a few times a second: one size check per scene.
func _refresh(force := false) -> void:
	var active := active_id()
	var restyle := force or active != _last_active
	_last_active = active
	var missing := 0
	var missing_bytes := 0
	for id in _tiles:
		var tile: Dictionary = _tiles[id]
		var is_active: bool = id == active
		if restyle:
			tile.badge.visible = is_active
			var style := ChaoUI.style(Color("101215e6"), ChaoUI.CYAN if is_active else Color.TRANSPARENT, 0, 0)
			style.set_border_width_all(2 if is_active else 0)
			tile.button.add_theme_stylebox_override("normal", style)
			var hover := ChaoUI.style(Color("1a1d22f0"), ChaoUI.CYAN if is_active else Color("ffffff66"), 0, 0)
			hover.set_border_width_all(2 if is_active else 1)
			tile.button.add_theme_stylebox_override("hover", hover)
		if id.begins_with(PREFIX):
			tile.state.text = ""
			continue
		var fraction := HomeScenePack.progress(id)
		tile.bar.visible = fraction >= 0.0
		if fraction >= 0.0:
			tile.bar.value = fraction
			tile.state.text = "下载中 %d%%" % int(fraction * 100.0)
			tile.state.add_theme_color_override("font_color", ChaoUI.CYAN)
		elif not HomeScenePack.error(id).is_empty():
			tile.state.text = "下载失败，点击重试"
			tile.state.add_theme_color_override("font_color", Color("ff8a7a"))
		elif HomeScenePack.is_cached(id):
			tile.state.text = "已下载"
			tile.state.add_theme_color_override("font_color", ChaoUI.MUTED)
		else:
			var bytes := HomeScenePack.download_size(HomeScenePack.entry(id))
			missing += 1
			missing_bytes += bytes
			tile.state.text = DownloadTracker.size_text(bytes)
			tile.state.add_theme_color_override("font_color", ChaoUI.MUTED)
	_cache.text = "场景包已缓存 %s" % DownloadTracker.size_text(HomeScenePack.cached_bytes()) + ("  ·  还有 %d 个场景未下载（%s）" % [missing, DownloadTracker.size_text(missing_bytes)] if missing > 0 else "  ·  全部已下载")
	_download_all.disabled = _all_running or missing == 0
	_download_all.text = "下载中…" if _all_running else "全部下载"
	_show_info()
