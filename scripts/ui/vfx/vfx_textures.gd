class_name VfxTextures
extends RefCounted
## Procedural particle sprites, generated once per run. Nothing is shipped as an image,
## so recipes stay tiny and every sprite is soft-edged at any scale.

static var _cache: Dictionary = {}

static func get_texture(id: String) -> Texture2D:
	if _cache.has(id): return _cache[id]
	if id in VfxRecipe.SPRITES:
		var sprite: Texture2D = load("res://assets/vfx/%s.png" % id)
		_cache[id] = sprite
		return sprite
	var image: Image
	match id:
		"dot": image = _radial(64, func(r: float, _a: float) -> float: return pow(clampf(1.0 - r, 0.0, 1.0), 2.2))
		"glow": image = _radial(128, func(r: float, _a: float) -> float: return exp(-r * r * 5.5) * clampf((1.0 - r) * 4.0, 0.0, 1.0))
		"ember": image = _radial(32, func(r: float, _a: float) -> float: return clampf(1.0 - r * 1.6, 0.0, 1.0) * 0.55 + exp(-r * r * 40.0) * 0.45)
		"ring": image = _radial(128, func(r: float, _a: float) -> float: return exp(-pow((r - 0.78) / 0.09, 2.0)))
		"bubble": image = _radial(48, func(r: float, a: float) -> float:
			var rim := exp(-pow((r - 0.8) / 0.1, 2.0))
			var shine := exp(-(pow(cos(a) * r + 0.35, 2.0) + pow(sin(a) * r + 0.35, 2.0)) * 30.0)
			return clampf(rim * 0.9 + shine + 0.08 * float(r < 0.8), 0.0, 1.0))
		"star": image = _radial(64, func(r: float, a: float) -> float:
			var arms := pow(absf(cos(a * 2.0)), 18.0)
			return clampf(exp(-r * r * 30.0) + arms * clampf(1.0 - r, 0.0, 1.0) * 0.9, 0.0, 1.0))
		"spark": image = _streak(16, 64, 0.9)
		"streak": image = _streak(12, 96, 0.55)
		"smoke": image = _smoke(128)
		"shard": image = _shard(32)
		"plus": image = _plus(48)
		"debris": image = _debris(24)
		_: image = _radial(64, func(r: float, _a: float) -> float: return clampf(1.0 - r, 0.0, 1.0))
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	_cache[id] = texture
	return texture

## Generates one missing sprite; returns false once all exist. Called once per frame
## when a battle opens, so the first effect never stalls a frame.
static func warm_step() -> bool:
	for id in VfxRecipe.TEXTURES:
		if not _cache.has(id):
			get_texture(id)
			return true
	return false

## A plain white square for shader quads, whose UV spans 0..1.
static func white() -> Texture2D:
	if _cache.has("_white"): return _cache["_white"]
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var texture := ImageTexture.create_from_image(image)
	_cache["_white"] = texture
	return texture

static func _radial(size: int, alpha: Callable) -> Image:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := size * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - half, y + 0.5 - half) / half
			image.set_pixel(x, y, Color(1, 1, 1, clampf(float(alpha.call(d.length(), d.angle())), 0.0, 1.0)))
	return image

## Vertical streak: particles align their Y axis with velocity.
static func _streak(width: int, height: int, core: float) -> Image:
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	for y in height:
		for x in width:
			var u := absf((x + 0.5) / width * 2.0 - 1.0)
			var v := (y + 0.5) / height
			var along := sin(PI * v) * lerpf(1.0, 0.35, v)
			var a := pow(clampf(1.0 - u, 0.0, 1.0), 1.0 / core) * along
			image.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	return image

static func _smoke(size: int) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := size * 0.5
	for y in size:
		for x in size:
			var r := Vector2(x + 0.5 - half, y + 0.5 - half).length() / half
			var mask := pow(clampf(1.0 - r, 0.0, 1.0), 1.4)
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
			image.set_pixel(x, y, Color(1, 1, 1, clampf(mask * (0.35 + n * 0.9), 0.0, 1.0)))
	return image

static func _shard(size: int) -> Image:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var a := Vector2(size * 0.5, 1); var b := Vector2(size - 3, size - 2); var c := Vector2(4, size * 0.7)
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5, y + 0.5)
			var inside := Geometry2D.point_is_inside_triangle(p, a, b, c)
			var edge := minf(minf(_segment(p, a, b), _segment(p, b, c)), _segment(p, c, a))
			var alpha := (0.55 + 0.45 * clampf(1.0 - edge / 2.5, 0.0, 1.0)) if inside else clampf(1.0 - edge / 1.2, 0.0, 1.0) * 0.6
			image.set_pixel(x, y, Color(1, 1, 1, alpha))
	return image

static func _segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

static func _plus(size: int) -> Image:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := size * 0.5
	for y in size:
		for x in size:
			var d := Vector2(absf(x + 0.5 - half), absf(y + 0.5 - half)) / half
			var bar := minf(maxf(d.x, d.y * 0.32), maxf(d.y, d.x * 0.32))
			var a := clampf((0.36 - bar) / 0.06, 0.0, 1.0) * clampf((0.92 - maxf(d.x, d.y)) / 0.1, 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, a))
	return image

static func _debris(size: int) -> Image:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var points := PackedVector2Array([Vector2(4, 7), Vector2(13, 2), Vector2(21, 8), Vector2(19, 19), Vector2(9, 22), Vector2(2, 15)])
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5, y + 0.5)
			var shade := 0.75 + 0.25 * float(x + y < size)
			image.set_pixel(x, y, Color(shade, shade, shade, 1.0 if Geometry2D.is_point_in_polygon(p, points) else 0.0))
	return image
