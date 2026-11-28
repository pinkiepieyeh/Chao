class_name SoundPresets
extends RefCounted
## Built-in sound presets (assets/audio/presets, CC0; built by tools/audio/build_presets.mjs).
## A card picks one with media.sounds.<slot> = "builtin:<id>"; otherwise the battle picks a
## default here from the moment and the unit class.

const DIR := "res://assets/audio/presets/"
const PREFIX := "builtin:"
const NAMES := {
	"rifle": "步枪", "pistol": "手枪", "machine_gun": "机枪", "musket": "火药枪", "cannon": "坦克炮", "artillery": "火炮",
	"heavy_gun": "重炮", "rocket": "火箭", "laser": "激光", "explosion_small": "小爆炸", "explosion": "爆炸",
	"explosion_large": "大爆炸", "explosion_heavy": "巨型爆炸", "bomb": "炸弹", "shell_impact": "炮弹命中",
	"metal_hit": "金属撞击", "slam": "重击", "machine": "机械", "shield": "护盾", "power_up": "增益", "power_down": "减益",
	"zap": "电击", "teleport": "传送", "summon": "召唤", "gong": "铜锣", "firework": "礼花",
}
const VEHICLES := ["tank", "artillery", "fighter", "bomber"]

static func is_preset(id: String) -> bool:
	return id.begins_with(PREFIX) and NAMES.has(id.trim_prefix(PREFIX))

static func path(id: String) -> String:
	return DIR + id.trim_prefix(PREFIX) + ".ogg"

## A preset id, a base sound key (frontline_audio SOUNDS), or "" for silence.
static func default_for(cue: String, info: Dictionary = {}) -> String:
	var unit_class := str(info.get("unit_class", ""))
	match cue:
		"attack":
			match unit_class:
				"infantry": return "rifle"
				"tank": return "cannon"
				"artillery": return "artillery"
				"fighter": return "machine_gun"
				"bomber": return "bomb"
			return "attack"
		"damage":
			if info.get("hq", false): return "explosion_large"
			var amount := int(info.get("amount", 1))
			return "explosion" if amount >= 6 else ("explosion_small" if amount >= 3 else "damage")
		"death": return "explosion_large" if unit_class in VEHICLES else "death"
		"deploy": return "machine" if unit_class in ["tank", "artillery"] else "deploy"
		"summon": return "summon"
		"veteran": return "gong"
		"buff": return "power_up"
		"debuff", "suppress": return "power_down"
		"armor": return "metal_hit"
		"hq_fortify": return "shield"
		"keyword": return "shield" if str(info.get("keyword", "")) == "core.guard" else ""
	return ""
