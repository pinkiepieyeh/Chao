extends CanvasLayer
## A small panel in the bottom-right corner while anything is downloading: what, how far, how fast and how long is left.
## Downloads of the same kind (many card pictures at once) share one row. Quick ones never show, so it does not flicker.

const SHOW_AFTER_MS := 600
const REFRESH := 0.25
const MAX_ROWS := 3
var panel: PanelContainer
var rows: VBoxContainer
var _elapsed := 0.0
var _rows: Array = []
var more: Label
## Returns true while the panel should stay out of the way.
var hidden_when: Callable

func _ready() -> void:
	layer = 95
	var anchor := Control.new()
	anchor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if get_parent() is Control: anchor.theme = get_parent().theme
	add_child(anchor)
	panel = PanelContainer.new()
	panel.name = "DownloadPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -18
	panel.offset_bottom = -18
	panel.custom_minimum_size.x = 340
	panel.add_theme_stylebox_override("panel", ChaoUI.slab(ChaoUI.SLAB, ChaoUI.CYAN, 12))
	anchor.add_child(panel)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(rows)
	panel.visible = false

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < REFRESH: return
	_elapsed = 0.0
	refresh()

## Downloads grouped by label, in the order they started.
static func groups(entries: Array) -> Array:
	var order: Array = []
	var by_label: Dictionary = {}
	for entry in entries:
		if int(entry.age_ms) < SHOW_AFTER_MS: continue
		var label := str(entry.label)
		if not by_label.has(label):
			by_label[label] = {"label":label, "count":0, "done":0, "total":0, "speed":0.0, "unknown":false}
			order.append(label)
		var group: Dictionary = by_label[label]
		group.count += 1
		group.done += int(entry.done)
		group.speed += float(entry.speed)
		if int(entry.total) > 0: group.total += int(entry.total)
		else: group.unknown = true
	var result: Array = []
	for label in order:
		var group: Dictionary = by_label[label]
		var total: int = 0 if group.unknown else int(group.total)
		var speed: float = group.speed
		group.total = total
		group.fraction = clampf(float(group.done) / float(total), 0.0, 1.0) if total > 0 else -1.0
		group.eta = int(ceil(float(total - int(group.done)) / speed)) if total > int(group.done) and speed > 1.0 else -1
		result.append(group)
	return result

## Rows are kept and reused, so an indeterminate bar keeps its animation between refreshes.
func _row(index: int) -> Dictionary:
	while _rows.size() <= index:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var title := Label.new()
		title.add_theme_font_size_override("font_size", 15)
		title.add_theme_color_override("font_color", ChaoUI.TEXT)
		box.add_child(title)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 5
		bar.max_value = 1.0
		bar.step = 0.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(bar)
		var detail := Label.new()
		detail.add_theme_font_size_override("font_size", 13)
		detail.add_theme_color_override("font_color", ChaoUI.MUTED)
		box.add_child(detail)
		rows.add_child(box)
		_rows.append({"box":box, "title":title, "bar":bar, "detail":detail})
	return _rows[index]

func refresh() -> void:
	var shown := groups(DownloadTracker.snapshot())
	panel.visible = not shown.is_empty() and not (hidden_when.is_valid() and hidden_when.call())
	var count := mini(shown.size(), MAX_ROWS)
	for index in count:
		var group: Dictionary = shown[index]
		var row := _row(index)
		row.box.visible = true
		row.title.text = "下载 " + str(group.label) + (" ×%d" % int(group.count) if int(group.count) > 1 else "")
		var known := float(group.fraction) >= 0.0
		row.bar.indeterminate = not known
		if known: row.bar.value = float(group.fraction)
		row.detail.text = DownloadTracker.describe(group)
	for index in range(count, _rows.size()): _rows[index].box.visible = false
	if more == null:
		more = Label.new()
		more.add_theme_font_size_override("font_size", 13)
		rows.add_child(more)
	rows.move_child(more, -1)
	more.visible = shown.size() > MAX_ROWS
	more.text = "另有 %d 项下载" % maxi(0, shown.size() - MAX_ROWS)
