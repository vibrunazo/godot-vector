## Button that turns the TV map on and off and tells if a TV was found, hidden where it can't work
extends Button


func _ready() -> void:
	visible = TvScreen.is_supported()
	pressed.connect(_on_pressed)
	TvScreen.status_changed.connect(_update_text)
	_update_text()


func _on_pressed() -> void:
	TvScreen.set_enabled(not Config.tv_map)


func _update_text() -> void:
	text = "TV MAP: %s" % TvScreen.status
