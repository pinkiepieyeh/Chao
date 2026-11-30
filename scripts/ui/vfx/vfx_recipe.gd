class_name VfxRecipe
extends RefCounted
## Battle effect recipes ("chao-vfx-v1"). A recipe is data, never code: layers of
## particles, built-in shader presets, projectiles and screen shake, each bounded so a
## card's effect cannot stall the board or a phone GPU. See docs/cards/VFX_AND_SOUNDS.md.
## Mirrored by server/src/vfx_recipe.js; tests/run_vfx_parity.mjs keeps them in step.

const FORMAT := "chao-vfx-v1"
const MAX_LAYERS := 12
const MAX_IMPACT_LAYERS := 8
const MAX_PARTICLES := 1200
const MAX_DURATION := 2.5
## Procedural sprites (VfxTextures) plus Kenney Particle Pack sprites in assets/vfx (CC0).
const PROCEDURAL := ["dot","glow","spark","ember","smoke","ring","shard","star","plus","bubble","debris","streak"]
const SPRITES := ["circle_01","circle_02","circle_03","circle_04","circle_05","dirt_01","dirt_02","dirt_03","fire_01","fire_02","flame_01","flame_02","flame_03","flame_04","flame_05","flame_06","flare_01","light_01","light_02","light_03","magic_01","magic_02","magic_03","magic_04","magic_05","muzzle_01","muzzle_02","muzzle_03","muzzle_04","muzzle_05","scorch_01","scorch_02","scorch_03","scratch_01","slash_01","slash_02","slash_03","slash_04","smoke_01","smoke_02","smoke_03","smoke_04","smoke_05","smoke_06","smoke_07","smoke_08","smoke_09","smoke_10","spark_01","spark_02","spark_03","spark_04","spark_05","spark_06","spark_07","star_01","star_02","star_03","star_04","star_05","star_06","star_07","star_08","star_09","symbol_02","trace_01","trace_02","trace_03","trace_04","trace_05","trace_06","trace_07","twirl_01","twirl_02","twirl_03"]
const TEXTURES := PROCEDURAL + SPRITES
const SHAPES := ["point","circle","ring","rect","card"]
const CURVES := ["flat","shrink","grow","pulse","pop"]
const BLENDS := ["add","mix"]
const ANCHORS := ["target","source","impact","board"]
const PRESETS := ["ring","flash","shockwave","beam","aura","sigil","glow"]
const PATHS := ["line","arc","drop"]
const PARTICLE_KEYS := ["texture","amount","lifetime","emit","explosiveness","shape","radius","extents","direction","spread","speed","gravity","damping","radial","scale","curve","colors","blend","angle","spin","align","aim"]
## Card slots in media.effects (docs/cards/VFX_AND_SOUNDS.md).
const SLOTS := ["play","deploy","attack","hit","heal","death","trigger"]
const SLOT_NAMES := {"play":"打出","deploy":"部署","attack":"攻击","hit":"受击","heal":"治疗","death":"阵亡","trigger":"能力触发"}

## Returns "" when the recipe is valid, otherwise a Chinese error naming the field.
static func validate(recipe: Variant) -> String:
	if not recipe is Dictionary: return "特效必须是对象"
	if str(recipe.get("format","")) != FORMAT: return "format 必须是 " + FORMAT
	for key in recipe:
		if not key in ["format","name","layers"]: return "不认识的字段 " + str(key)
	if recipe.has("name") and (not recipe.name is String or recipe.name.length() > 40): return "name 最多 40 个字"
	var layers: Variant = recipe.get("layers")
	if not layers is Array or layers.is_empty(): return "layers 至少要有一层"
	if layers.size() > MAX_LAYERS: return "layers 最多 %d 层" % MAX_LAYERS
	var budget := [0]
	for index in layers.size():
		var error := _layer(layers[index], false, budget)
		if not error.is_empty(): return "第 %d 层：%s" % [index + 1, error]
	if budget[0] > MAX_PARTICLES: return "粒子总数 %d 超过上限 %d" % [budget[0], MAX_PARTICLES]
	if duration(recipe) > MAX_DURATION + 0.001: return "总时长 %.2f 秒，超过 %.1f 秒" % [duration(recipe), MAX_DURATION]
	return ""

## Seconds from start until the last layer (including projectile impacts) is gone.
static func duration(recipe: Dictionary) -> float:
	var result := 0.0
	for layer in recipe.get("layers", []):
		result = maxf(result, _layer_end(layer))
	return result

static func _layer_end(layer: Dictionary) -> float:
	var at := float(layer.get("at", 0.0))
	match str(layer.get("type", "")):
		"particles": return at + float(layer.get("emit", 0.0)) + float(layer.get("lifetime", 0.5))
		"shader", "shake": return at + float(layer.get("life", 0.4))
		"projectile":
			var count := int(layer.get("count", 1))
			var arrive := at + float(layer.get("interval", 0.0)) * (count - 1) + float(layer.get("travel", 0.15))
			var tail := 0.0
			if layer.has("trail"): tail = float(layer.trail.get("lifetime", 0.3))
			for sub in layer.get("impact", []): tail = maxf(tail, _layer_end(sub))
			return arrive + tail
	return at

static func _layer(layer: Variant, nested: bool, budget: Array) -> String:
	if not layer is Dictionary: return "必须是对象"
	var type := str(layer.get("type", ""))
	var common := ["type","at","anchor","offset"]
	var allowed: Array = []
	match type:
		"particles": allowed = PARTICLE_KEYS
		"shader": allowed = ["preset","life","radius","width","color","color2","strength","spin"]
		"projectile":
			if nested: return "命中效果里不能再有弹道"
			allowed = ["path","travel","count","interval","jitter","arc","texture","size","color","blend","trail","impact"]
		"shake": allowed = ["strength","life"]
		_: return "type 只能是 particles、shader、projectile 或 shake"
	for key in layer:
		if not key in common and not key in allowed: return "%s 层不认识字段 %s" % [type, key]
	var error := _number(layer, "at", 0.0, 2.0)
	if error.is_empty(): error = _enum(layer, "anchor", ANCHORS)
	if error.is_empty(): error = _vector(layer, "offset", -400.0, 400.0)
	if not error.is_empty(): return error
	if nested and str(layer.get("anchor", "impact")) != "impact": return "命中效果的 anchor 只能是 impact"
	if not nested and str(layer.get("anchor", "")) == "impact": return "只有命中效果可以用 anchor impact"
	match type:
		"particles": return _particles(layer, budget, 1)
		"shader": return _shader(layer)
		"shake":
			error = _number(layer, "strength", 0.0, 24.0)
			return error if not error.is_empty() else _number(layer, "life", 0.05, 1.0)
		"projectile": return _projectile(layer, budget)
	return ""

static func _particles(layer: Dictionary, budget: Array, copies: int) -> String:
	if not layer.has("texture"): return "粒子层需要 texture"
	if not layer.has("amount"): return "粒子层需要 amount"
	var checks := [
		_enum(layer, "texture", TEXTURES), _integer(layer, "amount", 1, 256), _number(layer, "lifetime", 0.05, 2.0),
		_number(layer, "emit", 0.0, 1.5), _number(layer, "explosiveness", 0.0, 1.0), _enum(layer, "shape", SHAPES),
		_number(layer, "radius", 0.0, 400.0), _vector(layer, "extents", 0.0, 800.0), _vector(layer, "direction", -1.0, 1.0),
		_number(layer, "spread", 0.0, 180.0), _range(layer, "speed", 0.0, 3000.0), _vector(layer, "gravity", -3000.0, 3000.0),
		_range(layer, "damping", 0.0, 5000.0), _range(layer, "radial", -3000.0, 3000.0), _range(layer, "scale", 0.02, 32.0),
		_enum(layer, "curve", CURVES), _colors(layer, "colors", 6), _enum(layer, "blend", BLENDS),
		_range(layer, "angle", -360.0, 360.0), _range(layer, "spin", -1440.0, 1440.0), _bool(layer, "align"), _bool(layer, "aim")]
	for error in checks:
		if not error.is_empty(): return error
	budget[0] += int(layer.amount) * copies
	return ""

static func _shader(layer: Dictionary) -> String:
	if not layer.has("preset"): return "着色器层需要 preset"
	for error in [_enum(layer, "preset", PRESETS), _number(layer, "life", 0.05, 2.0), _number(layer, "radius", 4.0, 600.0),
			_number(layer, "width", 0.0, 1.0), _color(layer, "color"), _color(layer, "color2"), _number(layer, "strength", 0.0, 2.0),
			_number(layer, "spin", -8.0, 8.0)]:
		if not error.is_empty(): return error
	return ""

static func _projectile(layer: Dictionary, budget: Array) -> String:
	for error in [_enum(layer, "path", PATHS), _number(layer, "travel", 0.03, 1.5), _integer(layer, "count", 1, 8),
			_number(layer, "interval", 0.0, 0.4), _number(layer, "jitter", 0.0, 80.0), _number(layer, "arc", -400.0, 400.0),
			_enum(layer, "texture", TEXTURES), _number(layer, "size", 2.0, 96.0), _color(layer, "color"), _enum(layer, "blend", BLENDS)]:
		if not error.is_empty(): return error
	var count := int(layer.get("count", 1))
	if layer.has("trail"):
		var trail: Variant = layer.trail
		if not trail is Dictionary: return "trail 必须是粒子设置"
		for key in trail:
			if key in ["type","at","anchor","offset","emit","shape","radius","extents"]: return "trail 不能设置 " + str(key)
			if not key in PARTICLE_KEYS: return "trail 不认识字段 " + str(key)
		var error := _particles(trail, budget, count)
		if not error.is_empty(): return "trail：" + error
	if layer.has("impact"):
		var impact: Variant = layer.impact
		if not impact is Array: return "impact 必须是数组"
		if impact.size() > MAX_IMPACT_LAYERS: return "impact 最多 %d 层" % MAX_IMPACT_LAYERS
		for index in impact.size():
			var sub: Variant = impact[index]
			var before: int = budget[0]
			var error := _layer(sub, true, budget)
			if not error.is_empty(): return "命中第 %d 层：%s" % [index + 1, error]
			budget[0] = before + (budget[0] - before) * count
	return ""

static func _number(layer: Dictionary, key: String, low: float, high: float) -> String:
	if not layer.has(key): return ""
	var value: Variant = layer[key]
	if not (value is float or value is int) or not is_finite(float(value)): return key + " 必须是数字"
	if float(value) < low or float(value) > high: return "%s 必须在 %s 到 %s 之间" % [key, _plain(low), _plain(high)]
	return ""

static func _integer(layer: Dictionary, key: String, low: int, high: int) -> String:
	if not layer.has(key): return ""
	var value: Variant = layer[key]
	if not (value is float or value is int) or float(value) != floorf(float(value)): return key + " 必须是整数"
	if int(value) < low or int(value) > high: return "%s 必须在 %d 到 %d 之间" % [key, low, high]
	return ""

static func _vector(layer: Dictionary, key: String, low: float, high: float) -> String:
	if not layer.has(key): return ""
	var value: Variant = layer[key]
	if not value is Array or value.size() != 2: return key + " 必须是 [x, y]"
	for item in value:
		if not (item is float or item is int) or not is_finite(float(item)) or float(item) < low or float(item) > high:
			return "%s 的数值必须在 %s 到 %s 之间" % [key, _plain(low), _plain(high)]
	return ""

static func _range(layer: Dictionary, key: String, low: float, high: float) -> String:
	var error := _vector(layer, key, low, high)
	if not error.is_empty(): return error.replace("[x, y]", "[最小, 最大]")
	if layer.has(key) and float(layer[key][0]) > float(layer[key][1]): return key + " 的最小值不能大于最大值"
	return ""

static func _enum(layer: Dictionary, key: String, values: Array) -> String:
	if not layer.has(key): return ""
	if not str(layer[key]) in values or not layer[key] is String: return "%s 只能是 %s" % [key, "、".join(values)]
	return ""

static func _bool(layer: Dictionary, key: String) -> String:
	if layer.has(key) and not layer[key] is bool: return key + " 必须是 true 或 false"
	return ""

static func _color(layer: Dictionary, key: String) -> String:
	if not layer.has(key): return ""
	return "" if is_color(layer[key]) else key + " 必须是 #rrggbb 或 #rrggbbaa"

static func _colors(layer: Dictionary, key: String, limit: int) -> String:
	if not layer.has(key): return ""
	var value: Variant = layer[key]
	if not value is Array or value.is_empty() or value.size() > limit: return "%s 需要 1 到 %d 个颜色" % [key, limit]
	for item in value:
		if not is_color(item): return key + " 里的颜色必须是 #rrggbb 或 #rrggbbaa"
	return ""

static func is_color(value: Variant) -> bool:
	if not value is String: return false
	var text: String = value
	if not text.begins_with("#") or not text.length() in [7, 9]: return false
	for c in text.substr(1):
		if not c in "0123456789abcdefABCDEF": return false
	return true

static func _plain(value: float) -> String:
	return str(int(value)) if value == floorf(value) else str(value)
