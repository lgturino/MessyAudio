extends SceneTree # since running headlessly

# Run with: godot --headless --path . --script res://relay_server.gd -- 9123


# The Relay has the following purposes:
#     - Clustering peers into groups
#     - Forwarding messages from peers to peers
#
# The relay assumes that peers send messages in one of the following formats
# 	{"type": "create"} : tells the relay to create a new room with the peer as host
# 	{"type": "join"} : tells the relay to add the peer to a room as a player
# 	{"type": "message", "message": Dict, "target": "host"/"players"/int }
#
# Messages that the relay will send to peers:
#
# On ERROR:
# 	{"type": "error", "message": reason}
#
# On succesful CREATE:
# 	{"type": "created", "code": code}
#
# On succesful JOIN:
#	_send(id, {"type": "joined", "code": code, "id": id})
#	_send(room["host"], {"type": "player_joined", "id": id})
#
# On succesful MESSAGE
#	{"type": "message", "id": sender_id, "message": message}
#
# On host DISCONNECT (to all players):
# 	{"type": "host_left"}
# 	will also destroy the room, and kick out all players
#
# On player DISCONNECT (to host):
# 	{"type": "player_left", "id": id}
#
const Server = preload("res://web_socket_server.gd")
const FIRST_CODE := 1000
const LAST_CODE := 9999

var server: WebSocketServer

# e.g. rooms[peers[id][code]]["host"] results in the host peer id of the room a peer belongs to
var rooms: Dictionary = {} # code -> {host: peer id, players: {peer id: true}}
var peers: Dictionary = {} # peer id -> {code: int, role: String}

func _initialize() -> void:
	server = Server.new()

	root.add_child(server) # add as a node so its _process gets polled
	# will now receive signals:
	server.message_received.connect(_on_message)
	server.client_disconnected.connect(_on_disconnect)
	# (no need to use client_connected)

	# default to port 9123, otherwise use one provided as command argument
	var port := 9123
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		port = int(args[0])
	if port < 1 or port > 65535:
		push_error("Bad port: %d (must be between 1-65535)" % port)
		quit(1)
		return

	var error := server.listen(port)
	if error != OK:
		push_error("could not listen on %d: %s" % [port, error_string(error)])
		quit(1)
	else:
		print("listening on port %d" % port)

func _send(id: int, data: Dictionary) -> void:
	if server.peers.has(id):
		server.send(id, JSON.stringify(data))

func _error(id: int, reason: String) -> void:
	_send(id, {"type": "error", "message": reason})

func _new_code() -> int:
	if rooms.size() >= LAST_CODE - FIRST_CODE + 1:
		return -1
	var code := randi_range(FIRST_CODE, LAST_CODE)
	while rooms.has(code):
		# find the next empty room
		code = FIRST_CODE + ((code - FIRST_CODE + 1) % (LAST_CODE - FIRST_CODE + 1))
	return code

# received message from a peer
# need to parse message and figure out whether to
# (1) create room
# (2) add peer to room
# (3) forward message to another peer
func _on_message(id: int, raw: String) -> void:
	var data = JSON.parse_string(raw)
	if not data is Dictionary or not data.get("type") is String:
		_error(id, "invalid message")
		return

	var kind: String = data["type"]
	if kind == "create" or kind == "join":
		if peers.has(id):
			_error(id, "already in a room")
			return

		if kind == "create":
			var code := _new_code()
			if code < 0:
				_error(id, "wow, our game is so popular that no more rooms are available")
				return
			rooms[code] = {"host": id, "players": {}}
			peers[id] = {"code": code, "role": "host"}
			_send(id, {"type": "created", "code": code}) # send room code back

		else: # kind == "join"
			var code_value = data.get("code")
			if not code_value is float and not code_value is int and not code_value is String:
				_error(id, "invalid room code")
				return
			var code := int(code_value)
			if (not rooms.has(code)) or (code_value is float and float(code) != code_value) or (code_value is String and str(code) != code_value):
				_error(id, "room unavailable")
				return

			var room: Dictionary = rooms[code]
			room["players"][id] = true
			peers[id] = {"code": code, "role": "player"}
			_send(id, {"type": "joined", "code": code, "id": id})
			_send(room["host"], {"type": "player_joined", "id": id})
		return

	# don't allow sending messages if not in a room
	if not peers.has(id):
		_error(id, "create/join a room first")
		return

	var identity: Dictionary = peers[id]
	var room: Dictionary = rooms[identity["code"]]
	if kind != "message" or not data.get("message") is String:
		_error(id, "Invalid message")
		return
	var message: String = data["message"]
	if identity["role"] == "player":
		if data.get("target") != "host":
			_error(id, "players can only send to the host")
			return
		_send(room["host"], {"type": "message", "id": id, "message": message})
	elif identity["role"] == "host":
		var target = data.get("target")
		if target == "players":
			for player_id: int in room["players"]:
				_send(player_id, {"type": "message", "id": id, "message": message})
		elif (target is int or target is float) and room["players"].has(int(target)) and int(target) == target:
			_send(int(target), {"type": "message", "id": id, "message": message})
		else:
			_error(id, "player unavailable")

func _on_disconnect(id: int) -> void:
	# when disconnecting, make sure to remove from rooms
	if not peers.has(id):
		return
	var identity: Dictionary = peers[id]
	peers.erase(id)
	var code: int = identity["code"]
	if not rooms.has(code):
		return
	var room: Dictionary = rooms[code]
	if identity["role"] == "host":
		for player_id: int in room["players"]:
			_send(player_id, {"type": "host_left"})
			peers.erase(player_id)
		rooms.erase(code)
	else:
		room["players"].erase(id)
		_send(room["host"], {"type": "player_left", "id": id})
