extends Control

@export var game: RaceGame
@export var cam: RaceCam

@onready var button_center = %ButtonCenter
@onready var button_follow: ButtonSwitch = %ButtonFollow
@onready var panel_following = %PanelFollowing
@onready var track_info_label: Label = %TrackInfoLabel
@onready var pad_hint_label: Label = %PadHintLabel
@onready var status_banner: Label = %StatusBanner
@onready var build_date_label: Label = %BuildDateLabel
@onready var button_gear: Button = %ButtonGear
@onready var minimap: Minimap = %Minimap

@onready var pause_overlay: Control = %PauseOverlay
@onready var pause_sub_label: Label = %PauseSubLabel
@onready var button_resume: Button = %ButtonResume
@onready var button_pause_restart: Button = %ButtonPauseRestart
@onready var button_pause_quit: Button = %ButtonPauseQuit

@onready var winner_overlay: Control = %WinnerOverlay
@onready var winner_panel: PanelContainer = %WinnerPanel
@onready var winner_kicker_label: Label = %KickerLabel
@onready var winner_title_label: Label = %WinnerTitleLabel
@onready var winner_sub_label: Label = %WinnerSubLabel
@onready var standings_box: VBoxContainer = %StandingsBox
@onready var tournament_section: PanelContainer = %TournamentSection
@onready var tournament_standings_box: VBoxContainer = %TournamentStandingsBox
@onready var button_next_level: Button = %ButtonNextLevel
@onready var button_watch_replay: Button = %ButtonWatchReplay
@onready var button_race_again: Button = %ButtonRaceAgain
@onready var button_win_levels: Button = %ButtonWinLevels
@onready var button_win_menu: Button = %ButtonWinMenu

@onready var cam_control: Control = $CamControl
@onready var replay_bar: PanelContainer = %ReplayBar
@onready var replay_slider: HSlider = %ReplaySlider
@onready var replay_round_label: Label = %ReplayRoundLabel
@onready var button_replay_restart: Button = %ButtonReplayRestart
@onready var button_replay_prev: Button = %ButtonReplayPrev
@onready var button_replay_play: Button = %ButtonReplayPlay
@onready var button_replay_next: Button = %ButtonReplayNext
@onready var button_replay_speed: Button = %ButtonReplaySpeed
@onready var button_replay_cam: Button = %ButtonReplayCam
@onready var button_replay_exit: Button = %ButtonReplayExit

var score_labels: Array[Label]
var _notice_seq: int = 0
## Until when a notice stays over the turn text of online races
var _online_notice_time: int = 0
var _updating_replay_slider: bool = false

const CAR_COLORS: Dictionary = {
	"Car": Color(0.9, 0.2, 0.2, 1.0),
	"Car2": Color(0.0509804, 0.639216, 0.443137, 1.0),
	"Car3": Color(0.75, 0.5025, 0.67575, 1.0),
	"Car4": Color(0.541176, 0.172549, 0.960784, 1.0),
}


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	build_date_label.text = Game.BUILD_DATE
	var lvl := Game.get_current_level()
	var max_laps: int = game.track.max_laps if (game and game.track) else int(lvl.get("max_laps", 2))
	if Game.mode == Game.Mode.TOURNAMENT:
		track_info_label.text = "TOURNAMENT %d/%d  |  %s  |  %d LAPS" % [
			lvl["number"], Game.LEVELS.size(), lvl["name"], max_laps
		]
		pause_sub_label.text = "Tournament Race %d/%d - %s" % [lvl["number"], Game.LEVELS.size(), lvl["name"]]
	elif Game.mode == Game.Mode.ONLINE:
		track_info_label.text = "ONLINE  |  %02d. %s  |  %d LAPS" % [lvl["number"], lvl["name"], max_laps]
		pause_sub_label.text = "The race goes on - %s" % lvl["name"]
		button_pause_restart.visible = false
		button_pause_quit.text = "LEAVE RACE"
	else:
		track_info_label.text = "%02d. %s  |  %d LAPS" % [lvl["number"], lvl["name"], max_laps]
		pause_sub_label.text = "Practice - %02d. %s" % [lvl["number"], lvl["name"]]

	status_banner.visible = false
	pause_overlay.visible = false
	winner_overlay.visible = false
	replay_bar.visible = false

	minimap.setup(game, cam, lvl)
	register_signals()
	build_score_labels()
	button_follow.update_state(Config.follow_mode)
	update_follow_indicator()
	update_pad_hint()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		toggle_pause()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventJoypadButton or not event.pressed:
		return
	var is_menu_open: bool = pause_overlay.visible or game.is_replaying
	if event.button_index == JOY_BUTTON_START or (event.button_index == JOY_BUTTON_B and is_menu_open):
		toggle_pause()


## The button a controller starts on, null while racing. Called by Gamepad
func get_pad_focus() -> Control:
	if pause_overlay.visible:
		return button_resume
	if winner_overlay.visible:
		return button_next_level if button_next_level.visible else button_race_again
	if replay_bar.visible:
		return button_replay_play
	return null


func update_pad_hint() -> void:
	pad_hint_label.visible = Gamepad.is_used and not game.is_simulating_finish and not game.race_over
	if pad_hint_label.visible:
		pad_hint_label.text = Gamepad.get_race_hint()


func register_signals():
	button_follow.pressed.connect(_on_button_follow_pressed)
	button_gear.pressed.connect(toggle_pause)
	button_resume.pressed.connect(_on_resume_pressed)
	button_pause_restart.pressed.connect(Game.restart_level)
	button_pause_quit.pressed.connect(Game.go_to_main_menu)
	button_next_level.pressed.connect(_on_primary_win_action)
	button_watch_replay.pressed.connect(_on_watch_replay_pressed)
	button_race_again.pressed.connect(Game.restart_level)
	button_win_levels.pressed.connect(Game.go_to_level_select)
	button_win_menu.pressed.connect(Game.go_to_main_menu)
	button_replay_restart.pressed.connect(_on_replay_restart_pressed)
	button_replay_prev.pressed.connect(_on_replay_prev_pressed)
	button_replay_play.pressed.connect(_on_replay_play_pressed)
	button_replay_next.pressed.connect(_on_replay_next_pressed)
	button_replay_speed.pressed.connect(_on_replay_speed_pressed)
	button_replay_cam.pressed.connect(_on_replay_cam_pressed)
	button_replay_exit.pressed.connect(_on_replay_exit_pressed)
	Gamepad.used_changed.connect(update_pad_hint)
	replay_slider.value_changed.connect(_on_replay_slider_changed)
	if game:
		game.update_ui.connect(on_ui_update_requested)
		game.simulating_finish_started.connect(_on_simulating_finish_started)
		game.checkpoint_missed_notice.connect(_on_checkpoint_missed)
		game.race_finished.connect(_on_race_finished)
		game.replay_started.connect(_on_replay_started)
		game.replay_ended.connect(_on_replay_ended)
		game.replay_updated.connect(_on_replay_updated)


func toggle_pause() -> void:
	if game and game.is_replaying:
		game.stop_replay()
		return
	if winner_overlay.visible:
		return
	var next_paused := not pause_overlay.visible
	pause_overlay.visible = next_paused
	_set_paused(next_paused)
	Gamepad.focus(get_pad_focus())


func _on_resume_pressed() -> void:
	pause_overlay.visible = false
	_set_paused(false)


## Online races go on while the menu is open
func _set_paused(is_paused: bool) -> void:
	game.is_menu_open = is_paused
	get_tree().paused = is_paused and Game.mode != Game.Mode.ONLINE


func _process(_delta: float) -> void:
	if game and game.online_race and _online_notice_time <= Time.get_ticks_msec():
		_update_online_banner()


func _update_online_banner() -> void:
	var text: String = ""
	if Online.state == Online.State.RECONNECTING:
		text = Online.status
	elif game.race_over:
		pass
	elif game.is_simulating_finish:
		text = "SIMULATING REMAINING AI FOR FINAL STANDINGS..."
	elif game.online_race.turn_time > 0.0 and game.turn_is_open():
		var car := game.get_car_this_turn()
		var seconds := ceili(game.online_race.turn_time)
		if car.control_type == Car.Controller.LOCAL:
			text = "YOUR TURN  %d" % seconds
		else:
			text = "WAITING FOR %s  %d" % [car.pilot_name.to_upper(), seconds]
	status_banner.visible = not text.is_empty()
	status_banner.text = text


func _on_simulating_finish_started() -> void:
	status_banner.text = "SIMULATING REMAINING AI FOR FINAL STANDINGS..."
	status_banner.visible = true
	update_pad_hint()


func _on_checkpoint_missed(_car: Car) -> void:
	_notice_seq += 1
	_online_notice_time = Time.get_ticks_msec() + 2800
	var my_seq := _notice_seq
	status_banner.text = "FOLLOW THE ROAD ARROWS THROUGH THE CROSSING!"
	status_banner.visible = true
	await get_tree().create_timer(2.8, true, false, true).timeout
	if _notice_seq == my_seq and game and not game.is_simulating_finish:
		_refresh_tournament_finish_banner()


func _refresh_tournament_finish_banner() -> void:
	if not game or game.race_over or game.is_simulating_finish:
		return
	if Game.mode == Game.Mode.TOURNAMENT and game.finish_order.size() >= 1:
		var w_car: Car = game.finish_order[0]
		var diff: int = maxi(0, game.get_current_round() - game.get_winner_finish_round())
		var avail_pts: int = maxi(0, Game.TOURNAMENT_RUNNER_BASE_POINTS - diff)
		status_banner.text = "%s WON! CROSS THIS ROUND FOR +%d PTS" % [w_car.pilot_name.to_upper(), avail_pts]
		status_banner.visible = true
	else:
		status_banner.visible = false


func build_score_labels():
	var label: Label = $Score/VBox/Label
	for i in game.cars.size():
		var car: Car = game.cars[i]
		if not car: continue
		var new_label: Label = label.duplicate()
		score_labels.append(new_label)
		$Score/VBox.add_child(new_label)
		var settings: LabelSettings = new_label.label_settings.duplicate()
		new_label.label_settings = settings
		settings.font_color = car.color
		settings.font_color.v *= 1.1
		settings.outline_color = car.color
		settings.outline_color.v = 0.1
		settings.outline_color.a = 0.8
		update_car_score(i)
	label.queue_free()


func update_follow_indicator():
	panel_following.visible = Config.follow_mode != Config.FOLLOW.NONE


func on_ui_update_requested():
	for i in game.cars.size():
		var car: Car = game.cars[i]
		if not car: continue
		update_car_score(i)
	if not game.is_simulating_finish and not game.race_over:
		if Game.mode == Game.Mode.TOURNAMENT and game.finish_order.size() >= 1:
			_refresh_tournament_finish_banner()


func update_car_score(i: int):
	var label: Label = score_labels[i]
	var car: Car = game.cars[i]
	var pos: int = game.find_car_position(car)
	var max_laps: int = game.track.max_laps if game.track else 2
	var display_name: String = "%s (You)" % car.pilot_name if car.control_type == Car.Controller.LOCAL else car.pilot_name
	if car.is_finished:
		label.text = '%d. %s  FINISHED' % [pos, display_name]
	else:
		label.text = '%d. %s %s: %d/%d' % [pos, display_name, car.svector, clampi(car.laps, 0, max_laps), max_laps]
	label.get_parent().move_child(label, car.race_pos - 1)


func _on_primary_win_action() -> void:
	if Game.mode == Game.Mode.ONLINE:
		Game.go_to_online_menu()
	elif Game.mode == Game.Mode.TOURNAMENT and not Game.tournament_active:
		Game.start_new_tournament()
	else:
		Game.next_level()


func _on_race_finished(winner: Car, standings: Array[Car], tournament_summary: Dictionary) -> void:
	status_banner.visible = false
	pause_overlay.visible = false
	get_tree().paused = false

	var lvl := Game.get_current_level()
	var max_laps: int = game.track.max_laps if game.track else 2
	var is_tournament: bool = Game.mode == Game.Mode.TOURNAMENT and not tournament_summary.is_empty()
	var is_final_race: bool = is_tournament and bool(tournament_summary.get("is_final", false))

	var accent: Color = winner.color.lightened(0.2)
	var headline: String = "YOU WIN!" if winner.control_type == Car.Controller.LOCAL else "%s WINS!" % winner.pilot_name.to_upper()

	if is_final_race:
		var t_rows := Game.get_sorted_tournament_standings()
		var champ_name: String = t_rows[0]["name"]
		var champ_col: Color = CAR_COLORS.get(champ_name, Color.WHITE).lightened(0.22)
		accent = champ_col
		winner_kicker_label.text = "TOURNAMENT COMPLETE"
		headline = "TOURNAMENT CHAMPION: YOU!" if champ_name == "Car4" else "TOURNAMENT CHAMPION: %s!" % Game.get_pilot_name(champ_name).to_upper()
	elif is_tournament:
		winner_kicker_label.text = "TOURNAMENT RACE %d OF %d" % [int(tournament_summary["race_number"]), int(tournament_summary["total_races"])]
	else:
		winner_kicker_label.text = "RACE COMPLETE"

	winner_panel.custom_minimum_size = Vector2(1620, 0) if is_tournament else Vector2(1380, 0)

	var panel_style: StyleBoxFlat = winner_panel.get_theme_stylebox("panel").duplicate()
	panel_style.border_color = accent
	panel_style.shadow_color = Color(accent.r, accent.g, accent.b, 0.45)
	winner_panel.add_theme_stylebox_override("panel", panel_style)

	var title_settings: LabelSettings = winner_title_label.label_settings.duplicate()
	title_settings.font_color = accent
	title_settings.font_size = 78 if is_final_race else 96
	winner_title_label.label_settings = title_settings
	winner_title_label.text = headline

	var win_rd: int = game.get_winner_finish_round()
	if win_rd >= 0:
		winner_sub_label.text = "%02d. %s  -  %d Laps  (Won Round %d)" % [lvl["number"], lvl["name"], max_laps, win_rd + 1]
	else:
		var rounds: int = maxi(1, int(ceil(float(game.turn + 1) / float(maxi(1, game.cars.size())))))
		var round_word: String = "round" if rounds == 1 else "rounds"
		winner_sub_label.text = "%02d. %s  -  %d Laps (%d %s)" % [lvl["number"], lvl["name"], max_laps, rounds, round_word]

	# Populate true finish-order race standings (large mobile-friendly typography)
	for child in standings_box.get_children():
		child.queue_free()

	var race_pts: Dictionary = tournament_summary.get("race_points", {})
	var f_rounds: Dictionary = tournament_summary.get("finish_rounds", {})
	var w_round: int = int(tournament_summary.get("winner_round", maxi(0, win_rd)))
	var ordinals: Array[String] = ["1ST", "2ND", "3RD", "4TH"]
	for rank_idx in range(standings.size()):
		var car: Car = standings[rank_idx]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)

		var name_lbl := Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tag: String = " (YOU)" if car.control_type == Car.Controller.LOCAL else ""
		name_lbl.text = "%d. %s%s" % [rank_idx + 1, car.pilot_name, tag]
		var ns := LabelSettings.new()
		ns.font_size = 48 if rank_idx == 0 else 44
		ns.font_color = car.color.lightened(0.25)
		ns.outline_size = 7
		ns.outline_color = Color(0, 0, 0, 0.94)
		name_lbl.label_settings = ns
		row.add_child(name_lbl)

		var stat_lbl := Label.new()
		var cname := String(car.name)
		if is_tournament:
			var pts_val: int = int(race_pts.get(cname, 0))
			if rank_idx == 0:
				stat_lbl.text = "RD %d  +%d" % [w_round + 1, pts_val]
			elif f_rounds.has(cname):
				var diff: int = maxi(0, int(f_rounds[cname]) - w_round)
				var rd_tag: String = "SAME RD" if diff == 0 else ("+1 RD" if diff == 1 else "+%d RDS" % diff)
				stat_lbl.text = "%s  +%d" % [rd_tag, pts_val]
			else:
				stat_lbl.text = "DNF  +0"
		else:
			stat_lbl.text = ordinals[mini(rank_idx, 3)]
		var ss := LabelSettings.new()
		ss.font_size = 46 if rank_idx == 0 else 42
		ss.font_color = Color(1.0, 0.90, 0.32, 1.0) if rank_idx == 0 else Color(0.84, 0.90, 0.98, 0.96)
		ss.outline_size = 6
		ss.outline_color = Color(0, 0, 0, 0.92)
		stat_lbl.label_settings = ss
		row.add_child(stat_lbl)

		standings_box.add_child(row)

	# Populate Tournament Championship cumulative points table (side-by-side column)
	tournament_section.visible = is_tournament
	for child in tournament_standings_box.get_children():
		child.queue_free()
	if is_tournament:
		var t_rows := Game.get_sorted_tournament_standings()
		for i in range(t_rows.size()):
			var cname: String = t_rows[i]["name"]
			var total_pts: int = int(t_rows[i]["points"])
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 18)

			var nl := Label.new()
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var t_tag: String = " (YOU)" if cname == "Car4" else ""
			nl.text = "%d. %s%s" % [i + 1, Game.get_pilot_name(cname), t_tag]
			var nls := LabelSettings.new()
			nls.font_size = 48 if i == 0 else 44
			nls.font_color = CAR_COLORS.get(cname, Color.WHITE).lightened(0.25)
			nls.outline_size = 7
			nls.outline_color = Color(0, 0, 0, 0.94)
			nl.label_settings = nls
			row.add_child(nl)

			var pl := Label.new()
			pl.text = "%d PTS" % total_pts
			var pls := LabelSettings.new()
			pls.font_size = 46 if i == 0 else 42
			pls.font_color = Color(1.0, 0.90, 0.32, 1.0) if i == 0 else Color(0.88, 0.92, 0.98, 0.96)
			pls.outline_size = 6
			pls.outline_color = Color(0, 0, 0, 0.92)
			pl.label_settings = pls
			row.add_child(pl)
			tournament_standings_box.add_child(row)

	# Configure action buttons for Tournament vs Practice
	button_watch_replay.visible = game != null and game.has_replay()
	if is_tournament:
		button_race_again.visible = false
		button_win_levels.visible = false
		button_next_level.visible = true
		button_next_level.text = "NEW TOURNAMENT" if is_final_race else "NEXT RACE"
	elif Game.mode == Game.Mode.ONLINE:
		button_race_again.visible = false
		button_win_levels.visible = false
		button_next_level.visible = true
		button_next_level.text = "BACK TO LOBBY"
	else:
		button_race_again.visible = true
		button_win_levels.visible = true
		button_next_level.visible = Game.has_next_level()
		button_next_level.text = "NEXT LEVEL"

	winner_overlay.visible = true
	update_pad_hint()
	Gamepad.focus(get_pad_focus())


func _on_watch_replay_pressed() -> void:
	if game:
		game.start_replay()


func _on_replay_started() -> void:
	winner_overlay.visible = false
	pause_overlay.visible = false
	status_banner.visible = false
	cam_control.visible = false
	button_gear.visible = false
	replay_bar.visible = true
	minimap.set_replay_layout(true)
	_on_replay_updated()
	Gamepad.focus(get_pad_focus())


func _on_replay_ended() -> void:
	replay_bar.visible = false
	minimap.set_replay_layout(false)
	minimap.visible = true
	cam_control.visible = true
	button_gear.visible = true
	winner_overlay.visible = true
	Gamepad.focus(button_watch_replay)


func _on_replay_updated() -> void:
	if not game or not game.is_replaying:
		return
	var total: int = game.get_replay_total_rounds()
	var cur: int = game.replay_round
	_updating_replay_slider = true
	replay_slider.max_value = maxf(1.0, float(total))
	replay_slider.value = float(cur)
	_updating_replay_slider = false
	replay_round_label.text = "RD %d / %d" % [cur, total]
	if cur >= total and game.replay_paused:
		button_replay_play.text = "REPLAY"
	elif game.replay_paused:
		button_replay_play.text = "PLAY"
	else:
		button_replay_play.text = "PAUSE"
	var spd: float = game.get_replay_speed()
	button_replay_speed.text = "%.1fx" % spd if not is_equal_approx(spd, round(spd)) else "%dx" % int(round(spd))
	button_replay_cam.text = game.get_replay_cam_label()
	# The overview camera already shows the whole track
	minimap.visible = game.replay_cam_mode != RaceGame.ReplayCamMode.OVERVIEW


func _on_replay_restart_pressed() -> void:
	if game:
		game.restart_replay()


func _on_replay_prev_pressed() -> void:
	if game:
		game.step_replay(-1)


func _on_replay_play_pressed() -> void:
	if game:
		game.toggle_replay_pause()


func _on_replay_next_pressed() -> void:
	if game:
		game.step_replay(1)


func _on_replay_speed_pressed() -> void:
	if game:
		game.cycle_replay_speed()


func _on_replay_cam_pressed() -> void:
	if game:
		game.cycle_replay_camera()


func _on_replay_exit_pressed() -> void:
	if game:
		game.stop_replay()


func _on_replay_slider_changed(val: float) -> void:
	if _updating_replay_slider or not game or not game.is_replaying:
		return
	game.seek_replay(int(round(val)), true)


func _on_button_zp_pressed():
	if not cam: return
	cam.zoom_in()
	update_follow_indicator()


func _on_button_zm_pressed():
	if not cam: return
	cam.zoom_out()
	update_follow_indicator()


func _on_button_center_pressed():
	if not cam: return
	cam.zoom_reset()
	update_follow_indicator()


func _on_button_right_pressed():
	var cell_size := game.grid.cell_size
	cam.pan(Vector2(cell_size * 5, 0))
	update_follow_indicator()


func _on_button_left_pressed():
	var cell_size := game.grid.cell_size
	cam.pan(Vector2(-cell_size * 5, 0))
	update_follow_indicator()


func _on_button_up_pressed():
	var cell_size := game.grid.cell_size
	cam.pan(Vector2(0, -cell_size * 5))
	update_follow_indicator()


func _on_button_down_pressed():
	var cell_size := game.grid.cell_size
	cam.pan(Vector2(0, cell_size * 5))
	update_follow_indicator()


func _on_button_follow_pressed() -> void:
	Config.follow_mode = button_follow.state as Config.FOLLOW
	update_follow_indicator()
