extends "res://scripts/main.gd"
## Screenshots of the home scene pack in a real window. Run with APPDATA pointing to a scratch folder,
## FRONTLINE_PROFILE_PATH to a scratch profile, CHAO_SCENE_PACK_URL to tools/serve_scene_pack.mjs (use --rate to see
## the progress) and SHOTS_DIR to where the PNGs go. A few scenes are put into the cache first, like a player who
## already downloaded them; the rest download from the local server.
const PRESEED := ["ark-shiye", "ark-qingdian", "ark-chengkong", "ark-kuangmo"]
var shots := ""

func _startup_begin() -> void: _boot_loading=false

func _ready() -> void:
	shots = OS.get_environment("SHOTS_DIR")
	var pack := ProjectSettings.globalize_path("res://build/scene-pack")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(HomeScenePack.directory))
	for id in PRESEED:
		var item := HomeScenePack.entry(id)
		for pair in [[item.image,"webp"],[item.thumb,"webp"],[item.get("music",{}),"ogg"]]:
			if pair[0].is_empty(): continue
			var name := str(pair[0].id)+"."+str(pair[1])
			DirAccess.copy_absolute(pack.path_join(name), ProjectSettings.globalize_path(HomeScenePack.directory.path_join(name)))
	HomeScenePack.choose("ark-shiye")
	get_window().size = Vector2i(1600, 900)
	super._ready()
	store.settings.backend_url="http://127.0.0.1:1";store._ensure_context()
	_run.call_deferred()

func _shot(name: String, wait := 1.2) -> void:
	get_viewport().warp_mouse(Vector2(4,4))
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(name+".png"))
	print("SHOT ", name)

func _music_note(label: String) -> void:
	var stream: AudioStream = audio_system.current_music()
	var item := HomeScenePack.entry(menu_backdrop._music_id)
	var what := "login theme" if stream == audio_system.tracks.get("login") else ("scene song: "+str(item.get("bgm",{}).get("title","?")) if stream == audio_system.menu_music and stream != null else str(stream))
	print("MUSIC %-10s backdrop=%s  playing=%s  %s" % [label, menu_backdrop.shown, audio_system.music_players[audio_system._music_slot].playing, what])

func _pick(id: String) -> void:
	HomeScenePack.choose(id)
	menu_backdrop.refresh_scene()

func _run() -> void:
	while _boot_loading or page != "home": await get_tree().process_frame
	await get_tree().create_timer(1.5).timeout
	_music_note("视野")
	await _shot("01-home-shiye")
	for item in [["ark-qingdian","02-home-qingdian"],["ark-chengkong","03-home-chengkong"],["ark-kuangmo","04-home-kuangmo"]]:
		_pick(item[0])
		await _shot(item[1], 1.6)
		_music_note(item[0])
	_pick("")
	await _shot("05-home-3d-stage", 2.0)
	_music_note("3D")
	_pick("ark-shiye")
	await get_tree().create_timer(1.0).timeout
	_music_note("视野")
	# Settings: the picker, then pick a scene that is not downloaded and watch it come in.
	settings_tab = "display"
	_navigate("settings")
	await _shot("06-settings-picker", 2.5)
	var picker: HomeScenePicker = content.find_child("HomeScenePicker", true, false)
	picker._pick("ark-shanyue")
	await _shot("07-settings-downloading", 2.0)
	print("PROGRESS 山岳 ", HomeScenePack.progress("ark-shanyue"))
	while HomeScenePack.downloading("ark-shanyue"): await get_tree().process_frame
	await _shot("08-settings-downloaded", 1.5)
	_navigate("home")
	await _shot("09-home-shanyue", 2.0)
	_music_note("山岳")
	_scene_dialog()
	await _shot("10-scene-dialog", 2.0)
	_close_modal(false)
	settings_tab = "about"
	_navigate("settings")
	await _shot("11-about", 1.5)
	settings_tab = "audio"
	_render()
	var scroll: ScrollContainer = content.find_children("*", "ScrollContainer", true, false)[0]
	await get_tree().process_frame
	scroll.scroll_vertical = 100000
	await _shot("12-audio-credits", 1.0)
	get_tree().quit()
