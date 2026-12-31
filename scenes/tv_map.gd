class_name TvMap
extends Control

## Main scene of Vector TV. Waits for a phone running Vector, then shows the whole track of its race.
## TvScreen also uses it to draw on a second display of the phone, without any network.
## Nothing is played here: the cars are moved to where the phone says, like in a replay.

const BAR_HEIGHT: float = 110.0
const MARGIN: float = 16.0
const RING_RADIUS: float = 20.0
const NAME_SIZE: int = 28
const PING_INTERVAL: float = 1.0
## Long enough to keep the map while the phone is locked for a moment
const SILENCE_TIMEOUT: float = 60.0
const MAX_CARS: int = 8
## Moves the cars smoothly between the states, which come 20 times per second
const SMOOTHING: float = 18.0
const CAR_SCENE: PackedScene = preload("res://scenes/car.tscn")

@onready var camera: Camera2D = $Camera
@onready var world: Control = $World
@onready var cars_parent: Control = %Cars
@onready var waiting: Control = %Waiting
@onready var message_label: Label = %MessageLabel
@onready var address_label: Label = %AddressLabel
@onready var race_ui: Control = %RaceUI
@onready var markers: Control = %Markers
@onready var title_label: Label = %TitleLabel
@onready var bar: HBoxContainer = %Bar

## Set before adding it to the tree: this runs on the phone and TvScreen calls apply_state
var is_second_display: bool = false

var _udp := PacketPeerUDP.new()
var _server := TCPServer.new()
var _tcp: StreamPeerTCP
var _packets: PacketPeerStream
var _ping_time: float = 0.0
var _silence_time: float = 0.0
var _address_time: float = 0.0

var _level_id: String = ""
var _max_laps: int = 0
var _track: Track
var _cars: Array[Car] = []
var _targets: Array[Vector2] = []
var _labels: Array[Label] = []


func _ready() -> void:
	if not is_second_display:
		TvLink.set_enabled(false) # this is the TV, don't search for another one
		_listen()
	markers.draw.connect(_draw_markers)
	get_viewport().size_changed.connect(_fit_track)
	_show_waiting()


func _listen() -> void:
	var udp_error := _udp.bind(TvLink.PORT)
	var tcp_error := _server.listen(TvLink.PORT)
	if udp_error or tcp_error:
		push_warning('could not listen: %s, %s' % [error_string(udp_error), error_string(tcp_error)])


func _show_waiting(message: String = "Open Vector on your phone and turn on TV MAP") -> void:
	_clear_race()
	message_label.text = message
	address_label.visible = _tcp == null and not is_second_display
	waiting.visible = true
	race_ui.visible = false
	world.visible = false


func _process(delta: float) -> void:
	if not is_second_display:
		_answer_searches()
		_accept_phone()
	if _tcp:
		_receive(delta)
	_address_time -= delta
	if waiting.visible and _address_time <= 0.0:
		_address_time = 3.0
		var addresses := TvLink.get_local_addresses()
		address_label.text = "TV address: %s" % ", ".join(addresses) if addresses else "This TV does not seem to be on a home network"
	for i in _cars.size():
		_cars[i].position = _cars[i].position.lerp(_targets[i], 1.0 - exp(-SMOOTHING * delta))
	if race_ui.visible:
		markers.queue_redraw()


func _answer_searches() -> void:
	while _udp.get_available_packet_count() > 0:
		if _udp.get_packet().get_string_from_utf8() == TvLink.QUESTION:
			_udp.set_dest_address(_udp.get_packet_ip(), _udp.get_packet_port())
			_udp.put_packet(TvLink.ANSWER.to_utf8_buffer())


## The newest phone wins, so one that lost its connection can always come back
func _accept_phone() -> void:
	if not _server.is_connection_available():
		return
	_drop_phone()
	_tcp = _server.take_connection()
	_tcp.set_no_delay(true)
	_packets = PacketPeerStream.new()
	_packets.stream_peer = _tcp
	_ping_time = 0.0
	_silence_time = 0.0
	print('phone connected')


func _drop_phone() -> void:
	if _tcp:
		_tcp.disconnect_from_host()
		print('phone disconnected')
	_tcp = null
	_packets = null


func _receive(delta: float) -> void:
	_tcp.poll()
	_silence_time += delta
	# Only the newest state matters, but every sound. Packets that arrived before the phone left still count
	var newest: Dictionary = {}
	var sounds: Array = []
	while _packets.get_available_packet_count() > 0:
		var state: Variant = bytes_to_var(_packets.get_packet())
		if state is Dictionary:
			newest = state
			sounds.append_array(state.get("sounds", []))
	if newest:
		_silence_time = 0.0
		apply_state(newest)
		for sound: Array in sounds:
			_play_sound(sound)
	if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED or _silence_time > SILENCE_TIMEOUT:
		_drop_phone()
		_show_waiting()
		return
	_ping_time -= delta
	if _ping_time <= 0.0:
		_ping_time = PING_INTERVAL
		_tcp.put_partial_data(PackedByteArray([TvLink.PING_WITH_SOUND]))


## Shows a state made by TvLink.get_state
func apply_state(state: Dictionary) -> void:
	if state.get("protocol") != TvLink.PROTOCOL:
		_show_waiting("The phone and the TV have different versions of Vector. Install the same one on both")
		return
	var level_id: String = str(state.get("level", ""))
	if level_id.is_empty():
		if _level_id or not waiting.visible or message_label.text != "Connected. Start a race on your phone":
			_show_waiting("Connected. Start a race on your phone")
		return
	var car_states: Array = state.get("cars", [])
	if level_id != _level_id or car_states.size() != _cars.size():
		if not _start_race(level_id, car_states):
			return
	_max_laps = int(state.get("max_laps", 0))
	for i in _cars.size():
		_apply_car_state(i, car_states[i])


## Plays a sound sent by TvLink: [car index, move length, turn], or only the car index for a crash
func _play_sound(sound: Array) -> void:
	var i: int = sound[0]
	if i < 0 or i >= _cars.size():
		return
	if sound.size() == 3:
		_cars[i].play_replay_move_audio(sound[1], sound[2])
	else:
		_cars[i].play_replay_crash_audio()


func _start_race(level_id: String, car_states: Array) -> bool:
	var level: Dictionary = {}
	for l in Game.LEVELS:
		if l["id"] == level_id:
			level = l
	if level.is_empty() or car_states.size() > MAX_CARS:
		_show_waiting("This TV doesn't know that track. Install the same version of Vector on both")
		return false
	_clear_race()
	_level_id = level_id
	_track = (load(level["track_scene"]) as PackedScene).instantiate()
	world.add_child(_track)
	world.move_child(_track, 0)
	title_label.text = str(level["name"]).to_upper()

	for car_state: Dictionary in car_states:
		var car: Car = CAR_SCENE.instantiate()
		car.color = car_state["color"]
		car.position = car_state["position"]
		cars_parent.add_child(car)
		# it only looks like a car, it must not crash into anything
		car.set_replay_physics_enabled(false)
		car.set_audio_heard_everywhere()
		car.selection_sprite.visible = false
		_cars.append(car)
		_targets.append(car.position)
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 36)
		label.add_theme_color_override("font_color", car.color.lightened(0.3))
		label.size_flags_vertical = Control.SIZE_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		bar.add_child(label)
		_labels.append(label)
	waiting.visible = false
	race_ui.visible = true
	world.visible = true
	_fit_track()
	return true


func _clear_race() -> void:
	_level_id = ""
	for car in _cars:
		car.car_history.queue_free()
		car.car_shadows.queue_free()
		car.queue_free()
	for label in _labels:
		label.queue_free()
	_cars.clear()
	_targets.clear()
	_labels.clear()
	if _track:
		_track.queue_free()
		_track = null


func _apply_car_state(i: int, state: Dictionary) -> void:
	var car: Car = _cars[i]
	_targets[i] = state["position"]
	car.modulate = state["modulate"]
	car.pilot_name = state["name"]
	car.laps = state["laps"]
	car.race_pos = state["race_pos"]
	car.is_finished = state["is_finished"]
	var history: Array[Vector2i] = []
	history.assign(state["history"])
	if history != car.history or car.grid_pos != state["grid_pos"] or car.svector != state["svector"]:
		car.history = history
		car.grid_pos = state["grid_pos"]
		car.svector = state["svector"]
		car.update_draw()
	if car.is_my_turn != state["is_choosing"]:
		car.is_my_turn = state["is_choosing"]
		if car.is_my_turn:
			car.car_history.show_dots()
		else:
			car.car_history.hide_dots()

	var progress: String = "FINISHED" if car.is_finished else "%d/%d" % [clampi(car.laps, 0, _max_laps), _max_laps]
	# the speed is written like in the phone's standings
	_labels[i].text = "%d. %s\n%s  %s" % [car.race_pos, car.pilot_name, car.svector, progress]
	# the title is the first child of the bar
	bar.move_child(_labels[i], clampi(car.race_pos, 1, _labels.size()))


func _fit_track() -> void:
	if not _track:
		return
	var view := get_viewport_rect().size
	var bounds := _track.get_road_bounds()
	var area := Rect2(MARGIN, BAR_HEIGHT + MARGIN, view.x - MARGIN * 2.0, view.y - BAR_HEIGHT - MARGIN * 2.0)
	var fit: float = minf(area.size.x / bounds.size.x, area.size.y / bounds.size.y)
	camera.zoom = Vector2(fit, fit)
	camera.position = bounds.get_center() - (area.get_center() - view * 0.5) / fit


## Cars are only a few pixels wide at this zoom, so a ring, a name and the speed make them easy to follow
func _draw_markers() -> void:
	var texts: Array[Rect2] = []
	# The player goes first, so it is the one that keeps its texts when cars are close together
	for i in range(_cars.size() - 1, -1, -1):
		var car: Car = _cars[i]
		var pos: Vector2 = car.get_global_transform_with_canvas().origin
		var color: Color = car.color.lightened(0.3)
		markers.draw_arc(pos, RING_RADIUS, 0, TAU, 32, Color(0, 0, 0, 0.8), 8.0, true)
		markers.draw_arc(pos, RING_RADIUS, 0, TAU, 32, color, 4.0, true)
		_draw_text(car.pilot_name, pos - Vector2(0, RING_RADIUS + 8.0), color, texts)
		_draw_text(str(car.svector), pos + Vector2(0, RING_RADIUS + NAME_SIZE), color, texts)


## Draws a centered text, unless it would cover one of the others
func _draw_text(text: String, pos: Vector2, color: Color, others: Array[Rect2]) -> void:
	var font: Font = markers.get_theme_default_font()
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE)
	pos.x -= text_size.x * 0.5
	var rect := Rect2(pos - Vector2(0, text_size.y), text_size)
	if others.any(func(other: Rect2) -> bool: return other.intersects(rect)):
		return
	others.append(rect)
	markers.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, 8, Color(0, 0, 0, 0.9))
	markers.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE, color)
