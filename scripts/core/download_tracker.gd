class_name DownloadTracker
extends RefCounted
## Every download the game runs registers here, so one place can show how far each has got and how fast it is going.
## Speed is smoothed over recent samples; a download that has not reported its size yet uses the expected size, if any.

const SMOOTHING := 0.35
const SAMPLE_MS := 250
static var _next := 1
static var _active: Dictionary = {}

## Registers a running request; returns the id to pass to finish(). expected is the size known in advance (0 if none).
static func track(http: HTTPRequest, label: String, expected: int = 0) -> int:
	var id := _next
	_next += 1
	_active[id] = {"http":http, "label":label, "expected":maxi(0, expected), "started":Time.get_ticks_msec(),
		"sample_ms":Time.get_ticks_msec(), "sample_bytes":0, "speed":0.0}
	return id

static func finish(id: int) -> void:
	_active.erase(id)

## One entry per running download: label, done and total bytes (total 0 when unknown), speed in bytes per second,
## seconds left (-1 when unknown), the fraction done (-1 when unknown) and how long it has run.
static func snapshot() -> Array:
	var now := Time.get_ticks_msec()
	var result: Array = []
	for id in _active.keys():
		var entry: Dictionary = _active[id]
		var http: Variant = entry.http
		if not is_instance_valid(http):
			_active.erase(id)
			continue
		var done := maxi(0, (http as HTTPRequest).get_downloaded_bytes())
		var total := (http as HTTPRequest).get_body_size()
		if total <= 0: total = int(entry.expected)
		var elapsed := now - int(entry.sample_ms)
		if elapsed >= SAMPLE_MS:
			var instant := float(done - int(entry.sample_bytes)) * 1000.0 / float(elapsed)
			entry.speed = instant if float(entry.speed) <= 0.0 else lerpf(float(entry.speed), instant, SMOOTHING)
			entry.sample_ms = now
			entry.sample_bytes = done
		var speed: float = maxf(0.0, float(entry.speed))
		var fraction := clampf(float(done) / float(total), 0.0, 1.0) if total > 0 else -1.0
		var left := int(ceil(float(total - done) / speed)) if total > done and speed > 1.0 else -1
		result.append({"id":id, "label":str(entry.label), "done":done, "total":total, "speed":speed, "eta":left,
			"fraction":fraction, "age_ms":now - int(entry.started)})
	return result

static func size_text(bytes: float) -> String:
	if bytes >= 1048576.0: return "%.1f MB" % (bytes / 1048576.0)
	if bytes >= 1024.0: return "%d KB" % int(bytes / 1024.0)
	return "%d B" % int(bytes)

static func eta_text(seconds: int) -> String:
	if seconds < 0: return ""
	if seconds < 60: return "剩余 %d 秒" % maxi(1, seconds)
	if seconds < 3600: return "剩余 %d 分 %d 秒" % [seconds / 60, seconds % 60] if seconds < 600 else "剩余 %d 分钟" % (seconds / 60)
	return "剩余 %d 小时 %d 分" % [seconds / 3600, (seconds % 3600) / 60]

## "45% · 12.3 MB / 150.0 MB · 2.4 MB/s · 剩余 57 秒", leaving out what is not known yet.
static func describe(entry: Dictionary) -> String:
	var parts: Array = []
	if float(entry.fraction) >= 0.0: parts.append("%d%%" % int(float(entry.fraction) * 100.0))
	parts.append(size_text(entry.done) + (" / " + size_text(entry.total) if int(entry.total) > 0 else ""))
	if float(entry.speed) > 0.0: parts.append(size_text(entry.speed) + "/s")
	var left := eta_text(int(entry.eta))
	if not left.is_empty(): parts.append(left)
	return " · ".join(parts)
