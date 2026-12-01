class_name HomeScenePack
extends RefCounted
## Optional home-screen scenes (主界面场景包): a picture and, for most of them, a looping song.
## Only the catalog (names, descriptions, credits, SHA-256 ids and sizes) ships with the game, in
## res://assets/home_scenes/catalog.json; the pictures and songs are downloaded when a player picks a scene and kept in
## user://home-scenes. Files are named by their SHA-256, like card art, so every download is checked against the
## catalog and any host (homeserver, GitHub Releases) can serve them. tools/build_scene_pack.mjs makes both.
##
## The home screen shows either one of these pictures or a 3D stage from BattleSceneCatalog. Choosing a 3D stage here
## stores an empty selection, which means "follow the battle scene", the behaviour from before scene packs.

const CATALOG := "res://assets/home_scenes/catalog.json"
## homeserver first (Caddy serves /srv/chao/scenes there), the GitHub release as fallback. CHAO_SCENE_PACK_URL
## replaces both, for testing with a local server.
const ROOTS := ["https://chao.xiangwu.cc/scenes/", "https://github.com/xiangwu738-design/Chao/releases/download/scene-pack-1/"]
const LIMIT := 24 * 1024 * 1024
static var directory := "user://home-scenes"
static var _catalog: Dictionary = {}
static var _selected: Variant = null
## Scene id -> {"done": bytes finished in earlier files, "total": bytes of the scene, "http": running request, "error": text}.
static var jobs: Dictionary = {}
static var thumbs: Dictionary = {}
static var _thumbs_running: Dictionary = {}
static var _skip_until: Dictionary = {}
static var _texture_id := ""
static var _texture: Texture2D

static func roots() -> Array:
	var custom := OS.get_environment("CHAO_SCENE_PACK_URL").strip_edges()
	if not custom.is_empty(): return [custom if custom.ends_with("/") else custom + "/"]
	return ROOTS

static func catalog() -> Dictionary:
	if _catalog.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG)) if FileAccess.file_exists(CATALOG) else null
		_catalog = parsed if parsed is Dictionary else {"scenes": []}
	return _catalog

static func entries() -> Array:
	return catalog().get("scenes", [])

static func entry(id: String) -> Dictionary:
	for item in entries():
		if str(item.get("id", "")) == id: return item
	return {}

static func source_note() -> String:
	return str(catalog().get("source", ""))

## The picture scene shown on the home screen, or "" when the home screen follows the 3D battle scene.
static func selected() -> String:
	if _selected == null:
		var config := ConfigFile.new()
		config.load("user://visuals.cfg")
		_selected = str(config.get_value("visuals", "home_scene", ""))
		if entry(_selected).is_empty(): _selected = ""
	return _selected

static func choose(id: String) -> void:
	_selected = id if not entry(id).is_empty() else ""
	var config := ConfigFile.new()
	config.load("user://visuals.cfg")
	config.set_value("visuals", "home_scene", _selected)
	config.save("user://visuals.cfg")

## Name shown on buttons: the picture scene, or the 3D scene the home screen follows.
static func selected_name() -> String:
	var id := selected()
	return str(entry(id).name) if not id.is_empty() else str(BattleSceneCatalog.preset().name)

static func song_text(item: Dictionary) -> String:
	var bgm: Dictionary = item.get("bgm", {})
	if not item.has("music"): return "暂无配乐"
	var artists: Array = bgm.get("artists", [])
	return str(bgm.get("title", "")) + ("  ·  " + " / ".join(artists) if not artists.is_empty() else "")

static func _files(item: Dictionary, with_thumb := false) -> Array:
	var files: Array = [[item.image, "webp"]]
	if item.has("music"): files.append([item.music, "ogg"])
	if with_thumb: files.append([item.thumb, "webp"])
	return files

static func _path(file: Dictionary, ext: String) -> String:
	return directory.path_join(str(file.id) + "." + ext)

static func download_size(item: Dictionary) -> int:
	var total := 0
	for pair in _files(item): total += int(pair[0].size)
	return total

static func is_cached(id: String) -> bool:
	var item := entry(id)
	if item.is_empty(): return false
	for pair in _files(item):
		var path := _path(pair[0], pair[1])
		if _size(path) != int(pair[0].size): return false
	return true

static func _size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_length() if file != null else -1

static func downloading(id: String) -> bool:
	return jobs.has(id) and str(jobs[id].get("error", "")).is_empty()

## 0..1 while a download runs, -1 when nothing runs for this scene.
static func progress(id: String) -> float:
	if not downloading(id): return -1.0
	var job: Dictionary = jobs[id]
	var done := int(job.done)
	if is_instance_valid(job.get("http")): done += maxi(0, (job.http as HTTPRequest).get_downloaded_bytes())
	return clampf(float(done) / maxf(1.0, float(job.total)), 0.0, 1.0)

static func error(id: String) -> String:
	return str(jobs.get(id, {}).get("error", ""))

static func _digest(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()

## Downloads one content-addressed file into the cache, trying each host; true once the verified file is in place.
static func _fetch(file: Dictionary, ext: String, tree: SceneTree, job: Dictionary, label: String) -> bool:
	var target := _path(file, ext)
	if FileAccess.file_exists(target) and _digest(FileAccess.get_file_as_bytes(target)) == str(file.id): return true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var part := target + ".part"
	for root in roots():
		if int(_skip_until.get(root, 0)) > Time.get_ticks_msec(): continue
		var http := HTTPRequest.new()
		http.timeout = 60
		http.max_redirects = 4
		http.body_size_limit = LIMIT
		http.download_file = ProjectSettings.globalize_path(part)
		tree.root.add_child(http)
		job.http = http
		var response: Array = [HTTPRequest.RESULT_CANT_CONNECT, 0]
		if http.request(str(root) + str(file.id) + "." + ext) == OK:
			var tracked := DownloadTracker.track(http, label, int(file.size))
			response = await http.request_completed
			DownloadTracker.finish(tracked)
		job.http = null
		http.queue_free()
		if response[0] in [HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR, HTTPRequest.RESULT_TIMEOUT]:
			_skip_until[root] = Time.get_ticks_msec() + 300000
		if response[0] == HTTPRequest.RESULT_SUCCESS and response[1] == 200 and FileAccess.file_exists(part):
			if _digest(FileAccess.get_file_as_bytes(part)) == str(file.id):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
				if DirAccess.rename_absolute(ProjectSettings.globalize_path(part), ProjectSettings.globalize_path(target)) == OK: return true
			else: push_warning("Scene pack file failed its SHA-256 check: " + str(root) + str(file.id))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(part))
	return false

## Downloads a scene's picture and song. Returns true when both are cached; a second call waits for the first.
static func download(id: String, tree: SceneTree) -> bool:
	var item := entry(id)
	if item.is_empty(): return false
	if downloading(id):
		while downloading(id): await tree.process_frame
		return is_cached(id)
	if is_cached(id): return true
	var job := {"done": 0, "total": download_size(item), "http": null, "error": ""}
	jobs[id] = job
	var ok := true
	for pair in _files(item):
		if not await _fetch(pair[0], pair[1], tree, job, "场景包 · " + str(item.name)):
			ok = false
			break
		job.done = int(job.done) + int(pair[0].size)
	if ok: jobs.erase(id)
	else: job.error = "下载失败，请检查网络后重试。"
	return ok

## Small preview for the picker; downloads it the first time (about 15 KB).
static func load_thumb(id: String, tree: SceneTree) -> Texture2D:
	if thumbs.has(id): return thumbs[id]
	var item := entry(id)
	if item.is_empty(): return null
	if _thumbs_running.has(id):
		while _thumbs_running.has(id): await tree.process_frame
		return thumbs.get(id)
	_thumbs_running[id] = true
	var ok := await _fetch(item.thumb, "webp", tree, {}, "场景预览")
	var picture := Image.new()
	var texture: Texture2D = null
	if ok and picture.load_webp_from_buffer(FileAccess.get_file_as_bytes(_path(item.thumb, "webp"))) == OK:
		texture = ImageTexture.create_from_image(picture)
		thumbs[id] = texture
	_thumbs_running.erase(id)
	return texture

## The full picture from the cache (checked against its id), decoded on a worker thread; null when not cached.
static func load_texture(id: String, tree: SceneTree) -> Texture2D:
	if id == _texture_id and _texture != null: return _texture
	var item := entry(id)
	if item.is_empty() or not is_cached(id): return null
	var job := {"path": _path(item.image, "webp"), "id": str(item.image.id), "picture": null}
	var task := WorkerThreadPool.add_task(_decode.bind(job), false, "home scene")
	while not WorkerThreadPool.is_task_completed(task): await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	if job.picture == null: return null
	_texture_id = id
	_texture = ImageTexture.create_from_image(job.picture)
	return _texture

static func _decode(job: Dictionary) -> void:
	var bytes := FileAccess.get_file_as_bytes(job.path)
	var picture := Image.new()
	if _digest(bytes) != job.id or picture.load_webp_from_buffer(bytes) != OK: return
	picture.generate_mipmaps()
	job.picture = picture

## The scene's song from the cache, set to loop; null when the scene has none or it is not cached.
static func load_music(id: String) -> AudioStream:
	var item := entry(id)
	if item.is_empty() or not item.has("music"): return null
	var path := _path(item.music, "ogg")
	if not FileAccess.file_exists(path): return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if _digest(bytes) != str(item.music.id): return null
	var stream := AudioStreamOggVorbis.load_from_buffer(bytes)
	if stream == null: return null
	stream.loop = true
	return stream

## Bytes kept in the cache, partial downloads included.
static func cached_bytes() -> int:
	var total := 0
	var dir := DirAccess.open(directory)
	if dir == null: return 0
	for file in dir.get_files(): total += maxi(0, _size(directory.path_join(file)))
	return total

## Deletes every cached picture and song except the scene in use; previews are tiny and stay.
static func clear_cache() -> void:
	var keep := {}
	for item in entries(): keep[str(item.thumb.id) + ".webp"] = true
	var current := entry(selected())
	if not current.is_empty():
		for pair in _files(current, true): keep[str(pair[0].id) + "." + str(pair[1])] = true
	var dir := DirAccess.open(directory)
	if dir == null: return
	for file in dir.get_files():
		if keep.has(file) or (file.ends_with(".part") and not jobs.is_empty()): continue
		DirAccess.remove_absolute(ProjectSettings.globalize_path(directory.path_join(file)))
