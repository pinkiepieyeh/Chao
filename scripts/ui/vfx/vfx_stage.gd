class_name VfxStage
extends Node2D
## Plays battle effect recipes (VfxRecipe). Purely cosmetic: it never blocks input and
## never reads or writes the match state. Coordinates are those of the parent board.

const SHADERS := {
	"ring": preload("res://assets/shaders/vfx_ring.gdshader"),
	"flash": preload("res://assets/shaders/vfx_flash.gdshader"),
	"shockwave": preload("res://assets/shaders/vfx_shockwave.gdshader"),
	"beam": preload("res://assets/shaders/vfx_beam.gdshader"),
	"aura": preload("res://assets/shaders/vfx_aura.gdshader"),
	"sigil": preload("res://assets/shaders/vfx_sigil.gdshader"),
	"glow": preload("res://assets/shaders/vfx_glow.gdshader"),
}
const MAX_INSTANCES := 40
const MAX_LIVE_PARTICLES := 3600
## 1.0 full, 0.5 low (fewer particles, no refraction or shake), 0 off.
var quality := 1.0
## The node shaken by "shake" layers; usually the board.
var shake_target: Node
var _instances: Array = []
var _items: Array = []
var _shakes: Array = []
var _shake_offset := Vector2.ZERO
var _rng := RandomNumberGenerator.new()
static var _add_material: CanvasItemMaterial

var _warming := true

func _ready() -> void:
	_rng.randomize()
	VfxLibrary.builtin()

func _physics_process(_delta: float) -> void:
	# Sprites and shaders are prepared a little at a time before the first effect needs them.
	if _warming and not VfxTextures.warm_step():
		_warming = false
		# Drawing each preset once, invisibly, compiles it ahead of the first real use.
		if quality > 0.0:
			for preset in SHADERS: _shader({"preset": preset, "radius": 4.0, "strength": 0.0, "life": 0.1}, {"from": Vector2.ZERO, "to": Vector2(8, 0)}, Vector2(4, 4))
			set_process(true)
		set_physics_process(false)

## ctx: from, to (Vector2), rect (Rect2 of the target body, centred on `to`), board (Vector2 centre).
func play(recipe: Dictionary, ctx: Dictionary) -> bool:
	if quality <= 0.0 or recipe.is_empty(): return false
	if _instances.size() >= MAX_INSTANCES: return false
	var context := ctx.duplicate()
	context["from"] = ctx.get("from", ctx.get("to", Vector2.ZERO))
	context["to"] = ctx.get("to", context.from)
	context["board"] = ctx.get("board", context.to)
	var layers: Array = recipe.get("layers", [])
	_instances.append({"layers": layers, "ctx": context, "t": -maxf(0.0, float(ctx.get("delay", 0.0))), "started": [], "end": VfxRecipe.duration(recipe)})
	set_process(true)
	return true

func busy() -> bool:
	return not _instances.is_empty() or not _items.is_empty() or not _shakes.is_empty()

func clear() -> void:
	for item in _items:
		if is_instance_valid(item.node): item.node.queue_free()
	_items.clear()
	_instances.clear()
	_shakes.clear()
	_apply_shake(Vector2.ZERO)

func _exit_tree() -> void:
	_apply_shake(Vector2.ZERO)

func _process(delta: float) -> void:
	for instance in _instances.duplicate():
		instance.t += delta
		var layers: Array = instance.layers
		for index in layers.size():
			if index in instance.started: continue
			var layer: Dictionary = layers[index]
			if instance.t < float(layer.get("at", 0.0)): continue
			instance.started.append(index)
			_spawn(layer, instance.ctx, _anchor(layer, instance.ctx), instance.t - float(layer.get("at", 0.0)))
		if instance.started.size() >= layers.size(): _instances.erase(instance)
	for item in _items.duplicate():
		item.age += delta
		if not is_instance_valid(item.node):
			_items.erase(item)
			continue
		match item.kind:
			"shader":
				item.material.set_shader_parameter("progress", clampf(item.age / item.life, 0.0, 1.0))
			"projectile":
				_advance(item)
			"particles":
				if item.has("stop_at") and item.age >= float(item.stop_at): item.node.emitting = false
		if item.age >= item.life:
			item.node.queue_free()
			_items.erase(item)
	_update_shake(delta)
	if not busy(): set_process(false)

func _anchor(layer: Dictionary, ctx: Dictionary) -> Vector2:
	var base: Vector2
	# Projectile impact layers land where the shot did unless they say otherwise.
	match str(layer.get("anchor", "impact" if ctx.has("impact") else "target")):
		"source": base = ctx.from
		"board": base = ctx.board
		"impact": base = ctx.get("impact", ctx.to)
		_: base = ctx.to
	var offset: Array = layer.get("offset", [0, 0])
	return base + Vector2(float(offset[0]), float(offset[1]))

func _spawn(layer: Dictionary, ctx: Dictionary, at: Vector2, late := 0.0) -> void:
	match str(layer.type):
		"particles": _particles(layer, ctx, at)
		"shader": _shader(layer, ctx, at)
		"projectile": _projectile(layer, ctx)
		"shake":
			if quality >= 1.0: _shakes.append({"strength": float(layer.get("strength", 6.0)), "life": float(layer.get("life", 0.25)), "age": late})

# --- particles -------------------------------------------------------------

func _live_particles() -> int:
	var total := 0
	for item in _items:
		if item.kind == "particles" and is_instance_valid(item.node): total += item.node.amount
	return total

func _particles(layer: Dictionary, ctx: Dictionary, at: Vector2) -> void:
	var emitter := emitter_for(layer, ctx, quality)
	if _live_particles() + emitter.amount > MAX_LIVE_PARTICLES:
		emitter.free()
		return
	emitter.position = at
	add_child(emitter)
	var item := {"kind": "particles", "node": emitter, "age": 0.0, "life": float(layer.get("emit", 0.0)) + emitter.lifetime + 0.1}
	if float(layer.get("emit", 0.0)) > 0.0: item["stop_at"] = float(layer.emit)
	_items.append(item)

## Builds an emitter for a particle layer (or a projectile trail when `trail`).
static func emitter_for(layer: Dictionary, ctx: Dictionary, quality: float, trail := false) -> CPUParticles2D:
	var emitter := CPUParticles2D.new()
	var texture := VfxTextures.get_texture(str(layer.get("texture", "dot")))
	emitter.texture = texture
	var lifetime := float(layer.get("lifetime", 0.5))
	var amount := float(layer.get("amount", 16))
	if quality < 1.0: amount *= 0.45
	emitter.lifetime = lifetime
	var emit := 0.0 if trail else float(layer.get("emit", 0.0))
	if trail or emit > 0.0:
		# A steady stream: `amount` particles over `emit` seconds (trails: per lifetime).
		emitter.one_shot = false
		emitter.explosiveness = 0.0
		emitter.amount = maxi(1, int(ceil(amount * (1.0 if trail else minf(1.0, lifetime / emit)))))
	else:
		emitter.one_shot = true
		emitter.explosiveness = float(layer.get("explosiveness", 1.0))
		emitter.amount = maxi(1, int(round(amount)))
	emitter.randomness = 0.3
	emitter.local_coords = false
	match str(layer.get("shape", "point")):
		"circle":
			emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
			emitter.emission_sphere_radius = float(layer.get("radius", 16.0))
		"ring":
			emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
			emitter.emission_sphere_radius = float(layer.get("radius", 16.0))
		"rect":
			var extents: Array = layer.get("extents", [32, 32])
			emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			emitter.emission_rect_extents = Vector2(float(extents[0]), float(extents[1]))
		"card":
			var rect: Rect2 = ctx.get("rect", Rect2(-40, -55, 80, 110))
			emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			emitter.emission_rect_extents = rect.size * 0.5
		_:
			emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_POINT
	var direction: Array = layer.get("direction", [0, -1])
	emitter.direction = Vector2(float(direction[0]), float(direction[1]))
	# aim: "up" in the recipe means towards the target, for muzzle flashes, slashes and sprays.
	var turn := 0.0
	if layer.get("aim", false):
		var line: Vector2 = ctx.get("to", Vector2.ZERO) - ctx.get("from", Vector2.ZERO)
		if line.length() > 1.0: turn = line.angle() + PI * 0.5
		emitter.direction = emitter.direction.rotated(turn)
	emitter.spread = float(layer.get("spread", 180.0))
	var speed: Array = layer.get("speed", [60, 160])
	emitter.initial_velocity_min = float(speed[0])
	emitter.initial_velocity_max = float(speed[1])
	var gravity: Array = layer.get("gravity", [0, 0])
	emitter.gravity = Vector2(float(gravity[0]), float(gravity[1]))
	var damping: Array = layer.get("damping", [0, 0])
	emitter.damping_min = float(damping[0])
	emitter.damping_max = float(damping[1])
	var radial: Array = layer.get("radial", [0, 0])
	emitter.radial_accel_min = float(radial[0])
	emitter.radial_accel_max = float(radial[1])
	# scale 1 is about 32 px on the longest side, whatever the sprite.
	var unit := 32.0 / float(maxi(texture.get_width(), texture.get_height()))
	var scale_range: Array = layer.get("scale", [1, 1])
	emitter.scale_amount_min = float(scale_range[0]) * unit
	emitter.scale_amount_max = float(scale_range[1]) * unit
	var curve := _curve(str(layer.get("curve", "shrink")))
	if curve != null: emitter.scale_amount_curve = curve
	emitter.color_ramp = _ramp(layer.get("colors", ["#ffffff"]))
	var angle: Array = layer.get("angle", [0, 360])
	emitter.angle_min = float(angle[0]) + rad_to_deg(turn)
	emitter.angle_max = float(angle[1]) + rad_to_deg(turn)
	var spin: Array = layer.get("spin", [0, 0])
	emitter.angular_velocity_min = float(spin[0])
	emitter.angular_velocity_max = float(spin[1])
	emitter.particle_flag_align_y = bool(layer.get("align", false))
	if str(layer.get("blend", "add")) == "add": emitter.material = add_material()
	emitter.emitting = true
	return emitter

static func add_material() -> CanvasItemMaterial:
	if _add_material == null:
		_add_material = CanvasItemMaterial.new()
		_add_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add_material

static func _curve(kind: String) -> Curve:
	var points: Array = []
	match kind:
		"shrink": points = [Vector2(0, 1), Vector2(1, 0)]
		"grow": points = [Vector2(0, 0.2), Vector2(1, 1)]
		"pulse": points = [Vector2(0, 0), Vector2(0.35, 1), Vector2(1, 0)]
		"pop": points = [Vector2(0, 0.1), Vector2(0.12, 1), Vector2(1, 0.25)]
		_: return null
	var curve := Curve.new()
	for point in points: curve.add_point(point)
	return curve

static func _ramp(colors: Array) -> Gradient:
	var gradient := Gradient.new()
	if colors.size() == 1:
		# One colour fades out by itself.
		var color := Color(str(colors[0]))
		gradient.set_color(0, color)
		gradient.set_color(1, Color(color, 0.0))
		return gradient
	gradient.set_color(0, Color(str(colors[0])))
	gradient.set_color(1, Color(str(colors[-1])))
	for index in range(1, colors.size() - 1):
		gradient.add_point(float(index) / float(colors.size() - 1), Color(str(colors[index])))
	return gradient

# --- shader presets --------------------------------------------------------

class Quad extends Node2D:
	var rect := Rect2()
	func _draw() -> void:
		draw_texture_rect(VfxTextures.white(), rect, false)

func _shader(layer: Dictionary, ctx: Dictionary, at: Vector2) -> void:
	var preset := str(layer.get("preset", "flash"))
	if preset == "shockwave" and quality < 1.0: return
	var quad := Quad.new()
	var material := ShaderMaterial.new()
	material.shader = SHADERS[preset]
	quad.material = material
	var radius := float(layer.get("radius", 60.0))
	var color := Color(str(layer.get("color", "#ffffff")))
	material.set_shader_parameter("color", color)
	material.set_shader_parameter("color2", Color(str(layer.get("color2", layer.get("color", "#ffffff")))))
	material.set_shader_parameter("strength", float(layer.get("strength", 1.0)))
	material.set_shader_parameter("progress", 0.0)
	if layer.has("width"): material.set_shader_parameter("width", float(layer.width))
	if layer.has("spin"): material.set_shader_parameter("spin", float(layer.spin))
	quad.position = at
	match preset:
		"beam":
			var from: Vector2 = ctx.from
			var to: Vector2 = ctx.to
			quad.position = from
			quad.rotation = (to - from).angle()
			quad.rect = Rect2(0, -radius, from.distance_to(to), radius * 2.0)
		"aura":
			quad.rect = Rect2(-radius, -radius * 2.4, radius * 2.0, radius * 2.8)
		"glow":
			var body: Rect2 = ctx.get("rect", Rect2(-65, -89, 130, 178))
			var margin := radius
			var size := body.size + Vector2.ONE * margin * 2.0
			quad.rect = Rect2(-size * 0.5, size)
			material.set_shader_parameter("box", body.size / size)
			material.set_shader_parameter("corner", 8.0 / size.x)
		"flash":
			material.set_shader_parameter("seed", _rng.randf() * 10.0)
			quad.rect = Rect2(-radius, -radius, radius * 2.0, radius * 2.0)
		_:
			quad.rect = Rect2(-radius, -radius, radius * 2.0, radius * 2.0)
	add_child(quad)
	_items.append({"kind": "shader", "node": quad, "material": material, "age": 0.0, "life": float(layer.get("life", 0.4))})

# --- projectiles -----------------------------------------------------------

func _projectile(layer: Dictionary, ctx: Dictionary) -> void:
	var count := int(layer.get("count", 1))
	var interval := float(layer.get("interval", 0.06))
	for shot in count:
		var head := Node2D.new()
		var sprite := Sprite2D.new()
		var texture := VfxTextures.get_texture(str(layer.get("texture", "glow")))
		sprite.texture = texture
		var size := float(layer.get("size", 16.0))
		sprite.scale = Vector2.ONE * size / float(maxi(texture.get_width(), texture.get_height()))
		sprite.modulate = Color(str(layer.get("color", "#ffe9b0")))
		if str(layer.get("blend", "add")) == "add": sprite.material = add_material()
		head.add_child(sprite)
		var jitter := float(layer.get("jitter", 0.0))
		var target: Vector2 = ctx.to + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * jitter
		var path := str(layer.get("path", "line"))
		var start: Vector2 = ctx.from
		if path == "drop": start = target + Vector2(_rng.randf_range(-30, 30), -460)
		head.position = start
		head.visible = false
		add_child(head)
		var trail: CPUParticles2D
		if layer.has("trail"):
			trail = emitter_for(layer.trail, ctx, quality, true)
			trail.emitting = false
			head.add_child(trail)
		var travel := float(layer.get("travel", 0.15))
		var tail := 0.0
		if layer.has("trail"): tail = float(layer.trail.get("lifetime", 0.3))
		for sub in layer.get("impact", []): tail = maxf(tail, VfxRecipe._layer_end(sub))
		_items.append({"kind": "projectile", "node": head, "sprite": sprite, "trail": trail, "age": -shot * interval, "life": travel + tail + 0.1,
			"travel": travel, "start": start, "target": target, "path": path, "arc": float(layer.get("arc", -120.0)), "impact": layer.get("impact", []),
			"ctx": ctx, "arrived": false, "pending": []})

func _advance(item: Dictionary) -> void:
	var head: Node2D = item.node
	if item.age < 0.0: return
	if not item.arrived:
		head.visible = true
		if is_instance_valid(item.trail): item.trail.emitting = true
		var t := clampf(item.age / item.travel, 0.0, 1.0)
		var position := _path_point(item, t)
		var ahead := _path_point(item, minf(1.0, t + 0.02))
		if ahead.distance_squared_to(position) > 0.01: item.sprite.rotation = (ahead - position).angle() + PI * 0.5
		head.position = position
		if t >= 1.0:
			item.arrived = true
			item.sprite.visible = false
			if is_instance_valid(item.trail): item.trail.emitting = false
			var ctx: Dictionary = item.ctx.duplicate()
			ctx["impact"] = item.target
			for sub in item.impact: item.pending.append({"layer": sub, "ctx": ctx, "at": item.age + float(sub.get("at", 0.0))})
	for pending in item.pending.duplicate():
		if item.age < float(pending.at): continue
		item.pending.erase(pending)
		_spawn(pending.layer, pending.ctx, _anchor(pending.layer, pending.ctx), item.age - float(pending.at))

func _path_point(item: Dictionary, t: float) -> Vector2:
	var start: Vector2 = item.start
	var target: Vector2 = item.target
	match str(item.path):
		"arc":
			var middle := (start + target) * 0.5 + Vector2(0, float(item.arc))
			return start.lerp(middle, t).lerp(middle.lerp(target, t), t)
		"drop":
			return start.lerp(target, t * t)
	return start.lerp(target, t)

# --- shake -----------------------------------------------------------------

func _update_shake(delta: float) -> void:
	if _shakes.is_empty():
		if _shake_offset != Vector2.ZERO: _apply_shake(Vector2.ZERO)
		return
	var offset := Vector2.ZERO
	for shake in _shakes.duplicate():
		shake.age += delta
		var left := 1.0 - clampf(shake.age / shake.life, 0.0, 1.0)
		if left <= 0.0:
			_shakes.erase(shake)
			continue
		offset += Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * shake.strength * left * left
	_apply_shake(offset.limit_length(24.0))

func _apply_shake(offset: Vector2) -> void:
	if is_instance_valid(shake_target) and (shake_target is Node2D or shake_target is Control):
		shake_target.position += offset - _shake_offset
	_shake_offset = offset
