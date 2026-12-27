class_name GachaView
extends Control
## 0.18.0 抽卡: open packs of five cards from the library; rarity sets the odds and the foil finish.
## Unlimited and cosmetic: drawn cards show their foil in the library, deck and battle; decks are never restricted.

const Face = preload("res://scripts/ui/card_face.gd")
const CARD_WIDTH := 196.0
const RARITY_TONES := {"standard": Color("aeb7ad"), "limited": Color("57d1c0"), "special": Color("a160d8"), "elite": Color("f0c75a"), "abnormality": Color("d0434d")}
const FINISH_TONES := [Color("aab0b8"), Color("e8eef0"), Color("57d1c0"), Color("c48cf0"), Color("f0c75a")]

var store
var rng := RandomNumberGenerator.new()
var groups := {}
var slots: Array = []
var row: HBoxContainer
var progress: Label
var reveal_all: Button
var stage: VfxStage
var flash: ColorRect
var opened := 0

## A face-down card: a dark back whose rim glows in the rarity's colour, brighter for rarer cards.
class Back extends Control:
	var tone := Color.WHITE
	var strength := 0.0
	func _draw() -> void:
		var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() / 220.0)
		var glow := strength * pulse
		for i in 4:
			draw_rect(Rect2(Vector2(-4 - i * 3, -4 - i * 3), size + Vector2(8 + i * 6, 8 + i * 6)), Color(tone, glow * (0.22 - i * 0.045)), false, 3.0)
		draw_rect(Rect2(Vector2.ZERO, size), Color("15191e"))
		draw_rect(Rect2(Vector2(8, 8), size - Vector2(16, 16)), Color("1f252c"))
		draw_rect(Rect2(Vector2(8, 8), size - Vector2(16, 16)), Color(tone, 0.35 + glow * 0.5), false, 2.0)
		var font := get_theme_default_font()
		draw_string(font, Vector2(0, size.y * 0.5 + 10), "巢战", HORIZONTAL_ALIGNMENT_CENTER, size.x, 30, Color(tone, 0.55 + glow * 0.3))
		draw_string(font, Vector2(0, size.y - 22), "点击翻开", HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Color("8a9098"))
		if strength > 0.0: queue_redraw()

func setup(app_store) -> void:
	store = app_store
	rng.randomize()
	groups = FoilCollection.pool(store.latest_cards())
	_build()

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)
	var title := Label.new()
	title.text = "抽卡 · 闪卡收藏"
	title.add_theme_font_size_override("font_size", 26)
	head.add_child(title)
	progress = Label.new()
	progress.add_theme_color_override("font_color", Color("aab0b8"))
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(progress)
	var open := Button.new()
	open.text = "开一包（%d 张）" % FoilCollection.PACK_SIZE
	open.custom_minimum_size = Vector2(170, 44)
	open.pressed.connect(_open)
	head.add_child(open)
	reveal_all = Button.new()
	reveal_all.text = "全部翻开"
	reveal_all.custom_minimum_size = Vector2(120, 44)
	reveal_all.disabled = true
	reveal_all.pressed.connect(_reveal_all)
	head.add_child(reveal_all)
	var odds := Label.new()
	odds.text = "每张：普通 64% · 限定 24% · 特殊 9% · 精英 3%；每包最后一张至少是限定。闪卡效果：普通有 15% 闪光，限定微光，特殊炫彩，精英爆闪。只影响卡面显示，不影响组牌。"
	odds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	odds.add_theme_font_size_override("font_size", 13)
	odds.add_theme_color_override("font_color", Color("8a9098"))
	box.add_child(odds)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	center.add_child(row)
	stage = VfxStage.new()
	add_child(stage)
	flash = ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.color = Color(1, 1, 1, 0)
	add_child(flash)
	_update_progress()
	if groups.values().all(func(list): return list.is_empty()):
		var empty := Label.new()
		empty.text = "卡库还是空的，先刷新卡库再来抽卡。"
		row.add_child(empty)
		open.disabled = true

func _update_progress() -> void:
	var total := 0
	for list in groups.values(): total += list.size()
	progress.text = "已收藏 %d / %d 张 · 本次已开 %d 包" % [FoilCollection.collected(), total, opened]

## Draws and records the whole pack at once (closing early loses nothing), then deals it face down.
func _open() -> void:
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	slots.clear()
	var pack := FoilCollection.open_pack(groups, rng)
	for record in pack:
		var definition: Dictionary = record.definition
		var finish := FoilCollection.finish_by_rarity(definition, rng.randf())
		var outcome := FoilCollection.record(definition, finish)
		slots.append(_deal(record, finish, outcome, slots.size()))
	FoilCollection.save()
	opened += 1
	reveal_all.disabled = slots.is_empty()
	_update_progress()

func _deal(record: Dictionary, finish: int, outcome: String, index: int) -> Dictionary:
	var rarity := DeckRules.rarity(record.definition)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	row.add_child(column)
	var holder := Control.new()
	holder.custom_minimum_size = Face.full_size(CARD_WIDTH)
	column.add_child(holder)
	var face := Face.new()
	face.spec = store.display_definition(record)
	face.art_id = str(record.get("art", {}).get("id", ""))
	face.foil_override = finish
	face.use_tooltip = false
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.size = holder.custom_minimum_size
	face.visible = false
	holder.add_child(face)
	var back := Back.new()
	back.size = holder.custom_minimum_size
	back.tone = RARITY_TONES.get(rarity, Color.WHITE)
	back.strength = {"standard": 0.0, "limited": 0.45, "special": 0.75, "elite": 1.0, "abnormality": 1.0}.get(rarity, 0.0)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(back)
	var caption := Label.new()
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 14)
	caption.modulate.a = 0.0
	caption.text = DeckRules.NAMES.get(rarity, "普通") + " · " + FoilCollection.NAMES[finish] + ("  新！" if outcome == "new" else "  升级！" if outcome == "upgrade" else "")
	caption.add_theme_color_override("font_color", FINISH_TONES[finish])
	column.add_child(caption)
	var slot := {"record": record, "finish": finish, "rarity": rarity, "holder": holder, "face": face, "back": back, "caption": caption, "flipped": false}
	back.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: _flip(slot))
	# Deal in from below, one after another.
	holder.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_interval(0.06 * index)
	tween.tween_property(holder, "modulate:a", 1.0, 0.18)
	return slot

func _reveal_all() -> void:
	var delay := 0.0
	for slot in slots:
		if slot.flipped: continue
		get_tree().create_timer(delay).timeout.connect(func(): _flip(slot))
		delay += 0.22

func _flip(slot: Dictionary) -> void:
	if slot.flipped or not is_instance_valid(slot.holder): return
	slot.flipped = true
	var holder: Control = slot.holder
	holder.pivot_offset = holder.size * 0.5
	var tween := create_tween()
	tween.tween_property(holder, "scale:x", 0.0, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(func():
		slot.back.visible = false
		slot.face.visible = true
		_reveal_effect(slot))
	tween.tween_property(holder, "scale:x", 1.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(slot.caption, "modulate:a", 1.0, 0.2)
	if slots.all(func(s): return s.flipped): reveal_all.disabled = true

## 限定 a soft summon glow; 特殊 a violet flash; 精英 爆闪: a white-gold screen flash, a burst and a little jolt.
func _reveal_effect(slot: Dictionary) -> void:
	var holder: Control = slot.holder
	var center := holder.get_global_rect().get_center() - get_global_rect().position
	var context := {"from": center, "to": center, "rect": Rect2(-CARD_WIDTH * 0.5, -CARD_WIDTH * 0.7, CARD_WIDTH, CARD_WIDTH * 1.4), "board": center}
	match slot.rarity:
		"limited": stage.play(VfxLibrary.get_recipe("summon"), context)
		"special":
			stage.play(VfxLibrary.get_recipe("buff"), context)
			_flash(Color("c48cf0"), 0.22, 0.4)
		"elite", "abnormality":
			stage.play(VfxLibrary.get_recipe("veteran"), context)
			stage.play(VfxLibrary.get_recipe("hq_fortify"), context)
			_flash(Color("fff4d6"), 0.55, 0.6)
			var jolt := create_tween()
			for offset in [Vector2(6, -3), Vector2(-5, 4), Vector2(3, -2), Vector2.ZERO]: jolt.tween_property(holder, "position", offset, 0.04)
	var sound: String = {"limited": "summon", "special": "power_up", "elite": "firework", "abnormality": "firework"}.get(slot.rarity, "")
	if not sound.is_empty() and ResourceLoader.exists(SoundPresets.path(sound)):
		var player := AudioStreamPlayer.new()
		player.stream = load(SoundPresets.path(sound))
		player.volume_db = -6.0
		add_child(player)
		player.finished.connect(player.queue_free)
		player.play()

func _flash(tone: Color, peak: float, duration: float) -> void:
	flash.color = Color(tone, peak)
	var tween := create_tween()
	tween.tween_property(flash, "color:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
