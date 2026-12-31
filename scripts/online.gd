## Online autoload connects the game to a race server and keeps what the server says: the lobby and the race.
## The server is this same game started with scenes/server.tscn, see OnlineServer. It decides everything, players
## only ask. Messages are arrays that start with their type.
extends Node

## lobby, race or status changed
signal changed

## Change it when the messages or the tracks change, so an old version is told to update
const PROTOCOL: int = 1
const PORT: int = 45872
## Players who don't type an address use this one
const DEFAULT_ADDRESS_SETTING: String = "vector/online/server"
const PING_INTERVAL: float = 3.0
## Silence after which the other side is gone. Phones and Wi-Fi drop connections without saying it
const SILENCE_TIMEOUT: float = 12.0
const CONNECT_TIMEOUT: float = 10.0
const RETRY_INTERVAL: float = 2.0
const RETRY_FOR: float = 90.0
const BUFFER_SIZE: int = 1024 * 1024

enum State { OFFLINE, CONNECTING, JOINED, RECONNECTING }

var state: State = State.OFFLINE
## Short text for the player about the connection
var status: String = ""
## players (name, is_host, is_racing), you (index), level, bots, is_racing
var lobby: Dictionary = {}
## level, seats (name, is_bot), you (seat index), moves already made. Empty when not in a race
var race: Dictionary = {}
## Goes up with every race received, also when coming back to the same one
var race_serial: int = 0
## What happened in the race and was not shown yet, taken by OnlineRace
var events: Array[Array] = []
## Only in the server's process
var server: OnlineServer

var _peer: WebSocketMultiplayerPeer
var _address: String = ""
var _is_open: bool = false
var _state_time: float = 0.0
var _retry_time: float = 0.0
var _ping_time: float = 0.0
var _silent_time: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func start_server() -> void:
	if not server:
		server = OnlineServer.new()
		server.name = "Server"
		add_child(server)


func is_server() -> bool:
	return server != null


## Whether the race on screen is played on a server, so this device only shows it
func is_client_race() -> bool:
	return Game.mode == Game.Mode.ONLINE and not is_server()


static func get_default_address() -> String:
	return str(ProjectSettings.get_setting(DEFAULT_ADDRESS_SETTING, ""))


## Full address from what a player types. Public names use TLS, home names and numbers don't
static func get_url(address: String) -> String:
	var url := address.strip_edges().trim_suffix("/")
	url = url.replace("https://", "wss://").replace("http://", "ws://")
	if url.contains("://") or url.is_empty():
		return url
	var host := url.get_slice(":", 0)
	if host.contains(".") and not host.is_valid_ip_address():
		return "wss://" + url
	return "ws://" + (url if url.contains(":") else "%s:%d" % [url, PORT])


func join(address: String) -> void:
	leave()
	_address = get_url(address)
	if _address.is_empty():
		_set_state(State.OFFLINE, "TYPE THE SERVER'S ADDRESS")
		return
	_set_state(State.CONNECTING, "CONNECTING...")
	_open()


func leave(reason: String = "") -> void:
	if _is_open:
		send(["leave"])
		_close_when_sent(_peer)
		_peer = null
	_close()
	lobby = {}
	race = {}
	events.clear()
	_set_state(State.OFFLINE, reason)


## Closing right away would also drop the messages not sent yet
func _close_when_sent(peer: WebSocketMultiplayerPeer) -> void:
	for i in 30:
		peer.poll()
		await get_tree().process_frame
	peer.close()


func send(message: Array) -> void:
	if _is_open:
		_peer.set_target_peer(MultiplayerPeer.TARGET_PEER_SERVER)
		_peer.put_packet(JSON.stringify(message).to_utf8_buffer())


func is_host() -> bool:
	var you: int = int(lobby.get("you", -1))
	var players: Array = lobby.get("players", [])
	return you >= 0 and you < players.size() and bool(players[you]["is_host"])


func _set_state(new_state: State, new_status: String) -> void:
	state = new_state
	status = new_status
	_state_time = 0.0
	set_process(state != State.OFFLINE)
	changed.emit()


func _open() -> void:
	_close()
	_peer = WebSocketMultiplayerPeer.new()
	_peer.inbound_buffer_size = BUFFER_SIZE
	_peer.handshake_timeout = CONNECT_TIMEOUT
	_retry_time = 0.0
	_silent_time = 0.0
	if _peer.create_client(_address) != OK:
		_peer = null


func _close() -> void:
	if _peer:
		_peer.close()
	_peer = null
	_is_open = false


func _process(delta: float) -> void:
	# the first frame after the phone was locked is very long, the messages in it are not read yet
	delta = minf(delta / maxf(Engine.time_scale, 0.01), 0.1)
	_state_time += delta
	_retry_time += delta
	if _peer:
		_peer.poll()
		match _peer.get_connection_status():
			MultiplayerPeer.CONNECTION_CONNECTED:
				_process_connection(delta)
			MultiplayerPeer.CONNECTION_DISCONNECTED:
				_lose_connection()
	if state == State.CONNECTING and (_state_time > CONNECT_TIMEOUT or not _peer):
		leave("COULD NOT REACH THE SERVER")
	elif state == State.RECONNECTING:
		if _state_time > RETRY_FOR:
			leave("CONNECTION LOST")
			_return_to_menu()
		elif not _is_open and _retry_time > (CONNECT_TIMEOUT if _peer else RETRY_INTERVAL):
			_open()


func _process_connection(delta: float) -> void:
	if not _is_open:
		_is_open = true
		_ping_time = 0.0
		send(["hello", PROTOCOL, Config.online_token, Config.player_name])
	while _peer and _peer.get_available_packet_count() > 0:
		_silent_time = 0.0
		var message: Variant = bytes_to_var(_peer.get_packet())
		if message is Array and not message.is_empty():
			_receive(message)
	if not _peer:
		return
	_silent_time += delta
	_ping_time += delta
	if _ping_time > PING_INTERVAL:
		_ping_time = 0.0
		send(["ping"])
	if _silent_time > SILENCE_TIMEOUT:
		_lose_connection()


func _lose_connection() -> void:
	_close()
	_retry_time = 0.0
	if state == State.JOINED:
		_set_state(State.RECONNECTING, "CONNECTION LOST, RECONNECTING...")


func _receive(message: Array) -> void:
	match message[0]:
		"pong":
			pass
		"refused":
			leave(str(message[1]))
			_return_to_menu()
		"lobby":
			lobby = message[1]
			_set_state(State.JOINED, "")
			if not lobby["is_in_race"] and not race.is_empty() and not is_race_finished():
				# it ended while this player was away
				race = {}
				_return_to_menu()
		"race":
			race = message[1]
			race_serial += 1
			events.clear()
			_set_state(State.JOINED, "")
			Game.start_online_race(int(race["level"]), race["seats"])
		_:
			events.append(message)


func is_race_finished() -> bool:
	return bool(race.get("is_finished", false)) or events.any(func(e: Array): return e[0] == "finish")


func _return_to_menu() -> void:
	if Game.mode == Game.Mode.ONLINE:
		Game.go_to_online_menu()
