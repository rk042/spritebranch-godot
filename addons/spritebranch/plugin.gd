@tool
extends EditorPlugin

const Workspace = preload("workspace.gd")

var _dock: EditorDock
var _workspace: Workspace


func _enter_tree() -> void:
	_dock = EditorDock.new()
	_dock.name = "SpriteBranch"
	_dock.title = "SpriteBranch"
	_dock.available_layouts = EditorDock.DOCK_LAYOUT_MAIN_SCREEN
	_dock.default_slot = EditorDock.DOCK_SLOT_MAIN_SCREEN
	_workspace = Workspace.new()
	_workspace.undo_redo = get_undo_redo()
	_dock.add_child(_workspace)
	_dock.closed.connect(_workspace.cancel_pending_requests)
	add_dock(_dock)


func _exit_tree() -> void:
	_workspace.shutdown()
	remove_dock(_dock)
	_dock.queue_free()
	_dock = null
	_workspace = null
