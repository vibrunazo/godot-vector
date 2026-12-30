## Button that turns the TV map on and off and tells if a TV was found
extends Button


func _ready() -> void:
	visible = TvLink.is_supported()
	pressed.connect(_on_pressed)
	TvLink.status_changed.connect(_update_text)
	_update_text()


func _on_pressed() -> void:
	Config.set_tv_map(not Config.tv_map)


func _update_text() -> void:
	text = "TV MAP: %s" % TvLink.status
