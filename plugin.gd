@tool
extends EditorPlugin

var dock: Control

func _enter_tree() -> void:
	dock = preload("./todo_dock.gd").new()
	dock.plugin = self
	add_control_to_dock(DOCK_SLOT_RIGHT_BL, dock)
	dock.scan()


func _exit_tree() -> void:
	remove_control_from_docks(dock)
	dock.queue_free()
	dock = null
