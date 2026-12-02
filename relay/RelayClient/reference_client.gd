extends Node

# See the Client API in README.md
# Attach this script to a Node, then call host() or join()
# Also call any other relay function such as relay.send_to_host(message)

const Relay = preload("res://relay_client.gd")
const URL := "wss://turino14-relay.sipb.cloud"
var relay: RelayClient

@onready var Log: RichTextLabel = $"../Log"

func _ready() -> void:
	# this is the RelayClient
	relay = Relay.new()
	add_child(relay)

	# connect all signals to your desired handler functions
	relay.room_created.connect(_on_room_created)
	relay.room_joined.connect(_on_room_joined)
	relay.player_joined.connect(_on_player_joined)
	relay.received_message.connect(_on_received_message)
	relay.player_disconnected.connect(_on_player_disconnected)
	relay.host_disconnected.connect(func(): print("Host disconnected"))
	relay.connection_failed.connect(func(reason: String): push_warning(reason))

	# Example connection 
	$"../Host".pressed.connect(host)
	$"../Join".pressed.connect(_on_joined_pressed)

	
	

# call this to become a host
func host() -> void:
	var error := relay.connect_as_host(URL)
	if error != OK:
		push_warning(error_string(error))

# call this to join as a player
func join(code: int) -> void:
	var error := relay.connect_as_player(code, URL)
	if error != OK:
		push_warning(error_string(error))

func _on_joined_pressed() -> void:
	var code_text: String = $"../CodeField".text.strip_edges()
	if not code_text.is_valid_int():
		push_warning("not valid room code")
		return
	join(code_text.to_int())

func _on_room_created(code: int) -> void:
	Log.append_text("\nCreated room: %d" % code)
	print("Share room code: ", code)

func _on_room_joined(code: int, id: int) -> void:
	print("Joined room %d as player %d" % [code, id])
	Log.append_text("\nJoined room %d as player %d" % [code, id])
	relay.send_to_host("Hello, host! From player %d" % id)

func _on_player_joined(id: int) -> void:
	print("Player joined: ", id)
	Log.append_text("\nPlayer joined: %d" % id)
	relay.send_to_player(id, "Welcome! From host")
	relay.broadcast_to_players("Player %d has joined the game!" % id)

func _on_received_message(message: String, sender_id: int) -> void:
	print("Message from %d: %s" % [sender_id, message])
	Log.append_text("\nMessage from %d: %s" % [sender_id, message])

func _on_player_disconnected(id: int) -> void:
	print("Player disconnected: ", id)
	Log.append_text("Player disconnected: " % id)



	
