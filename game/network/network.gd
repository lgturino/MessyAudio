extends Node
# Autoload "Network": talks to the relay server for the whole game.
#
# Every message is a Dictionary with a "type", like {"type": "vote", "choice": "123"}.
# It gets turned into text to send, and back into a Dictionary when it arrives.
#
# Host:    Network.host()      then you get room_created(code)
# Player:  Network.join(code)  then you get room_joined(code, id)

const RELAY_URL := "wss://turino14-relay.sipb.cloud"

signal room_created(code: int)
signal room_joined(code: int, id: int)
signal player_joined(id: int)
signal player_left(id: int)
signal host_left
signal connection_failed(reason: String)
signal message(data: Dictionary, sender_id: int)

var relay: RelayClient
var url: String = RELAY_URL


func _ready() -> void:
	# for testing on your own computer:  -- --relay=ws://127.0.0.1:9123
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--relay="):
			url = arg.trim_prefix("--relay=")

	relay = RelayClient.new()
	add_child(relay)

	relay.room_created.connect(_on_relay_room_created)
	relay.room_joined.connect(_on_relay_room_joined)
	relay.player_joined.connect(_on_relay_player_joined)
	relay.player_disconnected.connect(_on_relay_player_disconnected)
	relay.host_disconnected.connect(_on_relay_host_disconnected)
	relay.connection_failed.connect(_on_relay_connection_failed)
	relay.received_message.connect(_on_relay_received_message)


func host() -> int:
	return relay.connect_as_host(url)


func join(code: int) -> int:
	return relay.connect_as_player(code, url)


func leave() -> void:
	relay.disconnect_from_relay()


# End of the game: disconnect and close.
# On the web a page can't close its own tab, so it goes back to the start menu instead.
func close_game() -> void:
	leave()
	if OS.has_feature("web"):
		get_tree().change_scene_to_file("res://StartMenu.tscn")
	else:
		get_tree().quit()


func send_to_host(type: String, data: Dictionary = {}) -> void:
	data["type"] = type
	relay.send_to_host(JSON.stringify(data))


func send_to_player(id: int, type: String, data: Dictionary = {}) -> void:
	data["type"] = type
	relay.send_to_player(id, JSON.stringify(data))


func broadcast(type: String, data: Dictionary = {}) -> void:
	data["type"] = type
	relay.broadcast_to_players(JSON.stringify(data))


func _on_relay_room_created(code: int) -> void:
	room_created.emit(code)


func _on_relay_room_joined(code: int, id: int) -> void:
	room_joined.emit(code, id)


func _on_relay_player_joined(id: int) -> void:
	player_joined.emit(id)


func _on_relay_player_disconnected(id: int) -> void:
	player_left.emit(id)


func _on_relay_host_disconnected() -> void:
	host_left.emit()


func _on_relay_connection_failed(reason: String) -> void:
	connection_failed.emit(reason)


func _on_relay_received_message(text: String, sender_id: int) -> void:
	var data = JSON.parse_string(text)
	if data is Dictionary and data.has("type"):
		message.emit(data, sender_id)
