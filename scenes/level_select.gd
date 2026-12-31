extends Control

@onready var back_button: Button = %BackButton
@onready var top_row: HBoxContainer = %TopRow
@onready var bottom_row: HBoxContainer = %BottomRow
@onready var build_date_label: Label = %BuildDateLabel


func _ready() -> void:
	build_date_label.text = Game.BUILD_DATE
	back_button.pressed.connect(Game.go_to_main_menu)
	_build_cards()
	Gamepad.focus(get_pad_focus())


## Called by Gamepad
func get_pad_focus() -> Control:
	return top_row.get_child(0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.is_action_pressed("ui_cancel"):
		Game.go_to_main_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		Game.go_to_main_menu()


func _build_cards() -> void:
	for i in range(Game.LEVELS.size()):
		var card := _create_level_card(i, Game.LEVELS[i])
		if i < 3:
			top_row.add_child(card)
		else:
			bottom_row.add_child(card)


func _create_level_card(index: int, level: Dictionary) -> Button:
	var accent: Color = level["color"]
	var won := Game.is_level_won(index)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(540, 350)

	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color(0.08, 0.11, 0.17, 0.94)
	normal_style.border_width_left = 3
	normal_style.border_width_top = 3
	normal_style.border_width_right = 3
	normal_style.border_width_bottom = 3
	normal_style.border_color = accent.darkened(0.25)
	normal_style.set_corner_radius_all(14)

	var hover_style := normal_style.duplicate()
	hover_style.bg_color = Color(0.12, 0.16, 0.25, 0.98)
	hover_style.border_color = accent.lightened(0.2)
	hover_style.shadow_color = Color(accent.r, accent.g, accent.b, 0.35)
	hover_style.shadow_size = 8

	btn.add_theme_stylebox_override("normal", normal_style)
	btn.add_theme_stylebox_override("hover", hover_style)
	btn.add_theme_stylebox_override("pressed", hover_style)
	btn.pressed.connect(func(): Game.start_practice_level(index))

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	btn.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	# Header: Track number + name + WON badge
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header)

	var title := Label.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text = "%02d. %s" % [level["number"], level["name"]]
	var title_settings := LabelSettings.new()
	title_settings.font_size = 40
	title_settings.font_color = Color(0.95, 0.97, 1.0, 1.0)
	title_settings.outline_size = 5
	title_settings.outline_color = Color(0, 0, 0, 0.85)
	title.label_settings = title_settings
	header.add_child(title)

	if won:
		var badge := Label.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.text = "WON"
		var badge_settings := LabelSettings.new()
		badge_settings.font_size = 28
		badge_settings.font_color = Color(0.32, 0.96, 0.56, 1.0)
		badge_settings.outline_size = 4
		badge_settings.outline_color = Color(0, 0, 0, 0.9)
		badge.label_settings = badge_settings
		header.add_child(badge)

	# Mini vector track preview
	var preview := TrackPreview.new()
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.custom_minimum_size = Vector2(0, 185)
	preview.setup(level["preview_points"], level["finish_tile"], accent)
	vbox.add_child(preview)

	# Footer: difficulty badge + description
	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(footer)

	var stars_count: int = int(level["stars"])
	var stars_str := "*".repeat(stars_count) + "-".repeat(5 - stars_count)
	var diff_label := Label.new()
	diff_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diff_label.text = "%s  [%s]" % [level["difficulty"].to_upper(), stars_str]
	var diff_settings := LabelSettings.new()
	diff_settings.font_size = 28
	diff_settings.font_color = accent
	diff_settings.outline_size = 4
	diff_settings.outline_color = Color(0, 0, 0, 0.85)
	diff_label.label_settings = diff_settings
	footer.add_child(diff_label)

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	var laps_label := Label.new()
	laps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	laps_label.text = "%d LAPS" % int(level["max_laps"])
	var laps_settings := LabelSettings.new()
	laps_settings.font_size = 26
	laps_settings.font_color = Color(0.78, 0.84, 0.94, 0.9)
	laps_settings.outline_size = 3
	laps_settings.outline_color = Color(0, 0, 0, 0.8)
	laps_label.label_settings = laps_settings
	footer.add_child(laps_label)

	var desc := Label.new()
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc.text = level["description"]
	var desc_settings := LabelSettings.new()
	desc_settings.font_size = 24
	desc_settings.font_color = Color(0.72, 0.78, 0.86, 0.92)
	desc.label_settings = desc_settings
	vbox.add_child(desc)

	return btn
