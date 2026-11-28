class_name VfxLibrary
extends RefCounted
## Built-in effects (data/vfx/builtin.json) and which ones play for each battle moment.

const PATH := "res://data/vfx/builtin.json"
const VEHICLES := ["tank", "artillery", "fighter", "bomber"]
static var _builtin: Dictionary = {}

static func builtin() -> Dictionary:
	if _builtin.is_empty():
		var file := FileAccess.open(PATH, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				for id in parsed:
					if VfxRecipe.validate(parsed[id]).is_empty(): _builtin[id] = parsed[id]
					else: push_warning("Built-in effect %s is invalid: %s" % [id, VfxRecipe.validate(parsed[id])])
	return _builtin

static func get_recipe(id: String) -> Dictionary:
	return builtin().get(id.trim_prefix("builtin:"), {})

## Built-in effect ids for a moment. info: unit_class, amount, hq (bool), friendly (bool), card_kind, keyword.
static func ids_for(cue: String, info: Dictionary = {}) -> Array:
	var unit_class := str(info.get("unit_class", ""))
	var friendly := bool(info.get("friendly", true))
	match cue:
		"attack":
			return ["attack_" + unit_class] if unit_class in ["infantry", "tank", "artillery", "fighter", "bomber"] else ["attack_generic"]
		"hit":
			if info.get("hq", false): return ["hit_hq"]
			var amount := int(info.get("amount", 1))
			return ["hit_large"] if amount >= 6 else (["hit_medium"] if amount >= 3 else ["hit_small"])
		"heal": return ["heal"]
		"death": return ["death_vehicle"] if unit_class in VEHICLES else ["death_unit"]
		"deploy":
			var ids := ["deploy_friendly" if friendly else "deploy_enemy"]
			if unit_class in ["tank", "artillery"]: ids.append("deploy_heavy")
			if unit_class in ["fighter", "bomber"]: ids.append("deploy_air")
			return ids
		"summon": return ["summon"]
		"buff": return ["buff"]
		"debuff": return ["debuff"]
		"keyword":
			match str(info.get("keyword", "")):
				"core.guard": return ["shield"]
				"core.poisonous": return ["poison"]
				"core.heavy_armor", "heavy_armor": return ["armor"]
			return ["keyword"]
		"armor": return ["armor"]
		"suppress": return ["suppress"]
		"veteran": return ["veteran"]
		"trigger": return ["trigger"]
		"hq_fortify": return ["hq_fortify"]
		"play":
			if str(info.get("card_kind", "")) == "field": return ["field"]
			return ["order_friendly" if friendly else "order_enemy"]
		"counter": return ["counter"]
	return []
