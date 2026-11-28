extends SceneTree
## Run: godot --headless --path . --script tests/test_download_progress.gd
## Download progress: a slow local server feeds an HTTPRequest; the tracker reports bytes, size, speed and time left,
## the panel groups downloads of one kind and hides quick ones, and the text reads as the player sees it.
var checks := 0
var failures := 0
const HudScript := preload("res://scripts/ui/download_hud.gd")
const BODY := 600000
const CHUNK := 20000

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(description)

func _run() -> void:
	check(DownloadTracker.size_text(512) == "512 B" and DownloadTracker.size_text(2048) == "2 KB" and DownloadTracker.size_text(12.3 * 1048576.0) == "12.3 MB", "sizes in B, KB and MB")
	check(DownloadTracker.eta_text(-1) == "" and DownloadTracker.eta_text(0) == "剩余 1 秒" and DownloadTracker.eta_text(75) == "剩余 1 分 15 秒" and DownloadTracker.eta_text(1500) == "剩余 25 分钟" and DownloadTracker.eta_text(3720) == "剩余 1 小时 2 分", "time left reads naturally")
	check(DownloadTracker.describe({"fraction":0.45, "done":45 * 1048576, "total":100 * 1048576, "speed":2.5 * 1048576.0, "eta":22}) == "45% · 45.0 MB / 100.0 MB · 2.5 MB/s · 剩余 22 秒", "full description")
	check(DownloadTracker.describe({"fraction":-1.0, "done":3072, "total":0, "speed":0.0, "eta":-1}) == "3 KB", "unknown size and speed are left out")

	var grouped := HudScript.groups([
		{"label":"卡图", "done":100, "total":1000, "speed":50.0, "age_ms":900},
		{"label":"卡图", "done":300, "total":1000, "speed":150.0, "age_ms":1200},
		{"label":"新版本 0.16.0", "done":10, "total":0, "speed":5.0, "age_ms":5000},
		{"label":"卡牌音效", "done":1, "total":10, "speed":1.0, "age_ms":100}])
	check(grouped.size() == 2, "quick downloads stay hidden")
	check(grouped[0].label == "卡图" and grouped[0].count == 2 and grouped[0].done == 400 and grouped[0].total == 2000 and is_equal_approx(grouped[0].fraction, 0.2) and grouped[0].eta == 8, "one row sums the downloads of one kind")
	check(grouped[1].total == 0 and grouped[1].fraction < 0.0 and grouped[1].eta == -1, "an unknown size shows no percentage")

	# A real request against a slow local server.
	var server := TCPServer.new()
	var port := 0
	for candidate in range(47810, 47830):
		if server.listen(candidate, "127.0.0.1") == OK:
			port = candidate
			break
	check(port != 0, "local test server listens")
	var http := HTTPRequest.new()
	http.use_threads = false
	root.add_child(http)
	var id := DownloadTracker.track(http, "测试资源", BODY)
	check(DownloadTracker.snapshot().size() == 1 and DownloadTracker.snapshot()[0].total == BODY and DownloadTracker.snapshot()[0].done == 0, "the expected size counts before the server answers")
	http.request("http://127.0.0.1:%d/file.bin" % port)
	var done := [false]
	http.request_completed.connect(func(_a, _b, _c, _d): done[0] = true)
	var peer: StreamPeerTCP = null
	var sent := 0
	var header_sent := false
	var seen_speed := 0.0
	var seen_fraction := 0.0
	var seen_eta := -1
	var started := Time.get_ticks_msec()
	while not done[0] and Time.get_ticks_msec() - started < 20000:
		await process_frame
		if peer == null and server.is_connection_available(): peer = server.take_connection()
		if peer == null: continue
		peer.poll()
		if not header_sent and peer.get_available_bytes() > 0:
			peer.get_data(peer.get_available_bytes())
			peer.put_data(("HTTP/1.1 200 OK\r\nContent-Length: %d\r\nContent-Type: application/octet-stream\r\nConnection: close\r\n\r\n" % BODY).to_ascii_buffer())
			header_sent = true
		elif header_sent and sent < BODY and Engine.get_process_frames() % 2 == 0:
			var piece := PackedByteArray()
			piece.resize(mini(CHUNK, BODY - sent))
			peer.put_data(piece)
			sent += piece.size()
		for entry in DownloadTracker.snapshot():
			if int(entry.id) != id: continue
			seen_speed = maxf(seen_speed, float(entry.speed))
			if float(entry.fraction) > 0.0 and float(entry.fraction) < 1.0:
				seen_fraction = float(entry.fraction)
				if int(entry.eta) > 0: seen_eta = int(entry.eta)
		OS.delay_msec(8)
	check(done[0], "the request completed")
	check(seen_fraction > 0.0, "a fraction between 0 and 1 was reported")
	check(seen_speed > 1000.0, "a speed was measured (%.0f B/s)" % seen_speed)
	check(seen_eta > 0, "time left was estimated")
	DownloadTracker.finish(id)
	check(DownloadTracker.snapshot().is_empty(), "finished downloads leave the list")
	var lost := HTTPRequest.new()
	root.add_child(lost)
	DownloadTracker.track(lost, "丢失")
	lost.free()
	check(DownloadTracker.snapshot().is_empty(), "a freed request is dropped")
	if peer != null: peer.disconnect_from_host()
	server.stop()
	http.queue_free()

	var hud := HudScript.new()
	root.add_child(hud)
	await process_frame
	hud.refresh()
	check(not hud.panel.visible, "nothing downloading, no panel")
	var slow := HTTPRequest.new()
	root.add_child(slow)
	var slow_id := DownloadTracker.track(slow, "卡库", 2048)
	DownloadTracker._active[slow_id].started = Time.get_ticks_msec() - 5000
	hud.refresh()
	check(hud.panel.visible and hud._rows[0].title.text == "下载 卡库" and hud._rows[0].detail.text.begins_with("0% · 0 B / 2 KB"), "a slow download shows its row")
	hud.hidden_when = func() -> bool: return true
	hud.refresh()
	check(not hud.panel.visible, "the panel steps aside when asked")
	DownloadTracker.finish(slow_id)
	slow.queue_free()
	hud.queue_free()
	print("download progress: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)
