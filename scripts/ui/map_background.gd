extends Control
const Audio := preload("res://scripts/ui/frontline_audio.gd")
var stage: BattleStage3D
var veil: Control
## Picture scenes from the scene pack (HomeScenePack) cover the 3D stage; the stage stops rendering while hidden.
var picture: TextureRect
var picture_under: TextureRect
var _revision := 0
var _fade: Tween
## Picture scene shown right now, "" while the 3D stage shows.
var shown := ""
var _music_id := ""
class Veil extends Control:
	var strength:=0.35
	func _draw() -> void:
		material.set_shader_parameter("strength",strength)
		draw_style_box(StyleBoxEmpty.new(),Rect2(Vector2.ZERO,size))
		draw_texture_rect(placeholder,Rect2(Vector2.ZERO,size),false)
	var placeholder:GradientTexture2D
	func _ready() -> void:
		placeholder=GradientTexture2D.new();placeholder.gradient=Gradient.new()
		var shader:=ShaderMaterial.new();shader.shader=preload("res://assets/shaders/menu_veil.gdshader");material=shader
		resized.connect(queue_redraw)

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage=BattleStage3D.new();stage.menu_mode=true
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(stage)
	picture_under=_picture_rect("ScenePictureUnder")
	picture=_picture_rect("ScenePicture")
	veil=Veil.new();veil.mouse_filter=Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(veil)
	# The dark veil over the backdrop is switched off: the background shows at full brightness behind the menus.
	veil.visible=false
	if not HomeScenePack.selected().is_empty(): refresh_scene.call_deferred()

func _picture_rect(node_name: String) -> TextureRect:
	var rect:=TextureRect.new();rect.name=node_name
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rect.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.visible=false
	add_child(rect)
	return rect

func set_page(page: String) -> void:
	visible=page!="battle"
	veil.strength=0.08 if page=="home" else 0.64
	veil.queue_redraw()

## Shows the selected home scene: a pack picture (downloaded first if needed) or the 3D stage, and hands the
## scene's song to the audio service. A newer call wins over a slower earlier one.
func refresh_scene() -> void:
	_revision+=1
	var revision:=_revision
	var id:=HomeScenePack.selected()
	if id.is_empty():
		_show_stage()
		return
	if not HomeScenePack.is_cached(id):
		if shown.is_empty(): _show_stage()
		if not await HomeScenePack.download(id,get_tree()) or revision!=_revision: return
	var texture:=await HomeScenePack.load_texture(id,get_tree())
	if revision!=_revision or not is_inside_tree(): return
	if texture==null:
		_show_stage()
		return
	_show_picture(id,texture)

func _show_stage() -> void:
	shown=""
	stage.visible=true
	stage.set_scene(BattleSceneCatalog.selected())
	stage._resize()
	if is_instance_valid(_fade): _fade.kill()
	picture.visible=false;picture_under.visible=false
	_music_id=""
	_set_music(null)

func _show_picture(id: String, texture: Texture2D) -> void:
	if id==shown and picture.visible and picture.texture==texture: return
	var first:=not picture.visible
	shown=id
	if is_instance_valid(_fade): _fade.kill()
	picture_under.texture=picture.texture;picture_under.visible=not first and picture.texture!=null
	picture.texture=texture;picture.visible=true
	var animate:=_animations()
	picture.modulate.a=0.0 if animate else 1.0
	if first: stage.visible=not animate
	if animate:
		_fade=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_fade.tween_property(picture,"modulate:a",1.0,0.6)
		_fade.tween_callback(func():picture_under.visible=false;stage.visible=false)
	else: picture_under.visible=false
	if _music_id!=id: _set_music(HomeScenePack.load_music(id))
	_music_id=id

func _animations() -> bool:
	var audio:=Audio.service(self)
	return audio==null or bool(audio.preferences.get("animations",true))

func _set_music(stream: AudioStream) -> void:
	var audio:=Audio.service(self)
	if audio!=null: audio.set_menu_music(stream)
