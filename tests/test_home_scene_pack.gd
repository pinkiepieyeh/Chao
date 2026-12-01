extends SceneTree
## Home scene pack: catalog, download with SHA-256 check, cache, picture and looping song, menu music hand-off and
## the backdrop switching between a picture and the 3D stage.
##
## Needs the built pack served locally (it never touches the real hosts):
##   node tools/build_scene_pack.mjs            (once)
##   node tools/serve_scene_pack.mjs --port 8765
##   set CHAO_SCENE_PACK_URL=http://127.0.0.1:8765/ and APPDATA to a scratch folder (keeps the real settings safe)
##   godot --headless --path . --script res://tests/test_home_scene_pack.gd
const Audio := preload("res://scripts/ui/frontline_audio.gd")
const Backdrop := preload("res://scripts/ui/map_background.gd")
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL " + message)

func _initialize() -> void: call_deferred("run")

func remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub in dir.get_directories(): remove_tree(path.path_join(sub))
	for file in dir.get_files(): DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)

func run() -> void:
	print("user dir: ", OS.get_user_data_dir())
	check(not OS.get_user_data_dir().contains("AppData/Roaming"), "Tests run with APPDATA pointing to a scratch folder")
	if failures > 0:
		quit(1)
		return
	check(not OS.get_environment("CHAO_SCENE_PACK_URL").is_empty(), "CHAO_SCENE_PACK_URL points to a local server")
	HomeScenePack.directory = "user://home-scenes-test"
	remove_tree(ProjectSettings.globalize_path(HomeScenePack.directory))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://visuals.cfg"))

	# Catalog
	var entries := HomeScenePack.entries()
	check(entries.size() == 23, "23 scenes in the catalog, got %d" % entries.size())
	var ids := {}
	var with_music := 0
	for item in entries:
		ids[item.id] = true
		check(CardArtCache.valid_id(str(item.image.id)) and CardArtCache.valid_id(str(item.thumb.id)), "Content ids for " + str(item.name))
		check(not str(item.description).is_empty(), "Description for " + str(item.name))
		if item.has("music"):
			with_music += 1
			check(CardArtCache.valid_id(str(item.music.id)), "Song id for " + str(item.name))
	check(ids.size() == 23, "Scene ids are unique")
	check(with_music == 16, "16 scenes have a song, got %d" % with_music)
	check(HomeScenePack.entry("ark-shiye").name == "视野" and HomeScenePack.catalog().default == "ark-shiye", "视野 is the default scene")
	check(HomeScenePack.source_note().contains("明日方舟") and HomeScenePack.source_note().contains("非盈利"), "Catalog carries the source note")
	check(not HomeScenePack.entry("ark-yemu").has("music") and HomeScenePack.song_text(HomeScenePack.entry("ark-yemu")) == "暂无配乐", "夜幕 has no song yet")

	# Selection: empty follows the 3D battle scene.
	HomeScenePack._selected = null
	check(HomeScenePack.selected() == "", "Nothing chosen: follows the 3D scene")
	check(HomeScenePack.selected_name() == str(BattleSceneCatalog.preset().name), "Name falls back to the 3D scene")
	HomeScenePack.choose("not-a-scene")
	check(HomeScenePack.selected() == "", "Unknown ids are not stored")

	# Download
	var id := "ark-shiye"
	check(not HomeScenePack.is_cached(id), "Fresh cache is empty")
	var seen_progress := [false]
	var probe := func(): if HomeScenePack.progress(id) >= 0.0: seen_progress[0] = true
	process_frame.connect(probe)
	var ok: bool = await HomeScenePack.download(id, self)
	process_frame.disconnect(probe)
	check(ok, "Downloaded 视野")
	check(seen_progress[0], "Progress reported while downloading")
	check(HomeScenePack.is_cached(id), "视野 is cached")
	check(HomeScenePack.progress(id) == -1.0 and HomeScenePack.error(id).is_empty(), "No job left after success")
	var texture := await HomeScenePack.load_texture(id, self)
	check(texture != null and texture.get_size() == Vector2(1820, 1024), "Picture decodes at full size")
	var song := HomeScenePack.load_music(id)
	check(song is AudioStreamOggVorbis and song.loop and song.get_length() > 150.0, "Song loads and loops")
	var thumb := await HomeScenePack.load_thumb("ark-mihai", self)
	check(thumb != null and thumb.get_width() == 384, "Thumbnail downloads alone")
	check(not HomeScenePack.is_cached("ark-mihai"), "A thumbnail does not count as the scene")

	# Corrupt cache: wrong bytes of the right size are refused.
	var music_path := HomeScenePack._path(HomeScenePack.entry(id).music, "ogg")
	var original := FileAccess.get_file_as_bytes(music_path)
	var broken := original.duplicate()
	broken[1000] = broken[1000] ^ 0xff
	FileAccess.open(music_path, FileAccess.WRITE).store_buffer(broken)
	check(HomeScenePack.load_music(id) == null, "Tampered song is refused")
	FileAccess.open(music_path, FileAccess.WRITE).store_buffer(original)

	# A host without the files: the download fails with a message, nothing is cached, a retry works.
	var real_url := OS.get_environment("CHAO_SCENE_PACK_URL")
	OS.set_environment("CHAO_SCENE_PACK_URL", real_url.trim_suffix("/") + "/missing/")
	check(not await HomeScenePack.download("ark-yemu", self), "Missing files fail")
	check(not HomeScenePack.error("ark-yemu").is_empty() and not HomeScenePack.downloading("ark-yemu"), "Failure is reported")
	check(not HomeScenePack.is_cached("ark-yemu"), "Nothing cached after failure")
	OS.set_environment("CHAO_SCENE_PACK_URL", real_url)
	check(await HomeScenePack.download("ark-yemu", self), "Retry succeeds")
	check(HomeScenePack.load_music("ark-yemu") == null, "Scene without a song has no stream")

	# Audio: the scene song replaces the built-in menu track, battles keep theirs.
	var audio: Node = Audio.new()
	audio.config_path = "user://audio-scene-test.cfg"
	root.add_child(audio)
	audio.set_scene("menu")
	check(audio.current_music() == audio.tracks.login, "Login theme when the scene has no song")
	audio.set_menu_music(song)
	check(audio.current_music() == song, "Scene song plays in menus")
	audio.set_scene("battle")
	check(audio.current_music() == song, "Battles keep the scene song")
	audio.set_scene("menu")
	check(audio.current_music() == song, "Back in menus: scene song again")
	audio.set_menu_music(null)
	check(audio.current_music() == audio.tracks.login, "Login theme again without a scene song")
	# Start-up screen: login theme loops and holds until the player enters, then the scene song takes over.
	check(audio.tracks.has("login") and audio.tracks.login.loop, "Login theme is bundled and loops")
	audio.begin_login()
	check(audio.current_music() == audio.tracks.login, "Login theme plays on the start-up screen")
	audio.set_scene("battle")
	audio.set_scene("menu")
	audio.set_menu_music(song)
	check(audio.current_music() == audio.tracks.login, "Scene changes wait while the login theme plays")
	audio.end_login()
	check(audio.current_music() == song and not audio.login, "Entering switches to the scene song")
	check(audio.targets[audio._music_slot] == 1.0 and audio.targets[1 - audio._music_slot] == 0.0, "Login theme fades out")
	audio.set_menu_music(null)

	# Backdrop: picture over the stage, song handed to the audio service; back to 3D.
	var holder := Control.new()
	holder.size = Vector2(1280, 720)
	root.add_child(holder)
	var backdrop: Control = Backdrop.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(backdrop)
	await process_frame
	HomeScenePack.choose(id)
	await backdrop.refresh_scene()
	check(backdrop.shown == id and backdrop.picture.visible, "Backdrop shows 视野")
	check(audio.menu_music != null and audio.menu_music.loop, "Backdrop handed the song over")
	await create_timer(0.8).timeout
	check(not backdrop.stage.visible, "3D stage hidden behind the picture")
	HomeScenePack.choose("ark-yemu")
	await backdrop.refresh_scene()
	check(backdrop.shown == "ark-yemu" and audio.menu_music == null, "夜幕: picture without a song, built-in menu music")
	HomeScenePack.choose("")
	await backdrop.refresh_scene()
	check(backdrop.shown == "" and backdrop.stage.visible and not backdrop.picture.visible, "Back to the 3D stage")
	# Selecting a scene that is not cached downloads it first, then switches.
	HomeScenePack.choose("ark-mihai")
	await backdrop.refresh_scene()
	check(backdrop.shown == "ark-mihai" and HomeScenePack.is_cached("ark-mihai"), "Uncached scene downloads, then shows")
	var config := ConfigFile.new()
	config.load("user://visuals.cfg")
	check(config.get_value("visuals", "home_scene", "") == "ark-mihai", "Choice saved in visuals.cfg")

	# Cache clearing keeps the scene in use and the previews.
	await HomeScenePack.load_thumb(id, self)
	var before := HomeScenePack.cached_bytes()
	HomeScenePack.clear_cache()
	check(HomeScenePack.cached_bytes() < before, "Clearing frees space")
	check(HomeScenePack.is_cached("ark-mihai") and not HomeScenePack.is_cached(id), "Scene in use stays, others go")
	check(FileAccess.file_exists(HomeScenePack._path(HomeScenePack.entry(id).thumb, "webp")), "Previews stay")

	holder.queue_free()
	audio.queue_free()
	remove_tree(ProjectSettings.globalize_path(HomeScenePack.directory))
	print("home scene pack: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
