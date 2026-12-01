extends Node
## Finds new clients through a signed manifest kept in the GitHub repository (mirrored on chao.xiangwu.cc) and
## installs them. Since 0.19.0 a release can also carry a patch pack per platform: only the files that changed
## since this installer, loaded over it at the next start. The manifest is signed with the maintainer's offline key,
## so neither the mirror nor write access to the repository alone can ship a client.
##
## This script is the bootstrap: it runs before any patch is loaded and can never be patched itself. It therefore
## refers to no other project script by class name; the helpers it uses are loaded by path once the patch is in place.
const BASE_BUILD := 2000
const BASE_VERSION := "0.20.0"
const MANIFEST := "release/client.json"
const RELEASES := "https://github.com/xiangwu738-design/Chao/releases"
const DOWNLOAD_PREFIX := RELEASES + "/download/"
## homeserver mirrors the repository (repo/) and the release files (releases/download/) from GitHub every few minutes.
const MIRROR := "https://chao.xiangwu.cc/"
const ROOTS := [MIRROR + "repo/", "https://raw.githubusercontent.com/xiangwu738-design/Chao/main/", "https://cdn.jsdelivr.net/gh/xiangwu738-design/Chao@main/"]
const DIRECTORY := "user://updates/"
const MANIFEST_LIMIT := 65536
const MAX_INSTALLER := 1073741824
const MAX_PATCH := 536870912
const PRIMARY_TIMEOUT := 12.0
const MIRROR_TIMEOUT := 30.0
const DOWNLOAD_TIMEOUT := 900.0
const REMOVE_ATTEMPTS := 20
## The Live2D extension sits beside the executable. Updates replace only the executable, so a build that finds the
## extension missing (or out of date) fetches the one the signed manifest names; it loads on the next start.
const LIVE2D_FILE := "libgd_cubism.windows.release.x86_64.dll"
const LIVE2D_LIMIT := 16777216
const TRACKER := "res://scripts/core/download_tracker.gd"
const EGGS := "res://scripts/core/easter_eggs.gd"
var current_build := BASE_BUILD
var current_version := BASE_VERSION
var available: Dictionary = {}
var public_key: CryptoKey
var busy := false
var progress := 0.0
var status := ""
var signature_failed := false
## A verified installer on disk, ready to launch.
var ready_path := ""
## A verified patch pack is saved and loads at the next start.
var patch_ready := false
## The Live2D extension has been saved beside the executable and loads after a restart.
var live2d_ready := false
var _envelope: Dictionary = {}
var _http: HTTPRequest
signal changed

func _init() -> void:
	public_key = CryptoKey.new()
	public_key.load("res://assets/update_public.pem", true)
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	# Autoloads are created before the main scene loads any other project script, so the patch replaces them all.
	_restore_patch()

func _ready() -> void:
	_remove_replaced.call_deferred()

## Patches exist for the installed platforms; other platforms (and editor runs) always use full releases.
static func platform() -> String:
	if not OS.has_feature("template"): return ""
	match OS.get_name():
		"Windows": return "windows"
		"Android": return "android"
	return ""

## Loads the saved patch when its signed manifest still describes it and it was built for this installer.
## A start that never reached mark_healthy() leaves boot_pending behind; the next start drops that patch.
func _restore_patch() -> void:
	var active := DIRECTORY + "active.json"
	# Runs from source share user:// with the installed game: they must leave its patch alone.
	if platform().is_empty(): return
	if not FileAccess.file_exists(active): return
	var verified := verify(JSON.parse_string(FileAccess.get_file_as_string(active)))
	var patch := _patch_entry(verified)
	if verified.is_empty() or patch.is_empty() or int(verified.build) <= BASE_BUILD:
		# A newer complete installer supersedes an old patch without downgrading.
		_clear_patches()
		return
	var file := _patch_path(int(verified.build))
	if FileAccess.file_exists(DIRECTORY + "boot_pending"):
		status = "上次更新补丁未能正常启动，已恢复为 " + BASE_VERSION
		DirAccess.rename_absolute(active, DIRECTORY + "failed.json")
		DirAccess.remove_absolute(DIRECTORY + "boot_pending")
		DirAccess.remove_absolute(file)
		return
	if not _valid_file(file, patch): return
	var marker := FileAccess.open(DIRECTORY + "boot_pending", FileAccess.WRITE)
	if marker == null: return
	marker.store_string(str(int(verified.build)))
	marker.close()
	if ProjectSettings.load_resource_pack(file, true):
		current_build = int(verified.build)
		current_version = str(verified.version)
	else:
		DirAccess.remove_absolute(DIRECTORY + "boot_pending")

## The game reached its main screen with the loaded patch.
func mark_healthy() -> void:
	DirAccess.remove_absolute(DIRECTORY + "boot_pending")

func _clear_patches() -> void:
	for file in DirAccess.get_files_at(DIRECTORY):
		if file.begins_with("patch-") or file in ["active.json", "boot_pending"]: DirAccess.remove_absolute(DIRECTORY + file)

func _patch_path(build: int) -> String:
	return DIRECTORY + "patch-%d.pck" % build

## Whether this build can replace its own executable; editor runs and other platforms only open the release page.
func installs_in_place() -> bool:
	return OS.get_name() == "Windows" and OS.has_feature("template")

func _file_entry(value: Variant, extension: String, limit: int = MAX_INSTALLER) -> bool:
	if not value is Dictionary or not value.get("url") is String or not value.get("sha256") is String: return false
	if not value.get("bytes") is float and not value.get("bytes") is int: return false
	if value.bytes != int(value.bytes) or value.bytes < 1 or value.bytes > limit: return false
	var url: String = value.url
	var name := url.get_file()
	var pattern := RegEx.new()
	pattern.compile("^" + LIVE2D_FILE.replace(".", "\\.") + "$" if extension == "dll" else "^Frontline-[A-Za-z0-9.-]+\\." + extension + "$")
	if not url.begins_with(DOWNLOAD_PREFIX) or url.contains("..") or url.contains("?") or url.contains("#") or pattern.search(name) == null: return false
	pattern.compile("^[a-f0-9]{64}$")
	return pattern.search(value.sha256) != null

## Returns the release a manifest describes, or an empty dictionary unless the maintainer's key signed it.
func verify(value: Variant) -> Dictionary:
	if not value is Dictionary or not value.get("payload") is String or not value.get("signature") is String: return {}
	if value.payload.length() > MANIFEST_LIMIT or value.signature.length() > 2048: return {}
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(value.payload.to_utf8_buffer())
	if not Crypto.new().verify(HashingContext.HASH_SHA256, digest.finish(), Marshalls.base64_to_raw(value.signature), public_key): return {}
	var parsed: Variant = JSON.parse_string(value.payload)
	if not parsed is Dictionary or parsed.get("schema") != 2: return {}
	if not parsed.get("build") is float and not parsed.get("build") is int: return {}
	if parsed.build != int(parsed.build) or parsed.build < 900 or not parsed.get("version") is String or parsed.version.length() > 32: return {}
	if not parsed.get("files") is Dictionary or not _file_entry(parsed.files.get("exe"), "exe") or not _file_entry(parsed.files.get("apk"), "apk"): return {}
	# Optional, and ignored by builds before 0.11.1.
	if parsed.files.has("live2d") and not _file_entry(parsed.files.live2d, "dll", LIVE2D_LIMIT): return {}
	# Optional, and ignored by builds before 0.19.0: {windows|android: {url, sha256, bytes, base_build}}.
	if parsed.has("patches"):
		if not parsed.patches is Dictionary: return {}
		for key in parsed.patches:
			var entry: Variant = parsed.patches[key]
			if not key in ["windows", "android"] or not _file_entry(entry, "pck", MAX_PATCH): return {}
			if not entry.get("base_build") is float and not entry.get("base_build") is int: return {}
			if entry.base_build != int(entry.base_build) or entry.base_build < 1900 or entry.base_build >= parsed.build: return {}
	if parsed.has("notes") and (not parsed.notes is String or parsed.notes.length() > 4000): return {}
	return parsed

## This platform's patch in a verified manifest when it applies to this installer, else {}.
func _patch_entry(release: Dictionary) -> Dictionary:
	var key := platform()
	if key.is_empty() or release.is_empty() or not release.get("patches", {}).has(key): return {}
	var entry: Dictionary = release.patches[key]
	return entry if int(entry.base_build) == BASE_BUILD else {}

func newer() -> bool:
	return not available.is_empty() and int(available.build) > current_build

## The patch for the available release, unless that very patch already failed to start here.
func _usable_patch() -> Dictionary:
	var entry := _patch_entry(available)
	if entry.is_empty(): return {}
	var failed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIRECTORY + "failed.json")) if FileAccess.file_exists(DIRECTORY + "failed.json") else null
	var failed_release := verify(failed)
	if not failed_release.is_empty() and int(failed_release.build) == int(available.build): return {}
	return entry

func _live2d_path() -> String:
	return OS.get_executable_path().get_base_dir().path_join(LIVE2D_FILE)

## Whether this Windows build lacks the Live2D extension the manifest offers (or has a different one).
func live2d_missing() -> bool:
	if not installs_in_place() or live2d_ready or available.is_empty() or not available.files.has("live2d"): return false
	return not _valid_file(_live2d_path(), available.files.live2d)

## Downloads a release file into part, from the mirror first and then from GitHub; true when it matches the manifest.
func _fetch(item: Dictionary, part: String, label: String) -> bool:
	var url := str(item.url)
	for source in [MIRROR + "releases/download/" + url.trim_prefix(DOWNLOAD_PREFIX), url]:
		# GitHub serves release assets through a redirect to its file host.
		var result := await _request(source, DOWNLOAD_TIMEOUT, int(item.bytes) + 1024, part, 5, label, int(item.bytes))
		if not result.is_empty() and result[0] == HTTPRequest.RESULT_SUCCESS and result[1] == 200 and _valid_file(part, item): return true
		DirAccess.remove_absolute(part)
	return false

## Saves the extension into folder; true when it is there and matches the manifest afterwards.
func _fetch_live2d(folder: String) -> bool:
	var item: Dictionary = available.files.live2d
	var target := folder.path_join(LIVE2D_FILE)
	if _valid_file(target, item): return true
	var part := target + ".part"
	if not await _fetch(item, part, "Live2D 组件"): return false
	# A loaded extension cannot be overwritten on Windows; it is replaced once the game has closed.
	if FileAccess.file_exists(target) and DirAccess.remove_absolute(target) != OK:
		DirAccess.remove_absolute(part)
		return false
	return DirAccess.rename_absolute(part, target) == OK

func download_live2d() -> void:
	if busy or not live2d_missing(): return
	busy = true
	status = "正在下载 Live2D 组件"
	changed.emit()
	var folder := _install_directory()
	var saved := folder == OS.get_executable_path().get_base_dir() and await _fetch_live2d(folder)
	busy = false
	live2d_ready = saved
	status = "Live2D 组件已下载，重启游戏后生效" if saved else "Live2D 组件下载失败，可到 GitHub Releases 下载 " + LIVE2D_FILE + " 放到游戏旁边"
	changed.emit()

## Starts this build again so a newly saved extension or patch loads. Android cannot relaunch itself.
func restart() -> void:
	if OS.get_name() != "Android" and OS.create_process(OS.get_executable_path(), []) > 0: get_tree().quit()
	elif OS.get_name() == "Android": get_tree().quit()
	else:
		status = "无法重新启动，请手动重新打开游戏"
		changed.emit()

## The download in progress, as DownloadTracker describes it: label, bytes, speed, time left.
var download_info: Dictionary = {}
var _download_id := 0
var _info_elapsed := 0.0

func _process(delta: float) -> void:
	if _download_id == 0 or not busy: return
	_info_elapsed += delta
	if _info_elapsed < 0.25: return
	_info_elapsed = 0.0
	var tracker: GDScript = load(TRACKER)
	for entry in tracker.snapshot():
		if int(entry.id) != _download_id: continue
		download_info = entry
		progress = maxf(0.0, float(entry.fraction))
		status = "正在下载 " + str(entry.label) + " · " + tracker.describe(entry)
		changed.emit()

## label names the file in the download panel; manifest reads pass none and stay out of it.
func _request(url: String, timeout: float, limit: int, output: String = "", redirects: int = 0, label: String = "", expected: int = 0) -> Array:
	_http = HTTPRequest.new()
	_http.timeout = timeout
	_http.body_size_limit = limit
	_http.max_redirects = redirects
	_http.download_file = output
	add_child(_http)
	if _http.request(url) != OK:
		_http.queue_free()
		_http = null
		return []
	var tracker: GDScript = load(TRACKER) if not label.is_empty() else null
	if tracker != null:
		_download_id = tracker.track(_http, label, expected)
		_info_elapsed = 1.0
	var response: Array = await _http.request_completed
	if _download_id != 0: load(TRACKER).finish(_download_id)
	_download_id = 0
	download_info = {}
	_http.queue_free()
	_http = null
	return response

## Reads the manifest from the mirror, falling back to GitHub; the signature makes every source equally trustworthy.
func check() -> void:
	if busy: return
	busy = true
	signature_failed = false
	var restored := status
	status = "正在检查更新"
	changed.emit()
	var reached := false
	var found: Dictionary = {}
	var envelope: Variant = null
	for index in ROOTS.size():
		var response := await _request(str(ROOTS[index]) + MANIFEST, PRIMARY_TIMEOUT, MANIFEST_LIMIT)
		if response.is_empty() or response[0] != HTTPRequest.RESULT_SUCCESS or response[1] != 200: continue
		reached = true
		envelope = JSON.parse_string(response[3].get_string_from_utf8())
		found = verify(envelope)
		if not found.is_empty(): break
	if reached: await _fetch_events()
	busy = false
	if not found.is_empty():
		available = found
		_envelope = envelope
		if patch_ready: status = "更新已下载，重启游戏后生效"
		elif newer(): status = "发现新版本 " + str(found.version)
		elif live2d_missing(): status = "已是最新版本，但缺少 Live2D 组件，角色只显示立绘"
		else: status = restored if restored.begins_with("上次更新补丁") else "已是最新版本"
	elif reached:
		signature_failed = true
		status = "更新信息签名无效，已忽略"
	else:
		status = "暂时无法检查更新"
	changed.emit()

const EVENTS := "release/events.json"

## Time-limited easter eggs, switched in the repository; unreachable or malformed means none.
func _fetch_events() -> void:
	for root in ROOTS:
		var response := await _request(str(root) + EVENTS, PRIMARY_TIMEOUT, 16384)
		if response.is_empty() or response[0] != HTTPRequest.RESULT_SUCCESS or response[1] != 200: continue
		load(EGGS).configure(JSON.parse_string(response[3].get_string_from_utf8()))
		return

func _valid_file(path: String, item: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return false
	var correct: bool = file.get_length() == int(item.bytes)
	file.close()
	return correct and FileAccess.get_sha256(path) == item.sha256

## Installers land beside the running game when that folder is writable, so the new build replaces it in place.
func _install_directory() -> String:
	var folder := OS.get_executable_path().get_base_dir()
	var probe := folder.path_join(".frontline-write-test")
	var file := FileAccess.open(probe, FileAccess.WRITE)
	if file == null: return ProjectSettings.globalize_path(DIRECTORY)
	file.close()
	DirAccess.remove_absolute(probe)
	return folder

func download() -> void:
	if busy or not newer() or patch_ready: return
	var patch := _usable_patch()
	if not patch.is_empty():
		await _download_patch(patch)
		return
	if not installs_in_place():
		# Android installs only through the system installer, which also enforces the same signing key.
		var key := "apk" if OS.get_name() == "Android" else "exe"
		status = "已在浏览器中打开下载，安装后重新打开游戏" if OS.shell_open(available.files[key].url) == OK else "无法打开浏览器，请到 GitHub Releases 下载"
		changed.emit()
		return
	var item: Dictionary = available.files.exe
	var target := _install_directory().path_join(str(item.url).get_file())
	if target == OS.get_executable_path(): return
	busy = true
	progress = 0.0
	status = "正在下载新版本 " + str(available.version)
	changed.emit()
	if not _valid_file(target, item):
		var part := target + ".part"
		if not await _fetch(item, part, "新版本 " + str(available.version)):
			busy = false
			status = "下载未完成或文件校验失败，请重试"
			changed.emit()
			return
		DirAccess.remove_absolute(target)
		if DirAccess.rename_absolute(part, target) != OK:
			busy = false
			status = "无法保存安装包"
			changed.emit()
			return
	if available.files.has("live2d") and target.get_base_dir() == OS.get_executable_path().get_base_dir():
		status = "正在下载 Live2D 组件"
		changed.emit()
		await _fetch_live2d(target.get_base_dir())
	busy = false
	ready_path = target
	status = "新版本已下载，点击“安装并重启”"
	changed.emit()

## Saves the patch and the signed manifest that describes it; the patch loads at the next start.
func _download_patch(patch: Dictionary) -> void:
	busy = true
	progress = 0.0
	status = "正在下载更新 " + str(available.version)
	changed.emit()
	var build := int(available.build)
	var target := _patch_path(build)
	var part := target + ".part"
	if not _valid_file(target, patch) and not await _fetch(patch, part, "更新 " + str(available.version)):
		busy = false
		status = "下载未完成或文件校验失败，请重试"
		changed.emit()
		return
	if FileAccess.file_exists(part):
		DirAccess.remove_absolute(target)
		DirAccess.rename_absolute(part, target)
	var saved := FileAccess.open(DIRECTORY + "active.json.part", FileAccess.WRITE)
	if saved == null or not _valid_file(target, patch):
		busy = false
		status = "无法保存更新"
		changed.emit()
		return
	saved.store_string(JSON.stringify(_envelope))
	saved.close()
	DirAccess.remove_absolute(DIRECTORY + "active.json")
	DirAccess.rename_absolute(DIRECTORY + "active.json.part", DIRECTORY + "active.json")
	DirAccess.remove_absolute(DIRECTORY + "failed.json")
	# Only the newest patch is kept; the running one stays until the next start no longer needs it.
	for file in DirAccess.get_files_at(DIRECTORY):
		if file.begins_with("patch-") and file != target.get_file() and file != _patch_path(current_build).get_file(): DirAccess.remove_absolute(DIRECTORY + file)
	busy = false
	patch_ready = true
	status = "更新已下载（%s），重启游戏后生效" % (load(TRACKER).size_text(float(patch.bytes)))
	changed.emit()

## Starts the new build and exits; the new build removes this executable once it has closed.
func install() -> void:
	if ready_path.is_empty() or busy: return
	if not _valid_file(ready_path, available.files.exe):
		ready_path = ""
		status = "安装包已损坏，请重新下载"
		changed.emit()
		return
	if OS.create_process(ready_path, ["--", "--replaced=" + OS.get_executable_path()]) <= 0:
		status = "无法启动新版本，请手动打开 " + ready_path.get_file()
		changed.emit()
		return
	get_tree().quit()

## Only an older Frontline executable in the same folder is ever removed, and only when this build was started to replace it.
func replaced_path(arguments: PackedStringArray) -> String:
	for argument in arguments:
		if not argument.begins_with("--replaced="): continue
		# Windows paths compare case-insensitively and may use either slash.
		var path := argument.trim_prefix("--replaced=").replace("\\", "/")
		var pattern := RegEx.new()
		pattern.compile("^Frontline-[A-Za-z0-9.-]+\\.exe$")
		var own := OS.get_executable_path().replace("\\", "/")
		if pattern.search(path.get_file()) != null and path.get_base_dir().to_lower() == own.get_base_dir().to_lower() and path.to_lower() != own.to_lower(): return path
	return ""

func _remove_replaced() -> void:
	if not installs_in_place(): return
	var path := replaced_path(OS.get_cmdline_user_args())
	if path.is_empty(): return
	for attempt in REMOVE_ATTEMPTS:
		if not FileAccess.file_exists(path) or DirAccess.remove_absolute(path) == OK: return
		await get_tree().create_timer(0.5).timeout

func action_text() -> String:
	if busy: return "请稍候…"
	if patch_ready: return "重启游戏" if OS.get_name() != "Android" else "退出游戏（重新打开后生效）"
	if not ready_path.is_empty(): return "安装并重启"
	if newer():
		if not _usable_patch().is_empty(): return "下载更新 " + str(available.version) + "（%s）" % load(TRACKER).size_text(float(_usable_patch().bytes))
		return ("下载 " if installs_in_place() else "前往下载 ") + str(available.version)
	if live2d_ready: return "重启游戏"
	if live2d_missing(): return "下载 Live2D 组件"
	return "检查更新"

func act() -> void:
	if busy: return
	if patch_ready: restart()
	elif not ready_path.is_empty(): install()
	elif newer(): await download()
	elif live2d_ready: restart()
	elif live2d_missing(): await download_live2d()
	else: await check()
