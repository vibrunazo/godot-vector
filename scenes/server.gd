## Starts the online race server, and is what it shows between races
extends Node


func _ready() -> void:
	Online.start_server()
