extends Control
## Start-up sequence in three phases, following the usual flow of a game start (download, title, connect):
##   sync   a dark screen with a city panorama and notes on the game's areas; a yellow bar at the bottom appears
##          only while something is downloading. Card library, emotes and the version check run meanwhile.
##   title  a light title screen: the 巢 mark and title, 进入终端 with the BHworks account under it, and a bottom bar
##          with account, notices, settings and the version.
##   link   a turning wireframe sphere around the commander's card while two progress lines close in from the
##          sides, then the screen fades into the game.
## Everything is drawn by this script; no artwork, logos or fonts from other games are used.
## main.gd drives it through stage() and finish() and listens to the signals below.
signal continue_requested
signal retry_requested
## The player asked to log in to BHworks from the title screen (main opens its login dialog above this screen).
signal account_requested
## The player asked for the settings from the title screen.
signal settings_requested

const BHAccount = preload("res://scripts/network/bh_account.gd")
const GOLD := Color("ffd21f")
const NIGHT := Color("0b0c0e")
const PAPER := Color("ecedeb")
const INK := Color("17181b")
const FADE_SECONDS := 0.32
const LINK_SECONDS := 2.1
const NOTICE_URL := "https://xiangwu.cc/chao/"
## Area notes shown under the panorama while the game syncs; they turn every few seconds. A local picture pack
## (PACK_DIR/entries.json with its images, kept on the player's own computer and never shipped) replaces them.
const PACK_DIR := "user://loading_art/"
const DEFAULT_AREAS := [
	{"name": "雨夜天台", "place": "都市边缘", "text": "都市的灯光在这里断开。雨水顺着废弃的广告牌流进排水渠，指挥官们习惯在天台上交换情报，也在天台上分出胜负。"},
	{"name": "晨光作战室", "place": "巢区高层", "text": "巢是都市里秩序最严密的区域。高层作战室的落地窗正对日出，每一份部署都要在晨会之前定稿，迟到的报告不会有人再看第二眼。"},
	{"name": "工坊街", "place": "旧城区", "text": "工坊街的灯从不熄灭。新卡在这里打样、测试、打包，再被送往各个巢区的前线；据说每一张卡背后，都有一个熬过夜的作者。"},
	{"name": "地下通道", "place": "旧城区", "text": "旧城区的地下通道连通着半座都市。没有人记得最初的图纸，只有活下来的小队记得哪一条路能走到天亮。"},
]
const TIPS := [
	"卡库在启动时自动更新，离线时使用本地缓存。",
	"做好的卡在工坊打包，测试后一次提交。",
	"主界面的角色可以拖动摆放，滚轮缩放，双击复原。",
	"联网对战需要登录 BHworks 账户，局域网对战不需要。",
	"网络较慢时，可以先使用本地数据进入，更新会在后台继续。",
]

## Shown on the card in the connection phase.
var commander_name := "指挥官"
var labels: Dictionary = {}
## Data source of the progress (one step per finished stage).
var progress_bar: ProgressBar
var continue_button: Button
## A mandatory update is running, so the slow-network way in is not offered.
var updating := false
var retry_button: Button
var note: Label
var phase := "sync"
var _started := 0
var _finished := false
var _time := 0.0
var _phase_time := 0.0
var _fade := 1.0
var _fading := false
var _area := 0
var _layers: Array = []
var _rain: Array = []
var _web: Array = []
var _sphere_points: Array = []
var _sphere_edges: Array = []
var _sync: Control
var _title: Control
var _link: Control
var _area_name: Label
var _area_headline: Label
var _areas: Array = DEFAULT_AREAS
var _textures: Dictionary = {}
var _area_turned := 0.0
var _area_place: Label
var _area_text: Label
var _download_label: Label
var _download_percent: Label
var _start_button: Button
var _account_label: Label
var _version_labels: Array = []
var _link_label: Label
var _account_seen := "?"

func _ready() -> void:
	z_index = 1000
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_STOP
	theme = ChaoUI.make_theme(OS.has_feature("mobile"))
	progress_bar = ProgressBar.new(); progress_bar.max_value = 3; progress_bar.visible = false; add_child(progress_bar)
	_load_pack()
	_area = randi() % _areas.size()
	_build_city()
	_build_web()
	_build_sphere()
	_build_sync()
	_build_title()
	_build_link()
	_show_area()
	_enter_phase("sync")
	resized.connect(_layout)
	_layout.call_deferred()
	_started = Time.get_ticks_msec()

# ---------------------------------------------------------------- building

func _plain(parent: Node, text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new(); label.text = text; label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size); label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label

func _layer() -> Control:
	var layer := Control.new(); layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(layer)
	return layer

func _chip(parent: Node, text: String, dark: bool) -> Button:
	var button := Button.new(); button.text = text; button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		var fill := Color(1, 1, 1, 0.16) if dark else Color("3a3d42")
		if state == "hover": fill = fill.lightened(0.15)
		if state == "pressed": fill = fill.darkened(0.15)
		box.bg_color = fill; box.set_corner_radius_all(14 if dark else 2); box.anti_aliasing = true
		box.content_margin_left = 14; box.content_margin_right = 14; box.content_margin_top = 4; box.content_margin_bottom = 4
		button.add_theme_stylebox_override(state, box)
	button.add_theme_color_override("font_color", Color.WHITE); button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_font_size_override("font_size", 13)
	parent.add_child(button)
	return button

func _build_sync() -> void:
	_sync = _layer(); _sync.name = "Sync"
	var top := HBoxContainer.new(); top.name = "Top"; top.add_theme_constant_override("separation", 10); _sync.add_child(top)
	retry_button = _chip(top, "重新同步", true); retry_button.pressed.connect(func(): retry_requested.emit())
	continue_button = _chip(top, "使用本地数据进入", true); continue_button.visible = false
	continue_button.pressed.connect(_to_title)
	_version_labels.append(_plain(_sync, "Ver " + ClientUpdate.current_version, 12, Color(1, 1, 1, 0.55)))
	_area_place = _plain(_sync, "", 14, Color(1, 1, 1, 0.7))
	_area_name = _plain(_sync, "", 30, Color.WHITE)
	_area_headline = _plain(_sync, "", 17, GOLD)
	_area_text = _plain(_sync, "", 15, Color(1, 1, 1, 0.88)); _area_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for label in [_area_name, _area_text, _area_place, _area_headline]:
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7)); label.add_theme_constant_override("shadow_offset_y", 2)
	note = _plain(_sync, "正在连接都市终端……", 14, Color(1, 1, 1, 0.8)); note.name = "Note"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var stages := HBoxContainer.new(); stages.name = "Stages"; stages.add_theme_constant_override("separation", 22); _sync.add_child(stages)
	for key in ["cards", "emotes", "update"]:
		var label := Label.new(); label.text = {"cards": "· 卡库 · 同步中", "emotes": "· 表情 · 准备中", "update": "· 版本 · 检查中"}[key]
		label.add_theme_font_size_override("font_size", 12); label.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
		labels[key] = label; stages.add_child(label)
	_download_label = _plain(_sync, "", 13, Color(1, 1, 1, 0.85))
	_download_percent = _plain(_sync, "", 13, GOLD); _download_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _build_title() -> void:
	_title = _layer(); _title.name = "Title"
	var power := Button.new(); power.name = "Power"; power.icon = ChaoUI.icon("log-out"); power.flat = true; power.expand_icon = true
	power.tooltip_text = "退出游戏"; power.custom_minimum_size = Vector2(40, 40); power.focus_mode = Control.FOCUS_NONE
	power.add_theme_constant_override("icon_max_width", 22); power.pressed.connect(func(): get_tree().quit())
	_title.add_child(power)
	_start_button = Button.new(); _start_button.name = "Start"; _start_button.text = "进入终端"; _start_button.focus_mode = Control.FOCUS_NONE
	_start_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new(); box.anti_aliasing = true
		box.bg_color = {"normal": Color("45484d"), "hover": Color("2f3236"), "pressed": Color("1f2124")}[state]
		box.border_width_bottom = 3; box.border_color = GOLD if state == "hover" else Color("2a2c30")
		box.shadow_color = Color(0, 0, 0, 0.28); box.shadow_size = 10; box.shadow_offset = Vector2(0, 4)
		_start_button.add_theme_stylebox_override(state, box)
	_start_button.add_theme_color_override("font_color", Color.WHITE); _start_button.add_theme_color_override("font_hover_color", Color.WHITE)
	_start_button.pressed.connect(_to_link)
	_title.add_child(_start_button)
	_account_label = _plain(_title, "", 13, INK); _account_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_account_label.mouse_filter = Control.MOUSE_FILTER_STOP; _account_label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_account_label.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: _account())
	var links := HBoxContainer.new(); links.name = "Links"; links.add_theme_constant_override("separation", 8); _title.add_child(links)
	_chip(links, "账户", false).pressed.connect(_account)
	_chip(links, "公告", false).pressed.connect(func(): OS.shell_open(NOTICE_URL))
	_chip(links, "设置", false).pressed.connect(func():
		if login_required() and BHAccount.account_name().is_empty(): account_requested.emit()
		else: settings_requested.emit())
	_version_labels.append(_plain(_title, "Ver " + ClientUpdate.current_version, 12, Color(1, 1, 1, 0.6)))

func _build_link() -> void:
	_link = _layer(); _link.name = "Link"
	_link_label = _plain(_link, "正在接入巢区作战网络……", 14, Color(1, 1, 1, 0.75)); _link_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_version_labels.append(_plain(_link, "Ver " + ClientUpdate.current_version, 12, Color(1, 1, 1, 0.45)))

## The skyline is generated once from a fixed seed, in fractions of the panorama: three layers of blocks, far to near.
func _build_city() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var tones := [Color("8d969c"), Color("646c72"), Color("343a3f")]
	var heights := [[0.18, 0.42], [0.12, 0.34], [0.06, 0.22]]
	for layer in 3:
		var blocks: Array = []
		var x := -0.02
		while x < 1.02:
			var width := rng.randf_range(0.012, 0.045) * (1.0 + layer * 0.35)
			var height: float = rng.randf_range(heights[layer][0], heights[layer][1])
			# Leave the middle open on the far layer for the central tower.
			if layer == 0 and absf(x - 0.5) < 0.04: height *= 0.5
			var roof := rng.randi() % 6
			var lights: Array = []
			if layer == 2:
				for i in rng.randi_range(0, 4): lights.append(Vector2(rng.randf(), rng.randf_range(0.1, 0.9)))
			blocks.append({"x": x, "w": width, "h": height, "roof": roof, "lights": lights})
			x += width + rng.randf_range(0.0, 0.012)
		_layers.append({"tone": tones[layer], "blocks": blocks})
	for i in 90: _rain.append(Vector3(rng.randf(), rng.randf(), rng.randf_range(0.6, 1.4)))

## Points of the gold web above the title, each drifting on its own slow orbit.
func _build_web() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	for i in 16:
		_web.append({"base": Vector2(rng.randf_range(0.28, 0.72), rng.randf_range(-0.04, 0.24)), "radius": rng.randf_range(0.006, 0.022),
			"speed": rng.randf_range(0.25, 0.7), "phase": rng.randf() * TAU})

## A geodesic sphere: an icosahedron with every edge split once (42 points, 120 edges).
func _build_sphere() -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var points: Array = []
	for p in [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]]:
		points.append(Vector3(p[0], p[1], p[2]).normalized())
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var middle := {}
	var mid := func(a: int, b: int) -> int:
		var key := Vector2i(mini(a, b), maxi(a, b))
		if not middle.has(key):
			points.append(((points[a] + points[b]) / 2.0).normalized()); middle[key] = points.size() - 1
		return middle[key]
	var edges := {}
	for f in faces:
		var ab: int = mid.call(f[0], f[1]); var bc: int = mid.call(f[1], f[2]); var ca: int = mid.call(f[2], f[0])
		for pair in [[f[0], ab], [ab, f[1]], [f[1], bc], [bc, f[2]], [f[2], ca], [ca, f[0]], [ab, bc], [bc, ca], [ca, ab]]:
			edges[Vector2i(mini(pair[0], pair[1]), maxi(pair[0], pair[1]))] = true
	_sphere_points = points
	_sphere_edges = edges.keys()

# ---------------------------------------------------------------- phases

func _enter_phase(next: String) -> void:
	phase = next; _phase_time = 0.0
	_sync.visible = phase == "sync"; _title.visible = phase == "title"; _link.visible = phase == "link"
	if phase == "title": _refresh_account()
	_layout()

## Fades to black, switches phase and fades back in.
func _switch(next: String) -> void:
	if _fading or phase == next: return
	_fading = true
	var tween := create_tween()
	tween.tween_method(func(v): _fade = v; queue_redraw(), 1.0, 0.0, FADE_SECONDS)
	await tween.finished
	_enter_phase(next)
	tween = create_tween()
	tween.tween_method(func(v): _fade = v; queue_redraw(), 0.0, 1.0, FADE_SECONDS)
	await tween.finished
	_fading = false

func _to_title() -> void:
	_switch("title")

## Released builds require a BHworks login before entering the game (source runs and tests skip it).
static func login_required() -> bool:
	return OS.has_feature("template") or OS.get_environment("CHAO_REQUIRE_LOGIN") == "1"

## Released builds must install a newer release on this screen before entering (source runs and tests skip it).
static func update_required() -> bool:
	return OS.has_feature("template") or OS.get_environment("CHAO_FORCE_UPDATE") == "1"

func _to_link() -> void:
	if login_required() and BHAccount.account_name().is_empty():
		account_requested.emit()
		return
	_switch("link")

func _account() -> void:
	if BHAccount.account_name().is_empty(): account_requested.emit()
	else: OS.shell_open(BHAccount.ACCOUNT_URL)

func _refresh_account() -> void:
	var name := BHAccount.account_name()
	if name == _account_seen: return
	_account_seen = name
	_account_label.text = ("BHworks · " + name) if not name.is_empty() else ("BHworks · 未登录 · 登录后才能进入游戏" if login_required() else "BHworks · 未登录（点此登录，联网对战需要）")

func _unhandled_input(event: InputEvent) -> void:
	if phase == "title" and not _fading and event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		get_viewport().set_input_as_handled(); _to_link()

# ---------------------------------------------------------------- layout

func _show_area() -> void:
	var area: Dictionary = _areas[_area]
	_area_name.text = area.name; _area_place.text = area.place
	_area_headline.text = str(area.get("headline", "")); _area_headline.visible = not _area_headline.text.is_empty()
	_area_text.text = str(area.text)
	_area_turned = _time

## Reads the local picture pack: an array of {name, place, headline, text, image} in PACK_DIR/entries.json.
func _load_pack() -> void:
	var path := PACK_DIR + "entries.json"
	if not FileAccess.file_exists(path): return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Array: return
	var entries: Array = []
	for item in data:
		if item is Dictionary and item.get("name") is String and item.get("text") is String:
			entries.append({"name": item.name, "place": str(item.get("place", "")), "headline": str(item.get("headline", "")),
				"text": item.text, "image": str(item.get("image", "")).get_file()})
	if not entries.is_empty(): _areas = entries

## The picture of an entry, loaded on first use and kept; null when the entry has none.
func _area_texture(index: int) -> Texture2D:
	var name: String = str(_areas[index].get("image", ""))
	if name.is_empty(): return null
	if _textures.has(name): return _textures[name]
	var image := Image.load_from_file(ProjectSettings.globalize_path(PACK_DIR + name))
	var texture: Texture2D = null
	if image != null and not image.is_empty():
		if image.get_width() > 2048: image.resize(2048, int(image.get_height() * 2048.0 / image.get_width()), Image.INTERPOLATE_LANCZOS)
		texture = ImageTexture.create_from_image(image)
	_textures[name] = texture
	return texture

func _panorama() -> Rect2:
	# Like the reference, the picture takes most of the screen (7 % to 87 % of the height).
	return Rect2(0, size.y * 0.07, size.x, size.y * 0.8)

func _bar_height() -> float:
	return clampf(size.y * 0.075, 44, 72)

func _layout() -> void:
	if not is_instance_valid(_sync): return
	var w := size.x; var h := size.y; var unit := minf(w / 1600.0, h / 900.0)
	# Download phase.
	var top: Control = _sync.get_node("Top"); top.position = Vector2(16, 12); top.reset_size()
	_version_labels[0].position = Vector2(22, 12 + top.size.y + 2)
	var pano := _panorama()
	_area_name.add_theme_font_size_override("font_size", int(clampf(34 * unit, 20, 40)))
	_area_place.add_theme_font_size_override("font_size", int(clampf(15 * unit, 11, 18)))
	_area_text.add_theme_font_size_override("font_size", int(clampf(16 * unit, 12, 19)))
	var left := w * 0.035
	_area_place.position = Vector2(left, pano.end.y - h * 0.2); _area_place.reset_size()
	_area_name.position = Vector2(left, _area_place.position.y + _area_place.size.y); _area_name.reset_size()
	var text_left := maxf(left + maxf(_area_name.size.x, _area_place.size.x) + w * 0.03, w * 0.22)
	_area_headline.add_theme_font_size_override("font_size", int(clampf(19 * unit, 14, 22)))
	_area_headline.position = Vector2(text_left, pano.end.y - h * 0.2); _area_headline.reset_size()
	var below: float = _area_headline.size.y + 4.0 if _area_headline.visible else 0.0
	_area_text.position = Vector2(text_left, _area_headline.position.y + below); _area_text.size = Vector2(w * 0.94 - text_left, 0)
	# Same line as the download text, clear of the yellow bar below it.
	note.position = Vector2(w * 0.2, h * 0.935); note.size = Vector2(w * 0.6, 0)
	var stages: Control = _sync.get_node("Stages"); stages.reset_size(); stages.position = Vector2(w - stages.size.x - 18, h - stages.size.y - 8)
	_download_label.position = Vector2(w * 0.04, h * 0.935); _download_percent.size = Vector2(120, 0)
	_download_percent.position = Vector2(w * 0.96 - 120, h * 0.935)
	# Title phase.
	var power: Control = _title.get_node("Power"); power.position = Vector2(10, 6)
	_start_button.add_theme_font_size_override("font_size", int(clampf(20 * unit, 15, 24)))
	_start_button.size = Vector2(clampf(240 * unit, 170, 280), clampf(56 * unit, 44, 64))
	_start_button.position = Vector2((w - _start_button.size.x) / 2, h * 0.7)
	_account_label.size = Vector2(w * 0.6, 0); _account_label.position = Vector2(w * 0.2, _start_button.position.y + _start_button.size.y + 10)
	var bar := _bar_height()
	var links: Control = _title.get_node("Links"); links.reset_size()
	_version_labels[1].reset_size()
	_version_labels[1].position = Vector2(w - _version_labels[1].size.x - 18, h - bar / 2 - _version_labels[1].size.y / 2)
	links.position = Vector2(_version_labels[1].position.x - links.size.x - 24, h - bar / 2 - links.size.y / 2)
	# Connection phase.
	_link_label.size = Vector2(w, 0); _link_label.position = Vector2(0, h * 0.8)
	_version_labels[2].reset_size(); _version_labels[2].position = Vector2(w - _version_labels[2].size.x - 18, h - bar / 2 - _version_labels[2].size.y / 2)

# ---------------------------------------------------------------- motion

func _process(delta: float) -> void:
	_time += delta; _phase_time += delta
	if phase == "sync":
		if not _finished and not updating and Time.get_ticks_msec() - _started > 8000 and not continue_button.visible:
			continue_button.visible = true; note.text = "网络较慢，可以先使用本地数据进入，更新会在后台继续。"; _layout()
		if int(_time / 7.0) != int((_time - delta) / 7.0):
			_area = (_area + 1) % _areas.size(); _show_area(); _layout()
		_update_downloads()
	elif phase == "title":
		if int(_time * 2.0) != int((_time - delta) * 2.0): _refresh_account()
	elif phase == "link":
		if _phase_time >= LINK_SECONDS and not _fading:
			_fading = true
			var tween := create_tween(); tween.tween_property(self, "modulate:a", 0.0, 0.42)
			await tween.finished
			if is_inside_tree(): continue_requested.emit()
	queue_redraw()

## The yellow bar shows only while something is downloading (card art, the catalog, an update).
func _update_downloads() -> void:
	var running := DownloadTracker.snapshot()
	var done := 0; var total := 0; var names: Array = []
	for entry in running:
		done += int(entry.get("done", 0)); total += int(entry.get("total", 0))
		if not str(entry.get("label", "")).is_empty() and names.size() < 2: names.append(str(entry.label))
	var active := not running.is_empty()
	_download_label.visible = active; _download_percent.visible = active and total > 0
	if active:
		_download_label.text = "正在下载 " + " · ".join(names) + ("    %s / %s" % [_bytes(done), _bytes(total)] if total > 0 else "")
		_download_percent.text = "%d%%" % int(100.0 * done / maxf(total, 1))
	set_meta("download_fraction", (float(done) / total) if total > 0 else (-1.0 if active else 0.0))

static func _bytes(value: int) -> String:
	if value >= 1048576: return "%.1f MB" % (value / 1048576.0)
	return "%d KB" % maxi(1, value / 1024)

# ---------------------------------------------------------------- drawing

func _draw() -> void:
	match phase:
		"sync": _draw_sync()
		"title": _draw_title()
		"link": _draw_link()
	if _fade < 1.0: draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1.0 - _fade))

func _gradient(rect: Rect2, from: Color, to: Color, horizontal: bool) -> void:
	var points := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	var colours := PackedColorArray([from, to, to, from]) if horizontal else PackedColorArray([from, from, to, to])
	draw_polygon(points, colours)

func _draw_sync() -> void:
	var w := size.x; var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), NIGHT)
	var pano := _panorama()
	var picture := _area_texture(_area)
	if picture != null: _draw_picture(picture, pano)
	else: _draw_city(pano)
	# Darken the lower part of the panorama for the area notes, and blend both edges into the black.
	_gradient(Rect2(0, pano.position.y + pano.size.y * 0.4, w, pano.size.y * 0.6), Color(0, 0, 0, 0.0), Color(0.02, 0.02, 0.03, 0.94), false)
	_gradient(Rect2(0, pano.position.y, w, pano.size.y * 0.08), Color(0.04, 0.045, 0.05, 0.9), Color(0, 0, 0, 0), false)
	draw_rect(Rect2(0, pano.end.y, w, h - pano.end.y), NIGHT)
	# The diamond: a fixed outline and a gold core turning on its vertical axis.
	var centre := Vector2(w / 2, h * 0.903)
	var r := clampf(h * 0.026, 14, 28)
	var outline := PackedVector2Array([centre + Vector2(0, -r), centre + Vector2(r, 0), centre + Vector2(0, r), centre + Vector2(-r, 0), centre + Vector2(0, -r)])
	draw_polyline(outline, GOLD, 2.0, true)
	var squeeze := absf(cos(_time * 2.4))
	var inner := r * 0.52
	draw_colored_polygon(PackedVector2Array([centre + Vector2(0, -inner), centre + Vector2(inner * squeeze, 0), centre + Vector2(0, inner), centre + Vector2(-inner * squeeze, 0)]), GOLD)
	var pulse := fmod(_time, 1.6) / 1.6
	var ring := r * (1.0 + pulse * 0.7)
	draw_polyline(PackedVector2Array([centre + Vector2(0, -ring), centre + Vector2(ring, 0), centre + Vector2(0, ring), centre + Vector2(-ring, 0), centre + Vector2(0, -ring)]), Color(GOLD, 0.5 * (1.0 - pulse)), 1.5, true)
	# The yellow download bar.
	var fraction: float = get_meta("download_fraction", 0.0)
	if _download_label.visible:
		var track := Rect2(w * 0.04, h * 0.963, w * 0.92, 4)
		draw_rect(track, Color(1, 1, 1, 0.14))
		if fraction >= 0.0: draw_rect(Rect2(track.position, Vector2(track.size.x * clampf(fraction, 0.0, 1.0), track.size.y)), GOLD)
		else:
			var sweep := fmod(_time * 0.6, 1.0)
			draw_rect(Rect2(track.position.x + track.size.x * sweep * 0.8, track.position.y, track.size.x * 0.2, track.size.y), GOLD)

func _draw_city(pano: Rect2) -> void:
	var w := size.x
	# Overcast sky, lighter towards the horizon.
	_gradient(Rect2(pano.position, Vector2(w, pano.size.y * 0.7)), Color("525a62"), Color("a9b0b4"), false)
	_gradient(Rect2(pano.position + Vector2(0, pano.size.y * 0.7), Vector2(w, pano.size.y * 0.3)), Color("a9b0b4"), Color("7d858b"), false)
	# Slow cloud bands.
	for i in 5:
		var y := pano.position.y + pano.size.y * (0.08 + i * 0.09)
		var drift := fmod(_time * (6.0 + i * 2.0) + i * w * 0.37, w * 1.6) - w * 0.5
		var band := Rect2(drift, y, w * 0.6, pano.size.y * (0.05 + 0.01 * i))
		var haze := Color(1, 1, 1, 0.045 + 0.01 * i)
		_gradient(Rect2(band.position, Vector2(band.size.x / 2, band.size.y)), Color(haze, 0.0), haze, true)
		_gradient(Rect2(band.position + Vector2(band.size.x / 2, 0), Vector2(band.size.x / 2, band.size.y)), haze, Color(haze, 0.0), true)
	var ground := pano.end.y - pano.size.y * 0.16
	for index in _layers.size():
		var layer: Dictionary = _layers[index]
		var tone: Color = layer.tone
		if index == 1: _draw_tower(pano, ground)
		var shift := sin(_time * 0.05) * w * 0.004 * (index + 1)
		for block in layer.blocks:
			var bx: float = pano.position.x + float(block.x) * w + shift; var bw: float = float(block.w) * w
			var bh: float = float(block.h) * pano.size.y
			var rect := Rect2(bx, ground - bh, bw, bh + pano.size.y * 0.2)
			draw_rect(rect, tone)
			match int(block.roof):
				0: draw_colored_polygon(PackedVector2Array([Vector2(bx, rect.position.y), Vector2(bx + bw / 2, rect.position.y - bw * 1.4), Vector2(bx + bw, rect.position.y)]), tone)
				1: draw_circle(Vector2(bx + bw / 2, rect.position.y), bw * 0.42, tone)
				2: draw_rect(Rect2(bx + bw * 0.45, rect.position.y - bw * 0.9, maxf(1.5, bw * 0.08), bw * 0.9), tone)
			for light in block.lights:
				draw_rect(Rect2(bx + light.x * (bw - 4), rect.position.y + light.y * bh, 3, 3), Color(1.0, 0.8, 0.45, 0.55))
		# Haze over each layer but the nearest, so the city recedes.
		if index < 2: _gradient(Rect2(pano.position.x, pano.position.y + pano.size.y * 0.25, w, pano.size.y * 0.75), Color(0.66, 0.69, 0.71, 0.0), Color(0.62, 0.66, 0.68, 0.32), false)
	# Rain.
	for drop in _rain:
		var x: float = fmod(drop.x * w + _time * 40.0 * drop.z, w)
		var y: float = pano.position.y + fmod(drop.y * pano.size.y + _time * 520.0 * drop.z, pano.size.y)
		draw_line(Vector2(x, y), Vector2(x - 3, y + 14 * drop.z), Color(1, 1, 1, 0.13), 1.0, true)

## A pack picture covers the panorama (cropped to fit, held a little above centre) and fades in when the page turns.
func _draw_picture(picture: Texture2D, pano: Rect2) -> void:
	var source_size := picture.get_size()
	var scale_to := maxf(pano.size.x / source_size.x, pano.size.y / source_size.y)
	var shown := pano.size / scale_to
	var drift := sin(_time * 0.08) * 0.02
	var source := Rect2((source_size - shown) * Vector2(0.5 + drift, 0.4), shown)
	draw_texture_rect_region(picture, pano, source)
	var appear := clampf((_time - _area_turned) / 0.6, 0.0, 1.0)
	if appear < 1.0: draw_rect(pano, Color(NIGHT, 1.0 - appear))

func _draw_tower(pano: Rect2, ground: float) -> void:
	var w := size.x
	var cx := w * 0.5; var base := w * 0.032; var top := pano.position.y + pano.size.y * 0.08
	var tone := Color("78818a")
	draw_colored_polygon(PackedVector2Array([Vector2(cx - base, ground + 40), Vector2(cx - base * 0.55, top + pano.size.y * 0.18), Vector2(cx - base * 0.18, top + pano.size.y * 0.05),
		Vector2(cx, top), Vector2(cx + base * 0.18, top + pano.size.y * 0.05), Vector2(cx + base * 0.55, top + pano.size.y * 0.18), Vector2(cx + base, ground + 40)]), tone)
	draw_line(Vector2(cx, top), Vector2(cx, top - pano.size.y * 0.05), tone, 2.0, true)
	for i in 3:
		var y := top + pano.size.y * (0.22 + i * 0.12)
		var half := base * (0.6 + i * 0.12)
		draw_rect(Rect2(cx - half, y, half * 2, 3), Color(tone, 0.8).darkened(0.15))
	var blink := 0.4 + 0.6 * absf(sin(_time * 1.7))
	draw_circle(Vector2(cx, top - pano.size.y * 0.05), 2.5, Color(1.0, 0.35, 0.25, blink))

func _draw_title() -> void:
	var w := size.x; var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	_gradient(Rect2(0, 0, w, h * 0.5), Color("f7f7f5"), PAPER, false)
	_gradient(Rect2(0, 0, w * 0.18, h), Color(0.55, 0.57, 0.6, 0.35), Color(0.55, 0.57, 0.6, 0.0), true)
	_gradient(Rect2(w * 0.82, 0, w * 0.18, h), Color(0.55, 0.57, 0.6, 0.0), Color(0.55, 0.57, 0.6, 0.35), true)
	# Fine survey lines.
	for i in 12:
		var x := w * (0.04 + i * 0.084)
		draw_line(Vector2(x, h * 0.06), Vector2(x, h * 0.92), Color(0, 0, 0, 0.035), 1.0)
	var bar := _bar_height()
	draw_rect(Rect2(0, 0, w, clampf(h * 0.055, 34, 52)), Color("2b2d31"))
	# The gold web: nearby points join; lines fade with distance.
	var unit := minf(w, h * 1.78)
	var points: Array = []
	for p in _web:
		var angle: float = _time * float(p.speed) + float(p.phase)
		points.append(Vector2(w * 0.5 + (float(p.base.x) - 0.5) * unit, h * float(p.base.y)) + Vector2(cos(angle), sin(angle)) * float(p.radius) * unit)
	var reach := unit * 0.2
	for i in points.size():
		for j in range(i + 1, points.size()):
			var d: float = points[i].distance_to(points[j])
			if d < reach: draw_line(points[i], points[j], Color(GOLD.darkened(0.08), 0.95 * (1.0 - d / reach)), 2.4, true)
	for p in points: draw_circle(p, 2.6, GOLD.darkened(0.1))
	# The mark and the title.
	var centre := Vector2(w / 2, h * 0.27)
	var r := clampf(h * 0.075, 34, 80)
	var hexagon := PackedVector2Array()
	for i in 7: hexagon.append(centre + Vector2.from_angle(PI / 6 + i * PI / 3) * r)
	draw_colored_polygon(hexagon, Color.WHITE)
	draw_polyline(hexagon, INK, maxf(r * 0.08, 3.0), true)
	var font := get_theme_default_font()
	var glyph := int(r * 0.95)
	draw_string(font, centre + Vector2(-r, glyph * 0.36), "巢", HORIZONTAL_ALIGNMENT_CENTER, r * 2, glyph, INK)
	var title_size := int(clampf(h * 0.15, 64, 170))
	var title_pos := Vector2(0, h * 0.5)
	draw_string_outline(font, title_pos + Vector2(6, 6), "巢战", HORIZONTAL_ALIGNMENT_CENTER, w, title_size, maxi(4, title_size / 14), Color(0, 0, 0, 0.12))
	draw_string_outline(font, title_pos, "巢战", HORIZONTAL_ALIGNMENT_CENTER, w, title_size, maxi(4, title_size / 14), INK)
	draw_string(font, title_pos, "巢战", HORIZONTAL_ALIGNMENT_CENTER, w, title_size, INK)
	var strip := Rect2(w / 2 - title_size * 1.15, title_pos.y + title_size * 0.2, title_size * 2.3, clampf(h * 0.032, 18, 30))
	draw_rect(strip, INK)
	var caption := int(strip.size.y * 0.62)
	draw_string(ChaoUI.display_font(), Vector2(strip.position.x, strip.get_center().y + caption * 0.36), "—  CHAO · NEST WARS  —", HORIZONTAL_ALIGNMENT_CENTER, strip.size.x, caption, Color.WHITE)
	# Bottom bar.
	draw_rect(Rect2(0, h - bar, w, bar), Color("2b2d31"))
	draw_rect(Rect2(0, h - bar, w, 2), GOLD)
	var brand := int(bar * 0.36)
	draw_string(ChaoUI.display_font(), Vector2(22, h - bar / 2 + brand * 0.36), "BHWORKS", HORIZONTAL_ALIGNMENT_LEFT, -1, brand, Color.WHITE)
	draw_string(font, Vector2(22 + brand * 4.6, h - bar / 2 + brand * 0.3), "巢战制作组", HORIZONTAL_ALIGNMENT_LEFT, -1, int(brand * 0.62), Color(1, 1, 1, 0.55))

func _draw_link() -> void:
	var w := size.x; var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), Color("101113"))
	var centre := Vector2(w / 2, h * 0.45)
	for i in 8:
		draw_circle(centre, h * (0.62 - i * 0.07), Color(0.17, 0.18, 0.2, 0.18))
	var bar := _bar_height()
	draw_rect(Rect2(0, h - bar, w, bar), Color("1b1c1f"))
	var radius := clampf(h * 0.26, 120, 300)
	var progress := clampf(_phase_time / (LINK_SECONDS * 0.9), 0.0, 1.0)
	# Progress closes in from both sides in a few steps, as a connection would.
	var stepped := _ease(minf(1.0, progress * 1.08))
	var reach := (centre.x - radius * 1.05) * stepped
	draw_line(Vector2(0, centre.y), Vector2(reach, centre.y), GOLD, 3.0, true)
	draw_line(Vector2(w, centre.y), Vector2(w - reach, centre.y), GOLD, 3.0, true)
	var percent := "%d%%" % int(round(stepped * 100.0))
	var small := ChaoUI.display_font()
	draw_string(small, Vector2(reach - 48, centre.y - 8), percent, HORIZONTAL_ALIGNMENT_RIGHT, 44, 14, GOLD)
	draw_string(small, Vector2(w - reach + 4, centre.y - 8), percent, HORIZONTAL_ALIGNMENT_LEFT, 44, 14, GOLD)
	# The sphere turns; edges at the back are faint.
	var spin := _time * 0.55
	var tilt := 0.35 + sin(_time * 0.4) * 0.12
	var basis := Basis(Vector3.UP, spin) * Basis(Vector3.RIGHT, tilt)
	var projected: Array = []
	for p in _sphere_points:
		var v: Vector3 = basis * p
		projected.append(Vector3(centre.x + v.x * radius, centre.y + v.y * radius, v.z))
	for edge in _sphere_edges:
		var a: Vector3 = projected[edge.x]; var b: Vector3 = projected[edge.y]
		var depth := ((a.z + b.z) / 2.0 + 1.0) / 2.0
		draw_line(Vector2(a.x, a.y), Vector2(b.x, b.y), Color(GOLD, 0.18 + 0.72 * depth), 1.0 + 1.6 * depth, true)
	# The commander's card in the middle.
	var card := Rect2(centre - Vector2(radius * 0.34, radius * 0.52), Vector2(radius * 0.68, radius * 1.04))
	var box := StyleBoxFlat.new(); box.bg_color = Color(1, 1, 1, 0.1); box.border_color = Color(1, 1, 1, 0.3); box.set_border_width_all(1)
	box.set_corner_radius_all(4); box.anti_aliasing = true
	draw_style_box(box, card)
	var font := get_theme_default_font()
	draw_string(font, Vector2(card.position.x, card.position.y + card.size.y * 0.16), "COMMANDER", HORIZONTAL_ALIGNMENT_CENTER, card.size.x, int(card.size.x * 0.1), Color(1, 1, 1, 0.6))
	draw_string(font, Vector2(card.position.x, card.position.y + card.size.y * 0.3), commander_name, HORIZONTAL_ALIGNMENT_CENTER, card.size.x, int(card.size.x * 0.15), Color.WHITE)
	draw_string(font, Vector2(card.position.x, card.position.y + card.size.y * 0.72), "巢", HORIZONTAL_ALIGNMENT_CENTER, card.size.x, int(card.size.x * 0.55), Color(1, 1, 1, 0.9))

## CSS "ease", cubic-bezier(0.25, 0.1, 0.25, 1).
static func _ease(x: float) -> float:
	var lo := 0.0; var hi := 1.0; var t := x
	for i in 18:
		t = (lo + hi) / 2
		var bx := 3 * (1 - t) * (1 - t) * t * 0.25 + 3 * (1 - t) * t * t * 0.25 + t * t * t
		if bx < x: lo = t
		else: hi = t
	return 3 * (1 - t) * (1 - t) * t * 0.1 + 3 * (1 - t) * t * t * 1.0 + t * t * t

# ---------------------------------------------------------------- main.gd interface

func stage(key: String, text: String, ok: bool) -> void:
	if not labels.has(key): return
	labels[key].text = ("✓ " if ok else "· ") + text
	labels[key].add_theme_color_override("font_color", Color(1, 1, 1, 0.75) if ok else Color("ffd6a0"))
	if not labels[key].has_meta("done"):
		labels[key].set_meta("done", true); progress_bar.value += 1
	_layout()

## A newer release is being installed: the way in stays closed and the note says what is happening. The yellow
## bar follows the download through DownloadTracker like any other.
func force_update(text: String) -> void:
	updating = true
	continue_button.visible = false
	note.text = text
	stage("update", "发现新版本 " + str(ClientUpdate.available.get("version", "")), false)

## Called once all three stages are done: on success the title screen follows; otherwise the player may retry or
## continue with the local data, which also leads to the title screen.
func finish(success: bool) -> void:
	_finished = true
	if success:
		note.text = "准备完成"
		# Let the area notes show for a moment even when everything was already up to date.
		if _phase_time < 1.8: await get_tree().create_timer(1.8 - _phase_time).timeout
		if is_inside_tree() and phase == "sync": _to_title()
	else:
		note.text = "部分数据未能更新，本地卡库和轮盘仍可使用。"
		continue_button.visible = true; _layout()
