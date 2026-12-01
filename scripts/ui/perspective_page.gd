class_name PerspectivePage
extends Control
## A page of UI seen in perspective, like one side of an open book turned towards the viewer: the page is turned about
## a vertical axis, so vertical lines stay vertical while the outer edge is taller than the edge at the spine (measured
## on the reference screenshots at about 20 %).
## The page and everything on it share one canvas_item shader that moves every vertex through the page's projection, so
## outlines are exact (a wide tile tapers like the page) while text, icons and lines are still drawn straight to the
## screen at full resolution. Pointer events over the page are mapped back through the inverse projection and handed
## to the flat layout underneath.
## side: "right" (spine on the left edge) or "left" (spine on the right edge).

## How much taller the outer edge is than the edge at the spine. Scales stay at or below 1, so nothing is enlarged.
const OUTER_RATIO := 1.2
const SHADER := """
shader_type canvas_item;
uniform mat3 flat_to_projected;
uniform mat4 world_to_page;
uniform mat4 page_to_world;
void vertex() {
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vec2 flat_point = (world_to_page * vec4(world, 0.0, 1.0)).xy;
	vec3 q = flat_to_projected * vec3(flat_point, 1.0);
	vec2 moved = (page_to_world * vec4(q.xy / q.z, 0.0, 1.0)).xy;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(moved, 0.0, 1.0)).xy;
}
"""

var side := "right"
## Kept for callers: elements are created under the page itself.
var page: Control
var _items: Array = []
var _to_projected := Basis.IDENTITY
var _to_flat := Basis.IDENTITY
var _material: ShaderMaterial
var _last_transform := Transform2D()

func _init(page_side: String = "right") -> void:
	side = page_side
	page = self
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new(); shader.code = SHADER
	_material = ShaderMaterial.new(); _material.shader = shader
	material = _material
	resized.connect(relayout)
	child_entered_tree.connect(_share_material)

## Every control on the page draws through the page's shader.
func _share_material(node: Node) -> void:
	if node is CanvasItem:
		(node as CanvasItem).use_parent_material = true
		if not node.child_entered_tree.is_connected(_share_material): node.child_entered_tree.connect(_share_material)
		for child in node.get_children(): _share_material(child)

## Lays out a control of this page: area() returns its rectangle in flat page coordinates; design_size, when given, is
## the size it is laid out at, scaled into the area.
func place(node: Control, area: Callable, design_size: Vector2 = Vector2.ZERO) -> void:
	node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_items.append({"node": node, "area": area, "design": design_size})
	node.minimum_size_changed.connect(relayout.call_deferred)
	relayout.call_deferred()

func relayout() -> void:
	if size.x < 2 or size.y < 2: return
	var unit := _square_to_quad(_corners())
	_to_projected = unit * Basis(Vector3(1.0 / size.x, 0, 0), Vector3(0, 1.0 / size.y, 0), Vector3(0, 0, 1))
	_to_flat = _to_projected.inverse()
	_material.set_shader_parameter("flat_to_projected", _to_projected)
	for item in _items:
		var node: Control = item.node
		if not is_instance_valid(node): continue
		var area: Rect2 = item.area.call()
		var design: Vector2 = item.design if item.design != Vector2.ZERO else area.size
		node.size = design
		node.position = area.position
		node.scale = area.size / design
	_last_transform = Transform2D()

func _process(_delta: float) -> void:
	# The page moves (parallax): keep the shader's idea of where the page is up to date.
	var global := get_global_transform()
	if global == _last_transform: return
	_last_transform = global
	_material.set_shader_parameter("page_to_world", _mat4(global))
	_material.set_shader_parameter("world_to_page", _mat4(global.affine_inverse()))

static func _mat4(t: Transform2D) -> Projection:
	return Projection(Vector4(t.x.x, t.x.y, 0, 0), Vector4(t.y.x, t.y.y, 0, 0), Vector4(0, 0, 1, 0), Vector4(t.origin.x, t.origin.y, 0, 1))

## Screen corners of the page's top-left, top-right, bottom-right and bottom-left.
func _corners() -> Array:
	var w := size.x; var h := size.y
	var inner := h / OUTER_RATIO
	var top := (h - inner) / 2.0
	if side == "right":
		return [Vector2(0, top), Vector2(w, 0), Vector2(w, h), Vector2(0, top + inner)]
	return [Vector2(0, 0), Vector2(w, top), Vector2(w, top + inner), Vector2(0, h)]

static func _apply(m: Basis, p: Vector2) -> Vector2:
	var q: Vector3 = m * Vector3(p.x, p.y, 1.0)
	return Vector2(q.x, q.y) / q.z

## A pointer over the drawn page is handed to the flat layout at the matching point.
func _input(event: InputEvent) -> void:
	if not event is InputEventMouse or event.has_meta("flat") or not is_visible_in_tree(): return
	var to_local := get_global_transform_with_canvas()
	var local: Vector2 = to_local.affine_inverse() * (event as InputEventMouse).position
	if not Rect2(Vector2.ZERO, size).has_point(local): return
	var flat := _apply(_to_flat, local)
	if not Rect2(Vector2.ZERO, size).has_point(flat):
		# Inside the page's rectangle but off the drawn page (near the spine the page is shorter): nothing of this
		# page is drawn here, yet its flat layout still is, so the event must not reach it. Controls behind the
		# page still get it.
		if not _flat_control_at((event as InputEventMouse).position): return
		get_viewport().set_input_as_handled()
		if event is InputEventMouseMotion:
			# Ends any hover the pointer had on this page.
			var away: InputEventMouse = event.duplicate()
			away.position = Vector2(-100000, -100000); away.global_position = away.position
			away.set_meta("flat", true)
			get_viewport().push_input(away, true)
		return
	var copy: InputEventMouse = event.duplicate()
	copy.position = to_local * flat
	copy.global_position = copy.position
	copy.set_meta("flat", true)
	get_viewport().set_input_as_handled()
	get_viewport().push_input(copy, true)

## Whether a control of this page that takes the mouse lies under the viewport point in the flat layout.
func _flat_control_at(point: Vector2, node: Node = self) -> bool:
	for child in node.get_children():
		if not child is Control or not (child as Control).visible: continue
		var control := child as Control
		if control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			var inside := control.get_global_transform_with_canvas().affine_inverse() * point
			if Rect2(Vector2.ZERO, control.size).has_point(inside): return true
		if _flat_control_at(point, control): return true
	return false

## Projective map from the unit square to a quad (Heckbert), as a 3x3 matrix acting on (u, v, 1).
static func _square_to_quad(p: Array) -> Basis:
	var p0: Vector2 = p[0]; var p1: Vector2 = p[1]; var p2: Vector2 = p[2]; var p3: Vector2 = p[3]
	var dx1 := p1.x - p2.x; var dx2 := p3.x - p2.x; var dx3 := p0.x - p1.x + p2.x - p3.x
	var dy1 := p1.y - p2.y; var dy2 := p3.y - p2.y; var dy3 := p0.y - p1.y + p2.y - p3.y
	var g := 0.0; var h := 0.0
	if not (is_zero_approx(dx3) and is_zero_approx(dy3)):
		var den := dx1 * dy2 - dx2 * dy1
		g = (dx3 * dy2 - dx2 * dy3) / den
		h = (dx1 * dy3 - dx3 * dy1) / den
	var a := p1.x - p0.x + g * p1.x; var b := p3.x - p0.x + h * p3.x; var c := p0.x
	var d := p1.y - p0.y + g * p1.y; var e := p3.y - p0.y + h * p3.y; var f := p0.y
	return Basis(Vector3(a, d, g), Vector3(b, e, h), Vector3(c, f, 1.0))
