extends Control
const Audio = preload("res://scripts/ui/frontline_audio.gd")

const HubScript = preload("res://scripts/ui/player_hub.gd")
const StoreScript = preload("res://scripts/app_store.gd")
const MatchScript = preload("res://scripts/network/match_controller.gd")
const BackgroundScript = preload("res://scripts/ui/map_background.gd")
const CardScript = preload("res://scripts/ui/card_face.gd")
const DeckDropScript = preload("res://scripts/ui/deck_drop_zone.gd")
const DeckStripScript = preload("res://scripts/ui/deck_strip.gd")
const BattleViewScript = preload("res://scripts/ui/battle_view.gd")
const ScreenLayout = preload("res://scripts/ui/screen_layout.gd")
const BHAccount = preload("res://scripts/network/bh_account.gd")
const CREAM := Color("eeeeee")
const MUTED := Color("a3a3a3")
const GOLD := Color("d2d2d2")
const GREEN := Color("aac4ab")
var emotes: Node
var startup: Control
var _boot_loading := true
var _boot_serial := 0
var _boot_done: Dictionary = {}
var _boot_ok := true
var store: AppStore
var audio_system: Audio
var match_controller: MatchController
var content: VBoxContainer
var footer: Label
var connection_badge: Label
var mobile := OS.has_feature("mobile") or OS.get_environment("FRONTLINE_MOBILE_TEST") == "1"
var page := "home"
var work_mode := 0
var source_text := ""
var json_text := ""
var draft: Dictionary = {}
var generation: Dictionary = {}
var generation_id := ""
var questions: Array = []
var answers: Dictionary = {}
var busy := false
var request_epoch := 0
var editor_revision := 1
var info_text := ""
var card_proposals: Array = []
var keyword_source := ""
var keyword_json := ""
var proposal: Dictionary = {}
var keyword_answers: Dictionary = {}
var keyword_busy := false
var keyword_epoch := 0
var pending_generation_id := ""
var pending_source := ""
var pending_editor_revision := 0
const RARITIES := DeckRules.RARITIES
const GITHUB_URL_LIMIT := 7000
const PACK_FORMAT := "chao-card-pack-v1"
const PACK_MAX_CARDS := 20
const PACK_MAX_PNG := 2097152
const PACK_IMPORT_LIMIT := 1048576
## Local card ids ticked in the workshop for the next pack.
var pack_selection: Dictionary = {}
var last_card_error := ""
var manual := {"name":"","kind":0,"cost":1,"operation_cost":1,"attack":1,"health":1,"blitz":false,"guard":false,"effect":0,"amount":1,"trigger":0,"keyword_refs":"[]"}
var creator_keywords: Dictionary = {}
var creator_effects: Array = []
var cloud_rooms: Array = []
var cloud_room_code := ""
var cloud_loading := false
var selected_hand := ""
var selected_unit := -1
var host_address := "127.0.0.1"
var online_room_code := ""
## Increments to stop a running browser login.
var bh_device_serial := 0
var port_number := 24567
const CardSeries = preload("res://scripts/core/card_series.gd")
var library_series := 0
var library_filter := ""
var library_rarity := ""
var library_sin := ""
var library_faction := ""
var library_kind := ""
var library_sort := 0
var library_cost := -1
## Deck builder: test factions (and cards without a faction) stay hidden until the 测试 switch is on (#100).
var library_show_test := false
var library_versions: Dictionary = {}
var library_grid: GridContainer
## Library cards stretch so each row fills the shelf; recomputed when the shelf is resized.
var library_card_width := 202.0
## Desktop deck building: the shelf is two rows that scroll sideways, and a detail panel on the left shows the card under
## the pointer (or the last one clicked). Phones keep the vertical grid.
var library_detail: VBoxContainer
## Desktop: the deck's name, count, sins, faction, HQ and actions in one bar above the shelf (the side panel is hidden).
var library_deck_bar: HBoxContainer
## Desktop shelf motion: the wheel eases towards a target position; dragging pans it and coasts after release.
var library_scroll_target := 0.0
var library_pan := {}
var library_panned := false
var library_pan_velocity := 0.0
var library_focus := ""
var library_scroll: ScrollContainer
var deck_scroll: ScrollContainer
var library_deck_list: VBoxContainer
var library_headquarters: Button
var library_deck_title: Button
var library_deck_count: Label
var library_faction_picker: OptionButton
var library_faction_entries: Array = []
var library_card_nodes: Dictionary = {}
var library_deck_nodes: Dictionary = {}
var library_scroll_positions := Vector2i.ZERO
var library_restoring := false
var library_count: Label
var library_drop: PanelContainer
var deck_drop: PanelContainer
var overlay: Control
var nav_buttons: Dictionary = {}
var shell_margin: MarginContainer
var shell_box: VBoxContainer
var shell_header: HBoxContainer
var shell_line: HSeparator
var shell_bottom: HBoxContainer
var battle_view: Control
var practice_console: CanvasLayer
var update_notified := 0
var modal_margin: MarginContainer
var safe_area_elapsed := 0.0
var menu_backdrop: Control
var sidebar: VBoxContainer
var shell_workspace: HBoxContainer
var page_chrome: HBoxContainer
var page_caption: Label
var account_button: Button
var settings_tab := "display"
## Mode shown on the 对战 terminal page: terminal, online, practice or lan.
var terminal_tab := "terminal"
## Random matching in progress (scripts/network/matchmaker.gd), freed when it ends.
var matchmaker: Node
const LOBBY_URL := "https://chao.xiangwu.cc/relay/lobby"
var library_curve: Control
var toast: PanelContainer
var _page_anim: Tween
const PAGE_NAMES={"gacha":"抽卡","home":"指挥中心","network":"对战","library":"卡库与构筑","workshop":"创作工坊","keywords":"词条图鉴","profile":"个人档案","statistics":"战局分析","settings":"设置"}
const PAGE_EN={"gacha":"PACKS","home":"TERMINAL","network":"BATTLE","library":"LIBRARY","workshop":"WORKSHOP","keywords":"CODEX","profile":"PROFILE","statistics":"ANALYSIS","settings":"SETTINGS"}
## Pale board behind secondary pages, header titles and the bottom tab bar of the terminal-style shell.
var board: TerminalBoard
var page_title_en: Label
var page_title_zh: Label
var tab_dock: Control
var tab_bar: HBoxContainer
var page_history: Array = []

## Even frame pacing: with V-Sync, a frame that misses its refresh waits for the next one, so a fast display (160 Hz
## leaves 6 ms a frame) alternates short and long frames whenever the Live2D model steps. Cap the rate at a whole
## fraction of the refresh rate, at most 90 (160 Hz -> 80, 144 Hz -> 72, 60 Hz -> 60), so every frame fits.
func _pace_frames() -> void:
	var refresh := DisplayServer.screen_get_refresh_rate()
	if refresh <= 0.0: refresh = 60.0
	var divisor := maxi(1, ceili(refresh / 90.0))
	Engine.max_fps = int(round(refresh / divisor))

func _ready() -> void:
	get_window().title="巢战 · "+ClientUpdate.current_version
	ScreenLayout.configure(get_window(), mobile)
	_apply_antialiasing()
	_pace_frames()
	if mobile: get_tree().quit_on_go_back = false
	_build_theme()
	audio_system = Audio.new()
	audio_system.name = "Audio"
	add_child(audio_system)
	audio_system.custom_music_notice.connect(_notify)
	var backdrop := Control.new()
	menu_backdrop=backdrop
	backdrop.set_script(BackgroundScript)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	board=TerminalBoard.new();board.name="TerminalBoard";board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(board)
	store = StoreScript.new()
	store.name = "AppStore"
	add_child(store)
	store.changed.connect(_store_changed)
	store.note_changed.connect(func(): if connection_badge != null: connection_badge.text = store.connection_note)
	store.deck_edited.connect(_update_library_deck)
	store.message.connect(_notify)
	emotes=preload("res://scripts/emote_service.gd").new();add_child(emotes);emotes.bind_store(store)
	emotes.progress.connect(func(text):
		if is_instance_valid(startup): startup.labels.emotes.text=text)
	match_controller = MatchScript.new()
	match_controller.name = "MatchController"
	add_child(match_controller)
	match_controller.emote_service=emotes
	match_controller.emote_received.connect(_receive_emote)
	match_controller.state_changed.connect(_battle_updated)
	match_controller.notice.connect(_notify)
	match_controller.status_changed.connect(_match_status)
	match_controller.account_invalid.connect(func():
		BHAccount.clear()
		_notify("BHworks 登录已失效（可能修改过密码），请重新登录后再联网对战。")
		if page == "network": _render()
	)
	_build_shell()
	resized.connect(_update_screen_margins)
	_render()
	ClientUpdate.changed.connect(_update_notice)
	var downloads := preload("res://scripts/ui/download_hud.gd").new()
	downloads.name = "DownloadHud"
	# The battle table keeps its corners for its own controls; the start-up screen shows its own download bar.
	downloads.hidden_when = func() -> bool: return page == "battle" or _boot_loading
	add_child(downloads)
	_startup_begin()

func _input(event: InputEvent) -> void:
	_library_shelf_drag(event)

func _process(delta: float) -> void:
	_library_shelf_step(delta)
	if not mobile: return
	safe_area_elapsed += delta
	if safe_area_elapsed >= 0.5:
		safe_area_elapsed = 0.0
		_update_screen_margins()

func _update_screen_margins() -> void:
	if not is_instance_valid(shell_margin): return
	var safe := ScreenLayout.safe_rect(self)
	var insets := {"left":safe.position.x,"top":safe.position.y,"right":size.x-safe.end.x,"bottom":size.y-safe.end.y}
	for side in insets:
		var padding := (16 if mobile else 36) if side in ["left", "right"] else (12 if mobile else (22 if side == "top" else 16))
		# The battle manages its own safe area so the table can reach every edge.
		# The battle and the home screen manage their own safe area so art can reach every edge.
		shell_margin.add_theme_constant_override("margin_"+side, 0 if page in ["battle","home"] else ceili(insets[side])+padding)
		if is_instance_valid(modal_margin): modal_margin.add_theme_constant_override("margin_"+side,ceili(insets[side])+12)
	if is_instance_valid(battle_view): battle_view._fit()
	if is_instance_valid(sidebar):_sync_shell()

## The About page outlives none of its renders, so each render binds its own listener and drops it on exit.
func _update_controls(parent: Control) -> void:
	var line := _text(parent, "", 15, GOLD)
	var bar := ProgressBar.new()
	bar.name = "UpdateProgress"
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.0
	bar.custom_minimum_size.y = 6
	parent.add_child(bar)
	var action := _button(parent, "", func(): ClientUpdate.act(), true)
	var refresh := func():
		if not is_instance_valid(line): return
		var notes := str(ClientUpdate.available.get("notes", "")).strip_edges() if ClientUpdate.newer() else ""
		line.text = ClientUpdate.status if notes.is_empty() else ClientUpdate.status + "\n" + notes
		bar.visible = ClientUpdate.busy and not ClientUpdate.download_info.is_empty()
		bar.value = ClientUpdate.progress
		action.text = ClientUpdate.action_text()
		action.disabled = ClientUpdate.busy
	ClientUpdate.changed.connect(refresh)
	line.tree_exiting.connect(func(): if ClientUpdate.changed.is_connected(refresh): ClientUpdate.changed.disconnect(refresh))
	refresh.call()

func _update_notice() -> void:
	var build := int(ClientUpdate.available.get("build", 0))
	if build > ClientUpdate.current_build and build > update_notified:
		update_notified = build
		# No pop-up at the bottom: the home notice and 设置 → 关于 already say a new version is out.
		if page == "home": _render()

func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or not mobile: return
	if is_instance_valid(overlay): _close_modal()
	elif page == "battle": _leave_match_dialog()
	elif page != "home": _navigate("home")
	else:
		var panel := _modal("退出游戏")
		_button(panel, "退出", func(): get_tree().quit())

func _build_theme() -> void:
	theme=ChaoUI.make_theme(mobile)

func _build_shell() -> void:
	shell_margin=MarginContainer.new();shell_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(shell_margin)
	shell_box=_vbox(shell_margin,0)
	# Secondary pages: back / home segments at the top left, then the page title in English and Chinese.
	shell_header=_hbox(shell_box,16);shell_header.custom_minimum_size.y=66
	var segments:=_hbox(shell_header,1);segments.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var back:=_button(segments,"",_go_back);ChaoUI.skin_button(back,false,"arrow-left");back.name="NavBack";back.tooltip_text="返回"
	var home:=_button(segments,"",func():_navigate("home"));ChaoUI.skin_button(home,false,"house");home.name="NavHome";home.tooltip_text="指挥中心"
	for item in [[back,76],[home,108]]:
		var b:Button=item[0];b.custom_minimum_size=Vector2(item[1],50)
		b.add_theme_stylebox_override("normal",ChaoUI.style(Color("24272bf5"),Color.TRANSPARENT,0,12))
		b.add_theme_constant_override("icon_max_width",24)
	var titles:=_hbox(shell_header,14)
	page_title_en=ChaoUI.display(_label(titles,"",48),48,ChaoUI.INK)
	page_title_zh=_label(titles,"",20,ChaoUI.INK);page_title_zh.size_flags_vertical=Control.SIZE_SHRINK_END
	page_title_zh.add_theme_constant_override("line_spacing",0);page_title_zh.custom_minimum_size.y=40
	_spacer(shell_header)
	connection_badge=_label(shell_header,"",12,ChaoUI.INK_MUTED)
	account_button=_button(shell_header,"档案",func():_navigate("profile"))
	ChaoUI.skin_button(account_button,false,"user-round")
	account_button.visible=false
	shell_line=HSeparator.new();shell_box.add_child(shell_line);shell_line.visible=false
	shell_workspace=_hbox(shell_box,0);shell_workspace.size_flags_vertical=Control.SIZE_EXPAND_FILL
	# Kept for older callers; navigation now lives in the bottom tab bar.
	sidebar=_vbox(shell_workspace,8);sidebar.visible=false
	var main:=_vbox(shell_workspace,14);main.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	page_chrome=_hbox(main);page_chrome.visible=false
	page_caption=_label(page_chrome,"",11,MUTED)
	content=_vbox(main,18);content.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tab_dock=Control.new();tab_dock.name="TabDock";tab_dock.custom_minimum_size.y=74;main.add_child(tab_dock)
	tab_dock.draw.connect(_draw_tab_marker)
	tab_bar=HBoxContainer.new();tab_bar.alignment=BoxContainer.ALIGNMENT_CENTER;tab_bar.add_theme_constant_override("separation",0)
	tab_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);tab_dock.add_child(tab_bar)
	for item in [["network","对战","swords"],["library","卡库","layers"],["workshop","工坊","hammer"],["keywords","图鉴","book-open"],["profile","档案","user-round"],["settings","设置","settings-2"]]:
		_add_navigation(item)
	tab_bar.resized.connect(tab_dock.queue_redraw)
	tab_bar.sort_children.connect(tab_dock.queue_redraw)
	shell_bottom=_hbox(main);shell_bottom.custom_minimum_size.y=4
	footer=_label(shell_bottom,"",11,ChaoUI.INK_MUTED);footer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_update_screen_margins()

func _add_navigation(item:Array) -> void:
	var key:String=item[0]
	var button:=Button.new();button.text=item[1];button.pressed.connect(func():_navigate(key));tab_bar.add_child(button)
	button.name="Nav_"+key;button.set_meta("caption",item[1]);button.tooltip_text=str(PAGE_NAMES.get(key,item[1]))
	button.icon=ChaoUI.icon(item[2]);button.expand_icon=true;button.add_theme_constant_override("icon_max_width",24)
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	nav_buttons[key]=button

## Thin rules between tabs and a marker triangle above the current one.
func _draw_tab_marker() -> void:
	var first:=true
	for key in nav_buttons:
		var button:Button=nav_buttons[key]
		if not button.visible: continue
		var rect:=Rect2(button.position+tab_bar.position,button.size)
		if not first: tab_dock.draw_line(Vector2(rect.position.x,rect.position.y+12),Vector2(rect.position.x,rect.end.y-8),Color(0,0,0,0.18),1.0)
		first=false
		if button.get_meta("active",false):
			var tip:=Vector2(rect.get_center().x,rect.position.y+11)
			tab_dock.draw_colored_polygon(PackedVector2Array([tip+Vector2(-8,-10),tip+Vector2(8,-10),tip]),ChaoUI.INK)

func _sync_shell() -> void:
	var battle:=page=="battle"
	var home:=page=="home"
	shell_header.visible=not battle and not home
	tab_dock.visible=not battle and not home
	sidebar.visible=false;page_chrome.visible=false
	var compact:=size.x<1100
	for key in nav_buttons:ChaoUI.nav_button(nav_buttons[key],page==key or (page=="statistics" and key=="profile"),compact)
	page_title_en.text=str(PAGE_EN.get(page,""))
	page_title_zh.text=str(PAGE_NAMES.get(page,""))
	page_caption.text="巢战  /  "+str(PAGE_NAMES.get(page,""))
	account_button.text=str(store.account_identity.get("display_name","登录"))
	connection_badge.text=store.connection_note
	if is_instance_valid(board): board.set_page(page)
	tab_dock.queue_redraw()

## Back goes to the previous page that is still meaningful; home is the root.
func _go_back() -> void:
	while not page_history.is_empty():
		var previous:String=page_history.pop_back()
		if previous!=page and previous!="battle":
			_navigate(previous,false)
			return
	_navigate("home",false)

func _navigate(next: String, remember := true) -> void:
	var changed := page != next
	if changed and remember and page != "battle":
		page_history.append(page)
		if page_history.size() > 20: page_history.pop_front()
	if next == "home": page_history.clear()
	page = next
	_render()
	if changed and page != "battle": _animate_page()
	if changed and next == "library": store.refresh()
	if next == "network" and store.authenticated and store.central_mode: _refresh_cloud_rooms()

func _render() -> void:
	_sync_shell()
	# Deck changes keep the live controls, layout and scroll offsets intact.
	if page == "library" and is_instance_valid(library_scroll) and library_scroll.is_inside_tree():
		_update_library_factions()
		_update_library_series()
		_populate_library()
		_update_library_deck()
		return
	if not library_restoring and is_instance_valid(library_scroll) and library_scroll.is_inside_tree():
		library_scroll_positions.x = library_scroll.scroll_vertical if mobile else library_scroll.scroll_horizontal
		if is_instance_valid(deck_scroll): library_scroll_positions.y = deck_scroll.scroll_vertical
	var in_battle := page == "battle"
	menu_backdrop.set_page(page)
	audio_system.set_scene("battle" if in_battle and not match_controller.state.is_empty() else "menu")
	shell_header.visible = not in_battle and page != "home"
	shell_line.visible = false
	shell_bottom.visible = not in_battle
	shell_box.add_theme_constant_override("separation",0)
	_update_screen_margins()
	if in_battle and is_instance_valid(battle_view) and not match_controller.state.is_empty():
		battle_view.present_snapshot(match_controller.state,match_controller.connected,selected_hand,selected_unit)
		return
	battle_view = null
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	match page:
		"home": _home()
		"workshop": _workshop()
		"library": _library()
		"gacha": _gacha()
		"keywords": _keywords()
		"network": _network_lobby()
		"battle": _battle()
		"settings": _settings()
		"profile", "statistics":
			var hub := VBoxContainer.new()
			hub.set_script(HubScript)
			content.add_child(hub)
			hub.setup(self, store, page == "statistics")

## 0.18.0 抽卡: unlimited packs of five; drawn cards keep their best foil finish in FoilCollection.
func _gacha() -> void:
	var view := GachaView.new()
	view.name = "Gacha"
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.custom_minimum_size = Vector2(0, 520)
	content.add_child(view)
	view.setup(store)

func _home() -> void:
	# The character fills the left of the screen (the player may drag and resize it); the menu board stands on the
	# right; icons, status, the commander's ring and the notice sit in the corners.
	var root:=Control.new();root.name="HomeStage";root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	root.size_flags_horizontal=Control.SIZE_EXPAND_FILL;root.size_flags_vertical=Control.SIZE_EXPAND_FILL;content.add_child(root)
	var figure:=CommanderFigure.new();figure.name="HomeCharacter";root.add_child(figure)
	figure.anchor_right=0.62;figure.anchor_bottom=1.0
	figure.configure(CharacterCatalog.selected(),"home",SinCatalog.color_for({"sin":store.main_sin}) if not store.main_sin.is_empty() else Color("8d8676"))
	var shade:=TextureRect.new();shade.mouse_filter=Control.MOUSE_FILTER_IGNORE;root.add_child(shade)
	shade.visible=false
	var fade:=GradientTexture2D.new();fade.fill_from=Vector2(0.5,0);fade.fill_to=Vector2(0.5,1);fade.gradient=Gradient.new()
	fade.gradient.set_color(0,Color(0.03,0.035,0.045,0.0));fade.gradient.set_color(1,Color(0.03,0.035,0.045,0.88))
	shade.texture=fade;shade.stretch_mode=TextureRect.STRETCH_SCALE;shade.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	shade.anchor_right=1.0;shade.anchor_top=0.62;shade.anchor_bottom=1.0
	var safe:=MarginContainer.new();safe.mouse_filter=Control.MOUSE_FILTER_IGNORE;safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);root.add_child(safe)
	var inset:=ScreenLayout.safe_rect(self)
	safe.add_theme_constant_override("margin_left",int(inset.position.x)+(16 if mobile else 34))
	safe.add_theme_constant_override("margin_right",int(size.x-inset.end.x)+(16 if mobile else 34))
	safe.add_theme_constant_override("margin_top",int(inset.position.y)+(12 if mobile else 24))
	safe.add_theme_constant_override("margin_bottom",int(size.y-inset.end.y)+(12 if mobile else 26))
	var hud:=Control.new();hud.mouse_filter=Control.MOUSE_FILTER_IGNORE;safe.add_child(hud)
	# Both halves of the interface sit on pages turned about a vertical axis, like an open book facing the player:
	# vertical lines stay vertical and each page's outer edge is taller than its edge at the centre (measured on the
	# reference at about 20 %). The level ring and name plate stay flat above them.
	var pages:={}
	for side in ["left","right"]:
		var book:=PerspectivePage.new(side);book.name="HomePage_"+side
		book.anchor_left=0.0 if side=="left" else 0.5;book.anchor_right=0.5 if side=="left" else 1.0;book.anchor_bottom=1.0
		hud.add_child(book);pages[side]=book
	var left_page:Control=pages.left.page
	var right_page:Control=pages.right.page

	var icons:=_hbox(left_page,10);icons.name="HomeIcons"
	for item in [["settings","settings-2","设置",func():_navigate("settings")],["emotes","sparkles","表情轮盘",_emote_dialog],["scene","sliders-horizontal","场景与画质",_scene_dialog],["skin","user-round","更换角色",_character_dialog]]:
		var icon_button:=Button.new();icon_button.name="HomeIcon_"+item[0];icon_button.icon=ChaoUI.icon(item[1]);icon_button.tooltip_text=item[2]
		icon_button.flat=true;icon_button.expand_icon=true;icon_button.custom_minimum_size=Vector2(46,46);icon_button.add_theme_constant_override("icon_max_width",28)
		icon_button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND;icon_button.pressed.connect(item[3]);icons.add_child(icon_button)
	pages.left.place(icons,func():return Rect2(Vector2.ZERO,icons.get_combined_minimum_size()))

	var status:=_vbox(right_page,4);status.name="HomeStatus";status.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT);status.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	var stamp:=Time.get_datetime_dict_from_system()
	var clock:=ChaoUI.display(_label(status,"%04d/%02d/%02d · %02d:%02d      %s"%[stamp.year,stamp.month,stamp.day,stamp.hour,stamp.minute,ClientUpdate.current_version],14),14,Color("cfd3d8"),false)
	clock.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;clock.custom_minimum_size.x=320
	var rule:=StyleBoxFlat.new();rule.bg_color=Color.TRANSPARENT;rule.border_color=Color.WHITE;rule.border_width_top=1;rule.content_margin_top=5;clock.add_theme_stylebox_override("normal",rule)
	var counts:=_hbox(status,24);counts.alignment=BoxContainer.ALIGNMENT_END
	for item in [["卡库","%d"%store.latest_cards().size()],["牌组","%d"%store.local_decks.size()],["连接",store.connection_note if not store.connection_note.is_empty() else "离线"]]:
		var pair:=_hbox(counts,8)
		var mark:=ColorRect.new();mark.color=ChaoUI.CYAN;mark.custom_minimum_size=Vector2(14,20);mark.size_flags_vertical=Control.SIZE_SHRINK_CENTER;pair.add_child(mark)
		var caption:=_label(pair,item[0],13,Color("b9bec5"));caption.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		ChaoUI.display(_label(pair,item[1],26),26)

	var ident:=_vbox(hud,12);ident.name="HomeIdentity";ident.anchor_top=0.27;ident.anchor_bottom=0.27
	var ring:=HomeRing.new();ring.value="%02d"%store.deck_ids.size();ring.caption="CARDS · 40";ring.fraction=store.deck_ids.size()/40.0;ident.add_child(ring)
	var name_plate:=PanelContainer.new();name_plate.add_theme_stylebox_override("panel",ChaoUI.slab(Color("0c0e11b8"),Color.WHITE,10,"left"));ident.add_child(name_plate)
	var name_box:=_vbox(name_plate,0);name_plate.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	_label(name_box,str(store.account_identity.get("display_name",store.settings.get("player_name","指挥官"))),19)
	ChaoUI.display(_label(name_box,"%s · %s"%[store.deck_name,_deck_sin_text(store.main_sin,store.ally_sin)],13),13,Color("9aa1a9"),false)
	var bh_name:=BHAccount.account_name()
	if not bh_name.is_empty(): _label(name_box,"BHworks · "+bh_name,13,GREEN)

	var notice:=PanelContainer.new();notice.name="HomeNotice";left_page.add_child(notice)
	notice.add_theme_stylebox_override("panel",ChaoUI.slab(Color("0e1014d1"),Color.WHITE,16))
	notice.anchor_top=1.0;notice.anchor_bottom=1.0;notice.offset_top=-230;notice.offset_bottom=-96;notice.offset_right=480
	var notice_box:=_vbox(notice,4)
	notice_box.add_child(ChaoUI.tag("NOTICE",Color.WHITE,ChaoUI.INK))
	var who:=_hbox(notice_box,10)
	var info:=CharacterCatalog.info()
	ChaoUI.display(_label(who,str(info.get("title_en",str(info.name))).to_upper(),30),30)
	var news:=_text(notice_box,_home_notice(),14,Color("e6e8eb"));news.max_lines_visible=2
	# The unified BHworks account (xiangwu.cc): online play and the player's record need it, so the notice invites
	# players who have not logged in yet. The panel grows upward to make room.
	if bh_name.is_empty():
		notice.grow_vertical=Control.GROW_DIRECTION_BEGIN
		var divider:=ColorRect.new();divider.color=Color("ffffff30");divider.custom_minimum_size.y=1;notice_box.add_child(divider)
		var invite:=_hbox(notice_box,8);invite.name="HomeAccount"
		invite.add_child(ChaoUI.tag("BHWORKS 账户",ChaoUI.CYAN,ChaoUI.INK));invite.get_child(0).size_flags_vertical=Control.SIZE_SHRINK_CENTER
		_label(invite,"在 xiangwu.cc 注册统一账户",18)
		if not mobile: _text(notice_box,"联网对战和个人战绩都靠它；登录后在 xiangwu.cc 还能一站查看公告和更新消息。",13,Color("cfd3d8"))
		var invite_actions:=_hbox(notice_box,8)
		_button(invite_actions,"免费注册  ↗",func():OS.shell_open(BHAccount.REGISTER_URL),true)
		_button(invite_actions,"已有账户，登录",_bh_login_dialog)
	notice.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and ClientUpdate.newer():settings_tab="about";_navigate("settings"))

	pages.right.place(status,func():
		var need:=status.get_combined_minimum_size()
		return Rect2(Vector2(right_page.size.x-need.x,0),need))
	pages.left.place(notice,func():
		var need:=Vector2(480,maxf(134.0,notice.get_combined_minimum_size().y))
		return Rect2(Vector2(0,left_page.size.y-96.0-need.y),need))
	var smalls:=_hbox(left_page,10)
	for item in [["gacha","PACKS","抽卡","light",func():_navigate("gacha")],["emotes","EMOTE","表情轮盘","light",_emote_dialog],["scene","SCENE",HomeScenePack.selected_name(),"light",_scene_dialog],["skin","SKIN","更换角色","dark",_character_dialog]]:
		var small:=HomeTile.new();small.name="Home_"+item[0];small.en=item[1];small.zh=item[2];small.kind=item[3];small.compact=true;small.title_size=26
		small.custom_minimum_size=Vector2(156,62);small.pressed.connect(item[4]);smalls.add_child(small)
	pages.left.place(smalls,func():
		var need:=smalls.get_combined_minimum_size()
		return Rect2(Vector2(0,left_page.size.y-need.y),need))

	# The board is laid out at a fixed design size (700 x 668), scaled to fit the right page (never enlarged) and put on
	# the page tile by tile.
	var board_area:=func(rect:Rect2)->Rect2:
		var room:=right_page.size
		var fit:=clampf(minf((room.y-150.0)/668.0,room.x*0.96/700.0),0.4,1.0)
		var origin:=Vector2(room.x-700.0*fit-8.0,maxf(96.0,(room.y-668.0*fit)*0.55))
		return Rect2(origin+rect.position*fit,rect.size*fit)
	var latest:=store.latest_cards().size()
	var tiles:=[
		["battle",Rect2(0,0,700,200),{"en":"BATTLE","zh":"联网对战","count":"%02d"%store.deck_ids.size(),"count_caption":"DECK / 40","chip":"当前牌组","note":"%s · %s"%[store.deck_name,_deck_sin_text(store.main_sin,store.ally_sin)],"bar":true,"glyph":"swords","title_size":66},func():_navigate("network")],
		["library",Rect2(0,216,342,150),{"en":"LIBRARY","zh":"卡库与构筑","note":"%d 张卡牌"%latest,"glyph":"layers"},func():_navigate("library")],
		["decks",Rect2(358,216,342,150),{"en":"DECKS","zh":"我的牌组","note":"%d 套 · 保存与切换"%store.local_decks.size(),"glyph":"save"},_saved_decks_dialog],
		["workshop",Rect2(0,382,460,150),{"en":"WORKSHOP","zh":"创作工坊","note":"做卡、打包提交","kind":"cyan","glyph":"hammer"},func():_navigate("workshop")],
		["keywords",Rect2(476,382,224,150),{"en":"CODEX","zh":"词条图鉴","strip":true,"glyph":"book-open","title_size":52},func():_navigate("keywords")],
		["profile",Rect2(0,548,460,120),{"en":"PROFILE","zh":"个人档案 · 战局分析","kind":"dark","glyph":"chart-no-axes-column","title_size":52},func():_navigate("profile")],
		["settings",Rect2(476,548,224,120),{"en":"SETTINGS","zh":"设置","kind":"dark","glyph":"settings-2","title_size":46},func():_navigate("settings")]]
	var order:=0
	for item in tiles:
		var tile:=HomeTile.new();tile.name="Home_"+item[0]
		var rect:Rect2=item[1]
		tile.size=rect.size
		for key in item[2]: tile.set(key,item[2][key])
		tile.pressed.connect(item[3]);right_page.add_child(tile)
		pages.right.place(tile,board_area.bind(rect),rect.size)
		_tile_entrance(tile,order);order+=1
	# Mouse parallax with the depths of the open-source ak-ui dashboard (MIT): character 0.065, interface 0.12.
	var parallax:=HomeParallax.new();parallax.name="HomeParallax";root.add_child(parallax)
	parallax.add_layer(figure,HomeParallax.depth(0.065))
	# The pages move the same way as the pointer pushes them, at different speeds: the right page (the menu) fastest,
	# the left page and the name plate slower, the character slowest.
	parallax.add_layer(pages.left,HomeParallax.depth(0.13))
	parallax.add_layer(ident,HomeParallax.depth(0.13))
	parallax.add_layer(pages.right,HomeParallax.depth(0.24))

## Tiles fade in one after another when the home page opens.
func _tile_entrance(tile: Control, order: int) -> void:
	if not audio_system.preferences.animations: return
	# The page owns position and scale, so the tiles only fade in, one after another.
	tile.modulate.a=0.0
	var tween:=tile.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(tile,"modulate:a",1.0,0.32).set_delay(0.045*order)

## Card art for the big home tiles: a card of the current deck for battle, an elite for the library, the newest card for
## the workshop. Missing art leaves the tile plain.
func _tile_art(tile: HomeTile, which: String) -> void:
	var pick:={}
	var cards:Array=store.latest_cards().filter(func(r): return r.get("art") is Dictionary and not str(r.art.get("id","")).is_empty())
	if cards.is_empty(): return
	match which:
		"battle":
			for id in store.deck_ids:
				var record:=store.get_card(id)
				if record.get("art") is Dictionary: pick=record;break
		"library":
			for record in cards:
				if DeckRules.rarity(record.definition)=="elite": pick=record;break
		"workshop":
			pick=cards[cards.size()-1]
	if pick.is_empty(): pick=cards[hash(which)%cards.size()]
	var texture:Texture2D=await CardArtCache.load_art(str(pick.art.id),get_tree())
	if texture!=null and is_instance_valid(tile): tile.art=texture

func _home_notice() -> String:
	if ClientUpdate.newer(): return "新版本 %s 已发布，点这里更新。" % str(ClientUpdate.available.get("version",""))
	if not info_text.is_empty(): return info_text
	return "卡库启动时自动更新。做好的卡在工坊打包，测试后一次提交。"

func _character_dialog() -> void:
	var panel:=_modal("选择角色")
	_text(panel,"角色只改变你的形象，不影响总部卡和规则。对手没有这个角色时会看到默认指挥官。",13,MUTED)
	# Many characters: a grid that scrolls vertically.
	var scroll:=ScrollContainer.new();scroll.name="CharacterScroll"
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size=Vector2(minf(size.x*0.86,1080.0),minf(size.y*0.62,600.0))
	panel.add_child(scroll)
	var row:=GridContainer.new();row.columns=3 if mobile else 5
	row.add_theme_constant_override("h_separation",14);row.add_theme_constant_override("v_separation",14)
	scroll.add_child(row)
	for entry in CharacterCatalog.entries():
		var id:String=entry.id
		var tile:=_panel(row);tile.custom_minimum_size=Vector2(180,0)
		var preview:=CommanderFigure.new();preview.custom_minimum_size=Vector2(180,220);tile.add_child(preview)
		preview.configure(id,"home",Color("8d8676"))
		_label(tile,str(entry.name)+("  ·  本地测试" if entry.get("local",false) else ""),17)
		if not str(entry.get("credits","")).is_empty():_text(tile,str(entry.credits).get_slice("\n",1).strip_edges(),11,MUTED)
		var active:=id==CharacterCatalog.selected()
		_button(tile,"使用中" if active else "选择",func():CharacterCatalog.choose(id);_close_modal();_render(),active)
	_button(panel,"关闭",_close_modal)

func _animate_page() -> void:
	if is_instance_valid(_page_anim):_page_anim.kill()
	if not audio_system.preferences.animations:return
	content.modulate.a=0
	_page_anim=create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_page_anim.tween_property(content,"modulate:a",1.0,0.22)

func _scene_dialog() -> void:
	var panel:=_modal("场景与画质")
	panel.custom_minimum_size.x=minf(980,ScreenLayout.safe_rect(self).size.x-64)
	_home_scene_picker(panel)
	_label(panel,"画质",14,MUTED)
	var qualities:=["low","balanced","high"]
	var quality:=_option(panel,["轻量","均衡","高"],maxi(0,qualities.find(BattleSceneCatalog.quality)))
	quality.item_selected.connect(func(index):
		BattleSceneCatalog.choose(BattleSceneCatalog.selected(),qualities[index])
		menu_backdrop.refresh_scene()
		if is_instance_valid(battle_view):battle_view.backdrop.set_scene(BattleSceneCatalog.selected());battle_view.backdrop._resize()
	)
	_text(panel,"场景仅影响本机画面。对战使用的 3D 场景在 设置 → 显示与场景 里选择。",12,MUTED)
	_button(panel,"关闭",_close_modal)

## Home-screen scene grid (3D stages and the downloadable scene pack); picking one switches the backdrop and its song.
func _home_scene_picker(parent: Control) -> HomeScenePicker:
	var picker:=HomeScenePicker.new();picker.name="HomeScenePicker";picker.mobile=mobile
	picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(picker)
	picker.changed.connect(func():
		menu_backdrop.refresh_scene()
		if is_instance_valid(battle_view):battle_view.backdrop.set_scene(BattleSceneCatalog.selected())
		var tile:=content.find_child("Home_scene",true,false) if is_instance_valid(content) else null
		if tile!=null:tile.zh=HomeScenePack.selected_name();tile.queue_redraw())
	return picker

func _scene_credits() -> void:
	var info:=_modal("场景来源")
	_text(info,HomeScenePack.source_note(),17)
	var lines:=PackedStringArray()
	for item in HomeScenePack.entries():
		lines.append(str(item.name)+"  ·  "+(HomeScenePack.song_text(item) if item.has("music") else "暂无配乐"))
	_text(info,"\n".join(lines),14,MUTED)
	_text(info,"场景名称与简介沿用原作。3D 场景模型来自 Kenney，材质与环境光来自 Poly Haven（CC0）。",13,MUTED)

func _workshop() -> void:
	_heading("创作工坊","")
	var row:=_hbox(content,24);row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var editor:=_panel(row);editor.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var modes:=_hbox(editor)
	_button(modes,"表单制作",func():_set_work_mode(0);_render(),work_mode!=1)
	_button(modes,"JSON",func():_set_work_mode(1);_render(),work_mode==1)
	if work_mode==1:_json_workshop(editor)
	else:_text_workshop(editor)
	var side:=_vbox(row,18);side.custom_minimum_size.x=340
	_workshop_result(side)
	_workshop_submissions(side)

func _workshop_result(parent: Control) -> void:
	var panel:=_panel(parent)
	_label(panel,"校验结果",22)
	_text(panel,info_text if not info_text.is_empty() else "填写后点击“校验并预览”。",15,GOLD if not last_card_error.is_empty() else MUTED)
	if not draft.is_empty():
		_text(panel,str(draft.get("rules_text","")),15)
		var confirm:=_button(panel,"保存到本地卡库",_confirm_card,true)
		confirm.set_meta("card_action","confirm");confirm.disabled=busy
	if not last_card_error.is_empty():
		_button(panel,"把报错发到 Issue  ↗",_report_card_error)

func _workshop_submissions(parent: Control) -> void:
	var panel:=_panel(parent);panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_label(panel,"我做的卡",22)
	var author:=_line(panel,str(store.settings.player_name),"提交署名")
	author.max_length=64
	author.text_changed.connect(func(value):store.settings.player_name=value.strip_edges();store.save_profile())
	_text(panel,"勾选卡牌打成卡包提交。提交前请先用这些卡组牌试玩。",13,MUTED)
	var mine:=store.cards.filter(func(record):return bool(record.get("local_only",false)))
	for id in pack_selection.keys():
		if not mine.any(func(record):return str(record.card_id)==str(id)):pack_selection.erase(id)
	var actions:=_hbox(panel,8)
	_button(actions,"导入卡包",_open_pack_import)
	var pack_button:=_button(actions,"打包提交（%d）" % pack_selection.size(),_pack_dialog,true)
	pack_button.disabled=pack_selection.is_empty()
	var scroll:=ScrollContainer.new();scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;panel.add_child(scroll)
	var list:=_vbox(scroll,8);list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if mine.is_empty():_text(list,"保存后的卡牌会出现在这里，可以打包提交到 GitHub。",14,MUTED)
	for record in mine:
		var check:=CheckButton.new()
		check.text=str(record.definition.name)
		check.button_pressed=pack_selection.has(str(record.card_id))
		check.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		check.toggled.connect(func(enabled):
			if enabled and pack_selection.size()>=PACK_MAX_CARDS:
				check.set_pressed_no_signal(false)
				_notify("一个卡包最多 %d 张卡。" % PACK_MAX_CARDS)
				return
			if enabled:pack_selection[str(record.card_id)]=true
			else:pack_selection.erase(str(record.card_id))
			pack_button.text="打包提交（%d）" % pack_selection.size()
			pack_button.disabled=pack_selection.is_empty()
		)
		list.add_child(check)

func _pack_records() -> Array:
	return store.cards.filter(func(record):return bool(record.get("local_only",false)) and pack_selection.has(str(record.card_id)))

## Names, art and a self-declared local test, then the pack is exported for upload.
func _pack_dialog() -> void:
	var records:=_pack_records()
	if records.is_empty():return
	var panel:=_modal("打包提交")
	var name_line:=_line(panel,"","卡包名称（1 至 32 字）")
	name_line.max_length=32
	var description:=_editor(panel,"","卡包简介（可选，最多 300 字）",90)
	var arts:={}
	_label(panel,"卡牌（%d 张）" % records.size(),18)
	for record in records:
		var row:=_hbox(panel,8)
		var title:=_label(row,str(record.definition.name),15);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var art_label:=_label(row,"无卡面",13,MUTED)
		_button(row,"选择 PNG 卡面",func():_pick_pack_art(func(path):
			arts[str(record.card_id)]=path
			art_label.text=path.get_file()
		))
	var tested:=CheckButton.new()
	tested.text="我已经用这些卡组牌试玩过，效果符合预期"
	panel.add_child(tested)
	var submit:=_button(panel,"生成卡包并打开提交页面",func():
		_export_pack(records,name_line.text.strip_edges(),description.text.strip_edges(),arts)
	,true)
	submit.disabled=true
	var refresh:=func():submit.disabled=not tested.button_pressed or name_line.text.strip_edges().is_empty()
	tested.toggled.connect(func(_on):refresh.call())
	name_line.text_changed.connect(func(_text):refresh.call())

func _pick_pack_art(chosen: Callable) -> void:
	var dialog:=FileDialog.new()
	dialog.access=FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters=PackedStringArray(["*.png ; PNG 卡面"])
	add_child(dialog)
	dialog.file_selected.connect(func(path):
		var problem:=_pack_art_problem(path)
		if problem.is_empty():chosen.call(path)
		else:_notify(problem)
		dialog.queue_free()
	)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(850,600))

## The same limits CI applies, so a pack that leaves the game is not rejected for its art.
func _pack_art_problem(path: String) -> String:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return "无法读取卡面文件。"
	var size:=file.get_length()
	var header:=file.get_buffer(8)
	file.close()
	if size>PACK_MAX_PNG:return "卡面不能超过 2 MiB。"
	if header!=PackedByteArray([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a]):return "卡面必须是 PNG。"
	var image:=Image.load_from_file(path)
	if image==null or image.get_width()<1 or image.get_width()>1024 or image.get_height()<1 or image.get_height()>1024:return "卡面边长需在 1 至 1024 像素之间。"
	return ""

## Builds pack-<hash>.pack.json exactly as tools/library/submission.mjs checks it; the hash covers the card hashes in order.
func _build_pack(records: Array, pack_name: String, pack_description: String) -> Dictionary:
	if pack_name.is_empty() or pack_name.length()>32:return {"error":"卡包名称需为 1 至 32 个字符。"}
	if pack_description.length()>300:return {"error":"卡包简介最多 300 个字符。"}
	if records.is_empty() or records.size()>PACK_MAX_CARDS:return {"error":"卡包需要包含 1 至 %d 张卡。" % PACK_MAX_CARDS}
	var entries:=[]
	var names:={}
	for record in records:
		var compiled:=store.compile_record(record)
		if not compiled.get("ok",false):return {"error":"《%s》无法编译：%s" % [record.definition.name,str(compiled.get("error",""))],"definition":record.definition}
		if names.has(str(record.definition.name)):return {"error":"卡包里有两张卡都叫《%s》。" % record.definition.name}
		names[str(record.definition.name)]=true
		entries.append({"definition":record.definition,"definition_hash":str(compiled.definition_hash)})
	var hashes:=entries.map(func(entry):return entry.definition_hash)
	var digest:String=CardRuntime.sha(hashes)
	var author:=str(store.settings.player_name).strip_edges()
	var pack:={"format":PACK_FORMAT,"game_version":ClientUpdate.current_version,"author":author if not author.is_empty() else "指挥官","name":pack_name,"cards":entries}
	if not pack_description.is_empty():pack["description"]=pack_description
	return {"pack":pack,"digest":digest,"file":"pack-%s.pack.json" % digest.left(12),"text":JSON.stringify(pack)}

func _pack_art_file(digest: String, definition_hash: String) -> String:
	return "pack-%s-%s.png" % [digest.left(12),definition_hash.left(12)]

func _export_pack(records: Array, pack_name: String, pack_description: String, arts: Dictionary) -> void:
	var built:=_build_pack(records,pack_name,pack_description)
	if built.has("error"):
		if built.has("definition"):_open_issue("[报错] 卡包无法生成",built.error,JSON.stringify(built.definition))
		else:_notify(built.error)
		return
	if mobile:
		# Phones cannot hand an app-private folder to the browser, so the pack text goes through the clipboard instead.
		var url:String=AppStore.GITHUB_REPO+"/new/main/submissions/inbox?filename="+built.file
		var filled:String=url+"&value="+str(built.text).uri_encode()
		if filled.length()<=GITHUB_URL_LIMIT:url=filled
		else:
			DisplayServer.clipboard_set(built.text)
			_notify("卡包内容已复制，请粘贴到打开的页面。")
		if not arts.is_empty():_notify("手机端暂不支持上传卡面，卡面请在电脑上补充。")
		_close_modal()
		if OS.shell_open(url)!=OK:_notify("无法打开浏览器，请访问 "+AppStore.GITHUB_REPO)
		return
	var folder:=ProjectSettings.globalize_path("user://packs").path_join(built.file.trim_suffix(".pack.json"))
	DirAccess.make_dir_recursive_absolute(folder)
	for old in DirAccess.get_files_at(folder):DirAccess.remove_absolute(folder.path_join(old))
	var out:=FileAccess.open(folder.path_join(built.file),FileAccess.WRITE)
	if out==null:
		_notify("无法写入卡包文件夹。")
		return
	out.store_string(built.text)
	out.close()
	for record in records:
		var source:=str(arts.get(str(record.card_id),""))
		if source.is_empty():continue
		var definition_hash:=str(built.pack.cards[records.find(record)].definition_hash)
		var bytes:=FileAccess.get_file_as_bytes(source)
		var art_out:=FileAccess.open(folder.path_join(_pack_art_file(built.digest,definition_hash)),FileAccess.WRITE)
		if art_out==null or bytes.is_empty():
			_notify("无法复制卡面：%s" % source.get_file())
			return
		art_out.store_buffer(bytes)
		art_out.close()
	_close_modal()
	var done:=_modal("卡包已生成")
	_text(done,"卡包《%s》共 %d 张卡，已保存到：\n%s" % [pack_name,records.size(),folder],15)
	_text(done,"1. 在打开的 GitHub 页面登录，把文件夹里的全部文件拖进网页。\n2. 选择 Propose changes，再点 Create pull request。\n3. 校验结果会出现在 PR 下方，失败时会自动开 Issue 说明原因。",14,MUTED)
	_button(done,"打开卡包文件夹",func():OS.shell_open(folder))
	_button(done,"打开 GitHub 上传页面  ↗",func():OS.shell_open(AppStore.GITHUB_REPO+"/upload/main/submissions/inbox"),true)
	OS.shell_open(folder)
	OS.shell_open(AppStore.GITHUB_REPO+"/upload/main/submissions/inbox")

func _open_pack_import() -> void:
	var dialog:=FileDialog.new()
	dialog.access=FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters=PackedStringArray(["*.pack.json ; 巢战卡包"])
	add_child(dialog)
	dialog.file_selected.connect(func(path):
		dialog.queue_free()
		_import_pack(path)
	)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(850,600))

## Imports every card of a pack as local cards, so the author (or a tester) can build a deck and play it.
func _import_pack(path: String) -> void:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:
		_notify("无法读取卡包文件。")
		return
	if file.get_length()>PACK_IMPORT_LIMIT:
		_notify("卡包文件不能超过 1 MiB。")
		return
	var parsed:Dictionary=CardRuntime.parse_json(file.get_as_text(),PACK_IMPORT_LIMIT)
	if not parsed.ok or not parsed.value is Dictionary or parsed.value.get("format")!=PACK_FORMAT or not parsed.value.get("cards") is Array:
		_notify("这不是巢战卡包文件。")
		return
	var imported:=0
	var failed:=PackedStringArray()
	var effects:=CardEffectCache.import_beside(path)
	for entry in parsed.value.cards:
		if not entry is Dictionary or not entry.get("definition") is Dictionary:continue
		var made:Dictionary=await store.create_draft(entry.definition)
		var saved:Dictionary=await store.confirm_draft(made.draft) if made.get("ok",false) else made
		if saved.get("ok",false):imported+=1
		else:failed.append("%s：%s" % [str(entry.definition.get("name","?")),str(saved.get("error",""))])
	_notify("已导入 %d 张卡到本地卡库%s%s。" % [imported,"（含 %d 个自定义特效）" % effects if effects>0 else "","，%d 张失败：%s" % [failed.size(),"；".join(failed)] if not failed.is_empty() else ""])
	_render()

func _report_card_error() -> void:
	_open_issue("[报错] 卡牌校验失败",last_card_error,json_text if work_mode==1 else JSON.stringify(_basic_card_definition()))

func _open_issue(title: String, details: String, card: String) -> void:
	var base:=AppStore.GITHUB_REPO+"/issues/new?template=bug.yml&title="+title.uri_encode()+"&version="+str(ClientUpdate.current_version).uri_encode()+"&details="+details.uri_encode()
	var url:=base+"&card="+card.uri_encode()
	if url.length()>GITHUB_URL_LIMIT:
		url=base
		DisplayServer.clipboard_set(card)
		_notify("卡牌 JSON 较长，已复制。请粘贴到 Issue 的卡牌栏。")
	if OS.shell_open(url)!=OK:_notify("无法打开浏览器，请访问 "+AppStore.GITHUB_REPO)

func _text_workshop(parent: Control) -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var form := _vbox(scroll, 10)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title_row := _hbox(form)
	var name_field := _line(title_row, str(manual.name), "卡牌名称")
	name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_field.text_changed.connect(func(value): _edit_manual("name", value))
	var kind_field := _option(title_row, ["步兵", "坦克", "炮兵", "战斗机", "轰炸机", "指令"], int(manual.kind))
	kind_field.item_selected.connect(func(index): _edit_manual("kind", index); _render())
	_creator_identity_row(form)
	var numbers := _hbox(form)
	_number_field(numbers, "部署费", "cost", 1, 12)
	if int(manual.kind) != 5:
		_number_field(numbers, "行动费", "operation_cost", 0, 4)
		_number_field(numbers, "攻击", "attack", 0, 20)
		_number_field(numbers, "防御", "health", 1, 20)
	var keyword_row := _hbox(form)
	_label(keyword_row, "词条", 18, GOLD)
	_spacer(keyword_row)
	_button(keyword_row, "选择已有词条", _choose_card_keywords)
	if store.model_configured: _button(keyword_row, "创建新词条", func(): _navigate("keywords"))
	var names: Array[String] = []
	for ref in creator_keywords.values():
		for definition in store.keyword_definitions:
			if definition.id == ref.id and int(definition.version) == int(ref.version):
				var suffix := ""
				for value in ref.params.values(): suffix += " " + str(value)
				names.append(str(definition.name) + suffix)
	_text(form, " · ".join(names) if not names.is_empty() else "未选择词条", 15, MUTED)
	var effects_header := _hbox(form)
	_label(effects_header, "效果组合", 18, GOLD)
	_spacer(effects_header)
	_button(effects_header, "＋ 添加效果", _add_creator_effect).disabled = creator_effects.size() >= 12
	for index in creator_effects.size(): _creator_effect_row(form, index)
	if store.model_configured:
		_label(form, "其他机制（可选）", 18, GOLD)
		var editor := _editor(form, source_text, "已有词条和效果组合即可完成的卡牌，留空直接预览。\n还有其他机制时，在这里描述，交给 DeepSeek 完善。", 104)
		editor.text_changed.connect(func():
			if source_text != editor.text:
				source_text = editor.text
				_invalidate_card_editor()
		)
		_text(form, "基础数值由你填写；DeepSeek 只理解词条和附加效果，细节不清楚时会继续询问。", 12, MUTED)
	else:
		_text(form, "更复杂的效果可切换到 JSON 编写；需要新机制时发 Issue。", 13, MUTED)
	if not questions.is_empty():
		_label(form, "补充效果细节", 20, GOLD)
		_questions_ui(form, questions, answers)
		var submit := _button(form, "提交回答，继续完善", _answer_card, true)
		submit.set_meta("card_action", "answers")
		submit.disabled = busy
	if not card_proposals.is_empty():
		_label(form, "先登记新词条", 19, GOLD)
		for candidate in card_proposals:
			_text(form, "%s — %s" % [candidate.get("name", "新词条"), candidate.get("requested_behavior", "")], 14)
		_button(form, "转到词条登记", _register_card_keyword)
	var buttons := _hbox(parent)
	var generate := _button(buttons, "正在处理…" if busy else ("校验并预览" if source_text.strip_edges().is_empty() else "完善效果并预览"), _generate_card, true)
	generate.set_meta("card_action", "generate")
	generate.disabled = busy
	if busy: _button(buttons, "取消", _cancel_generation)

func _add_creator_effect() -> void:
	if creator_effects.size() >= 12: return
	creator_effects.append({"trigger":"on_play", "op":"draw", "amount":1})
	_invalidate_card_editor()
	_render()

func _creator_effect_row(parent: Control, index: int) -> void:
	var item: Dictionary = creator_effects[index]
	var row := _hbox(parent, 6)
	var triggers := ["on_play", "own_turn_start", "own_turn_end", "on_death"]
	var trigger := _option(row, ["打出时" if int(manual.kind) == 5 else "部署时", "己方回合开始", "己方回合结束", "被消灭时"], triggers.find(item.trigger))
	trigger.disabled = int(manual.kind) == 5
	trigger.item_selected.connect(func(value): _edit_creator_effect(index, "trigger", triggers[value]))
	var operations := ["draw", "heal", "damage", "gain_kredits"]
	var operation := _option(row, ["抽 X 张牌", "总部回复 X 点", "敌方总部受到 X 点伤害", "获得 X 点指挥点"], operations.find(item.op))
	operation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	operation.item_selected.connect(func(value):
		_edit_creator_effect(index, "op", operations[value])
		_edit_creator_effect(index, "amount", mini(int(item.amount), _effect_maximum(operations[value])))
		_render()
	)
	var amount := SpinBox.new()
	amount.min_value = 1
	amount.max_value = _effect_maximum(str(item.op))
	amount.value = int(item.amount)
	amount.custom_minimum_size.x = 78
	amount.value_changed.connect(func(value): _edit_creator_effect(index, "amount", int(value)))
	row.add_child(amount)
	_button(row, "×", func(): creator_effects.remove_at(index); _invalidate_card_editor(); _render())

func _edit_creator_effect(index: int, field: String, value: Variant) -> void:
	if index < 0 or index >= creator_effects.size() or creator_effects[index].get(field) == value: return
	creator_effects[index][field] = value
	_invalidate_card_editor()

func _effect_maximum(operation: String) -> int:
	return 3 if operation in ["draw", "gain_kredits"] else 10

func _creator_abilities() -> Array:
	var grouped: Dictionary = {}
	for item in creator_effects:
		var trigger: String = "on_play" if int(manual.kind) == 5 else str(item.trigger)
		if not grouped.has(trigger): grouped[trigger] = []
		var effect := {"op":str(item.op), "amount":int(item.amount)}
		match str(item.op):
			"draw": effect["player"] = "owner"
			"heal": effect["target"] = "own_hq"
			"damage": effect["target"] = "enemy_hq"
		grouped[trigger].append(effect)
	var result: Array = []
	for trigger in grouped:
		var effects: Array = grouped[trigger]
		for offset in range(0, effects.size(), 4): result.append({"trigger":trigger,"effects":effects.slice(offset, mini(offset + 4, effects.size()))})
	return result

func _choose_card_keywords() -> void:
	var panel := _modal("选择已登记词条")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(650, 380)
	panel.add_child(scroll)
	var list := _vbox(scroll, 12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var latest: Dictionary = {}
	for definition in store.keyword_definitions:
		if not latest.has(definition.id) or int(definition.version) > int(latest[definition.id].version): latest[definition.id] = definition
	var choices: Dictionary = {}
	for definition in store.keyword_definitions:
		var definition_key := "%s@%d" % [definition.id, int(definition.version)]
		if int(definition.version) == int(latest[definition.id].version) or creator_keywords.has(definition_key): choices[definition_key] = definition
	for definition in choices.values():
		var key := "%s@%d" % [definition.id, int(definition.version)]
		var row := _hbox(list)
		var check := CheckButton.new()
		check.text = str(definition.name) + (" · v%d" % int(definition.version) if int(definition.version) != int(latest[definition.id].version) else "")
		check.tooltip_text = str(definition.description)
		check.button_pressed = creator_keywords.has(key)
		check.disabled = not _keyword_fits_card(definition)
		row.add_child(check)
		var parameters: Dictionary = creator_keywords.get(key, {}).get("params", {}).duplicate(true)
		for parameter in definition.parameters:
			var limits: Dictionary = definition.parameters[parameter]
			if not parameters.has(parameter): parameters[parameter] = int(limits.minimum)
			var label := _label(row, parameter, 13, MUTED)
			label.tooltip_text = str(definition.description)
			var spin := SpinBox.new()
			spin.min_value = int(limits.minimum)
			spin.max_value = int(limits.maximum)
			spin.value = int(parameters[parameter])
			spin.value_changed.connect(func(value):
				parameters[parameter] = int(value)
				if creator_keywords.has(key): creator_keywords[key].params = parameters.duplicate(true); _invalidate_card_editor()
			)
			row.add_child(spin)
		check.toggled.connect(func(enabled):
			if enabled:
				for existing in creator_keywords.keys():
					if creator_keywords[existing].id == definition.id: creator_keywords.erase(existing)
				creator_keywords[key] = {"id":definition.id,"version":int(definition.version),"params":parameters.duplicate(true)}
			else: creator_keywords.erase(key)
			_invalidate_card_editor()
			if enabled: call_deferred("_choose_card_keywords")
		)
		_text(list, str(definition.description), 13, MUTED)
	_button(panel, "完成", func(): _close_modal(); _render(), true)

func _keyword_fits_card(definition: Dictionary) -> bool:
	if int(manual.kind) != 5: return true
	var implementation: Dictionary = definition.get("implementation", {})
	if implementation.get("kind", "") == "builtin": return false
	for ability in implementation.get("abilities", []):
		if ability.get("trigger", "") != "on_play": return false
		for effect in ability.get("effects", []):
			if effect.get("target", "") == "self": return false
	return true

func _card_blueprint() -> Dictionary:
	var classes := ["infantry", "tank", "artillery", "fighter", "bomber", "order"]
	var kind: String = classes[int(manual.kind)]
	var blueprint := {"kind":"order" if kind == "order" else "unit", "unit_class":null if kind == "order" else kind, "cost":int(manual.cost), "operation_cost":0 if kind == "order" else int(manual.operation_cost), "attack":0 if kind == "order" else int(manual.attack), "health":0 if kind == "order" else int(manual.health), "keywords":creator_keywords.values().duplicate(true)}
	if not str(manual.name).strip_edges().is_empty(): blueprint["name"] = str(manual.name).strip_edges()
	if not creator_effects.is_empty(): blueprint["abilities"] = _creator_abilities()
	return blueprint

func _basic_card_definition() -> Dictionary:
	var definition := _card_blueprint()
	definition["name"] = str(manual.name).strip_edges()
	definition.merge({"schema_version":"1.0.0", "ruleset_version":"frontline-1", "flavor_text":"", "abilities":_creator_abilities(), "tokens":[], "play_target":null, "appearance":{"emblem":"order" if definition.kind == "order" else definition.unit_class}})
	definition["rarity"] = str(manual.get("rarity", "standard"))
	if not str(manual.get("faction_id", "")).is_empty(): definition["faction_id"] = str(manual.faction_id)
	if not str(manual.get("sin", "")).is_empty(): definition["sin"] = str(manual.sin)
	return definition

func _creator_identity_row(form: Control) -> void:
	var row := _hbox(form)
	var rarity := _option(row, ["普通", "限定", "特殊", "精英", "异想体"], maxi(0, RARITIES.find(str(manual.get("rarity", "standard")))))
	rarity.item_selected.connect(func(index): _edit_manual("rarity", RARITIES[index]))
	var faction_ids := [""]
	var faction_names := ["无阵营"]
	for id in store.factions:
		if bool(store.factions[id].get("archived", false)): continue
		faction_ids.append(id)
		faction_names.append(str(store.factions[id].name))
	var faction := _option(row, faction_names, maxi(0, faction_ids.find(str(manual.get("faction_id", "")))))
	faction.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	faction.item_selected.connect(func(index): _edit_manual("faction_id", faction_ids[index]))
	var sin_ids := [""]
	var sin_names := ["无罪孽"]
	for entry in SinCatalog.ENTRIES:
		sin_ids.append(entry.id)
		sin_names.append(entry.name)
	var sin_choice := _option(row, sin_names, maxi(0, sin_ids.find(str(manual.get("sin", "")))))
	sin_choice.item_selected.connect(func(index): _edit_manual("sin", sin_ids[index]))

func _manual_workshop(parent: Control) -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var form := _vbox(scroll, 10)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_field := _line(form, str(manual.name), "卡牌名称（必填）")
	name_field.text_changed.connect(func(value): _edit_manual("name", value))
	var types := _option(form, ["步兵", "坦克", "炮兵", "战斗机", "轰炸机", "指令"], int(manual.kind))
	types.item_selected.connect(func(index): _edit_manual("kind", index))
	var numbers := _hbox(form)
	_number_field(numbers, "部署费用", "cost", 1, 12)
	_number_field(numbers, "行动费用", "operation_cost", 0, 4)
	_number_field(numbers, "攻击", "attack", 0, 20)
	_number_field(numbers, "生命", "health", 1, 20)
	var keywords := _hbox(form)
	for pair in [["blitz","突击"],["guard","守护"]]:
		var key: String = pair[0]
		var check := CheckButton.new()
		check.text = pair[1]
		check.button_pressed = bool(manual[key])
		check.toggled.connect(func(value): _edit_manual(key, value))
		keywords.add_child(check)
	_label(form, "技能", 16, GOLD)
	var effect_row := _hbox(form)
	var trigger := _option(effect_row, ["部署时", "己方回合开始", "己方回合结束", "死亡时"], int(manual.trigger))
	trigger.item_selected.connect(func(index): _edit_manual("trigger", index))
	var effect := _option(effect_row, ["无技能", "对一个敌军单位造成伤害", "对敌方总部造成伤害", "抽牌", "恢复己方总部生命", "获得当前资源", "自身攻击和生命增加"], int(manual.effect))
	effect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	effect.item_selected.connect(func(index): _edit_manual("effect", index))
	_number_field(form, "技能数值（抽牌 / 资源≤3，属性≤5）", "amount", 1, 10)
	_label(form, "其它已登记词条引用（JSON，可选）", 13, MUTED)
	var refs := _editor(form, str(manual.keyword_refs), "[]", 70)
	refs.text_changed.connect(func(): _edit_manual("keyword_refs", refs.text))
	_text(form, "更复杂的多段技能、召唤和目标规则可通过 JSON 导入制作。所有数值由你确认。", 12, MUTED)
	var btn := _button(parent, "校验并预览", _preview_manual, true)
	btn.set_meta("card_action", "preview")
	btn.disabled = busy

func _json_workshop(parent: Control) -> void:
	_text(parent, "粘贴 CardSpec 或 .card.json 导出包。系统会检查字段、效果、参数与独立词条依赖。", 15, MUTED)
	var editor := _editor(parent, json_text, "在这里粘贴你的卡牌 JSON", 350)
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	editor.text_changed.connect(func(): _edit_json(editor.text))
	var actions := _hbox(parent)
	_button(actions, "从文件读取", _open_import_dialog)
	var btn := _button(actions, "校验并预览", _preview_json, true)
	btn.set_meta("card_action", "preview")
	btn.disabled = busy

func _edit_manual(key: String, value: Variant) -> void:
	if manual.get(key) == value:
		return
	manual[key] = value
	if key == "kind":
		if int(value) == 5:
			for effect in creator_effects: effect.trigger = "on_play"
		for ref_key in creator_keywords.keys():
			for definition in store.keyword_definitions:
				if definition.id == creator_keywords[ref_key].id and int(definition.version) == int(creator_keywords[ref_key].version) and not _keyword_fits_card(definition):
					creator_keywords.erase(ref_key)
					break
	_invalidate_card_editor()

func _edit_json(value: String) -> void:
	if json_text == value:
		return
	json_text = value
	_invalidate_card_editor()

func _set_work_mode(value: int) -> void:
	if work_mode == value:
		return
	work_mode = value
	_invalidate_card_editor()

func _invalidate_card_editor() -> void:
	var stale_job := generation_id
	editor_revision += 1
	request_epoch += 1
	busy = false
	draft = {}
	generation = {}
	generation_id = ""
	questions = []
	answers = {}
	card_proposals = []
	last_card_error = ""
	info_text = "输入已修改，请重新生成或预览。"
	_refresh_card_action_buttons()
	# Keep pending_editor_revision unchanged: edited cards must not resume an old keyword-linked task.
	if not stale_job.is_empty():
		store.request("/v1/card-generations/" + stale_job, HTTPClient.METHOD_DELETE)

func _refresh_card_action_buttons() -> void:
	if not is_instance_valid(content):
		return
	for button in content.find_children("*", "BaseButton", true, false):
		match str(button.get_meta("card_action", "")):
			"preview": button.disabled = busy
			"generate":
				button.disabled = busy
				button.text = "正在处理…" if busy else ("校验并预览" if source_text.strip_edges().is_empty() else "完善效果并预览")
			"confirm": button.disabled = busy or draft.is_empty()
			"answers": button.disabled = busy or questions.is_empty()

func _card_request_is_current(epoch: int, revision: int) -> bool:
	if epoch != request_epoch:
		return false
	if revision != editor_revision:
		# Only this request owns busy. A newer epoch must never be cleared by a late result.
		busy = false
		_refresh_card_action_buttons()
		return false
	return true

func _manual_definition() -> Dictionary:
	var classes := ["infantry","tank","artillery","fighter","bomber","order"]
	var kind: String = classes[int(manual.kind)]
	var refs = JSON.parse_string(str(manual.keyword_refs))
	if not refs is Array:
		return {"_error":"其它词条引用必须是 JSON 数组。"}
	var keyword_refs: Array = refs.duplicate(true)
	if manual.blitz:
		keyword_refs.append({"id":"core.blitz","version":1,"params":{}})
	if manual.guard:
		keyword_refs.append({"id":"core.guard","version":1,"params":{}})
	var effects: Array = []
	var target = null
	var amount := int(manual.amount)
	match int(manual.effect):
		1:
			effects.append({"op":"damage","target":"chosen","amount":amount})
			target = {"side":"enemy","row":"any"}
		2: effects.append({"op":"damage","target":"enemy_hq","amount":amount})
		3: effects.append({"op":"draw","player":"owner","amount":amount})
		4: effects.append({"op":"heal","target":"own_hq","amount":amount})
		5: effects.append({"op":"gain_kredits","amount":amount})
		6: effects.append({"op":"modify_stats","target":"self","attack_delta":amount,"health_delta":amount,"duration":"battle"})
	var abilities: Array = []
	if not effects.is_empty():
		abilities.append({"trigger":["on_play","own_turn_start","own_turn_end","on_death"][int(manual.trigger)],"effects":effects})
	return {"schema_version":"1.0.0","ruleset_version":"frontline-1","name":str(manual.name).strip_edges(),"flavor_text":"","kind":"order" if kind == "order" else "unit","unit_class":null if kind == "order" else kind,"cost":int(manual.cost),"operation_cost":0 if kind == "order" else int(manual.operation_cost),"attack":0 if kind == "order" else int(manual.attack),"health":0 if kind == "order" else int(manual.health),"keywords":keyword_refs,"play_target":target,"abilities":abilities,"tokens":[],"appearance":{"emblem":kind}}

func _preview_manual() -> void:
	var definition := _manual_definition()
	if definition.has("_error"):
		_notify(definition._error)
		return
	await _preview_definition(definition)

func _preview_json() -> void:
	var parsed := CardRuntime.parse_json(json_text)
	if not parsed.ok or not parsed.get("value") is Dictionary:
		_card_error(str(parsed.get("error", "JSON 必须是完整对象。")))
		return
	var data: Dictionary = parsed.value
	if data.has("definition") and not data.definition is Dictionary:
		_card_error("导出包 definition 必须是对象。")
		return
	var definition: Dictionary = data.get("definition", data)
	if data.has("definition"):
		if data.size() != 4 or data.get("package_version") != "1" or not data.get("keyword_bindings") is Array or not data.has("definition_hash"):
			_card_error("导出包必须包含 package_version、definition、definition_hash、keyword_bindings 四个字段。")
			return
		var check := CardRuntime.compile_card(definition, store.keyword_definitions)
		if not check.get("ok", false) or CardRuntime.canonical(data.keyword_bindings) != CardRuntime.canonical(check.get("keyword_bindings", [])):
			_card_error("导出包的词条依赖与当前登记版本不匹配。")
			return
	if data.has("definition_hash") and data.definition_hash != CardRuntime.sha(definition):
		_card_error("导出包的哈希与定义不一致。")
		return
	await _preview_definition(definition)

func _card_error(value: String) -> void:
	draft = {}
	info_text = value
	last_card_error = value
	_render()

func _preview_definition(definition: Dictionary) -> void:
	if busy:
		return
	request_epoch += 1
	var epoch := request_epoch
	var revision := editor_revision
	busy = true
	draft = {}
	last_card_error = ""
	info_text = "正在校验规则…"
	_render()
	var result := await store.create_draft(definition.duplicate(true))
	if not _card_request_is_current(epoch, revision):
		return
	busy = false
	if result.ok:
		draft = result.draft
		info_text = "校验通过。确认这张卡牌后，再导入卡库。"
	else:
		draft = {}
		info_text = str(result.error)
		last_card_error = info_text
	if page == "workshop":
		_render()

func _confirm_card() -> void:
	if draft.is_empty() or busy:
		return
	request_epoch += 1
	var epoch := request_epoch
	var revision := editor_revision
	var confirmed_draft := draft.duplicate(true)
	busy = true
	_refresh_card_action_buttons()
	var result := await store.confirm_draft(confirmed_draft)
	if not _card_request_is_current(epoch, revision):
		return
	busy = false
	if result.ok:
		draft = {}
		info_text = "已保存到本地卡库，可以组牌试玩，也可以在右侧提交到 GitHub。"
		_notify(info_text)
	else:
		info_text = str(result.error)
	_render()

func _generate_card() -> void:
	if source_text.strip_edges().is_empty():
		if str(manual.name).strip_edges().is_empty():
			info_text = "请填写卡牌名称。"
			_render()
			return
		await _preview_definition(_basic_card_definition())
		return
	await _start_generation({"request_id":AppStore.uuid(),"editor_revision":editor_revision,"source_text":source_text,"card_blueprint":_card_blueprint(),"clarification_answers":[],"schema_version":"1.0.0","ruleset_version":"frontline-1"})

func _answer_card() -> void:
	var response_answers: Array = []
	for q in questions:
		var answer := str(answers.get(q.id, "")).strip_edges()
		if answer.is_empty():
			_notify("请回答所有待澄清问题。")
			return
		response_answers.append({"question_id":q.id,"answer":answer})
	await _start_generation({"request_id":AppStore.uuid(),"editor_revision":editor_revision,"source_text":source_text,"clarification_answers":response_answers,"parent_generation_id":generation_id,"schema_version":"1.0.0","ruleset_version":"frontline-1"})

func _start_generation(payload: Dictionary) -> void:
	if busy:
		return
	request_epoch += 1
	var epoch := request_epoch
	var rev := editor_revision
	busy = true
	draft = {}
	info_text = "DeepSeek 正在理解你的描述…"
	card_proposals = []
	questions = []
	answers = {}
	_render()
	var result := await store.request("/v1/card-generations", HTTPClient.METHOD_POST, payload)
	if not _card_request_is_current(epoch, rev):
		if result.ok and not str(result.data.get("generation_id", "")).is_empty():
			store.request("/v1/card-generations/" + str(result.data.generation_id), HTTPClient.METHOD_DELETE)
		return
	if not result.ok:
		busy = false
		info_text = str(result.error)
		_render()
		return
	generation_id = str(result.data.get("generation_id", ""))
	await _poll_card_job(generation_id, epoch, rev)

func _poll_card_job(id: String, epoch: int, rev: int) -> void:
	if not _card_request_is_current(epoch, rev):
		return
	generation_id = id
	for attempt in range(48):
		await get_tree().create_timer(1.0 if attempt == 0 else 2.0).timeout
		if not _card_request_is_current(epoch, rev):
			return
		var result := await store.request("/v1/card-generations/" + id)
		if not _card_request_is_current(epoch, rev):
			return
		if not result.ok:
			busy = false
			info_text = str(result.error)
			if page == "workshop": _render()
			return
		generation = result.data
		var status := str(generation.get("status", ""))
		if status in ["queued", "running"]:
			continue
		busy = false
		questions = []
		answers = {}
		var value: Dictionary = generation.get("result", {})
		match status:
			"ready":
				draft = value
				info_text = "生成完成，请检查规则后确认。"
			"needs_clarification":
				questions = value.get("questions", generation.get("questions", []))
				info_text = "模型还需要一些细节。你的原始描述与前面的回答都会保留。"
			"needs_keyword_registration":
				card_proposals = value.get("proposals", [])
				info_text = "请先登记新词条，再继续生成这张卡牌。"
			"unsupported":
				info_text = "当前规则暂不支持：" + "；".join(value.get("reasons", []))
			_:
				var error = generation.get("error", {})
				info_text = str(error.get("message", "生成未完成，请保留描述后重试。")) if error is Dictionary else str(error)
		if page == "workshop": _render()
		return
	if _card_request_is_current(epoch, rev):
		busy = false
		info_text = "等待生成超时。任务记录仍保留，可取消后重试。"
		if page == "workshop": _render()

func _cancel_generation() -> void:
	request_epoch += 1
	busy = false
	draft = {}
	questions = []
	answers = {}
	card_proposals = []
	if not generation_id.is_empty():
		store.request("/v1/card-generations/" + generation_id, HTTPClient.METHOD_DELETE)
	generation_id = ""
	info_text = "生成已取消，输入内容已保留。"
	_render()

func _register_card_keyword() -> void:
	if card_proposals.is_empty(): return
	var first: Dictionary = {}
	for candidate in card_proposals:
		var registered := false
		for keyword in store.keyword_definitions:
			if keyword.get("name", "") == candidate.get("name", "") or candidate.get("name", "") in keyword.get("aliases", []): registered = true
		if not registered:
			first = candidate
			break
	if first.is_empty():
		await _resume_pending_card()
		return
	keyword_source = str(first.get("name", "")) + "：" + str(first.get("requested_behavior", ""))
	pending_generation_id = generation_id
	pending_source = source_text
	pending_editor_revision = editor_revision
	proposal = {}
	_navigate("keywords")

func _questions_ui(parent: Control, question_list: Array, target: Dictionary) -> void:
	for q in question_list:
		_text(parent, str(q.get("question", "")), 15, CREAM)
		var id: String = q.get("id", "")
		var answer := _line(parent, str(target.get(id, "")), "输入你的回答，也可选择下方选项")
		answer.text_changed.connect(func(value): target[id] = value)
		var choices: Array = q.get("options", [])
		if not choices.is_empty():
			var row := _hbox(parent, 6)
			for option in choices:
				var value := str(option)
				var b := _button(row, value, func(): answer.text = value; target[id] = value)
				b.add_theme_font_size_override("font_size", 12)

func _library() -> void:
	var heading := _hbox(content)
	library_count = _label(heading, "", 13, ChaoUI.INK_MUTED)
	library_count.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	_spacer(heading)
	_button(heading, "我的牌组", _saved_decks_dialog).name = "SavedDecksButton"
	_button(heading, "新建牌组", _new_deck_dialog).name = "NewDeckButton"
	var filters_scroll:=ScrollContainer.new();filters_scroll.name="FilterDock"
	filters_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;filters_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	filters_scroll.custom_minimum_size.y=50;content.add_child(filters_scroll)
	var tools:=_hbox(filters_scroll,6);tools.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tools.name="LibraryFilters"
	var search := _line(tools, library_filter, "搜索")
	search.name = "LibrarySearch"
	search.custom_minimum_size.x = 150
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(func(value): library_filter=value; _populate_library())
	var kinds := ["", "infantry", "tank", "artillery", "fighter", "bomber", "order", "counter", "field", "hq"]
	var types := _option(tools, ["全部类型", "步兵", "坦克", "炮兵", "战斗机", "轰炸机", "指令", "反制", "场地", "总部"], kinds.find(library_kind))
	types.name = "LibraryTypeFilter"
	types.fit_to_longest_item = false
	types.custom_minimum_size.x = 120
	types.item_selected.connect(func(index): library_kind=kinds[index]; _populate_library())
	var sins: Array = ["", "none"] + SinCatalog.IDS
	var sin_names: Array = ["全部罪孽", "未选择罪孽"] + SinCatalog.ENTRIES.map(func(e): return e.name)
	var sin_picker := _option(tools, sin_names, maxi(0,sins.find(library_sin)))
	sin_picker.name = "LibrarySinFilter"
	sin_picker.fit_to_longest_item = false
	sin_picker.custom_minimum_size.x = 120
	sin_picker.item_selected.connect(func(index): library_sin=sins[index]; _populate_library())
	library_faction_picker = _option(tools, ["全部阵营"], 0)
	# Factions are no longer part of deck building: the filter stays hidden and unset.
	library_faction_picker.visible = false
	library_faction = ""
	library_faction_picker.name = "LibraryFactionFilter"
	library_faction_picker.fit_to_longest_item = false
	library_faction_picker.custom_minimum_size.x = 150
	library_faction_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	library_faction_picker.size_flags_stretch_ratio = 0.5
	library_faction_picker.clip_text = true
	library_faction_entries = []
	_update_library_factions()
	library_faction_picker.item_selected.connect(func(index): library_faction = str(library_faction_picker.get_item_metadata(index)); _populate_library())
	var test_toggle := CheckButton.new()
	test_toggle.name = "LibraryTestToggle"
	test_toggle.text = "测试"
	test_toggle.tooltip_text = "显示测试阵营与无阵营的卡牌。测试阵营的卡不受主副罪孽与阵营类别限制。"
	test_toggle.button_pressed = library_show_test
	tools.add_child(test_toggle)
	test_toggle.toggled.connect(func(on):
		library_show_test = on
		library_faction_entries = []
		_update_library_factions()
		_populate_library())
	var rarities := [""]+DeckRules.RARITIES
	var rarity := _option(tools, ["全部稀有度", "普通 · 4", "限定 · 3", "特殊 · 2", "精英 · 1", "异想体 · 1"], rarities.find(library_rarity))
	rarity.name = "LibraryRarityFilter"
	rarity.fit_to_longest_item = false
	rarity.custom_minimum_size.x = 130
	rarity.item_selected.connect(func(index): library_rarity=rarities[index]; _populate_library())
	var series_values: Array = [0]+CardSeries.options(store.latest_cards(),store.series_catalog())
	var series_picker := _option(tools,["全部卡包"]+series_values.slice(1).map(func(n):return CardSeries.label(n,store.series_catalog())),maxi(0,series_values.find(library_series)))
	series_picker.name = "LibrarySeriesFilter"
	series_picker.fit_to_longest_item = false
	series_picker.custom_minimum_size.x = 100
	for index in series_values.size(): series_picker.set_item_metadata(index,series_values[index])
	series_picker.item_selected.connect(func(index): library_series=int(series_picker.get_item_metadata(index)); _populate_library())
	var costs: Array = ["全部费用"]
	for fee in range(1,21): costs.append("%d K" % fee)
	var cost_filter := _option(tools, costs, maxi(0,library_cost))
	cost_filter.name = "LibraryCostFilter"
	cost_filter.fit_to_longest_item = false
	cost_filter.custom_minimum_size.x = 120
	cost_filter.item_selected.connect(func(index): library_cost=index if index>0 else -1; _populate_library())
	library_deck_bar = null
	if not mobile:
		library_deck_bar = _hbox(content, 8)
		library_deck_bar.name = "LibraryDeckBar"
		var bar_title := _button(library_deck_bar, store.deck_name, _save_deck_dialog)
		bar_title.name = "BarDeckTitle"; bar_title.tooltip_text = "命名与保存"; bar_title.add_theme_font_size_override("font_size", 18)
		_label(library_deck_bar, "", 18, GOLD).name = "BarDeckCount"
		_button(library_deck_bar, "主、副罪孽", _deck_sins_dialog).name = "BarDeckSins"
		_button(library_deck_bar, "总部", _headquarters_dialog).name = "BarDeckHq"
		var bar_status := _label(library_deck_bar, "", 12, MUTED)
		bar_status.name = "BarDeckStatus"; bar_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; bar_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_button(library_deck_bar, "保存", _save_deck_dialog, true)
		_button(library_deck_bar, "导入", func(): _deck_browser(false))
		_button(library_deck_bar, "导出", func(): _export_deck_dialog(store.export_current_deck(), store.deck_name))
	var row := _hbox(content,20)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	library_focus = ""
	if not mobile:
		library_detail = _panel(row)
		library_detail.name = "LibraryDetail"
		library_detail.custom_minimum_size.x = 300
		_library_show_detail("")
	library_drop = DeckDropScript.new()
	library_drop.name = "LibraryDrop"
	library_drop.accepted_type = "deck_remove"
	library_drop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	library_drop.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	library_drop.card_dropped.connect(func(id): store.remove_from_deck(id))
	row.add_child(library_drop)
	var shelf := _vbox(library_drop, 14)
	shelf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	library_scroll = ScrollContainer.new()
	library_scroll.name = "LibraryShelf"
	library_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if mobile else ScrollContainer.SCROLL_MODE_AUTO
	if not mobile:
		library_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		library_scroll.gui_input.connect(_library_shelf_wheel)
		library_scroll_target = 0.0
		library_pan = {}
		library_pan_velocity = 0.0
	library_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	library_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shelf.add_child(library_scroll)
	library_grid = GridContainer.new()
	library_grid.columns = 4
	library_grid.add_theme_constant_override("h_separation", 20)
	library_grid.add_theme_constant_override("v_separation", 24)
	library_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL if mobile else Control.SIZE_SHRINK_BEGIN
	library_scroll.add_child(library_grid)
	library_scroll.resized.connect(_fit_library_grid)
	library_card_nodes.clear()
	_populate_library()
	deck_drop = DeckDropScript.new()
	deck_drop.name = "DeckDrop"
	deck_drop.custom_minimum_size.x=302 if size.x<1320 else 320
	deck_drop.add_theme_stylebox_override("panel", ChaoUI.style(Color("141414ed"),Color("adadad33"),12,16))
	deck_drop.card_dropped.connect(_library_add_card)
	row.add_child(deck_drop)
	deck_drop.visible = mobile
	var side := _vbox(deck_drop,12)
	_label(side,"当前构筑",10,MUTED)
	var deck_header := _hbox(side)
	var title := _button(deck_header, store.deck_name, _save_deck_dialog)
	library_deck_title = title
	title.flat = true
	title.clip_text = true
	title.alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 19)
	title.tooltip_text = "命名与保存"
	library_deck_count = _label(deck_header, "%02d / 40" % store.deck_ids.size(), 17, GOLD)
	_button(side, "主、副罪孽", _deck_sins_dialog).name="DeckSinsButton"
	var faction_button := _button(side, "阵营 · 不限", _deck_faction_dialog)
	faction_button.visible = false
	faction_button.name = "DeckFactionButton"
	faction_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	faction_button.clip_text = true
	var rules_status := _label(side, "", 12, MUTED)
	rules_status.name="DeckRulesStatus"
	rules_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var progress:=ProgressBar.new();progress.name="DeckProgress";progress.max_value=40;progress.value=store.deck_ids.size();progress.show_percentage=false;progress.custom_minimum_size.y=3;side.add_child(progress)
	library_curve=preload("res://scripts/ui/deck_curve.gd").new();side.add_child(library_curve)
	library_headquarters = _button(side,"总部 · 默认",_headquarters_dialog)
	library_headquarters.alignment=HORIZONTAL_ALIGNMENT_LEFT
	library_headquarters.clip_text=true
	deck_scroll = ScrollContainer.new()
	deck_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	deck_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(deck_scroll)
	library_deck_list = _vbox(deck_scroll, 2)
	library_deck_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	library_deck_nodes.clear()
	_update_library_deck()
	var actions := _hbox(side, 6)
	_button(actions, "保存", _save_deck_dialog,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(actions, "导入", func(): _deck_browser(false)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(actions, "导出", func(): _export_deck_dialog(store.export_current_deck(), store.deck_name)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck_drop.forward_children()
	library_restoring = true
	_restore_library_scroll(library_scroll, deck_scroll)

## Columns and card width so the cards fill the shelf edge to edge (cards between 176 and 236 px wide).
func _fit_library_grid() -> void:
	if not is_instance_valid(library_grid) or not is_instance_valid(library_scroll): return
	if not mobile:
		_fit_library_rows()
		return
	var gap := 20.0
	var room := library_scroll.size.x - 14.0
	if room <= 0.0: return
	var columns := maxi(1, int((room + gap) / (176.0 + gap)))
	var width := clampf((room - gap * (columns - 1)) / columns, 150.0, 236.0)
	if columns == library_grid.columns and is_equal_approx(width, library_card_width): return
	library_grid.columns = columns
	library_card_width = floorf(width)
	for column in library_card_nodes.values():
		column.custom_minimum_size.x = library_card_width
		column.get_child(0).custom_minimum_size = CardScript.full_size(library_card_width)

## Desktop shelf: two rows as tall as the shelf allows, filled column by column (top, bottom, next column), like a
## roster that scrolls sideways.
## The wheel moves the shelf by about a card, eased in _library_shelf_step.
func _library_shelf_wheel(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed: return
	var step := 0.0
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT: step = -1.0
		MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT: step = 1.0
	if step == 0.0: return
	var limit := maxf(0.0, library_scroll.get_h_scroll_bar().max_value - library_scroll.size.x)
	library_scroll_target = clampf(library_scroll_target + step * (library_card_width + 20.0) * 1.5, 0.0, limit)
	library_pan_velocity = 0.0
	library_scroll.accept_event()

## Dragging the shelf: press anywhere on it, move more than a few pixels and it pans with the pointer; the press does not
## then add the card it started on. Called from _input so it sees presses that land on cards.
func _library_shelf_drag(event: InputEvent) -> void:
	if mobile or page != "library" or not is_instance_valid(library_scroll) or not library_scroll.is_visible_in_tree(): return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if library_scroll.get_global_rect().has_point(event.position) and not is_instance_valid(overlay):
				library_pan = {"start": event.position.x, "scroll": float(library_scroll.scroll_horizontal), "moving": false, "last": event.position.x, "time": Time.get_ticks_msec()}
				library_panned = false
		elif not library_pan.is_empty():
			if library_pan.moving:
				library_panned = true
				get_viewport().set_input_as_handled()
			library_pan = {}
	elif event is InputEventMouseMotion and not library_pan.is_empty():
		var moved: float = event.position.x - float(library_pan.start)
		if not library_pan.moving and absf(moved) > 8.0: library_pan.moving = true
		if library_pan.moving:
			var limit := maxf(0.0, library_scroll.get_h_scroll_bar().max_value - library_scroll.size.x)
			library_scroll_target = clampf(float(library_pan.scroll) - moved, 0.0, limit)
			library_scroll.scroll_horizontal = int(library_scroll_target)
			var now := Time.get_ticks_msec()
			var span := maxf(1.0, float(now - int(library_pan.time)))
			library_pan_velocity = lerpf(library_pan_velocity, -(event.position.x - float(library_pan.last)) / span * 1000.0, 0.5)
			library_pan.last = event.position.x
			library_pan.time = now

## Eases the shelf towards its target and lets a released drag coast to a stop.
func _library_shelf_step(delta: float) -> void:
	if mobile or page != "library" or not is_instance_valid(library_scroll) or not library_pan.is_empty(): return
	var limit := maxf(0.0, library_scroll.get_h_scroll_bar().max_value - library_scroll.size.x)
	if absf(library_pan_velocity) > 20.0:
		library_scroll_target = clampf(library_scroll_target + library_pan_velocity * delta, 0.0, limit)
		library_pan_velocity *= exp(-5.0 * delta)
	else: library_pan_velocity = 0.0
	var current := float(library_scroll.scroll_horizontal)
	if absf(library_scroll_target - current) > 0.5:
		library_scroll.scroll_horizontal = int(round(lerpf(current, library_scroll_target, 1.0 - exp(-14.0 * delta))))

func _fit_library_rows() -> void:
	var gap := 20.0
	# The shelf grows with its cards, so measure the room left on screen above the navigation bar instead.
	var top := library_scroll.get_global_rect().position.y
	var bottom := get_viewport_rect().size.y - (150.0 if not mobile else 120.0)
	var room := bottom - top - gap - 30.0
	if room <= 0.0: return
	var aspect := CardScript.full_size(100.0).y / 100.0
	var width := floorf(clampf(room / 2.0 / aspect, 120.0, 236.0))
	var shown: Array = []
	for child in library_grid.get_children():
		if child is Control and (child as Control).visible: shown.append(child)
	var columns := maxi(1, ceili(shown.size() / 2.0))
	library_grid.columns = columns
	library_grid.add_theme_constant_override("v_separation", int(gap))
	if not is_equal_approx(width, library_card_width):
		library_card_width = width
		for column in library_card_nodes.values():
			column.custom_minimum_size.x = library_card_width
			column.get_child(0).custom_minimum_size = CardScript.full_size(library_card_width)
	# GridContainer fills row by row and skips hidden children: put the shown cards first, in row-major order, so that
	# reading down each column follows the sort order (top, bottom, next column).
	var order: Array = []
	for row in 2:
		for column in columns:
			var index := column * 2 + row
			if index < shown.size(): order.append(shown[index])
	for position in order.size(): library_grid.move_child(order[position], position)

## The detail panel: the card in full with its rules, and buttons to add it or open the full details.
func _library_show_detail(id: String) -> void:
	if not is_instance_valid(library_detail): return
	if id == library_focus and library_detail.get_child_count() > 0: return
	library_focus = id
	for child in library_detail.get_children(): library_detail.remove_child(child); child.queue_free()
	var record := store.get_card(id) if not id.is_empty() else {}
	if record.is_empty():
		_label(library_detail, "卡牌详情", 22)
		_text(library_detail, "把鼠标移到卡牌上查看详情。左键加入一张，右键拿出一张；牌组里的卡有蓝框，左上角是张数。滚轮左右翻看卡库。", 14, MUTED)
		return
	var face := CardScript.new()
	face.spec = store.display_definition(record)
	face.art_id = str(record.get("art", {}).get("id", ""))
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.custom_minimum_size = CardScript.full_size(244)
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	library_detail.add_child(face)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	library_detail.add_child(scroll)
	var info := _vbox(scroll, 8)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rules_info(info, face.spec)
	var actions := _hbox(library_detail, 6)
	var add := _button(actions, "加入牌组" if record.definition.kind != "hq" else "设为总部", func(): _library_add_card(id), true)
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.disabled = not DeckRules.can_include(record.definition)
	_button(actions, "完整详情", func(): _card_details(store.get_card(id)))

## A small lift under the pointer; the halo is the face's own.
func _lift_card(face: Control, up: bool) -> void:
	if not is_instance_valid(face): return
	face.pivot_offset = face.size / 2.0
	face.z_index = 2 if up else 0
	var tween := face.create_tween()
	tween.tween_property(face, "scale", Vector2.ONE * (1.035 if up else 1.0), 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## A card already in the deck: a blue frame round it and the number of copies in its top-left corner.
func _deck_badge(face: Control, copies: int) -> void:
	var badge: Label = face.get_node_or_null("DeckCopies")
	var frame: Panel = face.get_node_or_null("DeckFrame")
	if copies <= 0:
		if badge != null: badge.visible = false
		if frame != null: frame.visible = false
		return
	if frame == null:
		frame = Panel.new()
		frame.name = "DeckFrame"
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var outline := StyleBoxFlat.new()
		outline.draw_center = false
		outline.border_color = ChaoUI.CYAN
		outline.set_border_width_all(4)
		outline.anti_aliasing = true
		frame.add_theme_stylebox_override("panel", outline)
		frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		face.add_child(frame)
	frame.visible = true
	if badge == null:
		badge = Label.new()
		badge.name = "DeckCopies"
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_theme_font_size_override("font_size", 20)
		badge.add_theme_color_override("font_color", Color.WHITE)
		var box := ChaoUI.style(ChaoUI.CYAN, ChaoUI.CYAN, 0, 4)
		box.content_margin_left = 9
		box.content_margin_right = 9
		box.shadow_color = Color(0, 0, 0, 0.45)
		box.shadow_size = 4
		badge.add_theme_stylebox_override("normal", box)
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		badge.offset_left = 0
		badge.offset_top = 0
		face.add_child(badge)
	badge.visible = true
	badge.text = str(copies)
	face.move_child(frame, face.get_child_count() - 1)
	face.move_child(badge, face.get_child_count() - 1)

func _update_deck_bar() -> void:
	if not is_instance_valid(library_deck_bar) or not is_instance_valid(deck_drop): return
	var copy := func(bar_name: String, source: Node):
		var target: Control = library_deck_bar.get_node_or_null(bar_name)
		if target != null and source != null: target.set("text", str(source.get("text")))
	copy.call("BarDeckSins", deck_drop.find_child("DeckSinsButton", true, false))
	copy.call("BarDeckFaction", deck_drop.find_child("DeckFactionButton", true, false))
	copy.call("BarDeckStatus", deck_drop.find_child("DeckRulesStatus", true, false))
	copy.call("BarDeckHq", library_headquarters)
	(library_deck_bar.get_node("BarDeckTitle") as Button).text = store.deck_name
	(library_deck_bar.get_node("BarDeckCount") as Label).text = "%02d / 40" % store.deck_ids.size()

func _update_library_badges() -> void:
	for id in library_card_nodes:
		var column: Control = library_card_nodes[id]
		if is_instance_valid(column) and column.get_child_count() > 0: _deck_badge(column.get_child(0), store.deck_count(id))

func _restore_library_scroll(shelf: ScrollContainer, deck: ScrollContainer) -> void:
	# Two layout passes establish the new scroll ranges after a store refresh.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(shelf) or not shelf.is_inside_tree() or shelf != library_scroll: return
	if mobile: shelf.scroll_vertical = library_scroll_positions.x
	else:
		shelf.scroll_horizontal = library_scroll_positions.x
		library_scroll_target = float(shelf.scroll_horizontal)
	deck.scroll_vertical = library_scroll_positions.y
	library_restoring = false

func _library_add_card(id: String) -> void:
	var record := store.get_card(id)
	if record.is_empty(): return
	if store.active_deck_id.is_empty() and store.deck_ids.is_empty(): _new_deck_dialog(id); return
	var error: String = store.select_headquarters(id) if record.definition.kind=="hq" else store.add_to_deck(id)
	if not error.is_empty(): _notify(error)
	else: audio_system.sound("deploy")

func _library_card_details_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		if is_instance_valid(library_detail):
			_library_show_detail(id)
			if store.deck_count(id) > 0:
				store.remove_from_deck(id)
				audio_system.sound("close")
		else: _card_details(store.get_card(id))

func _new_deck_dialog(first_card := "") -> void:
	var panel := _modal("新建牌组")
	# Decks no longer choose a faction; only the main and ally sins.
	var choices: Array = []
	_label(panel,("01  选择阵营    /    02  牌组信息    /    03  选牌构筑") if not choices.is_empty() else "01  牌组信息    /    02  选牌构筑",12,MUTED)
	var chosen := {"faction":""}
	var tiles: Array = []
	if not choices.is_empty():
		_label(panel,"选牌时只显示所选阵营与基础阵营的卡牌。",13,MUTED)
		var grid := GridContainer.new()
		grid.name = "NewDeckFactions"
		grid.columns = 3 if mobile else 4
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		panel.add_child(grid)
		var counts := _faction_card_counts()
		var group := ButtonGroup.new()
		for faction in choices:
			var tile := _faction_tile(grid, faction, int(counts.get(str(faction.faction_id), 0)), group)
			tiles.append(tile)
	var title := _line(panel, "新牌组", "牌组名称")
	title.name="NewDeckName"
	title.max_length = 40
	var ids: Array = [""] + SinCatalog.IDS
	var names: Array = ["请选择"] + SinCatalog.ENTRIES.map(func(e): return e.name)
	var sins:=_hbox(panel,18)
	var main_column:=_vbox(sins,8);main_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var ally_column:=_vbox(sins,8);ally_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_label(main_column, "主罪孽 · 30 张", 14, MUTED)
	var primary := _option(main_column, names, 0)
	primary.name = "NewDeckMainSin"
	_label(ally_column, "副罪孽 · 10 张", 14, MUTED)
	var secondary := _option(ally_column, names, 0)
	secondary.name = "NewDeckAllySin"
	for i in SinCatalog.IDS.size():
		primary.set_item_icon(i+1,SinCatalog.icon(SinCatalog.IDS[i]))
		secondary.set_item_icon(i+1,SinCatalog.icon(SinCatalog.IDS[i]))
	_label(panel,"选好主、副罪孽后，卡库只显示这两种罪孽的卡；无罪孽的卡通用，可补足名额。",13,MUTED)
	var create := _button(panel, "开始选牌", func():
		var name := title.text.strip_edges()
		if name.is_empty(): _notify("请输入牌组名称。"); return
		if primary.selected==0 or secondary.selected==0 or primary.selected==secondary.selected: _notify("请选择两种不同的主罪孽与副罪孽。"); return
		if not choices.is_empty() and str(chosen.faction).is_empty(): _notify("请先选择阵营。"); return
		var result := store.new_local_deck(name, str(chosen.faction), ids[primary.selected], ids[secondary.selected])
		if not result.ok: _notify(result.error); return
		library_faction = ""
		library_faction_entries = []
		_close_modal()
		_navigate("library")
		if not first_card.is_empty(): _library_add_card(first_card)
	, true)
	create.name="StartDeckBuilding"
	create.disabled=true
	var refresh_create := func() -> void:
		create.disabled = primary.selected==0 or secondary.selected==0 or primary.selected==secondary.selected or (not choices.is_empty() and str(chosen.faction).is_empty())
	for tile in tiles:
		tile.toggled.connect(func(on: bool):
			if on: chosen.faction = str(tile.get_meta("faction_id"))
			refresh_create.call())
	primary.item_selected.connect(func(index):
		for i in secondary.item_count: secondary.set_item_disabled(i,i>0 and i==index)
		if secondary.selected==index: secondary.select(0)
		refresh_create.call()
	)
	secondary.item_selected.connect(func(_index): refresh_create.call())

## Cards each faction can put into a deck (derived and headquarters cards left out).
func _faction_card_counts() -> Dictionary:
	var counts := {}
	for record in store.latest_cards():
		var definition: Dictionary = record.definition
		if definition.get("kind") == "hq" or not DeckRules.can_include(definition): continue
		var id := str(definition.get("faction_id", ""))
		counts[id] = int(counts.get(id, 0)) + 1
	return counts

## A selectable faction card: colour bar, icon, name and how many cards it has.
func _faction_tile(parent: Control, faction: Dictionary, count: int, group: ButtonGroup) -> Button:
	var tile := Button.new()
	tile.name = "Faction_" + str(faction.faction_id).left(8)
	tile.set_meta("faction_id", str(faction.faction_id))
	tile.toggle_mode = true
	tile.button_group = group
	tile.custom_minimum_size = Vector2(150, 64 if not mobile else 72)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.alignment = HORIZONTAL_ALIGNMENT_LEFT
	tile.clip_text = true
	var basic := str(faction.faction_id) == FactionCatalog.basic_id(store.factions)
	tile.text = str(faction.name) + "\n" + ("通用卡池 · %d 张" % count if basic else "%d 张" % count)
	tile.tooltip_text = str(faction.name) + ("：只用基础牌构筑" if basic else "：本阵营与基础牌")
	var colour := Color.from_string(str(faction.get("color", "")), Color("52634d"))
	var states := {"normal":[ChaoUI.SLAB, colour], "hover":[Color("2a2d33f0"), colour.lightened(0.2)], "pressed":[Color("10324af0"), ChaoUI.CYAN], "hover_pressed":[Color("123a56f0"), ChaoUI.CYAN], "focus":[Color(0,0,0,0), Color(0,0,0,0)]}
	for state in states:
		var box := ChaoUI.style(states[state][0], states[state][1], 0, 10)
		box.border_width_left = 5
		if state in ["pressed", "hover_pressed"]: box.set_border_width_all(2); box.border_width_left = 5
		if state == "focus": box.draw_center = false
		box.content_margin_left = 16
		tile.add_theme_stylebox_override(state, box)
	tile.add_theme_color_override("font_color", CREAM)
	tile.add_theme_color_override("font_pressed_color", Color.WHITE)
	tile.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	tile.add_theme_font_size_override("font_size", 15)
	tile.add_theme_constant_override("icon_max_width", 28)
	tile.add_theme_constant_override("h_separation", 10)
	parent.add_child(tile)
	_load_button_icon(tile, str(faction.get("icon_id", "")))
	return tile

func _load_button_icon(button: Button, icon_id: String) -> void:
	if not CardArtCache.valid_id(icon_id): return
	var texture: Texture2D = await CardArtCache.load_art(icon_id, get_tree())
	if is_instance_valid(button) and texture != null: button.icon = texture

## Changes the faction the current deck is built for; the library then shows that faction and the basic one.
func _deck_faction_dialog() -> void:
	var panel := _modal("牌组阵营")
	_label(panel,"选牌时只显示所选阵营与基础阵营的卡牌；已放入牌组的卡不会被移除。",13,MUTED)
	var grid := GridContainer.new()
	grid.name = "DeckFactions"
	grid.columns = 3 if mobile else 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	panel.add_child(grid)
	var counts := _faction_card_counts()
	var group := ButtonGroup.new()
	var apply := func(id: String) -> void:
		var error: String = store.select_deck_faction(id)
		if not error.is_empty(): _notify(error); return
		store.save_profile()
		library_faction = ""
		library_faction_entries = []
		_update_library_factions()
		_populate_library()
		_update_library_deck()
		_close_modal()
	for faction in FactionCatalog.deck_choices(store.factions):
		var tile := _faction_tile(grid, faction, int(counts.get(str(faction.faction_id), 0)), group)
		tile.button_pressed = str(faction.faction_id) == store.deck_faction
		tile.pressed.connect(func(): apply.call(str(faction.faction_id)))
	_button(panel, "不限阵营 · 显示全部卡牌", func(): apply.call("")).name = "DeckFactionAll"

func _deck_sins_dialog() -> void:
	var panel := _modal("修改牌组罪孽")
	var ids: Array = [""]+SinCatalog.IDS
	var names: Array = ["请选择"]+SinCatalog.ENTRIES.map(func(e): return e.name)
	_label(panel,"主罪孽 · 30 张",14,MUTED)
	var primary := _option(panel,names,maxi(0,ids.find(store.main_sin)))
	_label(panel,"副罪孽 · 10 张",14,MUTED)
	var secondary := _option(panel,names,maxi(0,ids.find(store.ally_sin)))
	_label(panel,"修改后保留现有卡牌，可按提示调整不符合规则的卡。",13,MUTED)
	_button(panel,"确定",func():
		var error: String=store.select_deck_sins(ids[primary.selected],ids[secondary.selected])
		if not error.is_empty(): _notify(error); return
		_close_modal()
		# The library shows only the chosen sins' cards from now on.
		if page=="library": _populate_library()
	,true)

func _deck_sin_text(primary: String, secondary: String) -> String:
	return SinCatalog.label(primary) + (" · "+SinCatalog.label(secondary) if not secondary.is_empty() else "")

func _saved_decks_dialog() -> void:
	var panel := _modal("我的牌组",Vector2(900,620))
	var actions:=_hbox(panel)
	_button(actions,"新建牌组",_new_deck_dialog,true)
	_button(actions,"导入",func():_deck_browser(false))
	var scroll:=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var list:=GridContainer.new();list.columns=2;scroll.add_child(list)
	list.name="SavedDeckList"
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if store.local_decks.is_empty(): _label(list,"暂无已保存牌组",16,MUTED)
	for entry in store.local_decks.duplicate(true):
		var box:=PanelContainer.new()
		var sin_color:=SinCatalog.color_for({"sin":entry.get("main_sin","")})
		box.add_theme_stylebox_override("panel",ChaoUI.style(sin_color.lerp(Color("202020ee"),0.68),ChaoUI.BORDER,12,18))
		box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		list.add_child(box)
		var body:=_vbox(box,12)
		var row:=_hbox(body,12)
		var symbol:=TextureRect.new();symbol.texture=SinCatalog.icon(str(entry.get("main_sin","")));symbol.custom_minimum_size=Vector2(46,46);symbol.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;symbol.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;row.add_child(symbol)
		var info:=_vbox(row,5)
		info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var title:=_label(info,str(entry.name),19)
		title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		title.tooltip_text=str(entry.name)
		_label(info,"%d / 40 · %s"%[entry.cards.size(),_deck_sin_text(str(entry.get("main_sin","")),str(entry.get("ally_sin","")))],13,MUTED)
		var controls:=_hbox(body,8)
		var edit:=_button(controls,"编辑牌组",func():
			var result:=store.load_local_deck(entry.id)
			if not result.ok: _notify(result.error); return
			_close_modal()
			_navigate("library")
		)
		edit.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		edit.name="EditDeck_"+str(entry.id)
		_button(controls,"导出",func():_export_deck_dialog(store.export_local_deck(str(entry.id)),str(entry.name)))
		_button(controls,"重命名",func():_rename_deck_dialog(entry))
		_button(controls,"删除",func():_delete_deck_dialog(entry))

func _rename_deck_dialog(entry: Dictionary) -> void:
	var panel:=_modal("重命名牌组")
	var title:=_line(panel,str(entry.name),"牌组名称")
	title.max_length=40
	_button(panel,"保存",func():
		var result:=store.rename_local_deck(str(entry.id),title.text)
		if result.ok: _saved_decks_dialog()
		else: _notify(result.error)
	,true)

func _delete_deck_dialog(entry: Dictionary) -> void:
	var panel:=_modal("删除本地牌组")
	_label(panel,str(entry.name),19)
	_button(panel,"删除",func():
		var result:=store.delete_local_deck(str(entry.id))
		if result.ok: _saved_decks_dialog()
		else: _notify(result.error)
	,true)


func _save_deck_dialog() -> void:
	var panel := _modal("保存牌组")
	var title := _line(panel, store.deck_name, "牌组名称")
	title.name="SaveDeckName"
	title.max_length = 40
	_label(panel,_deck_sin_text(store.main_sin,store.ally_sin),14,MUTED)
	var actions := _hbox(panel)
	var save := func(as_copy: bool):
		var result := store.save_local_deck(title.text, as_copy)
		if not result.ok: _notify(result.error); return
		_close_modal()
		_render()
		_notify("已保存到本地。")
	_button(actions, "保存", func(): save.call(false), true).name="ConfirmDeckSave"
	_button(actions, "另存为新牌组", func(): save.call(true))

func _publish_deck_dialog() -> void:
	var prepared := store.cloud_deck_refs()
	if not prepared.ok: _notify(prepared.error); return
	var panel := _modal("上传共享牌组")
	var title := _line(panel, store.deck_name, "牌组名称")
	title.max_length = 40
	_label(panel, "40 张 · 其他玩家可选用此牌组", 14, MUTED)
	var publish := _button(panel, "上传", func(): pass, true)
	publish.pressed.connect(func():
		var saved := store.save_local_deck(title.text)
		if not saved.ok: _notify(saved.error); return
		publish.disabled = true
		publish.text = "上传中…"
		var result := await store.publish_deck()
		if not is_instance_valid(publish): return
		publish.disabled = false
		publish.text = "上传"
		if not result.ok: _notify(result.error); return
		_close_modal()
		_render()
		_notify("牌组已共享。")
	)

func _deck_browser(shared: bool, mine: bool = false, cursor: String = "0") -> void:
	var panel := _modal("导入牌组")
	var tabs := _hbox(panel)
	_button(tabs, "本地", func(): _deck_browser(false), not shared)
	_button(tabs, "JSON", _import_deck_json_dialog)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 330
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var list := _vbox(scroll, 10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var entries: Array = store.local_decks.duplicate(true)
	var next_cursor: Variant = null
	if shared:
		var status := _label(list, "读取中…", 14, MUTED)
		var endpoint := "/v1/decks" if store.authenticated else "/v1/public/decks"
		var result := await store.request(endpoint + "?cursor=" + cursor + ("&mine=1" if mine else ""))
		if not is_instance_valid(list): return
		status.queue_free()
		if not result.ok: _label(list, result.error, 14, GOLD); return
		entries = result.data.get("decks", [])
		next_cursor = result.data.get("next_cursor")
	else:
		entries.reverse()
	if entries.is_empty(): _label(list, "暂无牌组", 14, MUTED)
	for entry in entries:
		var row := _hbox(list, 12)
		var column := _vbox(row, 3)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var label := _label(column, str(entry.name), 17)
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var count: int = int(entry.get("card_count", 0)) if shared else entry.cards.size()
		_label(column, (str(entry.get("author", {}).get("name", "未署名")) + " · " if shared else "") + "%d / 40" % count + (" · 已撤回" if shared and not entry.get("published", true) else ""), 12, MUTED)
		if shared:
			_button(row, "查看", func(): _shared_deck_detail(str(entry.deck_id)))
		else:
			_button(row, "选用", func():
				var result := store.load_local_deck(entry.id)
				if result.ok: _close_modal()
				else: _notify(result.error)
			)
	if next_cursor != null: _button(panel, "下一页", func(): _deck_browser(true, mine, str(next_cursor)))
	elif cursor != "0": _button(panel, "返回首页", func(): _deck_browser(true, mine))

func _import_deck_json_dialog() -> void:
	var panel := _modal("导入牌组")
	var tabs := _hbox(panel)
	_button(tabs, "本地", func(): _deck_browser(false))
	_button(tabs, "JSON", _import_deck_json_dialog, true)
	var editor := _editor(panel, "", "粘贴牌组 JSON", 300)
	editor.name = "DeckImportJSON"
	var actions := _hbox(panel)
	_button(actions, "选择文件", func():
		var picker := FileDialog.new()
		picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		picker.access = FileDialog.ACCESS_FILESYSTEM
		picker.filters = PackedStringArray(["*.json ; JSON"])
		picker.use_native_dialog = mobile
		add_child(picker)
		picker.file_selected.connect(func(path):
			if is_instance_valid(editor):
				var file := FileAccess.open(path,FileAccess.READ)
				if file == null: _notify("无法读取文件。")
				elif file.get_length() > 8388608: _notify("牌组文件不能超过 8 MB。")
				else: editor.text=file.get_as_text()
			picker.queue_free()
		)
		picker.canceled.connect(picker.queue_free)
		picker.popup_centered(Vector2i(800,560))
	)
	_button(actions, "导入", func():
		var result := store.import_deck_json(editor.text)
		if not result.ok: _notify(result.error); return
		_close_modal()
		_render()
		_notify("牌组已导入。")
	, true)

func _shared_deck_detail(id: String) -> void:
	var panel := _modal("共享牌组")
	var status := _label(panel, "读取中…", 14, MUTED)
	var result := await store.request(("/v1/decks/" if store.authenticated else "/v1/public/decks/") + id)
	if not is_instance_valid(panel): return
	if not result.ok: status.text = result.error; return
	var bundle: Dictionary = result.data
	status.text = str(bundle.deck.name) + " · " + str(bundle.deck.author.name)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 340
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var list := _vbox(scroll, 2)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for record in bundle.cards:
		var strip := DeckStripScript.new()
		strip.record = record
		strip.draggable = false
		strip.copies = bundle.deck.cards.filter(func(ref): return ref.card_id==record.card_id and ref.revision==record.revision).size()
		list.add_child(strip)
	var actions := _hbox(panel)
	_button(actions, "选用并保存到本地", func():
		var accepted := store.accept_shared_deck(bundle)
		if accepted.ok: _close_modal(); _notify("已保存到本地。")
		else: _notify(accepted.error)
	, true)
	if bundle.deck.get("owned_by_me", false) and bundle.deck.get("published", true):
		var withdraw := _button(actions, "撤回共享", func(): pass)
		withdraw.pressed.connect(func():
			withdraw.disabled = true
			var response := await store.request("/v1/decks/"+id, HTTPClient.METHOD_DELETE)
			if not is_instance_valid(withdraw): return
			if not response.ok: withdraw.disabled=false; _notify(response.error); return
			for entry in store.local_decks:
				var published: Dictionary = entry.get("shared", {}).get(store._scope(), {})
				if published.get("deck_id") == id: entry.shared[store._scope()] = response.data
			store.save_profile()
			_deck_browser(true, true)
		)

func _update_library_factions() -> void:
	if not is_instance_valid(library_faction_picker): return
	var entries: Array = store.factions.values().filter(func(f): return not f.get("archived", false) and (library_show_test or not f.get("test", false)) and store.shows_for_deck({"faction_id":f.faction_id}))
	entries.sort_custom(func(a, b): return str(a.name).naturalnocasecmp_to(str(b.name)) < 0)
	var options: Array = entries.map(func(f): return [str(f.faction_id), str(f.name)])
	options.push_front(["", "本阵营与基础" if not store.deck_faction.is_empty() else "全部阵营"])
	if options == library_faction_entries: return
	library_faction_entries = options
	library_faction_picker.clear()
	var selected := 0
	for item in options:
		var index := library_faction_picker.item_count
		library_faction_picker.add_item(item[1])
		library_faction_picker.set_item_metadata(index, item[0])
		if item[0] == library_faction: selected = index
	library_faction = str(options[selected][0])
	library_faction_picker.select(selected)

func _headquarters_dialog() -> void:
	var box := _modal("选择总部", Vector2(700,540))
	_button(box,"默认总部 · 20 防御 · 每回合抽 1 张",func(): store.select_headquarters(""); _close_modal())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size=Vector2(0,360)
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var list := _vbox(scroll,8)
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for record in store.latest_cards():
		if record.definition.kind!="hq": continue
		var item := _button(list,str(record.definition.name),func():
			var error := store.select_headquarters(record.card_id)
			if not error.is_empty(): _notify(error)
			else: _close_modal()
		)
		item.tooltip_text=CardRuntime.rules_text(store.display_definition(record))

func _update_library_deck() -> void:
	if not is_instance_valid(library_deck_list): return
	var sins_button := deck_drop.find_child("DeckSinsButton",true,false)
	if sins_button!=null: sins_button.text=_deck_sin_text(store.main_sin,store.ally_sin)+" · 修改"
	var faction_button := deck_drop.find_child("DeckFactionButton",true,false)
	if faction_button!=null: faction_button.text="阵营 · "+(str(store.factions.get(store.deck_faction,{}).get("name","")) if not store.deck_faction.is_empty() else "不限")+" · 修改"
	var rules_status := deck_drop.find_child("DeckRulesStatus",true,false)
	if rules_status!=null:
		var composition: Dictionary=store.deck_composition()
		var primary_count := 0
		var secondary_count := 0
		var neutral_count := 0
		for id in store.deck_ids:
			var definition: Dictionary=store.get_card(id).get("definition",{})
			if definition.get("sin")==null or definition.get("sin")=="" or DeckRules.rarity(definition)=="abnormality": neutral_count+=1
			elif definition.get("sin")==store.main_sin: primary_count+=1
			elif definition.get("sin")==store.ally_sin: secondary_count+=1
		rules_status.text="主罪孽 %d / 30 · 副罪孽 %d / 10" % [primary_count,secondary_count]
		if neutral_count>0: rules_status.text+="\n通用 %d 张 · 自动补足剩余名额" % neutral_count
		if not composition.error.is_empty(): rules_status.text+="\n"+str(composition.error)
	library_deck_title.text = store.deck_name
	if is_instance_valid(library_headquarters):
		var hq: Dictionary=store.get_card(store.headquarters_id)
		library_headquarters.text="总部 · "+str(hq.get("definition",{}).get("name","默认"))
	library_deck_count.text = "%02d / 40" % store.deck_ids.size()
	_update_library_badges()
	_update_deck_bar()
	var progress:=deck_drop.find_child("DeckProgress",true,false)
	if progress!=null:progress.value=store.deck_ids.size()
	if is_instance_valid(library_curve):
		var distribution:Array=[];distribution.resize(8);distribution.fill(0)
		for id in store.deck_ids:
			var card:Dictionary=store.get_card(id)
			if not card.is_empty():distribution[mini(7,int(card.definition.cost))]+=1
		library_curve.counts=distribution;library_curve.queue_redraw()
	var counts := {}
	var entries := {}
	for id in store.deck_ids:
		counts[id] = int(counts.get(id, 0)) + 1
		if not entries.has(id): entries[id] = store.get_card(id)
	var ids: Array = counts.keys().filter(func(id): return not entries[id].is_empty())
	ids.sort_custom(func(a, b):
		var x: Dictionary = entries[a].definition
		var y: Dictionary = entries[b].definition
		return str(x.name).naturalnocasecmp_to(str(y.name)) < 0 if x.cost == y.cost else x.cost < y.cost
	)
	for id in library_deck_nodes.keys():
		if not id in ids:
			var obsolete: Control = library_deck_nodes[id]
			library_deck_list.remove_child(obsolete)
			obsolete.queue_free()
			library_deck_nodes.erase(id)
	var empty := library_deck_list.get_node_or_null("EmptyDeck")
	if ids.is_empty():
		if empty == null: _label(library_deck_list, "点击或拖入卡牌", 14, MUTED).name = "EmptyDeck"
	elif empty != null:
		library_deck_list.remove_child(empty)
		empty.queue_free()
	for index in ids.size():
		var id: String = ids[index]
		var strip: Button = library_deck_nodes.get(id)
		if strip == null:
			strip = DeckStripScript.new()
			strip.record = entries[id]
			strip.pressed.connect(func():
				if is_instance_valid(strip) and strip.is_inside_tree() and not strip.ignore_touch_click(): store.remove_from_deck(id)
			,CONNECT_DEFERRED)
			strip.gui_input.connect(func(event):_library_card_details_input(event,id))
			strip.touch_gate.inspect_requested = func(): _card_details(store.get_card(id))
			strip.drag_started.connect(func(_data): _close_modal(false))
			library_deck_nodes[id] = strip
			library_deck_list.add_child(strip)
		strip.record = entries[id]
		strip.copies = counts[id]
		strip.queue_redraw()
		if strip.get_index() != index: library_deck_list.move_child(strip, index)
	deck_drop.forward_children()

func _update_library_series() -> void:
	var picker: OptionButton = content.find_child("LibrarySeriesFilter",true,false)
	if picker == null: return
	var catalog := store.series_catalog()
	var values: Array = [0]+CardSeries.options(store.latest_cards(),catalog)
	var labels: Array = ["全部卡包"]+values.slice(1).map(func(n):return CardSeries.label(n,catalog))
	var unchanged := picker.item_count == values.size()
	if unchanged:
		for i in values.size():
			if picker.get_item_metadata(i) != values[i] or picker.get_item_text(i) != labels[i]: unchanged=false; break
	if unchanged: return
	picker.clear()
	for i in values.size():
		picker.add_item(labels[i])
		picker.set_item_metadata(i,values[i])
	if not library_series in values: library_series=0
	picker.select(values.find(library_series))

func _populate_library() -> void:
	if not is_instance_valid(library_grid): return
	var visible_cards: Array = []
	for latest in store.latest_cards():
		var entry: Dictionary = store.get_card(str(library_versions.get(store.card_identity(latest), latest.card_id))) if _developer_mode() else latest
		if entry.is_empty(): entry = latest
		if library_series>0 and CardSeries.number(entry)!=library_series: continue
		var spec: Dictionary = entry.definition
		var kind := str(spec.unit_class) if spec.kind == "unit" else str(spec.kind)
		if not library_kind.is_empty() and kind != library_kind and not library_kind in CardRuntime.definition_classes(store.display_definition(entry)): continue
		if not library_rarity.is_empty() and DeckRules.rarity(spec) != library_rarity: continue
		if not library_sin.is_empty() and (not SinCatalog.id_of(spec).is_empty() if library_sin=="none" else SinCatalog.id_of(spec)!=library_sin): continue
		# Once the deck has its main and ally sins, other sins' cards are hidden (cards without a sin still show).
		if library_sin.is_empty() and not store.main_sin.is_empty() and not store.ally_sin.is_empty():
			var card_sin := SinCatalog.id_of(spec)
			if DeckRules.rarity(spec)!="abnormality" and not card_sin.is_empty() and card_sin != store.main_sin and card_sin != store.ally_sin: continue
		if not library_faction.is_empty() and spec.get("faction_id", "") != library_faction: continue
		if not store.shows_for_deck(spec): continue
		# The player's own cards always show; catalog test cards wait for the 测试 switch.
		if not library_show_test and not entry.get("local_authored", false) and (str(spec.get("faction_id", "")).is_empty() or DeckRules.is_test_faction(store.factions, str(spec.get("faction_id", "")))): continue
		if library_cost >= 0 and int(spec.cost) != library_cost: continue
		if not library_filter.strip_edges().is_empty():
			var text := str(spec.name)+SinCatalog.label(SinCatalog.id_of(spec))+str(FactionCatalog.info(spec).get("name", ""))+store.card_author(entry)+CardRuntime.rules_text(store.display_definition(entry))
			if not library_filter.strip_edges().to_lower() in text.to_lower(): continue
		visible_cards.append(entry)
	visible_cards.sort_custom(func(a:Dictionary,b:Dictionary): return str(a.definition.name).naturalnocasecmp_to(str(b.definition.name)) < 0 if library_sort==1 or a.definition.cost==b.definition.cost else a.definition.cost<b.definition.cost)
	library_count.text = "%d 张卡牌" % visible_cards.size()
	var ids: Array = visible_cards.map(func(entry): return str(entry.card_id))
	# Filtered-out cards are only hidden, so switching filters back does not rebuild faces and reload their pictures.
	var shown := {}
	for id in ids: shown[id] = true
	for id in library_card_nodes.keys():
		if shown.has(id): continue
		var obsolete: Control = library_card_nodes[id]
		if not store.get_card(id).is_empty():
			obsolete.visible = false
			continue
		library_grid.remove_child(obsolete)
		obsolete.queue_free()
		library_card_nodes.erase(id)
	var empty := library_grid.get_node_or_null("EmptyLibrary")
	if ids.is_empty():
		if empty == null: _label(library_grid, "暂无匹配卡牌" if not store.cards.is_empty() else "暂无卡牌", 18, MUTED).name = "EmptyLibrary"
	elif empty != null:
		library_grid.remove_child(empty)
		empty.queue_free()
	for index in visible_cards.size():
		var entry: Dictionary = visible_cards[index]
		var id := str(entry.card_id)
		var column: VBoxContainer = library_card_nodes.get(id)
		if column == null:
			column = _vbox(library_grid, 8)
			column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			column.custom_minimum_size.x = library_card_width
			var face := CardScript.new()
			face.spec = store.display_definition(entry)
			# Desktop: dragging pans the shelf instead of dragging the card into the (hidden) deck panel.
			face.drag_payload = {"type":"deck_add","card_id":id} if DeckRules.can_include(entry.definition) and mobile else {}
			face.art_id = str(entry.get("art", {}).get("id", ""))
			face.pressed.connect(func():
				if is_instance_valid(face) and face.is_inside_tree() and not face.ignore_touch_click():
					# A drag that panned the shelf is not a click.
					if library_panned:
						library_panned = false
						return
					_library_add_card(id)
					_library_show_detail(id)
			,CONNECT_DEFERRED)
			face.mouse_entered.connect(func(): _library_show_detail(id))
			face.gui_input.connect(func(event):_library_card_details_input(event,id))
			face.touch_gate.inspect_requested = func(): _card_details(store.get_card(id))
			face.drag_started.connect(func(_data): _close_modal(false))
			column.add_child(face)
			face.custom_minimum_size = CardScript.full_size(library_card_width)
			face.mouse_entered.connect(func(): _lift_card(face, true))
			face.mouse_exited.connect(func(): _lift_card(face, false))
			_deck_badge(face, store.deck_count(id))
			if entry.has("derived_from"): _label(column, "衍生 · 可入组" if DeckRules.can_include(entry.definition) else "衍生 · 不可入组", 12, MUTED)
			library_card_nodes[id] = column
		else:
			column.visible = true
			var face: CardFace = column.get_child(0)
			face.drag_payload = {"type":"deck_add","card_id":id} if DeckRules.can_include(entry.definition) else {}
			face.author_name = store.card_author(entry)
			face.art_id = str(entry.get("art", {}).get("id", ""))
			face.refresh_art()
			face.queue_redraw()
		if column.get_index() != index: library_grid.move_child(column, index)
	if not mobile: _fit_library_rows.call_deferred()
	if is_instance_valid(library_drop): library_drop.forward_children()

func _card_details(record: Dictionary) -> void:
	var definition: Dictionary = record.definition
	var panel := _modal(str(definition.name), Vector2(1040, 0) if not mobile else Vector2.ZERO)
	var compiled := store.compile_record(record)
	var spec: Dictionary = compiled.get("definition", definition)
	var identity := store.card_identity(record)
	var latest: Dictionary = record
	for candidate in store.latest_cards():
		if store.card_identity(candidate) == identity: latest=candidate
	# Tags under the title: kind, rarity, sin and faction, each in its own colour.
	var tags := HFlowContainer.new()
	tags.add_theme_constant_override("h_separation", 6)
	tags.add_theme_constant_override("v_separation", 6)
	panel.add_child(tags)
	_detail_tag(tags, "%d K · %s" % [int(definition.get("cost", 0)), _kind_name(definition)], Color("3a3f47"))
	if definition.kind != "hq": _detail_tag(tags, DeckRules.NAMES.get(DeckRules.rarity(definition), "普通"), DeckRules.COLORS.get(DeckRules.rarity(definition), Color("aeb7ad")).darkened(0.35))
	var sin_id := SinCatalog.id_of(definition)
	_detail_tag(tags, SinCatalog.label(sin_id) if not sin_id.is_empty() else "无罪孽", SinCatalog.color_for(definition).darkened(0.2) if not sin_id.is_empty() else Color("3a3f47"), SinCatalog.icon(sin_id) if not sin_id.is_empty() else null)
	var faction: Dictionary = store.factions.get(str(definition.get("faction_id", "")), {})
	if not faction.is_empty(): _detail_tag(tags, str(faction.name), Color.from_string(str(faction.get("color", "")), Color("52634d")).darkened(0.25))
	if record.has("derived_from"): _detail_tag(tags, "衍生卡", Color("3a3f47"))
	if definition.has("level"): _detail_tag(tags, "等级 " + CardRuntime.level_label(definition), Color("5a4a1f"))
	for prefix in definition.get("prefixes", []): _detail_tag(tags, str(prefix), Color("2f4650"))
	var effects: Variant = definition.get("media", {}).get("effects", {}) if definition.get("media") is Dictionary else {}
	if effects is Dictionary and not effects.is_empty():
		var moments := PackedStringArray()
		for slot in VfxRecipe.SLOTS:
			if effects.has(slot): moments.append(VfxRecipe.SLOT_NAMES[slot])
		_detail_tag(tags, "特效：" + "、".join(moments), Color("4a3060"))
	var row := _hbox(panel, 26)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := _vbox(row, 10)
	left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var face := CardScript.new()
	face.spec = spec
	face.author_name = store.card_author(record)
	face.art_id = str(record.get("art", {}).get("id", ""))
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(face)
	face.custom_minimum_size = CardScript.full_size(300 if not mobile else 240)
	var versions := OptionButton.new()
	versions.name = "CardVersions"
	for version in latest.get("available_revisions",range(int(latest.get("revision",1)),0,-1)):
		versions.add_item("版本 v%d%s" % [version, " · 最新" if version==int(latest.get("revision",1)) else ""],version)
		if version == int(record.get("revision",1)): versions.select(versions.item_count-1)
	versions.visible = _developer_mode()
	left.add_child(versions)
	versions.item_selected.connect(func(index):
		var result := await store.load_card_version(latest,versions.get_item_id(index))
		if not result.ok: _notify(result.error); return
		library_versions[identity] = result.card.card_id
		_render()
		_card_details(result.card)
	)
	var info := _vbox(row, 14)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Rules and glossary scroll on their own, so long cards keep the actions in view.
	var rules_slab := PanelContainer.new()
	rules_slab.add_theme_stylebox_override("panel", ChaoUI.slab(Color("ffffff0d"), SinCatalog.color_for(definition) if not sin_id.is_empty() else Color("ffffff40"), 16, "left"))
	info.add_child(rules_slab)
	var rules_scroll := ScrollContainer.new()
	rules_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rules_slab.add_child(rules_scroll)
	var rules_box := _vbox(rules_scroll, 8)
	rules_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(rules_box, "规则", 12, MUTED)
	_rules_info(rules_box, spec)
	# The panel takes the height of its text, up to a limit past which it scrolls.
	rules_box.resized.connect(func(): if is_instance_valid(rules_scroll): rules_scroll.custom_minimum_size.y = minf(rules_box.size.y, 330.0 if not mobile else 260.0))
	# Facts as a two-column table.
	var facts := GridContainer.new()
	facts.columns = 2
	facts.add_theme_constant_override("h_separation", 18)
	facts.add_theme_constant_override("v_separation", 6)
	info.add_child(facts)
	var fact := func(caption: String, value: String) -> void:
		_label(facts, caption, 13, MUTED)
		var shown := _label(facts, value, 14, CREAM)
		shown.clip_text = true
		shown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fact.call("携带", "总部 · 单独选择 1 张" if definition.kind=="hq" else ("最多 %d 张 · 牌组中 %d 张" % [DeckRules.limit(definition), store.deck_count(record.card_id)]))
	fact.call("阵营", str(faction.get("name", "未指定")))
	fact.call("作者", store.card_author(record))
	var series := CardSeries.number(record)
	if series > 0: fact.call("卡包", CardSeries.label(series, store.series_catalog()))
	if record.has("derived_from"):
		fact.call("来源", str(record.derived_from.get("name","")))
		fact.call("入组", "允许加入牌组" if DeckRules.can_include(definition) else "衍生卡 · 不可主动加入牌组")
	_spacer(info, true)
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 8)
	info.add_child(actions)
	if definition.kind=="hq":
		_button(actions,"设为总部",func(): store.select_headquarters(record.card_id); _close_modal(),true)
	elif DeckRules.can_include(definition):
		_button(actions, "加入牌组", func():
			_close_modal()
			_library_add_card(str(record.card_id))
		, true).name = "DetailAddToDeck"
	var related := preload("res://scripts/ui/related_cards.gd")
	if compiled.get("ok",false) and not related.entries(compiled).is_empty():
		_button(actions,"查看衍生卡",func():
			var container:=_modal("衍生卡")
			var viewer:=related.new();viewer.parent_card=compiled;viewer.custom_minimum_size=Vector2(850,590);container.add_child(viewer)
			viewer.closed.connect(func():_card_details(record))
		)
	if definition.has("veteran"):
		_button(actions,"查看老兵形态",func(): _veteran_details(record))
	if _developer_mode() and (str(record.card_id) != str(latest.card_id) or library_versions.has(identity)):
		_button(actions, "在卡库中选用此版本", func(): library_versions[identity]=record.card_id; _close_modal(); _render())

## Developer mode (设置 → 关于) shows debugging controls such as a card's older versions.
func _developer_mode() -> bool:
	return str(store.settings.get("developer_mode", "")) == "1"

func _kind_name(definition: Dictionary) -> String:
	var names := {"infantry":"步兵", "tank":"坦克", "artillery":"炮兵", "fighter":"战斗机", "bomber":"轰炸机", "order":"指令", "counter":"反制", "field":"场地", "hq":"总部"}
	var key := str(definition.get("unit_class", "")) if definition.get("kind") == "unit" else str(definition.get("kind", ""))
	return str(names.get(key, "卡牌"))

## A small coloured tag with an optional icon, used under the card details title.
func _detail_tag(parent: Control, text: String, fill: Color, icon: Texture2D = null) -> void:
	var tag := PanelContainer.new()
	var box := ChaoUI.style(fill, fill, 0, 6)
	box.content_margin_left = 10
	box.content_margin_right = 10
	tag.add_theme_stylebox_override("panel", box)
	parent.add_child(tag)
	var line := _hbox(tag, 6)
	if icon != null:
		var picture := TextureRect.new()
		picture.texture = icon
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size = Vector2(16, 16)
		line.add_child(picture)
	_label(line, text, 13, Color.WHITE)

func _keywords() -> void:
	var top:=_hbox(content);_spacer(top)
	var search:=_line(content,"","查找词条名称或描述")
	var scroll:=ScrollContainer.new();scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;content.add_child(scroll)
	var grid:=GridContainer.new();grid.columns=2;grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL;grid.add_theme_constant_override("h_separation",18);grid.add_theme_constant_override("v_separation",16);scroll.add_child(grid)
	var latest:Dictionary={}
	for definition in store.keyword_definitions:
		if not latest.has(definition.id) or int(definition.version)>int(latest[definition.id].version):latest[definition.id]=definition
	for keyword in latest.values():
		var state:Dictionary=store.content_status("keywords",str(keyword.id))
		if state.get("archived",false) or state.get("deleted",false):continue
		var panel:=_panel(grid);panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var heading:=_hbox(panel);_label(heading,str(keyword.get("name","")),22);_spacer(heading);_label(heading,"v%s"%keyword.get("version",1),11,MUTED)
		_text(panel,CardRuntime.keyword_description(str(keyword.id),str(keyword.get("description",""))),15,MUTED)
		var tile:Control=panel.get_parent();tile.set_meta("filter",str(keyword.get("name",""))+str(keyword.get("description","")))
	search.text_changed.connect(func(text):
		for tile in grid.get_children():tile.visible=text.strip_edges().to_lower() in str(tile.get_meta("filter","")).to_lower())
	if latest.is_empty():_label(grid,"暂无词条",16,MUTED)

func _use_keyword(keyword: Dictionary) -> void:
	var params := {}
	for key in keyword.get("parameters", {}):
		params[key] = keyword.parameters[key].minimum
	var refs = JSON.parse_string(str(manual.keyword_refs))
	if not refs is Array: refs = []
	if keyword.id in ["core.blitz", "core.guard"]:
		manual["blitz" if keyword.id == "core.blitz" else "guard"] = true
	else:
		refs.append({"id":keyword.id,"version":keyword.version,"params":params})
		manual.keyword_refs = JSON.stringify(refs)
	work_mode = 1
	_invalidate_card_editor()
	_navigate("workshop")

func _generate_keyword() -> void:
	if keyword_source.strip_edges().is_empty() or keyword_busy:
		_notify("请先描述词条的含义。")
		return
	keyword_busy = true
	keyword_epoch += 1
	var epoch := keyword_epoch
	var result := await store.request("/v1/keyword-proposals", HTTPClient.METHOD_POST, {"request_id":AppStore.uuid(),"source_text":keyword_source,"suggested_name":keyword_source.split("：")[0].left(32),"related_generation_id":pending_generation_id if not pending_generation_id.is_empty() else null})
	if not result.ok:
		keyword_busy = false
		_notify(result.error)
		return
	await _poll_keyword(str(result.data.get("proposal_id", "")), epoch)

func _poll_keyword(id: String, epoch: int) -> void:
	for attempt in range(48):
		if epoch != keyword_epoch: return
		var result := await store.request("/v1/keyword-proposals/" + id)
		if not result.ok:
			keyword_busy = false
			_notify(result.error)
			return
		proposal = result.data
		if str(proposal.get("status", "")) != "proposed":
			keyword_busy = false
			keyword_answers = {}
			if page == "keywords": _render()
			return
		if attempt == 0 and page == "keywords": _render()
		await get_tree().create_timer(2.0).timeout
	keyword_busy = false
	_notify("词条生成仍未完成，请稍后重试。")

func _answer_keyword() -> void:
	var reply: Array = []
	for q in proposal.get("questions", []):
		var answer := str(keyword_answers.get(q.id, "")).strip_edges()
		if answer.is_empty(): _notify("请回答词条的所有问题。"); return
		reply.append({"question_id":q.id,"answer":answer})
	keyword_busy = true
	keyword_epoch += 1
	var result := await store.request("/v1/keyword-proposals/" + str(proposal.proposal_id) + "/answers", HTTPClient.METHOD_POST, {"request_id":AppStore.uuid(),"expected_revision":proposal.revision,"answers":reply})
	if result.ok:
		await _poll_keyword(str(proposal.proposal_id), keyword_epoch)
	else:
		keyword_busy = false
		_notify(result.error)

func _confirm_keyword() -> void:
	if keyword_busy: return
	keyword_busy = true
	var result := await store.request("/v1/keyword-proposals/" + str(proposal.proposal_id) + "/confirm", HTTPClient.METHOD_POST, {"request_id":AppStore.uuid(),"expected_revision":proposal.revision,"candidate_hash":proposal.candidate_hash})
	keyword_busy = false
	if result.ok:
		proposal.status = "approved"
		if result.data.has("resumed_generation_id"):
			proposal["resumed_generation_id"] = result.data.resumed_generation_id
		await store.refresh()
		_notify("词条已通过自动校验并登记。")
		_render()
	else:
		_notify(result.error)

func _resume_pending_card() -> void:
	if busy:
		return
	if pending_source.is_empty() or pending_editor_revision != editor_revision:
		_notify("原卡牌内容已变更，请从当前编辑内容继续生成。")
		return
	_navigate("workshop")
	var resume_epoch := request_epoch
	var resume_revision := editor_revision
	var resumed := str(proposal.get("resumed_generation_id", ""))
	if resumed.is_empty() and not pending_generation_id.is_empty():
		var old := await store.request("/v1/card-generations/" + pending_generation_id)
		if not _card_request_is_current(resume_epoch, resume_revision):
			return
		if old.ok: resumed = str(old.data.get("resumed_generation_id", ""))
	if not resumed.is_empty():
		request_epoch += 1
		busy = true
		info_text = "继续先前的生成任务，已保留澄清历史。"
		_render()
		await _poll_card_job(resumed, request_epoch, editor_revision)
		return
	for candidate in card_proposals:
		var registered := false
		for keyword in store.keyword_definitions:
			if keyword.get("name", "") == candidate.get("name", "") or candidate.get("name", "") in keyword.get("aliases", []): registered = true
		if not registered:
			info_text = "还有词条需要登记：" + str(candidate.get("name", ""))
			_render()
			return
	await _start_generation({"request_id":AppStore.uuid(),"editor_revision":editor_revision,"source_text":pending_source,"clarification_answers":[],"parent_generation_id":pending_generation_id,"schema_version":"1.0.0","ruleset_version":"frontline-1"})

func _manual_keyword_dialog() -> void:
	var panel := _modal("导入独立词条定义")
	_text(panel, "粘贴 KeywordDefinition。普通玩家只能登记受约束的 template；校验后仍需在词条页面确认。", 14, MUTED)
	var editor := _editor(panel, keyword_json, "粘贴词条 JSON", 300)
	_button(panel, "校验词条草稿", func():
		keyword_json = editor.text
		var parsed := CardRuntime.parse_json(keyword_json)
		if not parsed.ok or not parsed.get("value") is Dictionary: _notify("词条必须是完整且没有重复键的 JSON 对象。"); return
		var body := {"request_id":AppStore.uuid(),"definition":parsed.value}
		if not pending_generation_id.is_empty(): body["related_generation_id"] = pending_generation_id
		var result := await store.request("/v1/keyword-imports", HTTPClient.METHOD_POST, body)
		if result.ok:
			proposal = result.data.get("proposal", result.data)
			_close_modal()
			_render()
		else: _notify(result.error)
	, true)

## 对战 page, laid out as a terminal: the page for the chosen mode above, the mode bar along the bottom. 终端 gives an
## overview (online play first, then the deck, the to-do list, server status and the quick modes); 联网对战, 练习 and
## 局域网 open their own page; 观战 and 战绩 jump straight to the dialog or the record.
func _network_lobby() -> void:
	var heading:=_hbox(content);_spacer(heading)
	if match_controller.mode!="menu":
		_button(heading,"返回进行中的对局",func():_navigate("battle"),true)
	_button(heading,"切换牌组",_saved_decks_dialog)
	var body:=_hbox(content,16);body.name="TerminalBody";body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	match terminal_tab:
		"lobby": _terminal_lobby(body)
		"online": _terminal_mode(body,"ONLINE","联网对战","和任何地方的对手对战：不需要同一局域网，也不用设置端口。建房后把 6 位房间号发给对手，对手输入房间号即可加入；观战可以跟随任意一方。","wifi",true)
		"practice": _terminal_mode(body,"PRACTICE","练习场","用当前牌组和自己镜像对战，熟悉卡牌和连招。练习中按 F8 打开练习控制台，可以摸指定的牌、调整指挥点。","swords",false)
		"lan": _terminal_mode(body,"LAN","局域网直连","同一网络下的设备直接连接，不经过服务器，不需要账户，适合线下聚会。双方需要使用相同版本。","monitor",false)
		_: _terminal_overview(body)
	_terminal_bar(content)

func _terminal_overview(body: HBoxContainer) -> void:
	var left:=_vbox(body,14);left.size_flags_horizontal=Control.SIZE_EXPAND_FILL;left.size_flags_stretch_ratio=1.7
	var banner:=_terminal_tile(left,"ONLINE","联网对战","dark",0)
	banner.size_flags_vertical=Control.SIZE_EXPAND_FILL;banner.glyph="wifi";banner.bar=true
	var inside:=_tile_body(banner,150 if not mobile else 110)
	_text(inside,"和任何地方的对手对战：不需要同一局域网，也不用设置端口。建房后把 6 位房间号发给对手即可。",15,Color("d5d9de"))
	_spacer(inside,true)
	_bh_account_row(inside)
	var actions:=_hbox(inside,12)
	for action in [["随机匹配",_random_match,true],["创建房间",_host_online,true],["加入房间",_online_join_dialog.bind(false),false],["观战",_online_join_dialog.bind(true),false]]:
		var button:=_button(actions,action[0],action[1],action[2])
		button.custom_minimum_size=Vector2(0 if mobile else 150,54);button.add_theme_font_size_override("font_size",19)
		if mobile: button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var deck:=_terminal_tile(left,"DECK","出战牌组","light",1,func():_navigate("library"))
	deck.custom_minimum_size.y=104 if not mobile else 88
	deck.note="%d / 40  ·  %s  ·  %s"%[store.deck_ids.size(),store.deck_name,_deck_sin_text(store.main_sin,store.ally_sin)];deck.title_size=34;deck.strip=true
	var right:=_vbox(body,12);right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var todo:=_terminal_tile(right,"TO-DO","待办","light",2)
	todo.custom_minimum_size.y=236;todo.title_size=30;todo.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var list:=_tile_body(todo,86)
	var signed_in:=not BHAccount.account_name().is_empty()
	for item in [[signed_in,"登录 BHworks 账户","联网对战需要",_bh_login_dialog],[store.deck_ids.size()==40,"牌组凑满 40 张","%d / 40"%store.deck_ids.size(),func():_navigate("library")],
			[not store.main_sin.is_empty() and not store.ally_sin.is_empty(),"选好主、副罪孽",_deck_sin_text(store.main_sin,store.ally_sin),_deck_sins_dialog]]:
		var row:=_hbox(list,10)
		var mark:=_label(row,"✓" if item[0] else "○",16,GREEN if item[0] else ChaoUI.ORANGE);mark.custom_minimum_size.x=18
		var name:=_label(row,item[1],15,ChaoUI.INK);name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_label(row,item[2],12,ChaoUI.INK_MUTED)
		if not item[0]:
			var go:=_button(row,"前往",item[3]);go.custom_minimum_size=Vector2(60,30);go.add_theme_font_size_override("font_size",13)
	var status:=_terminal_tile(right,"STATUS","全服动态","dark",3,func():_navigate("statistics"))
	status.custom_minimum_size.y=112;status.title_size=34;status.glyph="chart-no-axes-column";status.note="正在读取……"
	_terminal_status(status)
	var quick:=_hbox(right,12);quick.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var practice:=_terminal_tile(quick,"PRACTICE","练习场","light",4,_start_solo)
	practice.size_flags_horizontal=Control.SIZE_EXPAND_FILL;practice.size_flags_vertical=Control.SIZE_EXPAND_FILL;practice.glyph="swords";practice.title_size=30;practice.note="镜像练习"
	var lan:=_terminal_tile(quick,"LAN","局域网","dark",5,_lan_dialog)
	lan.size_flags_horizontal=Control.SIZE_EXPAND_FILL;lan.size_flags_vertical=Control.SIZE_EXPAND_FILL;lan.glyph="monitor";lan.title_size=30;lan.note="直连设备"

## One mode's page: a large tile with the description and the mode's actions, and the deck beside it.
func _terminal_mode(body: HBoxContainer, en: String, zh: String, about: String, glyph: String, online: bool) -> void:
	var main_tile:=_terminal_tile(body,en,zh,"dark",0)
	main_tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL;main_tile.size_flags_stretch_ratio=1.7;main_tile.glyph=glyph;main_tile.bar=true
	var inside:=_tile_body(main_tile,150 if not mobile else 110)
	_text(inside,about,16,Color("d5d9de"))
	_spacer(inside,true)
	var actions:=_hbox(inside,12)
	var list:Array=[["创建房间",_host_online,true],["加入房间",_online_join_dialog.bind(false),true],["观战",_online_join_dialog.bind(true),false]]
	if online: _bh_account_row(inside); inside.move_child(inside.get_child(inside.get_child_count()-1),inside.get_child_count()-2)
	elif en=="PRACTICE": list=[["开始练习",_start_solo,true],["编辑当前牌组",func():_navigate("library"),false]]
	else: list=[["直连设备",_lan_dialog,true]]
	for action in list:
		var button:=_button(actions,action[0],action[1],action[2])
		button.custom_minimum_size=Vector2(0 if mobile else 170,54);button.add_theme_font_size_override("font_size",19)
	var side:=_vbox(body,12);side.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var deck:=_terminal_tile(side,"DECK","出战牌组","light",1,func():_navigate("library"))
	deck.size_flags_vertical=Control.SIZE_EXPAND_FILL;deck.count="%02d"%store.deck_ids.size();deck.count_caption="DECK / 40"
	deck.note=store.deck_name;deck.title_size=34;deck.strip=true
	var swap:=_terminal_tile(side,"SWITCH","切换牌组","dark",2,_saved_decks_dialog)
	swap.custom_minimum_size.y=96;swap.title_size=30;swap.glyph="layers";swap.note="%d 套已保存"%store.local_decks.size()

## A HomeTile in a container (slides in with the others).
func _terminal_tile(parent: Control, en: String, zh: String, kind: String, order: int, pressed: Callable = Callable()) -> HomeTile:
	var tile:=HomeTile.new();tile.en=en;tile.zh=zh;tile.kind=kind;tile.title_size=52 if not mobile else 40
	tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if pressed.is_valid(): tile.pressed.connect(pressed)
	else: tile.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(tile)
	_terminal_entrance(tile,order)
	return tile

## Controls placed inside a tile, below its title.
func _tile_body(tile: Control, top: int) -> VBoxContainer:
	var margin:=MarginContainer.new();margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for side in ["left","right","bottom"]: margin.add_theme_constant_override("margin_"+side,24 if not mobile else 14)
	margin.add_theme_constant_override("margin_top",top)
	tile.add_child(margin)
	var box:=_vbox(margin,10);box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return box

## Terminal tiles fade and grow into place one after another (containers own their positions, so scale is used).
func _terminal_entrance(tile: Control, order: int) -> void:
	if not audio_system.preferences.animations: return
	tile.modulate.a=0.0;tile.scale=Vector2.ONE*0.96
	var start:=func():
		if not is_instance_valid(tile): return
		tile.pivot_offset=tile.size/2.0
		var tween:=tile.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(tile,"modulate:a",1.0,0.28).set_delay(0.05*order)
		tween.tween_property(tile,"scale",Vector2.ONE,0.34).set_delay(0.05*order)
	start.call_deferred()

## 大厅: public rooms from the relay, refreshed every few seconds. Rooms waiting for an opponent can be joined, rooms
## already playing can be watched. Creating a public room and random matching start here too.
func _terminal_lobby(body: HBoxContainer) -> void:
	var main_tile:=_terminal_tile(body,"LOBBY","联机大厅","dark",0)
	main_tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL;main_tile.size_flags_stretch_ratio=1.7;main_tile.glyph="search"
	var inside:=_tile_body(main_tile,120 if not mobile else 96)
	var actions:=_hbox(inside,12)
	for action in [["创建公开房间",func():_host_online(true),true],["随机匹配",_random_match,true],["刷新",func():_render(),false]]:
		var button:=_button(actions,action[0],action[1],action[2])
		button.custom_minimum_size=Vector2(0 if mobile else 150,48)
	var scroll:=ScrollContainer.new();scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;inside.add_child(scroll)
	var list:=_vbox(scroll,8);list.name="LobbyRooms";list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_label(list,"正在读取大厅……",15,MUTED)
	var refresh:=Timer.new();refresh.wait_time=5.0;refresh.autostart=true;list.add_child(refresh)
	refresh.timeout.connect(func():_lobby_load(list))
	_lobby_load(list)
	var side:=_vbox(body,12);side.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var deck:=_terminal_tile(side,"DECK","出战牌组","light",1,func():_navigate("library"))
	deck.size_flags_vertical=Control.SIZE_EXPAND_FILL;deck.count="%02d"%store.deck_ids.size();deck.count_caption="DECK / 40"
	deck.note=store.deck_name;deck.title_size=34;deck.strip=true
	var help:=_terminal_tile(side,"HOW","怎么玩","dark",2)
	help.custom_minimum_size.y=150;help.title_size=30;help.note="公开房间会列在大厅里；随机匹配会自动配对一位对手"

func _lobby_load(list: VBoxContainer) -> void:
	var result: Dictionary = await BHAccount.fetch_json(self, LOBBY_URL)
	if not is_instance_valid(list) or not list.is_inside_tree(): return
	for child in list.get_children():
		if not child is Timer: list.remove_child(child); child.queue_free()
	if not result.ok or not result.data is Dictionary:
		_text(list,str(result.get("error","大厅读取失败。")),15,GOLD)
		return
	var rooms: Array = result.data.get("rooms", []) if result.data.get("rooms") is Array else []
	var waiting := int(result.data.get("waiting", 0))
	_label(list,"%d 个公开房间%s" % [rooms.size(), (" · %d 人正在随机匹配" % waiting) if waiting > 0 else ""],13,MUTED)
	if rooms.is_empty():
		_text(list,"大厅里还没有公开房间。点「创建公开房间」开一个，或者「随机匹配」等一位对手。",15,Color("d5d9de"))
		return
	for room in rooms:
		if not room is Dictionary: continue
		var row:=PanelContainer.new();row.add_theme_stylebox_override("panel",ChaoUI.style(Color("ffffff12"),Color("ffffff22"),0,10));list.add_child(row)
		var line:=_hbox(row,12)
		var who:=_vbox(line,2);who.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_label(who,str(room.get("title","")) if not str(room.get("title","")).is_empty() else "联网房间",17)
		var host: Variant = room.get("host")
		_label(who,"房主 %s · 房间号 %s · %s" % [str(host) if host is String else "游客", str(room.get("code","")), "对局中" if room.get("playing",false) else "等待对手"],13,MUTED)
		var code := str(room.get("code",""))
		if room.get("playing",false): _button(line,"观战",func():_join_room(code,true))
		else: _button(line,"加入",func():_join_room(code,false),true)

## Joins (or watches) a room by its code, as the 加入房间 dialog does.
func _join_room(code: String, watch: bool) -> void:
	if not _online_signed_in() or not _can_begin_match(): return
	online_room_code = code
	match_controller.account_token = BHAccount.token()
	var err: int
	if watch:
		match_controller.commander_name = str(store.account_identity.get("display_name",store.settings.get("player_name","指挥官")))
		err = match_controller.watch_online(code, 0)
	else:
		var deck := _prepare_match()
		if deck.is_empty(): return
		err = match_controller.join_online(code, deck.deck, deck.get("keyword_definitions", store.keyword_definitions))
	if err != OK: _notify(("观战失败：" if watch else "加入失败：") + error_string(err)); return
	_navigate("battle")

## Random matching: wait in the relay's queue; whichever side the relay picks hosts a room, the other joins it.
func _random_match() -> void:
	if not _online_signed_in() or not _can_begin_match(): return
	if _prepare_match().is_empty(): return
	if is_instance_valid(matchmaker):
		matchmaker.cancel(); matchmaker.queue_free()
	matchmaker = preload("res://scripts/network/matchmaker.gd").new()
	matchmaker.token = BHAccount.token()
	matchmaker.protocol = match_controller.PROTOCOL
	add_child(matchmaker)
	var panel := _modal("随机匹配")
	var status := _text(panel,"正在寻找对手……",16,Color("d5d9de"))
	_text(panel,"找到对手后会自动开始，房间号不用手动输入。",13,MUTED)
	var searcher: Node = matchmaker
	_button(panel,"取消匹配",func():
		if is_instance_valid(searcher): searcher.cancel()
		_close_modal())
	searcher.waiting.connect(func(paired: bool):
		if is_instance_valid(status): status.text = "找到对手，正在建立房间……" if paired else "正在寻找对手……")
	searcher.matched_host.connect(func():
		var deck := _prepare_match()
		if deck.is_empty():
			searcher.cancel(); _close_modal(); return
		match_controller.account_token = BHAccount.token()
		var err: int = match_controller.host_online(deck.deck, deck.get("keyword_definitions", store.keyword_definitions))
		if err != OK:
			_notify("建房失败：" + error_string(err)); searcher.cancel(); _close_modal(); return
		match_controller.multiplayer.multiplayer_peer.room_ready.connect(func(code: String):
			if is_instance_valid(searcher): searcher.send_room(code))
		_close_modal()
		_navigate("battle"))
	searcher.matched_join.connect(func(code: String):
		_close_modal()
		_join_room(code,false))
	searcher.failed.connect(func(message: String):
		if is_instance_valid(overlay): _close_modal()
		_notify(message))
	if searcher.start() != OK:
		_close_modal()
		_notify("无法连接匹配服务，请检查网络。")

func _terminal_mode_pressed(id: String) -> void:
	audio_system.sound("open")
	match id:
		"watch": _online_join_dialog(true)
		"record": _navigate("profile")
		_:
			if terminal_tab!=id:
				terminal_tab=id
				_render()

## Online players and today's matches from the relay.
func _terminal_status(tile: HomeTile) -> void:
	var result:Dictionary=await BHAccount.fetch_json(self,"https://chao.xiangwu.cc/relay/health")
	if not is_instance_valid(tile): return
	if result.ok and result.data is Dictionary:
		tile.note="在线 %d · 今日对局 %d · 进行中 %d"%[int(result.data.get("online",0)),int(result.data.get("matches_today",0)),int(result.data.get("matches_live",0))]
	else: tile.note="暂时无法连接联机服务"
	tile.queue_redraw()

## The mode bar along the bottom: the current mode shows its name under a marker.
func _terminal_bar(parent: Control) -> void:
	var bar:=PanelContainer.new();bar.name="TerminalModes"
	var box:=StyleBoxFlat.new();box.bg_color=Color("1a1c20e8");box.border_width_top=1;box.border_color=Color("ffffff22")
	box.content_margin_top=6;box.content_margin_bottom=6;bar.add_theme_stylebox_override("panel",box);parent.add_child(bar)
	var row:=HBoxContainer.new();row.alignment=BoxContainer.ALIGNMENT_CENTER;row.add_theme_constant_override("separation",8 if mobile else 26);bar.add_child(row)
	for mode in [["terminal","终端","house"],["lobby","大厅","search"],["online","联网对战","wifi"],["practice","练习","swords"],["lan","局域网","monitor"],["watch","观战","eye"],["record","战绩","chart-no-axes-column"]]:
		var active:bool=terminal_tab==mode[0]
		var button:=Button.new();button.name="Mode_"+mode[0];button.flat=true;button.focus_mode=Control.FOCUS_NONE
		button.icon=ChaoUI.icon(mode[2]);button.expand_icon=false;button.text=mode[1]
		button.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP;button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("icon_max_width",30);button.custom_minimum_size=Vector2(92,64)
		button.add_theme_font_size_override("font_size",13)
		button.add_theme_color_override("font_color",Color.WHITE if active else Color("8d9298"))
		button.add_theme_color_override("icon_normal_color",Color.WHITE if active else Color("8d9298"))
		button.add_theme_color_override("font_hover_color",Color.WHITE);button.add_theme_color_override("icon_hover_color",Color.WHITE)
		button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		if active:
			var marker:=ColorRect.new();marker.color=ChaoUI.CYAN;marker.custom_minimum_size=Vector2(0,3)
			marker.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE);marker.offset_top=-3;marker.mouse_filter=Control.MOUSE_FILTER_IGNORE;button.add_child(marker)
		button.pressed.connect(_terminal_mode_pressed.bind(str(mode[0])))
		row.add_child(button)

## BHworks account line in the online panel. Online rooms need a logged-in account with the game_access permission
## (checked by the relay); the relay shows the account name to the other players.
func _bh_account_row(parent: Control) -> void:
	var row:=_hbox(parent,10)
	var account:=BHAccount.account_name()
	_text(row,("BHworks 账户：" + account) if not account.is_empty() else "联网对战需要登录 BHworks 账户",14,GREEN if not account.is_empty() else GOLD)
	_spacer(row)
	if account.is_empty():
		_button(row,"登录",_bh_login_dialog,true)
		_button(row,"注册  ↗",func():OS.shell_open(BHAccount.REGISTER_URL))
	else:
		_button(row,"退出登录",func():
			BHAccount.clear()
			_notify("已退出 BHworks 账户。")
			_render()
		)

## Logged in from the start-up title screen: carry straight on into the game.
func _bh_logged_in_at_startup() -> void:
	if _boot_loading and is_instance_valid(startup) and startup.phase == "title": startup._to_link()

func _bh_login_dialog() -> void:
	var panel := _modal("登录 BHworks 账户")
	_text(panel, "和地下城联机共用的账户。进入游戏和联网对战都需要登录，对手会看到你的账号名；本机只保存登录凭证，不保存密码，30 天后需重新登录。", 14, MUTED)
	_button(panel, "在浏览器中登录", _bh_browser_login, true)
	_text(panel, "推荐：在 xiangwu.cc 网页上登录并确认，不用在游戏里输入密码。用 GitHub 登录 BHworks 的账户只能用这种方式。", 13, MUTED)
	_label(panel, "或用账号密码登录", 16, MUTED)
	_label(panel, "账号名", 16, MUTED)
	var username := _line(panel, "", "3～16 个英文字母、数字或下划线")
	username.max_length = 16
	_label(panel, "密码", 16, MUTED)
	var password := _line(panel, "", "密码")
	password.secret = true
	password.max_length = 128
	# Two-step verification: shown once the site asks for it (code "totp_required"). The authenticator's 6-digit code,
	# or one of the account's recovery codes.
	var second := _vbox(panel, 6)
	second.name = "TwoStep"
	second.visible = false
	var second_label := _label(second, "两步验证码", 16, MUTED)
	var second_code := _line(second, "", "身份验证器上的 6 位数字")
	second_code.name = "TwoStepCode"
	second_code.max_length = 32
	var use_recovery := [false]
	var switch := _button(second, "改用恢复码", func(): pass)
	switch.pressed.connect(func():
		use_recovery[0] = not use_recovery[0]
		second_label.text = "恢复码" if use_recovery[0] else "两步验证码"
		second_code.placeholder_text = "形如 abcde-fghjk，每个只能用一次" if use_recovery[0] else "身份验证器上的 6 位数字"
		switch.text = "改用验证码" if use_recovery[0] else "改用恢复码"
		second_code.text = ""
		second_code.grab_focus())
	var busy := [false]
	var submit := func():
		if busy[0]: return
		if second.visible and second_code.text.strip_edges().is_empty():
			_notify("请输入恢复码。" if use_recovery[0] else "请输入两步验证码。")
			return
		busy[0] = true
		var entered := second_code.text if second.visible else ""
		var result: Dictionary = await BHAccount.login(self, username.text, password.text, "" if use_recovery[0] else entered, entered if use_recovery[0] else "")
		busy[0] = false
		if not result.ok:
			match str(result.get("code", "")):
				"totp_required":
					second.visible = true
					second_code.grab_focus()
					_notify("这个账户开启了两步验证，请输入验证码。")
				"totp_invalid":
					second_code.text = ""
					second_code.grab_focus()
					_notify(result.error)
				_: _notify(result.error)
			return
		_close_modal()
		_notify("已登录 BHworks：" + str(result.name))
		_bh_logged_in_at_startup()
		_render()
	password.text_submitted.connect(func(_value): submit.call())
	second_code.text_submitted.connect(func(_value): submit.call())
	_button(panel, "用密码登录", submit)
	_button(panel, "没有账户？在 xiangwu.cc 注册  ↗", func(): OS.shell_open(BHAccount.REGISTER_URL))
	_button(panel, "忘记密码或管理账户  ↗", func(): OS.shell_open(BHAccount.ACCOUNT_URL))

## Browser login: the game shows a code, the player confirms it on xiangwu.cc (password or GitHub), and the game
## polls until the site hands over the token. Closing the dialog stops the polling.
func _bh_browser_login() -> void:
	bh_device_serial += 1
	var serial := bh_device_serial
	var panel := _modal("在浏览器中登录")
	var status := _text(panel, "正在向 xiangwu.cc 申请登录码…", 15, MUTED)
	var started: Dictionary = await BHAccount.device_start(self)
	if serial != bh_device_serial or not is_instance_valid(panel) or not panel.is_inside_tree(): return
	if not started.ok:
		status.text = started.error
		_button(panel, "重试", _bh_browser_login, true)
		return
	status.text = "已在浏览器中打开 xiangwu.cc。登录后核对页面上的登录码与下面一致，再点“确认授权”。"
	var code := _label(panel, str(started.user_code), 40, GOLD)
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var waiting := _text(panel, "等待确认…", 14, MUTED)
	_button(panel, "重新打开浏览器  ↗", func(): OS.shell_open(started.verify_url))
	_button(panel, "取消", func():
		bh_device_serial += 1
		_close_modal()
	)
	OS.shell_open(started.verify_url)
	var interval := float(started.interval)
	var deadline := Time.get_ticks_msec() / 1000.0 + float(started.expires_in)
	var failures := 0
	while true:
		await get_tree().create_timer(interval).timeout
		if serial != bh_device_serial or not is_instance_valid(panel) or not panel.is_inside_tree(): return
		if Time.get_ticks_msec() / 1000.0 > deadline:
			waiting.text = "登录码已过期，请重新开始。"
			_button(panel, "重新开始", _bh_browser_login, true)
			return
		var reply: Dictionary = await BHAccount.device_poll(self, started.device_code)
		if serial != bh_device_serial or not is_instance_valid(panel) or not panel.is_inside_tree(): return
		match str(reply.status):
			"ok":
				bh_device_serial += 1
				_close_modal()
				_notify("已登录 BHworks：" + str(reply.name))
				_bh_logged_in_at_startup()
				_render()
				return
			"pending":
				failures = 0
				interval = float(reply.get("interval", interval))
			"slow_down":
				interval = maxf(interval, float(reply.get("interval", interval))) + 2.0
			"offline":
				failures += 1
				interval = minf(interval * 1.5, 20.0)
				waiting.text = "网络不稳定，正在重试…（第 %d 次）" % failures
			"denied":
				waiting.text = "已在浏览器中取消登录。"
				return
			_:
				waiting.text = str(reply.get("error", "登录码已失效，请重新开始。"))
				_button(panel, "重新开始", _bh_browser_login, true)
				return

func _lan_dialog() -> void:
	var network := _modal("局域网直连")
	var address := _line(network, host_address, "主机 IP，例如 192.168.1.10")
	address.text_changed.connect(func(value): host_address = value)
	var port := SpinBox.new()
	port.min_value = 1024
	port.max_value = 65535
	port.value = port_number
	port.prefix = "UDP 端口  "
	port.value_changed.connect(func(value): port_number = int(value))
	network.add_child(port)
	var my_ips: Array[String] = []
	for address_value in IP.get_local_addresses():
		if address_value.begins_with("192.168.") or address_value.begins_with("10."):
			my_ips.append(address_value)
	_text(network, "本机局域网地址：" + (" / ".join(my_ips) if not my_ips.is_empty() else "请查看系统网络设置"), 13, GOLD)
	_text(network, "双方需要使用相同版本，并位于同一局域网或可互通的网络。", 13, MUTED)
	var actions := _hbox(network)
	_button(actions, "创建房间", func(): _close_modal(); _host_match(), true)
	_button(actions, "加入房间", func(): _close_modal(); _join_match())
	_button(actions, "观战", func(): _close_modal(); _lan_watch_dialog())

func _lan_watch_dialog() -> void:
	var panel := _modal("局域网观战")
	_text(panel, "观战不需要牌组，最多 %d 人。选择要跟随的一方：会看到这一方的手牌，本局视角固定。" % MatchController.MAX_SPECTATORS, 15, MUTED)
	_text(panel, "房主地址：%s · UDP %d" % [host_address if not host_address.is_empty() else "（未填写）", port_number], 13, GOLD)
	for seat in [0, 1]:
		_button(panel, "跟随房主" if seat == 0 else "跟随加入方", _watch_match.bind(seat), seat == 0)

func _watch_match(seat: int) -> void:
	_close_modal()
	if match_controller.mode != "menu":
		_notify("请先离开当前对局或观战。")
		return
	match_controller.commander_name = str(store.account_identity.get("display_name",store.settings.get("player_name","指挥官")))
	var err: int = match_controller.watch_game(host_address, seat, port_number)
	if err != OK: _notify("观战失败：" + ("请填写房主地址" if err == ERR_INVALID_PARAMETER else error_string(err))); return
	_navigate("battle")

func _refresh_cloud_rooms() -> void:
	if cloud_loading: return
	cloud_loading = true
	var result := await store.request("/v1/rooms")
	cloud_loading = false
	if result.ok: cloud_rooms = result.data.get("rooms", [])
	else: _notify(result.error)
	if page == "network": _render()

func _start_cloud(room_id: String) -> void:
	if cloud_loading or not _can_begin_match(): return
	cloud_loading = true
	await store.refresh()
	var prepared := store.cloud_deck_refs()
	if not prepared.ok:
		cloud_loading = false
		_notify(prepared.error)
		return
	var error: int = await match_controller.start_cloud(store, prepared.get("deck", prepared.get("refs", [])), room_id, prepared.get("headquarters"))
	cloud_loading = false
	if error != OK: return
	_navigate("battle")

func _choose_spectator(room_id: String) -> void:
	if cloud_loading: return
	if match_controller.mode!="menu":
		if match_controller.spectating and room_id in [match_controller.cloud_room_id,match_controller.cloud_room_code]: _navigate("battle")
		else: _notify("请先离开当前对局或观战。")
		return
	cloud_loading=true
	var result: Dictionary=await store.request("/v1/rooms")
	cloud_loading=false
	if not result.get("ok",false): _notify(str(result.get("error","无法读取房间")));return
	cloud_rooms=result.data.get("rooms",[])
	for room in cloud_rooms:
		if room_id not in [str(room.room_id),str(room.code)]: continue
		if room.status not in ["active","suspended"]: _notify("对局开始后才能观战。");return
		var panel:=_modal("选择跟随玩家")
		_text(panel,"只显示所选一方的手牌，本局视角固定。",16,MUTED)
		var names: Array=room.get("commanders",["房主","对手"])
		for seat in [0,1]:
			if room.get("followed_player")!=null and int(room.followed_player)!=seat: continue
			_button(panel,str(names[seat]),_start_spectating.bind(str(room.room_id),seat),true)
		return
	_notify("未找到正在进行的房间。")

func _start_spectating(room_id: String, seat: int) -> void:
	if cloud_loading or match_controller.mode!="menu": return
	_close_modal()
	cloud_loading=true
	var error: int=await match_controller.watch_cloud(store,room_id,seat)
	cloud_loading=false
	if error==OK: _navigate("battle")
	elif page=="network": _render()

func _start_solo() -> void:
	if not _can_begin_match(): return
	match_controller.faction_catalog = store.factions.duplicate(true)
	match_controller.main_sin = store.main_sin
	match_controller.ally_sin = store.ally_sin
	match_controller.commander_name = str(store.account_identity.get("display_name",store.settings.get("player_name","指挥官")))
	match_controller.character_id = CharacterCatalog.selected()
	match_controller.main_faction_id = store.main_faction_id
	var deck := store.compile_deck()
	if not deck.ok: _notify(deck.error); return
	match_controller.headquarters=deck.headquarters
	var err: String = match_controller.start_solo(deck.deck, deck.get("keyword_definitions", store.keyword_definitions))
	if not err.is_empty(): _notify(err); return
	_navigate("battle")

func _host_match() -> void:
	if not _can_begin_match(): return
	match_controller.faction_catalog = store.factions.duplicate(true)
	match_controller.main_sin = store.main_sin
	match_controller.ally_sin = store.ally_sin
	match_controller.commander_name = str(store.account_identity.get("display_name",store.settings.get("player_name","指挥官")))
	match_controller.character_id = CharacterCatalog.selected()
	match_controller.main_faction_id = store.main_faction_id
	var deck := store.compile_deck()
	if not deck.ok: _notify(deck.error); return
	match_controller.headquarters=deck.headquarters
	var err: int = match_controller.host_game(deck.deck, deck.get("keyword_definitions", store.keyword_definitions), port_number)
	if err != OK: _notify("房间创建失败：" + error_string(err)); return
	_navigate("battle")

func _join_match() -> void:
	if not _can_begin_match(): return
	match_controller.faction_catalog = store.factions.duplicate(true)
	match_controller.main_sin = store.main_sin
	match_controller.ally_sin = store.ally_sin
	match_controller.commander_name = str(store.account_identity.get("display_name",store.settings.get("player_name","指挥官")))
	match_controller.character_id = CharacterCatalog.selected()
	match_controller.main_faction_id = store.main_faction_id
	var deck := store.compile_deck()
	if not deck.ok: _notify(deck.error); return
	match_controller.headquarters=deck.headquarters
	var err: int = match_controller.join_game(host_address, deck.deck, deck.get("keyword_definitions", store.keyword_definitions), port_number)
	if err != OK: _notify("加入失败：" + error_string(err)); return
	_navigate("battle")

## Copies the deck and commander settings into match_controller; {} when the deck cannot be used.
func _prepare_match() -> Dictionary:
	if not _can_begin_match(): return {}
	match_controller.faction_catalog = store.factions.duplicate(true)
	match_controller.main_sin = store.main_sin
	match_controller.ally_sin = store.ally_sin
	match_controller.commander_name = str(store.account_identity.get("display_name",store.settings.get("player_name","指挥官")))
	match_controller.character_id = CharacterCatalog.selected()
	match_controller.main_faction_id = store.main_faction_id
	var deck := store.compile_deck()
	if not deck.ok:
		_notify(deck.error)
		return {}
	match_controller.headquarters=deck.headquarters
	return deck

## Online rooms need a BHworks account: without one the login dialog opens instead.
func _online_signed_in() -> bool:
	if not BHAccount.token().is_empty(): return true
	_bh_login_dialog()
	_notify("联网对战需要先登录 BHworks 账户。")
	return false

## public: the room is listed in the online lobby while it waits for an opponent.
func _host_online(public := false) -> void:
	if not _online_signed_in(): return
	var deck := _prepare_match()
	if deck.is_empty(): return
	match_controller.account_token = BHAccount.token()
	var title := (BHAccount.account_name() + " 的房间") if public else ""
	var err: int = match_controller.host_online(deck.deck, deck.get("keyword_definitions", store.keyword_definitions), public, title)
	if err != OK: _notify("联网房间创建失败：" + error_string(err)); return
	var announce := func(_code := ""):
		var code: String = match_controller.online_code
		if code.is_empty(): return
		DisplayServer.clipboard_set(code)
		_notify("联网房间号 %s 已复制，发给对手即可加入。" % code)
	match_controller.multiplayer.multiplayer_peer.room_ready.connect(announce)
	_navigate("battle")

func _online_join_dialog(watch: bool) -> void:
	if not _online_signed_in(): return
	var panel := _modal("联网观战" if watch else "加入联网房间")
	_text(panel, "输入房主给你的 6 位房间号。" + ("观战不需要牌组，选择要跟随的一方：会看到这一方的手牌。" if watch else "双方需要使用相同版本。"), 15, MUTED)
	var code := _line(panel, online_room_code, "房间号，例如 K7Q2MX")
	code.max_length = 6
	code.text_changed.connect(func(value): online_room_code = value.strip_edges().to_upper())
	if watch:
		for seat in [0, 1]:
			_button(panel, "跟随房主" if seat == 0 else "跟随加入方", func():
				_close_modal()
				if not _can_begin_match(): return
				match_controller.commander_name = str(store.account_identity.get("display_name",store.settings.get("player_name","指挥官")))
				match_controller.account_token = BHAccount.token()
				var err: int = match_controller.watch_online(online_room_code, seat)
				if err != OK: _notify("观战失败：" + ("请输入 6 位房间号" if err == ERR_INVALID_PARAMETER else error_string(err))); return
				_navigate("battle")
			, seat == 0)
		return
	_button(panel, "加入", func():
		_close_modal()
		var deck := _prepare_match()
		if deck.is_empty(): return
		match_controller.account_token = BHAccount.token()
		var err: int = match_controller.join_online(online_room_code, deck.deck, deck.get("keyword_definitions", store.keyword_definitions))
		if err != OK: _notify("加入失败：" + ("请输入 6 位房间号" if err == ERR_INVALID_PARAMETER else error_string(err))); return
		_navigate("battle")
	, true)

## Anti-aliasing of the whole window (2D and 3D multisampling), on unless the player turned it off in 设置 → 画面.
## Phones use 2x, which smooths edges at a lower cost; the 3D battle stage sets its own level from the quality.
func _antialiasing_enabled() -> bool:
	var config:=ConfigFile.new();config.load("user://visuals.cfg")
	return bool(config.get_value("graphics","antialiasing",true))

func _apply_antialiasing() -> void:
	var level:=(Viewport.MSAA_2X if mobile else Viewport.MSAA_4X) if _antialiasing_enabled() else Viewport.MSAA_DISABLED
	get_window().msaa_2d=level
	get_window().msaa_3d=level

func _can_begin_match() -> bool:
	if match_controller.mode != "menu":
		_notify("已有一场对局或房间，请先返回当前战局并退出。")
		_navigate("battle")
		return false
	return true

func _battle() -> void:
	var state := match_controller.state
	if state.is_empty():
		var waiting := _panel(content)
		waiting.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_label(waiting, "等待对手进入战场", 35, GOLD)
		if match_controller.mode == "cloud":
			_label(waiting, "房间号  " + match_controller.cloud_room_code, 40, CREAM)
		_text(waiting, match_controller.status, 18, MUTED)
		_text(waiting, "对手加入后将自动校验双方卡牌与词条，然后开始对战。", 16, MUTED)
		_button(waiting, "取消并返回", func(): match_controller.leave_game(); _navigate("network"))
		return
	battle_view = BattleViewScript.new()
	battle_view.emote_service=emotes
	battle_view.emote_requested.connect(match_controller.send_emote)
	battle_view.state = state
	battle_view.me = match_controller.local_player
	battle_view.connected = match_controller.connected
	battle_view.solo = match_controller.mode == "solo"
	battle_view.spectating = match_controller.spectating
	battle_view.commander = str(store.account_identity.get("display_name",store.settings.get("player_name", "指挥官")))
	battle_view.selected_hand = selected_hand
	battle_view.selected_unit = selected_unit
	battle_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	battle_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battle_view.hand_clicked.connect(_hand_clicked)
	battle_view.action_requested.connect(_act)
	battle_view.cancel_requested.connect(func(): selected_hand = ""; selected_unit = -1; _render())
	battle_view.menu_requested.connect(_leave_match_dialog)
	battle_view.help_requested.connect(_battle_help)
	battle_view.history_requested.connect(_battle_history)
	battle_view.finish_requested.connect(func(): match_controller.leave_game(); _navigate("network"))
	content.add_child(battle_view)

func _battle_history() -> void:
	var panel := _modal("战场记录")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(650, 360)
	panel.add_child(scroll)
	var entries := _vbox(scroll, 10)
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for entry in match_controller.state.get("log", []):
		_text(entries, str(entry), 15, MUTED)
func _hand_clicked(card: Dictionary) -> void:
	# Only a deployed card awaiting its effect target can latch this state.
	if not is_instance_valid(battle_view) or battle_view.pending_deployment.get("hand_id","")!=str(card.instance_id):return
	selected_unit = -1
	selected_hand = str(card.instance_id)
	_render()

func _selection_hint() -> String:
	if is_instance_valid(battle_view) and not battle_view.pending_deployment.is_empty(): return "选择高亮目标以完成部署效果。"
	return "按住卡牌拖动，松手出牌或行动。拖回原处或松在无效位置取消。"

func _act(action: Dictionary) -> void:
	if match_controller.spectating: return
	match_controller.submit_action(action)
	selected_hand = ""
	selected_unit = -1
	if page == "battle": _render()

func _battle_updated() -> void:
	selected_hand = ""
	selected_unit = -1
	if page in ["battle", "network"] and not match_controller.state.is_empty():
		page = "battle"
		_render()

func _match_status() -> void:
	_notify(match_controller.status)
	if page == "battle": _render()

func _leave_match_dialog() -> void:
	if match_controller.spectating:
		var watching:=_modal("观战菜单")
		_button(watching,"声音与动效",_audio_dialog)
		_button(watching,"退出观战",func(): match_controller.leave_game();_close_modal();_navigate("network"))
		return
	var panel := _modal("对局菜单")
	if match_controller.mode=="solo": _button(panel,"练习控制台 · F8",_open_practice_console)
	_button(panel, "声音与动效", _audio_dialog)
	_button(panel, "游戏规则", _battle_help)
	_text(panel, "退出将关闭当前连接。若要认输，请先发送投降行动。", 16, MUTED)
	_button(panel, "投降", func(): _act({"type":"concede"}); _close_modal())
	_button(panel, "离开并返回", func(): match_controller.leave_game(); _close_modal(); _navigate("network"))
	if match_controller.mode in ["client", "cloud"]:
		_button(panel, "尝试重新连接", func(): match_controller.reconnect_game(); _close_modal())

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F8 and page=="battle" and match_controller.mode=="solo":
		get_viewport().set_input_as_handled()
		_open_practice_console()

func _open_practice_console() -> void:
	if match_controller.mode!="solo" or match_controller.spectating: return
	if is_instance_valid(practice_console): return
	_close_modal()
	selected_hand="";selected_unit=-1
	var catalog: Array=[]
	for record in store.cards:
		var compiled:=store.compile_record(record)
		if compiled.get("ok",false):
			if record.get("art") is Dictionary: compiled["art_id"]=str(record.art.get("id",""))
			catalog.append(compiled)
	practice_console=preload("res://scripts/ui/practice_console.gd").new()
	practice_console.controller=match_controller
	practice_console.catalog=catalog
	if is_instance_valid(battle_view):
		battle_view.emote_hud.input_blocked=true
	practice_console.dismissed.connect(func():
		practice_console=null
		if is_instance_valid(battle_view): battle_view.emote_hud.input_blocked=false
		_render())
	add_child(practice_console)

func _battle_help() -> void:
	var panel := _modal("前线规则")
	_text(panel, "操作：按住卡牌拖动，松手出牌或行动。按住己方单位拖向敌军或总部进行攻击，拖向前线进行移动。拖回原处或松在无效位置取消，也可按右键或 Esc 取消。点击卡牌只查看信息；效果需要另选目标时，按提示完成选择。", 17)
	_text(panel, "双方总部 20 生命。每回合增加一个资源槽并补满资源，抽一张牌。\n\n单位部署在后援线，通常下回合才能行动。步兵和坦克可进入无敌军占据的前线。步兵推进后不能攻击，坦克可以。前线单位能攻击敌方后援与总部。\n\n炮兵与飞机可以远程攻击。炮兵不受反击，轰炸机仅遭飞机反击。守护仅保护同阵线左右紧邻的友方目标（包括总部）；炮兵、轰炸机和技能伤害不受守护限制。\n\n突击允许刚部署的单位行动。单位每回合最多移动一次，默认攻击一次，额外攻击次数以卡牌效果为准。每次移动和攻击分别支付当前行动费用。", 17)

func _settings() -> void:
	_heading("设置","")
	var row:=_hbox(content,24);row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var categories:=_vbox(row,6);categories.custom_minimum_size.x=148
	for entry in [["display","显示与场景","monitor"],["audio","声音与动效","volume-2"],["about","关于","book-open"]]:
		var button:=_button(categories,entry[1],func():settings_tab=entry[0];_render())
		button.set_meta("caption",entry[1]);ChaoUI.skin_button(button,false,entry[2]);ChaoUI.nav_button(button,settings_tab==entry[0],false)
	var scroll:=ScrollContainer.new();scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;row.add_child(scroll)
	var body:=_vbox(scroll,20);body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	match settings_tab:
		"display":
			var home_scene:=_panel(body);_label(home_scene,"主界面场景",24)
			_home_scene_picker(home_scene)
			var panel:=_panel(body);_label(panel,"战场场景",24)
			_text(panel,"对战时使用的 3D 场景。主界面选了 3D 场景时，两边保持一致。",13,MUTED)
			var options:=_hbox(panel,14)
			for entry in BattleSceneCatalog.entries():
				var tile:=_panel(options);tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				_label(tile,str(entry.name),22);_label(tile,str(entry.get("subtitle","")),13,MUTED)
				var active:bool=entry.id==BattleSceneCatalog.selected()
				_button(tile,"使用中" if active else "选择场景",func():
					BattleSceneCatalog.choose(entry.id);menu_backdrop.refresh_scene();_render()
				,active)
			var character:=_panel(body);_label(character,"角色",24)
			var character_row:=_hbox(character,14)
			_label(character_row,str(CharacterCatalog.info().name),18);_spacer(character_row)
			_button(character_row,"更换角色",_character_dialog)
			var hq_toggle:=CheckButton.new()
			hq_toggle.name="Character_hq"
			hq_toggle.text="对局中总部格显示角色"
			hq_toggle.button_pressed=CharacterCatalog.hq_enabled()
			hq_toggle.custom_minimum_size.y=48 if mobile else 32
			hq_toggle.toggled.connect(func(value):
				CharacterCatalog.set_hq_enabled(value)
				if is_instance_valid(battle_view): battle_view.refresh_characters()
			)
			character.add_child(hq_toggle)
			_text(character,"角色显示在主界面和对局中的总部格里，只改变形象，不影响规则。关闭后总部格恢复为总部卡样式（名称、卡面和血量），胜负特写不受影响。",13,MUTED)
			var graphics:=_panel(body);_label(graphics,"画质",24)
			var quality:=_option(graphics,["轻量 · 降低阴影和渲染开销","均衡 · 推荐","高 · 更平滑的边缘"],maxi(0,["low","balanced","high"].find(BattleSceneCatalog.quality)))
			quality.item_selected.connect(func(index):BattleSceneCatalog.choose(BattleSceneCatalog.selected(),["low","balanced","high"][index]);menu_backdrop.refresh_scene())
			var smoothing:=CheckButton.new()
			smoothing.name="Graphics_antialiasing"
			smoothing.text="抗锯齿（让卡牌、文字和图形边缘更平滑）"
			smoothing.button_pressed=_antialiasing_enabled()
			smoothing.custom_minimum_size.y=48 if mobile else 32
			smoothing.toggled.connect(func(value):
				var config:=ConfigFile.new();config.load("user://visuals.cfg")
				config.set_value("graphics","antialiasing",value);config.save("user://visuals.cfg")
				_apply_antialiasing())
			graphics.add_child(smoothing)
			_text(graphics,"场景和画质仅影响本机画面。抗锯齿在较旧的手机上可能略微增加耗电。",13,MUTED)
		"audio":
			var panel:=_panel(body);_label(panel,"声音与动效",24);_audio_controls(panel)
			var controls:=_panel(body);_label(controls,"表情",24);_button(controls,"配置轮盘",_emote_dialog)
		"about":
			var panel:=_panel(body);_label(panel,"巢战",42);_label(panel,ClientUpdate.current_version,18,GOLD)
			_text(panel,"卡库启动时自动更新，GitHub 连不上时会改用镜像。客户端新版本从 GitHub Releases 下载，安装包经过签名校验。",15,MUTED)
			_update_controls(panel)
			var developer:=CheckButton.new()
			developer.name="DeveloperMode"
			developer.text="开发者模式"
			developer.tooltip_text="显示卡牌的历史版本选择等调试功能。"
			developer.button_pressed=_developer_mode()
			developer.custom_minimum_size.y=48 if mobile else 32
			developer.toggled.connect(func(value):
				store.settings["developer_mode"]="1" if value else ""
				store.save_profile()
				if not value:
					library_versions.clear())
			panel.add_child(developer)
			_button(panel,"版本发布页  ↗",func():OS.shell_open(ClientUpdate.RELEASES))
			_button(panel,"反馈问题  ↗",func():_open_issue("[报错] ","",""))
			if not mobile:_button(panel,"打开本地档案目录",func():OS.shell_open(ProjectSettings.globalize_path("user://")))
			_text(panel,"场景模型 · Kenney
材质与环境光 · Poly Haven
界面图标 · Lucide
主界面场景图与音乐、登录界面音乐（明日方舟登录曲） · 《明日方舟》（鹰角网络），仅用于非盈利同人创作",14,MUTED)
			_button(panel,"场景来源",_scene_credits)
			_button(panel,"资源来源与许可",func():
				var license_panel:=_modal("资源来源与许可")
				var license_text:=_editor(license_panel,FileAccess.get_file_as_string("res://assets/vendor/THIRD_PARTY.txt"),"",420)
				license_text.editable=false
			)

func _audio_dialog() -> void:
	_audio_controls(_modal("声音与动效"))

## Local music folder picker. Desktop only: Android/iOS/Web builds have no usable folder access here.
func _custom_music_controls(panel:VBoxContainer) -> void:
	if not OS.has_feature("pc") or mobile: return
	var section := _vbox(panel,8)
	section.name = "CustomMusic"
	_label(section,"自定义音乐",20)
	var folder := _text(section,"",14,MUTED)
	folder.name = "CustomMusic_folder"
	var status := _text(section,"",14,MUTED)
	status.name = "CustomMusic_status"
	var row := _hbox(section,10)
	var refresh := func():
		var path := audio_system.custom_music_dir()
		folder.text = "文件夹：" + (path if not path.is_empty() else "未选择")
		status.text = audio_system.custom_music_status()
	var pick := _button(row,"选择文件夹",func():
		var dialog := FileDialog.new()
		dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
		dialog.access = FileDialog.ACCESS_FILESYSTEM
		dialog.use_native_dialog = true
		dialog.title = "选择音乐文件夹"
		var current := audio_system.custom_music_dir()
		if not current.is_empty() and DirAccess.dir_exists_absolute(current): dialog.current_dir = current
		dialog.dir_selected.connect(func(path:String):
			audio_system.set_custom_music_dir(path)
			if is_instance_valid(folder) and is_instance_valid(status): refresh.call()
			dialog.queue_free()
		)
		dialog.canceled.connect(dialog.queue_free)
		add_child(dialog)
		dialog.popup_centered_ratio(0.6)
	)
	pick.name = "CustomMusic_pick"
	var clear := _button(row,"清除",func():
		audio_system.set_custom_music_dir("")
		refresh.call()
	)
	clear.name = "CustomMusic_clear"
	_spacer(row)
	var scopes := ["both","menu","battle"]
	var scope := _option(row,["替换菜单和战斗音乐","仅替换菜单音乐","仅替换战斗音乐"],maxi(0,scopes.find(audio_system.custom_music_scope())))
	scope.name = "CustomMusic_scope"
	scope.item_selected.connect(func(index): audio_system.set_custom_music_scope(scopes[index]))
	_text(section,"支持 mp3 / ogg / wav，随机播放，最多读取 %d 首（含一层子文件夹）。网易云等平台下载的 .ncm 是加密格式，无法播放；请使用你自己电脑上的普通音频文件。音乐只在本机播放，不会上传，也不会让对手听到。对局中场地卡自带的音乐仍会优先播放。" % Audio.CUSTOM_SCAN_LIMIT,13,MUTED)
	refresh.call()

func _audio_controls(panel:VBoxContainer) -> void:
	for item in [["master","总音量"],["music","音乐"],["effects","音效"]]:
		var key: String = item[0]
		var row := _hbox(panel)
		var caption := _label(row,item[1],18)
		caption.custom_minimum_size.x = 85
		var slider := HSlider.new()
		slider.name = "Audio_"+key
		slider.min_value = 0
		slider.max_value = 100
		slider.step = 1
		slider.value = roundf(float(audio_system.preferences[key])*100)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.custom_minimum_size = Vector2(280,48 if mobile else 34)
		row.add_child(slider)
		var value := _label(row,"%d%%" % slider.value,18,MUTED)
		value.custom_minimum_size.x = 60
		slider.value_changed.connect(func(amount):
			audio_system.set_preference(key,amount/100.0)
			value.text = "%d%%" % amount
		)
		slider.drag_ended.connect(func(changed):
			if changed and key == "effects": audio_system.sound("deploy")
		)
	var vfx_row := _hbox(panel)
	var vfx_caption := _label(vfx_row,"战斗特效",18)
	vfx_caption.custom_minimum_size.x = 85
	var vfx_levels := [1.0,0.5,0.0]
	var vfx_now := float(audio_system.preferences.get("vfx",1.0))
	var vfx_index := 0 if vfx_now >= 0.75 else (1 if vfx_now > 0.0 else 2)
	var vfx := _option(vfx_row,["高","低（粒子减半，无折射和震屏）","关"],vfx_index)
	vfx.name = "Audio_vfx"
	vfx.item_selected.connect(func(index): audio_system.set_preference("vfx",vfx_levels[index]))
	for item in [["muted","静音"],["background_mute","切到后台时静音"],["animations","界面动效"]]:
		var key: String = item[0]
		var toggle := CheckButton.new()
		toggle.name = "Audio_"+key
		toggle.text = item[1]
		toggle.button_pressed = audio_system.preferences[key]
		toggle.custom_minimum_size.y = 48 if mobile else 32
		toggle.toggled.connect(func(value): audio_system.set_preference(key,value))
		panel.add_child(toggle)
	_custom_music_controls(panel)
	var credits := _hbox(panel)
	_spacer(credits)
	_button(credits,"音频来源",func():
		var info := _modal("音频来源")
		_text(info,"音效 · Kenney 等（CC0 1.0）",17,MUTED)
		_text(info,"主界面场景音乐、登录界面音乐（明日方舟登录曲） · 《明日方舟》原声（鹰角网络 / 塞壬唱片-MSR），仅用于非盈利同人创作",15,MUTED)
	)
	_button(credits,"角色来源",func():
		var info := _modal("角色来源")
		for entry in CharacterCatalog.entries():
			if not str(entry.get("credits","")).is_empty():_text(info,str(entry.credits),17,MUTED)
	)
	_button(credits,"场景来源",_scene_credits)
	var scene_note:=_text(panel,"场景图与音乐来自《明日方舟》（鹰角网络），仅用于非盈利同人创作。",12,MUTED)
	scene_note.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT

func _store_changed() -> void:
	if is_instance_valid(emotes) and emotes.bind_store(store) and not _boot_loading: emotes.refresh()
	if connection_badge != null:
		connection_badge.text = store.connection_note
	if page in ["home","library","settings","profile"]:
		_render()

func _notify(value: String) -> void:
	if is_instance_valid(battle_view):battle_view.show_notice(value)
	info_text=value
	if is_instance_valid(footer):footer.text=""
	if value.is_empty():return
	if is_instance_valid(toast):remove_child(toast);toast.queue_free()
	toast=PanelContainer.new();toast.mouse_filter=Control.MOUSE_FILTER_IGNORE;toast.z_index=600
	toast.add_theme_stylebox_override("panel",ChaoUI.style(Color("172b35f5"),Color("c6c6c655"),9,16));add_child(toast)
	var text:=_text(toast,value,14);text.custom_minimum_size.x=minf(480,size.x-80)
	var token:=toast
	await get_tree().process_frame
	if not is_instance_valid(token):return
	token.position=Vector2((size.x-token.size.x)/2,size.y-token.size.y-26)
	audio_system.fade_in(token)
	await get_tree().create_timer(4.5).timeout
	if is_instance_valid(token):
		var tween:=token.create_tween();tween.tween_property(token,"modulate:a",0.0,0.2);tween.tween_callback(token.queue_free)

func _open_import_dialog() -> void:
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters = PackedStringArray(["*.json ; 卡牌定义 JSON"])
	add_child(dialog)
	dialog.file_selected.connect(func(path):
		var source_file := FileAccess.open(path, FileAccess.READ)
		if source_file == null: _notify("无法读取文件。"); dialog.queue_free(); return
		if source_file.get_length() > 32768: _notify("导入文件不能超过 32 KiB。"); dialog.queue_free(); return
		_edit_json(source_file.get_as_text())
		dialog.queue_free()
		_render()
	)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(850, 600))

func _export_card(record: Dictionary) -> void:
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.current_file = "card.card.json"
	dialog.filters = PackedStringArray(["*.json ; 卡牌定义 JSON"])
	add_child(dialog)
	dialog.file_selected.connect(func(path):
		var compiled := store.compile_record(record)
		if not compiled.get("ok", false):
			_notify("导出失败：" + str(compiled.get("error", "缺少词条依赖")))
			dialog.queue_free()
			return
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify({"package_version":"1","definition":record.definition,"definition_hash":compiled.definition_hash,"keyword_bindings":compiled.get("keyword_bindings",[])}, "\t"))
			_notify("卡牌已导出。")
		else: _notify("导出失败，请检查文件权限。")
		dialog.queue_free()
	)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(850, 600))

## Shows an exported deck: copy the JSON or save it as a file; 导入牌组 → JSON reads either.
func _export_deck_dialog(result: Dictionary, title: String) -> void:
	if not result.get("ok", false):
		_notify(str(result.get("error", "导出失败。")))
		return
	var panel := _modal("导出牌组")
	_text(panel, "“%s” · 40 张卡牌及总部，包含卡牌定义和词条，别人在“导入牌组 → JSON”里粘贴或选择这个文件即可导入。" % title, 14, MUTED)
	var editor := _editor(panel, str(result.text), "", 320)
	editor.name = "DeckExportJSON"
	editor.editable = false
	var actions := _hbox(panel)
	_button(actions, "复制 JSON", func(): DisplayServer.clipboard_set(str(result.text)); _notify("牌组 JSON 已复制。"), true)
	if not mobile:
		_button(actions, "保存为文件", func():
			var picker := FileDialog.new()
			picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
			picker.access = FileDialog.ACCESS_FILESYSTEM
			picker.filters = PackedStringArray(["*.json ; JSON"])
			picker.current_file = _deck_file_name(title)
			picker.file_selected.connect(func(path: String):
				var file := FileAccess.open(path, FileAccess.WRITE)
				if file == null: _notify("保存失败，请检查文件夹权限。")
				else:
					file.store_string(str(result.text))
					file.close()
					_notify("已保存：" + path.get_file())
				picker.queue_free()
			)
			picker.canceled.connect(picker.queue_free)
			add_child(picker)
			picker.popup_centered(Vector2i(850, 600))
		)

static func _deck_file_name(title: String) -> String:
	var name := title.strip_edges()
	for bad in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]: name = name.replace(bad, "_")
	return (name if not name.is_empty() else "牌组") + ".deck.json"

func _show_json(title: String, value: Dictionary) -> void:
	var panel := _modal(title)
	var editor := _editor(panel, JSON.stringify(value, "\t"), "", 380)
	editor.editable = false
	_button(panel, "复制 JSON", func(): DisplayServer.clipboard_set(editor.text); _notify("已复制。"))

func _modal(title: String, fixed_size: Vector2 = Vector2.ZERO) -> VBoxContainer:
	_close_modal(false)
	overlay = Control.new()
	# Above the start-up screen while it is shown (the title screen opens the BHworks login).
	overlay.z_index=1100 if _boot_loading else 500
	if is_instance_valid(battle_view) and is_instance_valid(battle_view.emote_hud): battle_view.emote_hud.input_blocked=true
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var shade := ColorRect.new()
	shade.color=Color(0.015,0.025,0.04,0.80)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_margin = MarginContainer.new()
	modal_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(modal_margin)
	_update_screen_margins()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if fixed_size == Vector2.ZERO:
		var modal_scroll := ScrollContainer.new()
		modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		modal_margin.add_child(modal_scroll)
		modal_scroll.add_child(center)
	else:
		modal_margin.add_child(center)
	var panel := _panel(center)
	if fixed_size == Vector2.ZERO:
		panel.custom_minimum_size.x=minf(760,ScreenLayout.safe_rect(self).size.x-64)
	else:
		var frame: Control = panel.get_parent()
		var fit := func(): frame.custom_minimum_size = fixed_size.min(ScreenLayout.safe_rect(self).size - Vector2(24, 24))
		overlay.resized.connect(fit)
		center.resized.connect(fit)
		fit.call_deferred()
	var header := _hbox(panel)
	_label(header,title,25,CREAM)
	_spacer(header)
	var close:=_button(header,"",_close_modal);ChaoUI.skin_button(close,false,"x");close.tooltip_text="关闭"
	audio_system.sound("open")
	audio_system.fade_in(overlay)
	return panel

func _close_modal(play_sound: bool = true) -> void:
	if is_instance_valid(battle_view) and is_instance_valid(battle_view.emote_hud): battle_view.emote_hud.input_blocked=false
	if is_instance_valid(overlay):
		if play_sound: audio_system.sound("close")
		remove_child(overlay)
		overlay.queue_free()
	overlay = null
	modal_margin = null

## The page title lives in the shell header; a subtitle, when given, sits on the board in dark ink.
func _heading(_title: String, subtitle: String) -> void:
	if subtitle.is_empty(): return
	var row := _hbox(content)
	_spacer(row)
	_label(row, subtitle, 12, ChaoUI.INK_MUTED)

func _label(parent: Control, value: String, font_size: int = 16, color: Color = CREAM) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", maxi(17, font_size) if mobile else font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _text(parent: Control, value: String, font_size: int = 16, color: Color = CREAM) -> Label:
	var label := _label(parent, value, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

func _vbox(parent: Node, separation: int = 12) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	parent.add_child(box)
	return box

func _hbox(parent: Node, separation: int = 12) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	parent.add_child(box)
	return box

func _button(parent: Control,value:String,callback:Callable,primary:bool=false) -> Button:
	var button:=Button.new();button.text=value
	ChaoUI.skin_button(button,primary)
	button.custom_minimum_size.y=48 if mobile else 42
	button.pressed.connect(callback);parent.add_child(button)
	return button

func _panel(parent: Control) -> VBoxContainer:
	var panel:=PanelContainer.new();panel.add_theme_stylebox_override("panel",ChaoUI.slab(ChaoUI.SLAB,Color("ffffff38"),22));parent.add_child(panel)
	var box:=_vbox(panel,16)
	box.resized.connect(func():
		panel.size_flags_horizontal=box.size_flags_horizontal
		panel.size_flags_vertical=box.size_flags_vertical
		panel.size_flags_stretch_ratio=box.size_flags_stretch_ratio)
	return box

func _box(fill: Color, stroke: Color, radius: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = stroke
	style.set_border_width_all(0)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style

func _line(parent: Control, value: String, placeholder: String) -> LineEdit:
	var field := LineEdit.new()
	field.text = value
	field.placeholder_text = placeholder
	field.custom_minimum_size.y = 54 if mobile else 42
	parent.add_child(field)
	return field

func _editor(parent: Control, value: String, placeholder: String, height: float) -> TextEdit:
	var field := TextEdit.new()
	field.text = value
	field.placeholder_text = placeholder
	field.custom_minimum_size.y = height
	field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	parent.add_child(field)
	return field

func _option(parent: Control, options: Array, selected: int) -> OptionButton:
	var field := OptionButton.new()
	field.expand_icon=true
	field.custom_minimum_size.y = 52 if mobile else 40
	for option in options: field.add_item(str(option))
	field.select(selected)
	parent.add_child(field)
	return field

func _number_field(parent: Control, title: String, key: String, minimum: int, maximum: int) -> SpinBox:
	var column := _vbox(parent, 4)
	_label(column, title, 12, MUTED)
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.value = int(manual[key])
	spin.custom_minimum_size.x = 104
	spin.value_changed.connect(func(value): _edit_manual(key, int(value)))
	column.add_child(spin)
	return spin

func _stat(parent: Control, number: String, caption: String) -> void:
	var box := _vbox(parent, 3)
	_label(box, number, 33, GOLD)
	_label(box, caption, 12, MUTED)

func _spacer(parent: Control, vertical: bool = false) -> void:
	var spacer := Control.new()
	if vertical: spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else: spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(spacer)

func _rules_info(parent: Control, definition: Dictionary) -> void:
	var label:=RichTextLabel.new()
	label.bbcode_enabled=true
	label.fit_content=true
	label.scroll_active=false
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("normal_font_size",15)
	label.add_theme_color_override("default_color",CREAM)
	label.text=CardRuntime.bold_rules_text(CardRuntime.detailed_rules_text(definition),definition)
	parent.add_child(label)


func _emote_dialog() -> void:
	if not match_controller.state.is_empty() and int(match_controller.state.get("winner",-1))==-1 and match_controller.mode!="menu": return
	var panel := _modal("表情轮盘",Vector2(850,620))
	var editor := preload("res://scripts/ui/emote_editor.gd").new()
	editor.service=emotes;panel.add_child(editor)
	editor.message.connect(_notify)

func _receive_emote(player: int, id: String, point: Vector2, display_scale: float) -> void:
	if not is_instance_valid(battle_view) or (player!=match_controller.local_player and emotes.mute_opponent): return
	var current := battle_view
	if emotes.entry(id).is_empty(): await emotes.refresh()
	if not is_instance_valid(current) or current!=battle_view: return
	if is_instance_valid(battle_view.emote_hud): battle_view.emote_hud.show_emote(player,id,point,display_scale)

func _startup_begin() -> void:
	_boot_loading=true;_boot_serial+=1;_boot_done.clear();_boot_ok=true
	if is_instance_valid(startup): remove_child(startup);startup.queue_free()
	startup=preload("res://scripts/ui/startup_loading.gd").new();add_child(startup)
	audio_system.begin_login()
	startup.commander_name=str(store.account_identity.get("display_name",store.settings.get("player_name","指挥官")))
	startup.continue_requested.connect(_startup_enter)
	startup.account_requested.connect(_bh_login_dialog)
	startup.settings_requested.connect(func():
		_startup_enter()
		settings_tab="display"
		_navigate("settings"))
	startup.retry_requested.connect(_startup_begin)
	_startup_catalog(_boot_serial)
	_startup_updates(_boot_serial)

func _startup_catalog(serial: int) -> void:
	await store.refresh()
	if serial!=_boot_serial: return
	_startup_stage("cards",store.connection_note,store.bundled_ready)
	emotes.bind_store(store)
	var ok: bool=await emotes.refresh()
	if ok: ok=await emotes.preload_slots()
	if serial!=_boot_serial: return
	_startup_stage("emotes",("内置表情 · %d 个"%emotes.catalog.size()) if ok else "表情 · 使用本地配置",ok)

func _startup_updates(serial: int) -> void:
	# Reaching the startup screen means a freshly loaded update patch works; keep it for the next start.
	ClientUpdate.mark_healthy()
	await ClientUpdate.check()
	if serial!=_boot_serial: return
	if ClientUpdate.newer() and preload("res://scripts/ui/startup_loading.gd").update_required():
		await _startup_force_update(serial)
		return
	# Being offline is not a startup failure; only a manifest with a bad signature is.
	var ok := not ClientUpdate.signature_failed
	_startup_stage("update",ClientUpdate.status if not ClientUpdate.status.is_empty() else "更新检查未完成",ok)

## A newer release is mandatory: it downloads on the startup screen (the yellow bar) and the game restarts into
## it. The "update" stage never completes, so the title screen stays out of reach until then.
func _startup_force_update(serial: int) -> void:
	var version:=str(ClientUpdate.available.get("version",""))
	if not is_instance_valid(startup): return
	startup.force_update("发现新版本 %s，正在下载更新……"%version)
	if not ClientUpdate.patch_ready and ClientUpdate.ready_path.is_empty(): await ClientUpdate.download()
	if serial!=_boot_serial or not is_instance_valid(startup): return
	if ClientUpdate.patch_ready:
		var android:=OS.get_name()=="Android"
		startup.force_update("更新完成，请重新打开游戏" if android else "更新完成，正在重新启动……")
		await get_tree().create_timer(2.5 if android else 1.2).timeout
		ClientUpdate.restart()
	elif not ClientUpdate.ready_path.is_empty():
		startup.force_update("新版本已下载，正在安装……")
		await get_tree().create_timer(1.0).timeout
		ClientUpdate.install()
	else:
		startup.force_update(ClientUpdate.status+"\n需要更新到 %s 才能进入，点左上角「重新同步」重试。"%version)

func _startup_stage(key: String, text: String, ok: bool) -> void:
	_boot_done[key]=true;_boot_ok=_boot_ok and ok
	if is_instance_valid(startup):
		startup.stage(key,text,ok)
		if _boot_done.size()==3: startup.finish(_boot_ok)

func _startup_enter() -> void:
	_boot_loading=false
	audio_system.end_login()
	if is_instance_valid(startup): remove_child(startup);startup.queue_free()
	startup=null

func _veteran_details(record: Dictionary) -> void:
	var compiled: Dictionary=store.compile_record(record)
	if not compiled.get("ok",false): return
	var form: Dictionary=BattleEngine.new()._generated_card(compiled,record.definition.veteran.token_id)
	if form.is_empty(): return
	var panel:=_modal(str(form.definition.name)+" · 老兵")
	var row:=_hbox(panel,24)
	var face:=CardScript.new()
	face.spec=CardRuntime.display_definition(form)
	face.art_id=str(form.get("art_id",""))
	face.mouse_filter=Control.MOUSE_FILTER_IGNORE
	face.custom_minimum_size=CardScript.full_size(226)
	face.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	row.add_child(face)
	var info:=_vbox(row,15)
	info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_rules_info(info,face.spec)
	_button(info,"返回原形态",func(): _card_details(record))
