extends Node

# See the Client API in README.md
# Attach this script to a Node, then call host() or join()
# Also call any other relay function such as relay.send_to_host(message)

const Relay = preload("res://tools/relay_client.gd")
const URL := "wss://turino14-relay.sipb.cloud"
var relay: RelayClient

var ROOM_CODE := -1

@onready var GameManager := $"../GameManager"

func _ready() -> void:
	# this is the RelayClient
	relay = Relay.new()
	add_child(relay)

	# connect all signals to your desired handler functions
	relay.room_created.connect(_on_room_created)
	relay.player_joined.connect(_on_player_joined)
	relay.received_message.connect(_on_received_message)
	relay.player_disconnected.connect(_on_player_disconnected)
	relay.host_disconnected.connect(func(): print("Host disconnected"))
	relay.connection_failed.connect(_error_handler)
	GameManager.round_sounds_selected.connect(_on_round_sounds_selected)

	# Connect as host
	host()

# call this to become a host
func host() -> void:
	var error := relay.connect_as_host(URL)
	if error != OK:
		push_warning(error_string(error))
		return_to_menu()

func return_to_menu() -> void:
	get_tree().change_scene_to_file("res://StartMenu.tscn")

func _on_room_created(code: int) -> void:
	ROOM_CODE = code
	print("Share room code: ", code)
	var room_code: Label = $"../RoomCode"
	room_code.text += str(code)

# func _on_room_joined(code: int, id: int) -> void:
#	print("Joined room %d as player %d" % [code, id])
#	relay.send_to_host("Hello, host! From player %d" % id)

func _on_player_joined(id: int) -> void:
	print("Player joined: ", id)
	# don't actually update players until receive message with player name

func _on_round_sounds_selected(round_number: int, sounds: Array) -> void:
	relay.broadcast_to_players(JSON.stringify({
		"type": "round_sounds",
		"round_number": round_number,
		"sounds": sounds
	}))

func _on_player_disconnected(id: int) -> void:
	print("Player disconnected: ", id)
	GameManager.remove_player(str(id))
	relay.broadcast_to_players(JSON.stringify({"type": "player_left", "player": GameManager.players[str(id)]}))

func _error_handler(reason: String) -> void:
	if ROOM_CODE == -1:
		push_warning("Could not get room code: %s" % reason)
		return_to_menu()

	push_warning("Error: %s" % reason)


# Expected messages
#
# joining game with name:
# 	{"type": "join", "name": "BOB"}
func _on_received_message(message: String, sender_id: int) -> void:
	print("Message from %d: %s" % [sender_id, message])
	var data = JSON.parse_string(message)
	if not data is Dictionary:
		return
	match data.get("type", ""):
		"join": 
			if (GameManager.players.has(str(sender_id))):
				return
			var name = data.get("name", "")
			if name == "":
				relay.send_to_player(sender_id, JSON.stringify({"type": "error", "reason": "Bad Player Name"}))
			else:
				GameManager.add_player(str(sender_id), name)
				relay.broadcast_to_players(JSON.stringify({"type": "new_player", "player": GameManager.players[str(sender_id)]}))
				relay.send_to_player(sender_id, JSON.stringify({"type": "welcome", "players": GameManager.players}))

		"submit_answer":
			var received = JSON.parse_string(data.get("submission"))
			if not received is Dictionary:
				return
			var submission: Dictionary = received 
			GameManager.submit_answer(str(sender_id), submission)

	




	
