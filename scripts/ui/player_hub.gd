extends VBoxContainer
## 档案 page: the player's online record and the server-wide statistics, both read from the relay's public statistics
## (homeserver/relay.mjs). Records exist only for matches played with a BHworks account in an online room; the old
## central server and its per-card statistics stopped with 0.9.7.
const BHAccount = preload("res://scripts/network/bh_account.gd")
const RESULTS := {"win": "胜", "loss": "负", "draw": "平", "abandoned": "未完成"}
var ui: Control
var store: AppStore
var public_stats := false
var body: VBoxContainer
var alive := true
var _serial := 0

func setup(shell: Control, app_store: AppStore, public: bool) -> void:
	ui = shell
	store = app_store
	public_stats = public
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_render()

func _exit_tree() -> void:
	alive = false

func _render() -> void:
	for child in get_children(): remove_child(child); child.queue_free()
	_serial += 1
	var top: HBoxContainer = ui._hbox(self)
	# The page title is shown by the shell header.
	ui._spacer(top)
	ui._button(top, "在 xiangwu.cc 查看  ↗", func(): OS.shell_open(BHAccount.STATS_PAGE))
	ui._button(top, "个人档案" if public_stats else "全服统计", func(): ui._navigate("profile" if public_stats else "statistics"))
	var account := BHAccount.account_name()
	if not public_stats and account.is_empty():
		_guest()
		return
	if not public_stats: _profile_header(account)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	body = ui._vbox(scroll)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ui._label(body, "正在读取", 16, ui.MUTED)
	_load(body, account, _serial)

func _guest() -> void:
	var guest:VBoxContainer=ui._panel(self)
	guest.size_flags_vertical=Control.SIZE_EXPAND_FILL
	ui._spacer(guest,true)
	var mark:=TextureRect.new();mark.texture=ChaoUI.icon("user-round");mark.custom_minimum_size=Vector2(64,64);mark.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;mark.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;mark.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;guest.add_child(mark)
	var title:Label=ui._label(guest,"你的战斗档案",30);title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var note:Label=ui._label(guest,"登录 BHworks 账户后，联网对局会记入你的战绩",16,ChaoUI.MUTED);note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var actions:HBoxContainer=ui._hbox(guest);actions.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	ui._button(actions, "登录 BHworks 账户", ui._bh_login_dialog, true)
	ui._button(actions, "注册  ↗", func(): OS.shell_open(BHAccount.REGISTER_URL))
	ui._spacer(guest,true)

func _profile_header(account: String) -> void:
	var plate:VBoxContainer=ui._panel(self)
	var row: HBoxContainer = ui._hbox(plate, 20)
	var mark:=TextureRect.new();mark.texture=ChaoUI.icon("user-round");mark.custom_minimum_size=Vector2(56,56);mark.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;mark.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;row.add_child(mark)
	var description: VBoxContainer = ui._vbox(row, 3)
	ui._label(description, account, 24)
	ui._label(description, "BHworks 账户 · 联网对局战绩", 14, ui.MUTED)
	ui._spacer(row)
	ui._button(row, "管理账户  ↗", func(): OS.shell_open(BHAccount.ACCOUNT_URL))
	ui._button(row, "退出登录", func():
		BHAccount.clear()
		ui._notify("已退出 BHworks 账户。")
		_render()
	)

func _load(target: VBoxContainer, account: String, serial: int) -> void:
	var url := BHAccount.STATS_URL + ("" if public_stats else "/player/" + account.uri_encode())
	var result: Dictionary = await BHAccount.fetch_json(self, url)
	if not alive or serial != _serial or not is_instance_valid(target) or target != body: return
	for child in target.get_children(): target.remove_child(child); child.queue_free()
	if not result.ok or not result.data is Dictionary:
		ui._text(target, str(result.get("error", "统计读取失败。")), 16, ui.GOLD)
		ui._button(target, "重试", _render)
		return
	if public_stats: _public(target, result.data)
	else: _personal(target, result.data)

func _personal(target: VBoxContainer, data: Dictionary) -> void:
	var ranked: Dictionary = data.get("ranked", {}) if data.get("ranked") is Dictionary else {}
	var played := int(ranked.get("played", 0))
	var counters:=GridContainer.new();counters.columns=4;target.add_child(counters)
	_metric(counters, str(played), "排位对局")
	_metric(counters, "%d / %d / %d" % [int(ranked.get("wins", 0)), int(ranked.get("losses", 0)), int(ranked.get("draws", 0))], "胜 / 负 / 平")
	_metric(counters, _rate(int(ranked.get("wins", 0)), played), "胜率")
	_metric(counters, "第 %d 名" % int(ranked.rank) if ranked.get("rank") != null else "—", "胜场排名")
	var section: VBoxContainer = ui._panel(target)
	ui._label(section, "最近对局", 22)
	var recent: Array = data.get("recent", []) if data.get("recent") is Array else []
	for item in recent:
		if not item is Dictionary: continue
		var row: HBoxContainer = ui._hbox(section)
		var outcome: Label = ui._label(row, str(RESULTS.get(str(item.get("result", "")), "—")), 16, ChaoUI.ACCENT)
		outcome.custom_minimum_size.x = 62
		var opponent: Variant = item.get("opponent")
		var who: Label = ui._label(row, "对手 " + (str(opponent) if opponent is String else "游客"), 16)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not bool(item.get("ranked", false)): ui._label(row, "不计入胜负榜", 13, ui.MUTED)
		if item.get("turns") != null: ui._label(row, "%d 回合" % int(item.turns), 14, ui.MUTED)
		ui._label(row, _when(str(item.get("started", ""))), 13, ui.MUTED)
	if recent.is_empty():
		ui._text(section, "还没有联网对局记录。在“对战 → 联网对战”里建房或加入，打完的对局会出现在这里。", 15, ui.MUTED)
	ui._text(section, "只记录登录 BHworks 账户后打的联网对局，最多显示最近 30 局。胜负榜只计算两个不同账户之间打完的对局；结果由房主的游戏上报。", 13, ui.MUTED)

func _public(target: VBoxContainer, data: Dictionary) -> void:
	var totals: Dictionary = data.get("totals", {}) if data.get("totals") is Dictionary else {}
	var counters:=GridContainer.new();counters.columns=4;target.add_child(counters)
	_metric(counters, str(int(data.get("online", 0))), "当前在线")
	_metric(counters, str(int(data.get("matches_live", 0))), "进行中对局")
	_metric(counters, str(int(data.get("matches_today", 0))), "今日对局")
	_metric(counters, str(int(totals.get("matches", 0))), "累计对局")
	var section: VBoxContainer = ui._panel(target)
	ui._label(section, "胜负榜", 22)
	var board: Array = data.get("leaderboard", []) if data.get("leaderboard") is Array else []
	var rank := 0
	for item in board:
		if not item is Dictionary: continue
		rank += 1
		var row: HBoxContainer = ui._hbox(section)
		var place: Label = ui._label(row, str(rank), 16, ChaoUI.ACCENT)
		place.custom_minimum_size.x = 40
		var name: Label = ui._label(row, str(item.get("name", "")), 16)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ui._label(row, "%d 胜 %d 负 %d 平" % [int(item.get("wins", 0)), int(item.get("losses", 0)), int(item.get("draws", 0))], 14, ui.MUTED)
		ui._label(row, _rate(int(item.get("wins", 0)), int(item.get("played", 0))), 14)
	if board.is_empty(): ui._text(section, "还没有排位对局。两个登录了 BHworks 账户的玩家打完一局联网对战后，这里就会出现记录。", 15, ui.MUTED)
	var days: Array = data.get("days", []) if data.get("days") is Array else []
	if not days.is_empty():
		var daily: VBoxContainer = ui._panel(target)
		ui._label(daily, "最近每日对局", 22)
		for index in range(days.size() - 1, maxi(-1, days.size() - 15), -1):
			var day: Variant = days[index]
			if not day is Dictionary: continue
			var row: HBoxContainer = ui._hbox(daily)
			var date: Label = ui._label(row, str(day.get("date", "")), 15)
			date.custom_minimum_size.x = 130
			ui._label(row, "开局 %d · 打完 %d · 最多同时在线 %d" % [int(day.get("matches", 0)), int(day.get("finished", 0)), int(day.get("peak_online", 0))], 14, ui.MUTED)
	ui._text(section, "统计来自 chao.xiangwu.cc 的联机中继，只包含联网房间里的对局，按北京时间计日。", 13, ui.MUTED)

func _metric(parent:Control,value:String,caption:String)->void:
	var tile:VBoxContainer=ui._panel(parent)
	tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._label(tile,caption,13,ChaoUI.MUTED)
	ui._label(tile,value,30,ChaoUI.TEXT)

func _rate(wins: int, played: int) -> String:
	return "—" if played <= 0 else "%.1f%%" % (100.0 * wins / played)

## An ISO 8601 UTC time as local "YYYY-MM-DD HH:MM".
func _when(iso: String) -> String:
	if iso.length() < 19: return ""
	var unix := Time.get_unix_time_from_datetime_string(iso.substr(0, 19))
	unix += int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return Time.get_datetime_string_from_unix_time(unix, true).left(16)
