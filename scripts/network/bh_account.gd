extends RefCounted
## BHworks account (xiangwu.cc), the same account as the dungeon game. Used for online rooms: the relay checks the
## token and shows the account name to the other players. Only the token is stored on this device, never the password.
## Registration happens on the website. Loaded by path (no class_name) so changes can ship in an update pack.

const SITE := "https://xiangwu.cc"
const TOKEN_URL := SITE + "/api/site/auth/token"
## Where password login posts; tests point it at a local stand-in.
static var token_url := TOKEN_URL
## Browser login (device code flow, see the BHworks DEVICE_LOGIN notes): works for password and GitHub accounts.
const DEVICE_START_URL := SITE + "/api/site/auth/device/start"
const DEVICE_POLL_URL := SITE + "/api/site/auth/device/poll"
const USER_CODE_PATTERN := "^[A-Z2-9]{4}-[A-Z2-9]{4}$"
const REGISTER_URL := SITE + "/account/#register"
const ACCOUNT_URL := SITE + "/account/"
const STATS_PAGE := SITE + "/chao/stats/"
## Public statistics of the online relay (homeserver/relay.mjs); /player/<name> gives one account's record.
const STATS_URL := "https://chao.xiangwu.cc/relay/stats"
const PATH := "user://bhworks_account.json"
const NAME_PATTERN := "^[A-Za-z0-9_]{3,16}$"

## {name, token, expires} of the logged-in account, or {} when logged out or the token has expired.
static func current() -> Dictionary:
	if not FileAccess.file_exists(PATH): return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not data is Dictionary or not data.get("token") is String or not data.get("name") is String: return {}
	var token: String = data.token
	if token.is_empty() or token.length() > 512 or not valid_name(data.name): return {}
	if expired(data.get("expires")):
		clear()
		return {}
	return {"name": data.name, "token": token, "expires": data.get("expires")}

static func account_name() -> String:
	return str(current().get("name", ""))

static func token() -> String:
	return str(current().get("token", ""))

static func valid_name(value: Variant) -> bool:
	if not value is String: return false
	var pattern := RegEx.new()
	pattern.compile(NAME_PATTERN)
	return pattern.search(value) != null

## expires may be Unix seconds, Unix milliseconds or an ISO 8601 time; anything unreadable counts as not expired
## (the relay still checks the token).
static func expired(value: Variant, now: float = -1.0) -> bool:
	if now < 0.0: now = Time.get_unix_time_from_system()
	var at := 0.0
	if value is int or value is float: at = float(value)
	elif value is String and (value as String).is_valid_float(): at = (value as String).to_float()
	elif value is String and (value as String).length() >= 19:
		at = float(Time.get_unix_time_from_datetime_string((value as String).substr(0, 19)))
	else: return false
	if at > 100000000000.0: at /= 1000.0
	return at > 0.0 and at <= now

static func save(name: String, token_value: String, expires: Variant) -> bool:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify({"name": name, "token": token_value, "expires": expires}))
	file.close()
	return true

static func clear() -> void:
	if FileAccess.file_exists(PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))

## GETs a JSON document. Returns {ok, data} or {ok: false, error}.
static func fetch_json(parent: Node, url: String) -> Dictionary:
	var request := HTTPRequest.new()
	request.timeout = 15.0
	request.body_size_limit = 4194304
	parent.add_child(request)
	if request.request(url, ["Accept: application/json"]) != OK:
		request.queue_free()
		return {"ok": false, "error": "无法连接统计服务。"}
	var result: Array = await request.request_completed
	request.queue_free()
	if int(result[0]) != HTTPRequest.RESULT_SUCCESS: return {"ok": false, "error": "无法连接统计服务，请检查网络。"}
	if int(result[1]) != 200: return {"ok": false, "error": "统计服务暂时不可用（HTTP %d）。" % int(result[1])}
	var data: Variant = JSON.parse_string((result[3] as PackedByteArray).get_string_from_utf8())
	if not data is Dictionary: return {"ok": false, "error": "统计数据格式不正确。"}
	return {"ok": true, "data": data}

## POSTs JSON. Returns {sent, code, data}: sent is false when the site could not be reached at all.
static func _post_json(parent: Node, url: String, body: Dictionary) -> Dictionary:
	var request := HTTPRequest.new()
	request.timeout = 20.0
	request.body_size_limit = 65536
	parent.add_child(request)
	if request.request(url, ["Content-Type: application/json", "Accept: application/json"], HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		request.queue_free()
		return {"sent": false, "code": 0, "data": null}
	var result: Array = await request.request_completed
	request.queue_free()
	if int(result[0]) != HTTPRequest.RESULT_SUCCESS: return {"sent": false, "code": 0, "data": null}
	return {"sent": true, "code": int(result[1]), "data": JSON.parse_string((result[3] as PackedByteArray).get_string_from_utf8())}

## Saves a token the site issued. Returns {ok, name} or {ok: false, error}.
static func _adopt(data: Dictionary, fallback_name: String) -> Dictionary:
	if not data.get("token") is String or str(data.token).is_empty() or str(data.token).length() > 512:
		return {"ok": false, "error": "xiangwu.cc 返回了无效的登录凭证。"}
	var account := str(data.get("name", fallback_name))
	if not valid_name(account): account = fallback_name
	if not valid_name(account): return {"ok": false, "error": "xiangwu.cc 返回了无效的账号名。"}
	if not save(account, data.token, data.get("expires")): return {"ok": false, "error": "无法保存登录状态。"}
	return {"ok": true, "name": account}

## Exchanges name and password for a 30-day token. Returns {ok, name} or {ok: false, error, code}.
## Accounts with two-step verification also need totp (6 digits) or a recovery_code; without one the site answers
## code "totp_required", a wrong one "totp_invalid", too many tries "totp_rate_limited".
static func login(parent: Node, name: String, password: String, totp := "", recovery_code := "") -> Dictionary:
	name = name.strip_edges()
	if not valid_name(name): return {"ok": false, "error": "账号名是 3～16 个英文字母、数字或下划线。"}
	if password.is_empty(): return {"ok": false, "error": "请输入密码。"}
	var body := {"name": name, "password": password}
	totp = totp.replace(" ", "").strip_edges()
	recovery_code = recovery_code.strip_edges()
	if not totp.is_empty(): body["totp"] = totp
	elif not recovery_code.is_empty(): body["recovery_code"] = recovery_code
	var response: Dictionary = await _post_json(parent, token_url, body)
	if not response.sent: return {"ok": false, "error": "无法连接 xiangwu.cc，请检查网络。"}
	var data: Variant = response.data
	if response.code == 200 and data is Dictionary: return _adopt(data, name)
	var code := str(data.get("code", "")) if data is Dictionary else ""
	var message := str(data.get("error", "")) if data is Dictionary else ""
	if message.is_empty(): message = "登录失败（HTTP %d）。" % response.code
	return {"ok": false, "error": message.substr(0, 200), "code": code}

## Starts a browser login. Returns {ok, device_code, user_code, verify_url, interval, expires_in} or {ok: false, error}.
## device_code stays in memory only; user_code is shown to the player to compare with the web page.
static func device_start(parent: Node) -> Dictionary:
	var response: Dictionary = await _post_json(parent, DEVICE_START_URL, {"client": "chao"})
	if not response.sent: return {"ok": false, "error": "无法连接 xiangwu.cc，请检查网络。"}
	var data: Variant = response.data
	if response.code == 429: return {"ok": false, "error": "登录请求太频繁，请稍后再试。"}
	if response.code != 200 or not data is Dictionary:
		var message := str(data.get("error", "")) if data is Dictionary else ""
		return {"ok": false, "error": message.substr(0, 200) if not message.is_empty() else "无法开始浏览器登录（HTTP %d）。" % response.code}
	var pattern := RegEx.new()
	pattern.compile(USER_CODE_PATTERN)
	var device := str(data.get("device_code", ""))
	var user := str(data.get("user_code", ""))
	var url := str(data.get("verify_url", ""))
	# Only ever open a page on the BHworks site.
	if device.length() < 20 or device.length() > 200 or pattern.search(user) == null or not url.begins_with(SITE + "/"):
		return {"ok": false, "error": "xiangwu.cc 返回了无效的登录码。"}
	return {"ok": true, "device_code": device, "user_code": user, "verify_url": url,
		"interval": clampi(int(data.get("interval", 3)), 1, 30), "expires_in": clampi(int(data.get("expires_in", 600)), 30, 3600)}

## Asks once whether the browser login was confirmed. Returns {status} with status "pending", "ok" (the account is
## saved, name given), "denied", "expired", "invalid", "slow_down" or "offline"; interval when the site sends one.
static func device_poll(parent: Node, device_code: String) -> Dictionary:
	var response: Dictionary = await _post_json(parent, DEVICE_POLL_URL, {"device_code": device_code})
	if not response.sent: return {"status": "offline"}
	var data: Variant = response.data
	if not data is Dictionary: return {"status": "offline" if response.code >= 500 else "invalid"}
	var status := str(data.get("status", ""))
	var reply := {"status": status}
	if data.get("interval") != null: reply["interval"] = clampi(int(data.interval), 1, 30)
	if response.code == 429: reply["status"] = "slow_down"
	elif response.code >= 500: reply["status"] = "offline"
	elif status == "ok":
		var saved := _adopt(data, "")
		if not saved.ok: return {"status": "invalid", "error": saved.error}
		reply["name"] = saved.name
	elif not status in ["pending", "denied", "expired", "invalid"]: reply["status"] = "invalid"
	return reply
