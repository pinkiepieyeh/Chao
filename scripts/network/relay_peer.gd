class_name RelayPeer
extends MultiplayerPeerExtension
## Online rooms through the homeserver relay (homeserver/relay.mjs). It behaves like ENetMultiplayerPeer for
## match_controller: the host is peer 1 and runs the match, guests talk only to the host. The relay forwards packets
## and never sees or changes the game rules; WebSocket keeps every packet reliable and in order.
## Rooms need a BHworks token (the relay checks it and the game_access permission) and report the verified account
## names; only while the account site cannot be reached does the relay let a player in as a guest.

const URL := "wss://chao.xiangwu.cc/relay"
const BUFFER := 8 * 1024 * 1024

signal room_ready(code: String)
signal relay_error(message: String)
## The relay refused the stored BHworks token (expired or the password changed); the player must log in again.
signal auth_invalid

var url := URL
## BHworks token sent with the hello.
var token := ""
## Verified account name of this player, empty for a guest.
var account_name := ""
var _names: Dictionary = {}
var room_code := ""
## A new room is listed in the relay's public lobby (with this short title) while it waits for an opponent.
var public_room := false
var room_title := ""
var _secret := ""
var _protocol := ""
var _hosting := false
var _socket := WebSocketPeer.new()
var _status := MultiplayerPeer.CONNECTION_DISCONNECTED
var _unique_id := 0
var _target := 0
var _channel := 0
var _mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
var _incoming: Array = []
var _current: Array = []
var _peers: Dictionary = {}
var _refusing := false
var _greeted := false
var _reclaim_until := 0.0
var _retry_at := 0.0
## An error message from the relay was already passed on for this connection.
var _reported := false

## Opens a new room; room_ready reports its code.
func host(protocol: String) -> Error:
	_hosting = true
	_protocol = protocol
	room_code = ""
	_secret = ""
	return _open()

## Joins the room with this code.
func join(protocol: String, code: String) -> Error:
	_hosting = false
	_protocol = protocol
	room_code = code.strip_edges().to_upper()
	return _open()

func _open() -> Error:
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = BUFFER
	_socket.outbound_buffer_size = BUFFER
	_socket.max_queued_packets = 8192
	_greeted = false
	_reported = false
	var error := _socket.connect_to_url(url, TLSOptions.client())
	# A host reclaiming its room stays connected for match_controller while the relay comes back.
	if not (_hosting and not _secret.is_empty()): _status = MultiplayerPeer.CONNECTION_CONNECTING if error == OK else MultiplayerPeer.CONNECTION_DISCONNECTED
	return error

func _send_control(message: Dictionary) -> void:
	_socket.send_text(JSON.stringify(message))

func _poll() -> void:
	if _retry_at > 0.0:
		if Time.get_ticks_msec() / 1000.0 < _retry_at: return
		_retry_at = 0.0
		if _open() != OK: _lost()
		return
	_socket.poll()
	var state := _socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN and not _greeted:
		_greeted = true
		if _hosting:
			var hello := {"op": "host", "protocol": _protocol}
			if not _secret.is_empty(): hello.merge({"room": room_code, "secret": _secret})
			elif public_room: hello.merge({"public": true, "title": room_title.left(24)})
			if not token.is_empty(): hello["token"] = token
			_send_control(hello)
		else:
			var hello := {"op": "join", "protocol": _protocol, "room": room_code}
			if not token.is_empty(): hello["token"] = token
			_send_control(hello)
	while _socket.get_available_packet_count() > 0:
		var data := _socket.get_packet()
		if _socket.was_string_packet(): _control(JSON.parse_string(data.get_string_from_utf8()))
		elif data.size() >= 6 and _status == MultiplayerPeer.CONNECTION_CONNECTED:
			var source := data.decode_s32(0)
			if _hosting and not _peers.has(source): continue
			if not _hosting and source != 1: continue
			_incoming.append([data.slice(6), source, data[4], data[5]])
	if state == WebSocketPeer.STATE_CLOSED and _status != MultiplayerPeer.CONNECTION_DISCONNECTED:
		# The relay repeats its error in the close reason (code 4000) in case the error message was not read.
		if not _reported and _socket.get_close_code() == 4000 and not _socket.get_close_reason().is_empty():
			_reported = true
			relay_error.emit(_socket.get_close_reason())
		_lost()

func _control(message: Variant) -> void:
	if not message is Dictionary: return
	if str(message.get("op", "")) in ["hosted", "joined"]:
		var verified: Variant = message.get("name")
		account_name = verified if verified is String and verified.length() <= 16 else ""
		if str(message.get("auth", "")) == "invalid":
			token = ""
			auth_invalid.emit()
	match str(message.get("op", "")):
		"hosted":
			room_code = str(message.get("room", ""))
			_secret = str(message.get("secret", ""))
			_unique_id = 1
			_status = MultiplayerPeer.CONNECTION_CONNECTED
			_reclaim_until = 0.0
			room_ready.emit(room_code)
		"joined":
			_unique_id = int(message.get("id", 0))
			_status = MultiplayerPeer.CONNECTION_CONNECTED
			_peers[1] = true
			peer_connected.emit(1)
		"peer":
			var id := int(message.get("id", 0))
			if _hosting and id > 1 and not _peers.has(id):
				if _refusing:
					_send_control({"op": "kick", "id": id})
					return
				_peers[id] = true
				var verified: Variant = message.get("name")
				if verified is String and verified.length() <= 16: _names[id] = verified
				peer_connected.emit(id)
		"left":
			var id := int(message.get("id", 0))
			_names.erase(id)
			if _peers.erase(id): peer_disconnected.emit(id)
		"error":
			# The relay refused the stored token outright (rooms need a valid account).
			if str(message.get("code", "")) == "auth_invalid" and not token.is_empty():
				token = ""
				auth_invalid.emit()
			_reported = true
			relay_error.emit(str(message.get("message", "联机服务出错")))

## Host only: the verified account name of a guest, empty for a guest without an account.
func peer_name(id: int) -> String:
	return str(_names.get(id, ""))

## Host only: tells the relay that a match began ({op: "start", opponent}) or ended ({op: "end", winner, turns})
## for the public statistics.
func report(message: Dictionary) -> void:
	if _hosting and _status == MultiplayerPeer.CONNECTION_CONNECTED and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send_control(message)

## The relay connection dropped. A host keeps its room for a minute and reconnects to it; guests reconnect through
## match_controller's resume token, exactly as after an ENet drop.
func _lost() -> void:
	for id in _peers.keys():
		_peers.erase(id)
		_names.erase(id)
		peer_disconnected.emit(id)
	if _hosting and not _secret.is_empty():
		var now := Time.get_ticks_msec() / 1000.0
		if _reclaim_until == 0.0: _reclaim_until = now + 55.0
		if now < _reclaim_until:
			# The host stays "connected": its match keeps running while guests wait to come back.
			_retry_at = now + 2.0
			return
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED

func _get_available_packet_count() -> int:
	return _incoming.size()

func _get_max_packet_size() -> int:
	return BUFFER - 16

func _get_packet_script() -> PackedByteArray:
	if _incoming.is_empty(): return PackedByteArray()
	_current = _incoming.pop_front()
	return _current[0]

func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _status != MultiplayerPeer.CONNECTION_CONNECTED or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN: return ERR_UNCONFIGURED
	var header := PackedByteArray()
	header.resize(6)
	header.encode_s32(0, _target if _hosting else 1)
	header[4] = _channel
	header[5] = _mode
	return _socket.send(header + buffer, WebSocketPeer.WRITE_MODE_BINARY)

func _get_packet_channel() -> int:
	return int(_current[2]) if not _current.is_empty() else 0

func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return int(_current[3]) as MultiplayerPeer.TransferMode if not _current.is_empty() else MultiplayerPeer.TRANSFER_MODE_RELIABLE

func _get_packet_peer() -> int:
	return int(_current[1]) if not _current.is_empty() else 0

func _set_transfer_channel(channel: int) -> void:
	_channel = channel

func _get_transfer_channel() -> int:
	return _channel

func _set_transfer_mode(mode: MultiplayerPeer.TransferMode) -> void:
	_mode = mode

func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode

func _set_target_peer(peer: int) -> void:
	_target = peer

func _is_server() -> bool:
	return _hosting

func _is_server_relay_supported() -> bool:
	return false

func _get_unique_id() -> int:
	return _unique_id

func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return _status

func _set_refuse_new_connections(enable: bool) -> void:
	_refusing = enable

func _is_refusing_new_connections() -> bool:
	return _refusing

func _disconnect_peer(peer: int, _force: bool) -> void:
	if _hosting and _peers.erase(peer):
		_names.erase(peer)
		_send_control({"op": "kick", "id": peer})
		peer_disconnected.emit(peer)
	elif not _hosting and peer == 1:
		_socket.close()

func _close() -> void:
	_secret = ""
	_socket.close()
	_peers.clear()
	_names.clear()
	_incoming.clear()
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
