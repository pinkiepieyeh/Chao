extends Node
## Random matching through the relay (homeserver/relay.mjs): opens its own WebSocket, queues with {op:"queue"} and waits.
## The relay picks one of two waiting players to host: that client opens an ordinary online room and passes the code
## back with send_room(); the other is told the code and joins it. Matching needs a BHworks token like any online room.

signal waiting(paired: bool)
signal matched_host
signal matched_join(code: String)
signal failed(message: String)

var url := RelayPeer.URL
var token := ""
var protocol := ""
var _socket := WebSocketPeer.new()
var _greeted := false
var _done := false
var _started := false

func start() -> Error:
	_done = false
	_greeted = false
	_started = true
	_socket = WebSocketPeer.new()
	return _socket.connect_to_url(url, TLSOptions.client())

## The host's room is ready: hand its code to the opponent.
func send_room(code: String) -> void:
	if _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text(JSON.stringify({"op": "room", "code": code}))

func cancel() -> void:
	_done = true
	_socket.close()

func _process(_delta: float) -> void:
	if not _started or (_done and _socket.get_ready_state() == WebSocketPeer.STATE_CLOSED): return
	_socket.poll()
	var state := _socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN and not _greeted:
		_greeted = true
		var hello := {"op": "queue", "protocol": protocol}
		if not token.is_empty(): hello["token"] = token
		_socket.send_text(JSON.stringify(hello))
	while _socket.get_available_packet_count() > 0:
		var message: Variant = JSON.parse_string(_socket.get_packet().get_string_from_utf8())
		if not message is Dictionary: continue
		match str(message.get("op", "")):
			"waiting": waiting.emit(bool(message.get("paired", false)))
			"matched":
				if str(message.get("role", "")) == "host": matched_host.emit()
				else:
					_done = true
					matched_join.emit(str(message.get("code", "")))
			"error":
				_done = true
				failed.emit(str(message.get("message", "匹配失败，请重试。")))
	if state == WebSocketPeer.STATE_CLOSED and not _done:
		_done = true
		var reason := _socket.get_close_reason()
		failed.emit(reason if not reason.is_empty() else "与匹配服务的连接已断开，请重试。")
