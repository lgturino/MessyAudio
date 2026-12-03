class_name RelayClient
extends Node

# Implements the Client API, see README.md

const Client = preload("res://network/web_socket_client.gd")

enum Role { NONE, HOST, PLAYER }

# all possible responses from the relay
signal received_message(message: String, sender_id: int)
signal room_created(code: int)
signal room_joined(code: int, id: int)
signal player_joined(id: int)
signal player_disconnected(id: int)
signal host_disconnected()
signal connection_failed(reason: String)

var role := Role.NONE
var room_code := 0
var player_id := 0
var socket: WebSocketClient
var _pending_code := 0

func _ready() -> void:
	_ensure_socket()

func _ensure_socket() -> void:
	if socket != null:
		return
	socket = Client.new()
	add_child(socket)
	socket.connected_to_server.connect(_on_connected)
	socket.connection_closed.connect(_on_closed)
	socket.message_received.connect(_on_message)

func connect_as_host(url: String) -> int:
	return _connect(Role.HOST, 0, url)

func connect_as_player(code: int, url: String) -> int:
	if code < 1000 or code > 9999:
		return ERR_INVALID_PARAMETER
	return _connect(Role.PLAYER, code, url)

func _connect(new_role: Role, code: int, url: String) -> int:
	_ensure_socket()
	if role != Role.NONE:
		push_warning("tried connecting when already connected")
		return ERR_ALREADY_IN_USE
	if not url.begins_with("ws://") and not url.begins_with("wss://"):
		push_warning("bad relay url")
		return ERR_INVALID_PARAMETER
	role = new_role
	_pending_code = code
	var error := socket.connect_to_url(url)
	if error != OK:
		push_warning("failed connecting to relay")
		role = Role.NONE
	return error

## Sends message to the host of the room the player belongs to
## Must be used by a Player
func send_to_host(message: String) -> int:
	if role != Role.PLAYER or room_code == 0:
		push_warning("invalid send_to_host")
		return ERR_UNCONFIGURED
	return socket.send(JSON.stringify({"type": "message", "target": "host", "message": message}))

## Sends a message to a specific player
## Must be used by the Host
func send_to_player(id: int, message: String) -> int:
	if role != Role.HOST or room_code == 0:
		# can only send as host
		push_warning("invalid send_to_player")
		return ERR_UNCONFIGURED
	return socket.send(JSON.stringify({"type": "message", "target": id, "message": message}))

## Sends a message to ALL players in the room
## Must be used by the Host
func broadcast_to_players(message: String) -> int:
	if role != Role.HOST or room_code == 0:
		push_warning("invalid broadcast_to_players")
		return ERR_UNCONFIGURED
	return socket.send(JSON.stringify({"type": "message", "target": "players", "message": message}))

## Close connection completely
func disconnect_from_relay() -> void:
	if socket != null:
		socket.close()
	_reset()

func _on_connected() -> void:
	if role == Role.HOST:
		socket.send(JSON.stringify({"type": "create"}))
	elif role == Role.PLAYER:
		socket.send(JSON.stringify({"type": "join", "code": _pending_code}))

func _on_closed() -> void:
	var previous_role := role
	_reset()
	socket.clear()
	if previous_role == Role.HOST:
		connection_failed.emit("Connection to relay closed")
	elif previous_role == Role.PLAYER:
		host_disconnected.emit()

func _reset() -> void:
	role = Role.NONE
	room_code = 0
	player_id = 0
	_pending_code = 0

# convert any of the possible received messages into a signal
func _on_message(raw: Variant) -> void:
	var data = JSON.parse_string(str(raw))
	if not data is Dictionary:
		return
	match data.get("type", ""):
		"created":
			room_code = int(data.get("code", 0))
			room_created.emit(room_code)
		"joined":
			room_code = int(data.get("code", 0))
			player_id = int(data.get("id", 0))
			room_joined.emit(room_code, player_id)
		"player_joined":
			player_joined.emit(int(data.get("id", 0)))
		"player_left":
			player_disconnected.emit(int(data.get("id", 0)))
		"host_left":
			_reset()
			host_disconnected.emit()
			socket.close()
		"message":
			if data.get("message") is String:
				received_message.emit(data["message"], int(data.get("id", 0)))
		"error":
			connection_failed.emit(str(data.get("message", "Relay error")))
			if room_code == 0:
				disconnect_from_relay()
