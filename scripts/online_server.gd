## Runs the races of online players and is the only one that decides what happens in them. Made by Online in the
## process started with scenes/server.tscn. It has one lobby and one race at a time.
## Anyone on the internet may be able to connect, so nothing a player sends is trusted.
class_name OnlineServer
extends Node

const SERVER_SCENE: String = "res://scenes/server.tscn"
const MAX_RACERS: int = 4
const MAX_PLAYERS: int = 8
## Includes connections that have not said hello yet
const MAX_CONNECTIONS: int = 24
const HELLO_TIMEOUT: float = 6.0
const MAX_MESSAGE_SIZE: int = 1024
const MAX_MESSAGES_PER_SECOND: int = 40
## Seconds to choose a move, then the autopilot makes it
const TURN_TIME: float = 30.0
## The same for a player who lost the connection
const AWAY_TURN_TIME: float = 6.0
## Seconds a lost player can take to come back before a bot gets the car for good
const AWAY_TIMEOUT: float = 90.0
const AUTOPILOT_DIFFICULTY: float = 5.0


class Player:
	var peer_id: int = 0
	var token: String
	var name: String


class Connection:
	var player: Player
	var opened_at: int = Time.get_ticks_msec()
	var heard_at: int = opened_at
	var second: int = 0
	var messages: int = 0


## A car in the race. The token is empty for bots, and for players who left
class Seat:
	var token: String = ""
	var name: String
	var autopilot: BotDriver
	var away_since: int = 0


var _peer := WebSocketMultiplayerPeer.new()
var _connections: Dictionary[int, Connection] = {}
## The first one is the host, who picks the track and starts
var _players: Array[Player] = []
var _level: int = 0
var _has_bots: bool = true
var _seats: Array[Seat] = []
var _game: RaceGame
var _is_racing: bool = false
var _moves: Array[Dictionary] = []
var _turn_time: float = 0.0
var _is_waiting_for_player: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Engine.max_fps = 60
	Config.tv_map = false
	TvLink.set_enabled(false)
	TvScreen.update_enabled()
	AudioServer.set_bus_mute(0, true)

	# Only this computer by default. Players come in through Tailscale, which hides its real address
	var bind_to: String = "127.0.0.1"
	var port: int = Online.PORT
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--bind="):
			bind_to = argument.trim_prefix("--bind=")
		elif argument.begins_with("--port="):
			port = int(argument.trim_prefix("--port="))
	_peer.outbound_buffer_size = Online.BUFFER_SIZE
	_peer.inbound_buffer_size = 8 * 1024
	_peer.peer_connected.connect(_on_peer_connected)
	_peer.peer_disconnected.connect(_on_peer_disconnected)
	var error := _peer.create_server(port, bind_to)
	if error:
		printerr('SERVER: could not listen on %s:%d (%s), is it already running?' % [bind_to, port, error_string(error)])
		get_tree().quit(1)
		return
	_log('ready on %s:%d' % [bind_to, port])


func _log(text: String) -> void:
	print('%s SERVER: %s' % [Time.get_datetime_string_from_system(false, true), text])


func _process(delta: float) -> void:
	_peer.poll()
	while _peer.get_available_packet_count() > 0:
		var id := _peer.get_packet_peer()
		_receive(id, _peer.get_packet())
	_drop_silent_connections()
	if _is_racing:
		_process_race(delta)


# ------------------------------------------------------------------------------
# Connections
# ------------------------------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	if _connections.size() >= MAX_CONNECTIONS:
		_peer.disconnect_peer(id)
		return
	_connections[id] = Connection.new()


func _on_peer_disconnected(id: int) -> void:
	var connection: Connection = _connections.get(id)
	_connections.erase(id)
	if connection and connection.player and connection.player.peer_id == id:
		_remove_player(connection.player, false)


func _drop_silent_connections() -> void:
	var now := Time.get_ticks_msec()
	for id: int in _connections.keys():
		var connection := _connections[id]
		var is_silent := now - connection.heard_at > Online.SILENCE_TIMEOUT * 1000.0
		var has_no_hello := not connection.player and now - connection.opened_at > HELLO_TIMEOUT * 1000.0
		if is_silent or has_no_hello:
			_disconnect(id)


func _disconnect(id: int) -> void:
	if _connections.has(id):
		_peer.disconnect_peer(id)
		# the signal only comes if the peer was still there
		_on_peer_disconnected(id)


func _refuse(id: int, reason: String) -> void:
	_send(id, ["refused", reason])
	_disconnect(id)


func _send(id: int, message: Array) -> void:
	if _connections.has(id):
		_peer.set_target_peer(id)
		_peer.put_packet(var_to_bytes(message))


func _send_to_racers(message: Array) -> void:
	for player in _players:
		if _find_seat(player.token) >= 0:
			_send(player.peer_id, message)


func _receive(id: int, packet: PackedByteArray) -> void:
	var connection: Connection = _connections.get(id)
	if not connection:
		return
	var now := Time.get_ticks_msec()
	connection.heard_at = now
	@warning_ignore("integer_division")
	var second := now / 1000
	if connection.second != second:
		connection.second = second
		connection.messages = 0
	connection.messages += 1
	if packet.size() > MAX_MESSAGE_SIZE or connection.messages > MAX_MESSAGES_PER_SECOND:
		_disconnect(id)
		return
	var json := JSON.new()
	if json.parse(packet.get_string_from_utf8()) != OK or not json.data is Array or json.data.is_empty():
		_disconnect(id)
		return
	var message: Array = json.data
	if message[0] is String and message[0] == "hello":
		if not connection.player:
			_on_hello(id, connection, message)
	elif connection.player:
		_handle(connection.player, message)


## Whether the values after the type of a message are numbers, as many as expected. JSON has no integers
static func _has_numbers(message: Array, amount: int) -> bool:
	if message.size() != amount + 1:
		return false
	for value: Variant in message.slice(1):
		if not value is float or not is_finite(value) or absf(value) > 1000000.0:
			return false
	return true


func _handle(player: Player, message: Array) -> void:
	var is_host: bool = _players[0] == player
	match message[0]:
		"ping":
			_send(player.peer_id, ["pong"])
		"leave":
			_remove_player(player, true)
			_disconnect(player.peer_id)
		"level":
			if is_host and not _is_racing and _has_numbers(message, 1):
				_level = clampi(int(message[1]), 0, Game.LEVELS.size() - 1)
				_send_lobby()
		"bots":
			if is_host and not _is_racing and message.size() == 2 and message[1] is bool:
				_has_bots = message[1]
				_send_lobby()
		"start":
			# right after a race its scene is still being removed
			var is_ready: bool = get_tree().current_scene and get_tree().current_scene.scene_file_path == SERVER_SCENE
			if is_host and not _is_racing and is_ready and can_start(_players.size(), _has_bots):
				_start_race()
		"move":
			if _has_numbers(message, 3):
				_on_move(player, int(message[1]), Vector2i(int(message[2]), int(message[3])))


static func can_start(player_count: int, has_bots: bool) -> bool:
	return player_count >= (1 if has_bots else 2)


# ------------------------------------------------------------------------------
# Players and lobby
# ------------------------------------------------------------------------------

func _on_hello(id: int, connection: Connection, message: Array) -> void:
	if message.size() < 2 or not message[1] is float or int(message[1]) != Online.PROTOCOL:
		_refuse(id, "THIS SERVER HAS ANOTHER VERSION, UPDATE THE GAME")
		return
	if message.size() != 4 or not message[2] is String or not message[3] is String or message[2].length() != 32:
		_disconnect(id)
		return
	var token: String = message[2]
	# the same player again: the old connection died without saying it
	for other in _players.duplicate():
		if other.token == token:
			_disconnect(other.peer_id)
	if _players.size() >= MAX_PLAYERS:
		_refuse(id, "THE SERVER IS FULL")
		return
	var player := Player.new()
	player.peer_id = id
	player.token = token
	player.name = clean_name(message[3])
	connection.player = player
	_players.append(player)
	_log('%s joined, %d online' % [player.name, _players.size()])
	var seat := _find_seat(token)
	if seat >= 0:
		_seats[seat].away_since = 0
		_send(id, ["race", _get_race_for(seat)])
		if _is_waiting_for_player and _game.cars.find(_game.get_car_this_turn()) == seat:
			_turn_time = TURN_TIME
		if _game.turn_is_open():
			_send(id, _get_turn_message())
	_send_lobby()


static func clean_name(text: String) -> String:
	var cleaned: String = ""
	for character in text.left(100):
		var code := character.unicode_at(0)
		# control characters, and the ones that change the direction of the text
		if code >= 32 and not (code >= 127 and code < 160) and not (code >= 0x200B and code <= 0x202E) \
				and not (code >= 0x2060 and code <= 0x206F):
			cleaned += character
	cleaned = cleaned.strip_edges().left(Config.MAX_NAME_LENGTH)
	return cleaned if cleaned else "Pilot"


func _remove_player(player: Player, is_leaving: bool) -> void:
	if not _players.has(player):
		return
	_players.erase(player)
	_log('%s %s, %d online' % [player.name, "left" if is_leaving else "lost the connection", _players.size()])
	var seat := _find_seat(player.token)
	if seat >= 0:
		if is_leaving:
			_give_to_bot(seat)
		else:
			_seats[seat].away_since = Time.get_ticks_msec()
			_turn_time = minf(_turn_time, AWAY_TURN_TIME)
	_send_lobby()


func _send_lobby() -> void:
	var rows: Array[Dictionary] = []
	for i in _players.size():
		rows.append({
			"name": _players[i].name,
			"is_host": i == 0,
			"is_racing": _find_seat(_players[i].token) >= 0,
		})
	for i in _players.size():
		_send(_players[i].peer_id, ["lobby", {
			"players": rows,
			"you": i,
			"level": _level,
			"bots": _has_bots,
			"is_racing": _is_racing,
			"is_in_race": rows[i]["is_racing"],
		}])


# ------------------------------------------------------------------------------
# Race
# ------------------------------------------------------------------------------

func _start_race() -> void:
	_seats.clear()
	_moves.clear()
	var names: Array[String] = []
	for player in _players.slice(0, MAX_RACERS):
		var seat := Seat.new()
		seat.token = player.token
		seat.name = player.name
		names.append(player.name)
		_seats.append(seat)
	if _has_bots:
		for bot_name in PilotNames.pick(MAX_RACERS - _seats.size(), names):
			var seat := Seat.new()
			seat.name = bot_name
			_seats.append(seat)
	# the first on the grid also moves first
	_seats.shuffle()
	_is_racing = true
	_is_waiting_for_player = false
	_log('race started on %s with %s' % [Game.LEVELS[_level]["name"], ", ".join(names)])
	Game.start_online_race(_level, _get_seat_info())
	for i in _seats.size():
		var player := _find_player(_seats[i].token)
		if player:
			_send(player.peer_id, ["race", _get_race_for(i)])
	_send_lobby()


func _get_seat_info() -> Array:
	return _seats.map(func(seat: Seat): return { "name": seat.name, "is_bot": seat.token.is_empty() })


func _get_race_for(seat: int) -> Dictionary:
	return { "level": _level, "seats": _get_seat_info(), "you": seat, "moves": _moves }


func _find_seat(token: String) -> int:
	if token.is_empty():
		return -1
	return _seats.find_custom(func(seat: Seat): return seat.token == token)


func _find_player(token: String) -> Player:
	for player in _players:
		if player.token == token:
			return player
	return null


## Called by the Map when the race is ready
func attach_race(game: RaceGame) -> void:
	_game = game
	game.turn_started.connect(_on_turn_started)
	game.move_started.connect(_on_move_started)
	game.move_finished.connect(_on_move_finished)
	game.simulating_finish_started.connect(func(): _send_to_racers(["sim"]))
	game.race_finished.connect(_on_race_finished)
	for i in game.cars.size():
		var car := game.cars[i]
		car.crashed.connect(func(): _send_to_racers(["crash", i]))
		car.missed_checkpoint.connect(func(): _send_to_racers(["missed", i]))
		var bot := BotDriver.new()
		bot.difficulty = AUTOPILOT_DIFFICULTY
		bot.setup(car)
		_seats[i].autopilot = bot
		# players who left while the race was loading
		if _seats[i].token.is_empty() and car.control_type != Car.Controller.AI:
			_make_ai(i)


func _get_turn_message() -> Array:
	return ["turn", _game.turn, _turn_time if _is_waiting_for_player else 0.0]


func _on_turn_started(car: Car) -> void:
	_is_waiting_for_player = car.control_type == Car.Controller.REMOTE
	var seat := _seats[_game.cars.find(car)]
	_turn_time = AWAY_TURN_TIME if seat.away_since else TURN_TIME
	_send_to_racers(_get_turn_message())


func _on_move(player: Player, turn: int, input: Vector2i) -> void:
	if not _is_racing or not _is_waiting_for_player or not is_instance_valid(_game) or turn != _game.turn:
		return
	if _find_seat(player.token) != _game.cars.find(_game.get_car_this_turn()):
		return
	_is_waiting_for_player = false
	_game.input_move(input.clamp(Vector2i(-1, -1), Vector2i(1, 1)))


func _on_move_started(car: Car, input: Vector2i) -> void:
	_send_to_racers(["move", _game.turn, input])


func _on_move_finished(move: Dictionary) -> void:
	_moves.append(move)
	_send_to_racers(["done", move])


func _process_race(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for i in _seats.size():
		if _seats[i].away_since and now - _seats[i].away_since > AWAY_TIMEOUT * 1000.0:
			_give_to_bot(i)
	if not _is_racing or not is_instance_valid(_game):
		return
	if _is_waiting_for_player:
		_turn_time -= delta
		if _turn_time <= 0.0:
			_play_autopilot()


func _play_autopilot() -> void:
	_is_waiting_for_player = false
	var game := _game
	var turn := game.turn
	var input: Vector2i = await _seats[game.cars.find(game.get_car_this_turn())].autopilot.play_turn()
	if is_instance_valid(game) and game == _game and game.turn == turn and _is_racing:
		game.input_move(input)


## For players who are not coming back
func _give_to_bot(seat: int) -> void:
	_seats[seat].token = ""
	_seats[seat].away_since = 0
	if _seats.all(func(s: Seat): return s.token.is_empty()):
		_log('everyone left the race')
		_end_race()
		return
	if is_instance_valid(_game):
		_make_ai(seat)


func _make_ai(seat: int) -> void:
	var car := _game.cars[seat]
	car.ai = _seats[seat].autopilot
	car.control_type = Car.Controller.AI
	if _is_waiting_for_player and _game.get_car_this_turn() == car:
		_play_autopilot()
	_game.check_players_finished()


func _on_race_finished(winner: Car, standings: Array[Car], _tournament: Dictionary) -> void:
	_log('%s won' % winner.pilot_name)
	var game := _game
	# the winning move is still being made
	if game.get_car_this_turn().is_moving:
		await game.move_finished
	if game != _game:
		return
	var order: Array = standings.map(func(car: Car): return _game.cars.find(car))
	_send_to_racers(["finish", order])
	# let the ones who had to wait race next
	var racers: Array[Player] = _players.filter(func(p: Player): return _find_seat(p.token) >= 0)
	var waiting: Array[Player] = _players.filter(func(p: Player): return _find_seat(p.token) < 0)
	if not waiting.is_empty():
		_players = waiting + racers
	_end_race()


func _end_race() -> void:
	_is_racing = false
	_is_waiting_for_player = false
	_game = null
	_seats.clear()
	_moves.clear()
	Game.reset_time()
	get_tree().change_scene_to_file.call_deferred(SERVER_SCENE)
	_send_lobby()
