class_name FoilCollection
extends RefCounted
## 0.18.0 抽卡收藏: the best foil finish the player has drawn for each card name, kept on this device only.
## Purely cosmetic — every card stays usable in decks whether or not it was drawn.

const PATH := "user://foil_collection.json"
## Finish ranks; a card keeps the best one drawn.
const NONE := 0
const SHINE := 1
const SHIMMER := 2
const HOLO := 3
const PRISMATIC := 4
const NAMES := ["普通", "闪光", "微光", "炫彩", "爆闪"]
## Pack odds per slot, by card rarity (the last slot is at least 限定).
const RARITY_WEIGHTS := {"standard": 64, "limited": 24, "special": 9, "elite": 3, "abnormality": 3}
const PACK_SIZE := 5
const SHINE_CHANCE := 0.15

static var _entries: Dictionary = {}
static var _loaded := false

static func _load() -> void:
	if _loaded: return
	_loaded = true
	if not FileAccess.file_exists(PATH): return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary and parsed.get("entries") is Dictionary: _entries = parsed.entries

static func save() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify({"version": 1, "entries": _entries}))

static func key(definition: Dictionary) -> String:
	return DeckRules.name_key(definition)

## The finish to draw on this card face (0 when never drawn).
static func finish_for(definition: Dictionary) -> int:
	_load()
	if definition.is_empty(): return NONE
	return int(_entries.get(key(definition), {}).get("finish", NONE))

static func count_for(definition: Dictionary) -> int:
	_load()
	return int(_entries.get(key(definition), {}).get("count", 0))

static func collected() -> int:
	_load()
	return _entries.size()

## Finish a drawn card gets: 精英 爆闪, 特殊 炫彩, 限定 微光, 普通 sometimes 闪光.
static func finish_by_rarity(definition: Dictionary, roll: float) -> int:
	match DeckRules.rarity(definition):
		"elite", "abnormality": return PRISMATIC
		"special": return HOLO
		"limited": return SHIMMER
	return SHINE if roll < SHINE_CHANCE else NONE

## Records a drawn card; returns "new", "upgrade" or "".
static func record(definition: Dictionary, finish: int) -> String:
	_load()
	var id := key(definition)
	var entry: Dictionary = _entries.get(id, {})
	var result := "new" if entry.is_empty() else "upgrade" if finish > int(entry.get("finish", NONE)) else ""
	_entries[id] = {"name": str(definition.get("name", "")), "finish": maxi(finish, int(entry.get("finish", NONE))), "count": int(entry.get("count", 0)) + 1}
	return result

## The cards a pack can contain: every deck-legal, non-HQ card in the library, grouped by rarity.
static func pool(records: Array) -> Dictionary:
	var groups := {"standard": [], "limited": [], "special": [], "elite": [], "abnormality": []}
	var seen := {}
	for record in records:
		var definition: Dictionary = record.get("definition", {})
		if definition.is_empty() or definition.get("kind") == "hq" or not DeckRules.can_include(definition): continue
		var id := key(definition)
		if seen.has(id): continue
		seen[id] = true
		groups.get(DeckRules.rarity(definition), groups.standard).append(record)
	return groups

## Five records: each slot picks a rarity by weight (only among rarities that have cards), then a card in it.
static func open_pack(groups: Dictionary, rng: RandomNumberGenerator) -> Array:
	var result: Array = []
	for slot in PACK_SIZE:
		var weights := {}
		for rarity in RARITY_WEIGHTS:
			if groups.get(rarity, []).is_empty(): continue
			if slot == PACK_SIZE - 1 and rarity == "standard" and _higher(groups) > 0: continue
			weights[rarity] = RARITY_WEIGHTS[rarity]
		if weights.is_empty(): break
		var total := 0
		for rarity in weights: total += int(weights[rarity])
		var pick := rng.randi_range(1, total)
		var chosen: String = weights.keys()[0]
		for rarity in weights:
			pick -= int(weights[rarity])
			if pick <= 0:
				chosen = rarity
				break
		var list: Array = groups[chosen]
		result.append(list[rng.randi_range(0, list.size() - 1)])
	return result

static func _higher(groups: Dictionary) -> int:
	return groups.get("limited", []).size() + groups.get("special", []).size() + groups.get("elite", []).size() + groups.get("abnormality", []).size()

## Test hook: forget everything (does not touch the file until save()).
static func reset_for_tests() -> void:
	_entries = {}
	_loaded = true
