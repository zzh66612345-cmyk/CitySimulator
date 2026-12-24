extends Node
func _ready() -> void:
	UpdateManager.call_deferred("boot")
