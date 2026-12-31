## TvLink autoload finds Vector TV on the local network and sends it the race, so it can show the whole track.
## The TV side is scenes/tv_map.gd. It only listens, this side does the searching.
extends Node

signal status_changed

## Change it when the state sent to the TV changes, so an old version on the TV doesn't get it wrong
const PROTOCOL: int = 1
## UDP for finding the TV and TCP for sending it the race
const PORT: int = 45871
const QUESTION: String = "VECTOR-TV?"
const ANSWER: String = "VECTOR-TV!"

const SEARCH_INTERVAL: float = 4.0
const SEARCHES_PER_FRAME: int = 16
const CONNECT_TIMEOUT: float = 4.0
## The TV sends a byte every second
const SILENCE_TIMEOUT: float = 5.0
const SEND_INTERVAL: float = 0.05
const SEND_INTERVAL_IDLE: float = 1.0
## The arrows older than this are fully faded, see CarHistory
const MAX_HISTORY: int = 32
## The byte sent by a TV that can play the race sounds. Version 1.18 sends 1 and is silent
const PING_WITH_SOUND: int = 2
const MAX_SOUNDS: int = 16

## short text about the TV, for the settings button
var status: String = "OFF":
	set(value):
		if value != status:
			status = value
			print('tv map: %s' % value)
			status_changed.emit()

var _race: RaceGame
var _udp: PacketPeerUDP
var _tcp: StreamPeerTCP
var _is_connected: bool = false
var _addresses: Array[String] = []
var _searches_done: int = 0
var _search_time: float = 0.0
var _wait_time: float = 0.0
var _send_time: float = 0.0
var _outgoing := PackedByteArray()
## Sounds since the last state sent: [car index, move length, turn], a crash only has the car index
var _sounds: Array[Array] = []
## The TV plays the race sounds, this device stays silent so they are not heard twice
var _is_sound_on_tv: bool = false:
	set(value):
		if value != _is_sound_on_tv:
			_is_sound_on_tv = value
			AudioServer.set_bus_mute(0, value)
			_sounds.clear()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_enabled(Config.tv_map and is_supported())


## Browsers can't open sockets
func is_supported() -> bool:
	return not OS.has_feature("web")


func set_enabled(is_enabled: bool) -> void:
	_disconnect()
	_udp = null
	set_process(is_enabled)
	if is_enabled:
		status = "SEARCHING"
		_searches_done = 0
	else:
		status = "OFF"


## Called by the Map when a race begins
func start_race(race: RaceGame) -> void:
	_race = race
	_send_time = 0.0
	_sounds.clear()


## Called by the Map when its race is removed
func end_race(race: RaceGame) -> void:
	if _race == race:
		_race = null
		_sounds.clear()


## Called by a Car when it plays its own sound
func add_move_sound(car: Car, length: float, turn: int) -> void:
	_add_sound(car, [length, turn])


func add_crash_sound(car: Car) -> void:
	_add_sound(car, [])


func _add_sound(car: Car, sound: Array) -> void:
	if _is_sound_on_tv and _race and _sounds.size() < MAX_SOUNDS:
		_sounds.append([_race.cars.find(car)] + sound)


func _process(delta: float) -> void:
	# after the phone was locked the first frame can be very long, the TV had no chance to answer in it
	delta = minf(delta, 0.1)
	if _tcp:
		_process_connection(delta)
	else:
		_process_search(delta)


## Asks every address of the local network instead of broadcasting. Many routers and Android devices
## drop broadcasts on Wi-Fi, and with a VPN on they can leave through the wrong network
func _process_search(delta: float) -> void:
	if not _udp:
		_udp = PacketPeerUDP.new()
		_udp.set_broadcast_enabled(true)
		var error := _udp.bind(0)
		if error:
			push_warning('could not open a socket: %s' % error_string(error))
			_udp = null
			set_process(false)
			status = "NO NETWORK"
			return
		_addresses.clear()
		_search_time = 0.0

	_search_time -= delta
	if _addresses.is_empty() and _search_time <= 0.0:
		_search_time = SEARCH_INTERVAL
		_addresses = get_search_addresses()
		if _searches_done >= 2:
			status = "NO TV FOUND"
		_searches_done += 1
	for i in mini(SEARCHES_PER_FRAME, _addresses.size()):
		var address: String = _addresses.pop_back()
		_udp.set_dest_address(address, PORT)
		_udp.put_packet(QUESTION.to_utf8_buffer())

	while _udp.get_available_packet_count() > 0:
		var answer := _udp.get_packet().get_string_from_utf8()
		if answer.begins_with(ANSWER):
			_connect_to(_udp.get_packet_ip())
			return


## All addresses next to this device's own ones, only in home networks
static func get_search_addresses() -> Array[String]:
	var addresses: Array[String] = []
	for own in get_local_addresses():
		var prefix: String = own.substr(0, own.rfind(".") + 1)
		for i in range(1, 255):
			var address: String = prefix + str(i)
			if not addresses.has(address):
				addresses.append(address)
	addresses.append("255.255.255.255")
	return addresses


## This device's addresses in home networks. Leaves out VPNs like Tailscale (100.x) and mobile data
static func get_local_addresses() -> Array[String]:
	var addresses: Array[String] = []
	for address in IP.get_local_addresses():
		var parts := address.split(".")
		if parts.size() != 4:
			continue
		var second := int(parts[1])
		if parts[0] == "192" and second == 168 or parts[0] == "10" or parts[0] == "172" and second >= 16 and second < 32:
			addresses.append(address)
	return addresses


func _connect_to(address: String) -> void:
	print('tv map: found a TV')
	_udp = null
	_is_connected = false
	_wait_time = 0.0
	_tcp = StreamPeerTCP.new()
	if _tcp.connect_to_host(address, PORT) != OK:
		_disconnect()


func _process_connection(delta: float) -> void:
	_tcp.poll()
	_wait_time += delta
	match _tcp.get_status():
		StreamPeerTCP.STATUS_CONNECTING:
			if _wait_time > CONNECT_TIMEOUT:
				_disconnect()
		StreamPeerTCP.STATUS_CONNECTED:
			if not _is_connected:
				_is_connected = true
				_wait_time = 0.0
				_send_time = 0.0
				_tcp.set_no_delay(true)
				status = "CONNECTED"
			var received := _tcp.get_available_bytes()
			if received > 0:
				var pings: PackedByteArray = _tcp.get_partial_data(received)[1]
				_is_sound_on_tv = pings.has(PING_WITH_SOUND)
				_wait_time = 0.0
			elif _wait_time > SILENCE_TIMEOUT:
				_disconnect()
				return
			_send(delta)
		_:
			_disconnect()


func _disconnect() -> void:
	if _tcp:
		_tcp.disconnect_from_host()
	_tcp = null
	_outgoing.clear()
	_is_sound_on_tv = false
	if _is_connected:
		_searches_done = 0
		status = "SEARCHING"
	_is_connected = false


## Never waits for the TV: while the last state is not fully sent, newer ones are skipped
func _send(delta: float) -> void:
	_send_time -= delta
	if _outgoing.is_empty() and _send_time <= 0.0:
		_send_time = SEND_INTERVAL if _race else SEND_INTERVAL_IDLE
		var state := get_state(_race)
		state["sounds"] = _sounds
		var data := var_to_bytes(state)
		_sounds.clear()
		_outgoing.resize(4)
		_outgoing.encode_u32(0, data.size())
		_outgoing.append_array(data)
	if _outgoing.is_empty():
		return
	var result: Array = _tcp.put_partial_data(_outgoing)
	if result[0] != OK:
		_disconnect()
		return
	_outgoing = _outgoing.slice(int(result[1]))


## Everything the TV needs to draw the race, see TvMap.apply_state
static func get_state(race: RaceGame) -> Dictionary:
	var state: Dictionary = { "protocol": PROTOCOL, "level": "" }
	if not race:
		return state
	state["level"] = Game.get_current_level()["id"]
	state["max_laps"] = race.track.max_laps
	var cars: Array[Dictionary] = []
	for car in race.cars:
		cars.append({
			"name": car.pilot_name,
			"color": car.color,
			"position": car.position,
			"modulate": car.modulate,
			"grid_pos": car.grid_pos,
			"svector": car.svector,
			"history": car.history.slice(-MAX_HISTORY),
			"laps": car.laps,
			"race_pos": race.find_car_position(car),
			"is_finished": car.is_finished,
			"is_choosing": car.is_my_turn and not car.is_moving and not race.is_replaying and not race.race_over,
		})
	state["cars"] = cars
	return state
