# WebSocket relay

The relay server is exposed through `wss://turino14-relay.sipb.cloud`

The example `RelayClient/project.godot` can be played at https://seccomp.itch.io/testrelayclient

files:

`RelayClient/relay_client.gd`: the Client API for you to use

`RelayClient/reference_client.gd`: a starter point for using the client API

`relay_server.gd`: the actual relay that runs in a public server

## Client API (what you need to know)

Add `relay_client.gd` as a child Node (or instantiate `RelayClient.new()`). 


**See `reference_client.gd` for an example.**

**Connecting:**

- `func connect_as_host(url: String) -> int` tells relay to create a room where you are a host
- `signal room_created(code: int)` notifies that you are now HOST of the room with the given code

- `func connect_as_player(code: int, url: String) -> int:` tells relay you want to join a room #code
- `signal room_joined(code: int, id: int)` notifies that you are now PLAYER of the room #code

- `signal player_joined(id: int)` notify the HOST that a player #id connected to your room
- `signal player_disconnected(id: int)` notify the HOST that player #id disconnected
		(NOTE: rn, if a player connects again after disconnecting, it will have a different #id)
		
- `signal host_disconnected()` notifies a player when the host leaves or its relay connection closes.

- `func disconnect_from_relay()` closes the connection.


**Errors:**

- `signal connection_failed(reason: String)` reports relay errors or a host's lost relay connection.
(this can happen from any function call)

**Messaging:**

(TIP: messages are strings, but if you want to send/receive a message as a Dict, you can use JSON.stringify() and JSON.parse() )

- `func send_to_host(message: String)` sends from a PLAYER to its host.

- `func send_to_player(id: int, message: String)` sends from a HOST to one player.
- `func broadcast_to_players(message: String)` sends from a HOST to every player in its room.

- `signal received_message(message: String, sender_id: int)` reports a received message and its sender id.


Connection and room registration are asynchronous: wait for `room_created(code)` or `room_joined(code, id)` before sending messages. 

## Technical Details

We use WebSockets in order to interact through the browser bidirectionally

### WebSocketPeer

This is the Godot class that implements the API for managing WebSockets 
https://docs.godotengine.org/en/stable/classes/class_websocketpeer.html

#### WebSocket Client

In short, the client connects via connect_to_url(), then poll() in _process for updates. 

web_socket_client.gd creates a simple abstraction:

    signal connected_to_server() 
    signal connection_closed()
    signal message_received(message: Variant)
    
    func connect_to_url(url: Stirng) -> int
    func send(message: String) -> int
    
The signals are updated by poll()

#### WebSocket Server

For the server, it must have a TCP connection open

Moreover, to accomodate the fact that many connections may happen simultaneously with the server, we create a dictionary of all peers

web_socket_server.gd creates the simple abstraction:

    signal message_received(peer_id: int, message: String)
    signal client_connected(peer_id: int)
    signal client_disconnected(peer_id: int)
    
    func listen(port: int) -> int
    func send(peer_id: int, message: String) -> int
    

The WebSocketPeer logic is adapted from https://github.com/godotengine/godot-demo-projects/blob/master/networking/websocket_chat
(web_socket_server.gd, web_socket_client.gd)

#### Relay Logic

Read the top comments in relay_server.gd

To run locally
```sh
godot --headless --path . --script res://relay_server.gd -- 9123
```

To host in [hyades](https://hyades.mit.edu)
- Obtain a forgejo.mit.edu token
- `make login`
- `make deploy`
- ssh into hyades and start VM
