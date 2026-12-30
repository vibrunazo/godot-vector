## Button that cycles the mobile frame rate limit, hidden on desktop
extends Button


func _ready() -> void:
	visible = Config.is_mobile
	pressed.connect(_on_pressed)
	_update_text()


func _on_pressed() -> void:
	var options: Array[int] = Config.MOBILE_FPS_OPTIONS
	var next: int = (options.find(Config.mobile_max_fps) + 1) % options.size()
	Config.set_mobile_max_fps(options[next])
	_update_text()


func _update_text() -> void:
	var fps: int = Config.mobile_max_fps
	var value: String = str(fps) if fps > 0 else "UNLIMITED"
	text = "MAX FPS: %s" % value
