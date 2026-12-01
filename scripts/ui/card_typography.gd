extends RefCounted
static var _card_fonts: Dictionary = {}
static var _weights: Dictionary = {}
## Card captures already sample at 2–4x. Rasterize glyphs at 4x as well:
## runtime MSDF generation of a previously unseen CJK name can stall a draw.
## Share the atlas across cards, captures, inspectors and rebuilt UI themes.
static func card_font(source: Font) -> Font:
	# The bundled variable face (ChaoUI.cjk_font): a copy of the file rasterised at 4x for cards, same weight.
	if source is FontVariation and (source as FontVariation).base_font is FontFile:
		var key := "var:" + str(source.get_instance_id())
		if not _card_fonts.has(key):
			var original: FontVariation = source
			var file: FontFile = (original.base_font as FontFile).duplicate()
			file.oversampling = 4.0
			var copy := FontVariation.new(); copy.base_font = file
			copy.variation_opentype = original.variation_opentype; copy.fallbacks = original.fallbacks
			_card_fonts[key] = copy
		return _card_fonts[key]
	if not source is SystemFont or not source.multichannel_signed_distance_field: return source
	var key := str([source.font_names,source.font_weight,source.font_italic,source.font_stretch])
	if not _card_fonts.has(key):
		var font: SystemFont = source.duplicate()
		font.multichannel_signed_distance_field = false
		font.oversampling = 4.0
		_card_fonts[key] = font
	return _card_fonts[key]

static func weighted_font(source: Font, weight: float) -> FontVariation:
	var key := str(source.get_instance_id())+":"+str(weight)
	if not _weights.has(key):
		var font := FontVariation.new()
		if source is FontVariation and (source as FontVariation).base_font is FontFile:
			# A variable face takes a real weight instead of synthetic bolding, which breaks its overlapping strokes
			# into fragments: 0.35 -> about 500, 0.5 -> 550, 0.65 -> 600.
			var original: FontVariation = source
			font.base_font = original.base_font; font.fallbacks = original.fallbacks
			font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("weight"): int(clampf(400.0 + weight * 300.0, 400.0, 700.0))}
		else:
			font.base_font = source
			font.variation_embolden = weight
		_weights[key] = font
	return _weights[key]

## Latin text uses the bundled proportional face and word boundaries. Mixed
## CJK names keep the Chinese face and the creator's explicit break.
static func is_latin(value: String) -> bool:
	var letters := false
	for c in value:
		var code := c.unicode_at(0)
		if (code>=0x2e80 and code<=0x9fff) or (code>=0xac00 and code<=0xd7af) or code>=0x20000: return false
		if (code>=65 and code<=90) or (code>=97 and code<=122) or (code>=0xc0 and code<=0x24f): letters=true
	return letters

static func font_for(value: String, chinese: Font) -> Font:
	return ThemeDB.fallback_font if is_latin(value) else chinese

static func wrap_words(value: String, font: Font, width: float, fs: int) -> Array[String]:
	var result: Array[String]=[]
	for paragraph in value.split("\n"):
		var line := ""
		for word in paragraph.split(" ",false):
			if not line.is_empty():
				if font.get_string_size(line+" "+word,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x<=width:
					line+=" "+word;continue
				result.append(line);line=""
			# Only unbreakable words wider than the entire line may split.
			for letter in word:
				if font.get_string_size(line+letter,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>width and not line.is_empty():
					result.append(line);line=""
				line+=letter
		if not line.strip_edges().is_empty(): result.append(line.strip_edges())
	return result
