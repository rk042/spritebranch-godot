@tool
extends VBoxContainer

const ASSET_NODE = preload("asset_node.tscn")
const AssetNode = preload("asset_node.gd")
const OpenAIService = preload("openai_service.gd")
const Store = preload("workspace_store.gd")
const _CANCELLED := "Run stopped locally. OpenAI may have accepted the request. Check usage before running again."
const _RESTORE_PNG := "Restore the original PNG, then select Refresh Images."

var undo_redo: EditorUndoRedoManager
var _graph: GraphEdit
var _menu: PopupMenu
var _spawn_position: Vector2
var _assets: Dictionary[String, AssetNode] = {}
var _attempt_ids := {}
var _openai: OpenAIService
var _key_entry: LineEdit
var _clear_key: Button
var _check_connection: Button
var _credential_status: Label
var _connection_status: Label
var _checking := false
var _prompt_model_status := ""
var _running_asset: AssetNode
var _running_attempt: Dictionary
var _closed := false
var _workspace_status: Label
var _save_timer: Timer
var _save_blocked := false
var _restoring := true
var _dirty := false
var _saved_scroll := Vector2.ZERO
var _saved_zoom := 1.0
var _saved_records: Dictionary[String, Dictionary] = {}
var _remove_dialog: ConfirmationDialog


func _ready() -> void:
	_openai = OpenAIService.new()
	add_child(_openai)
	_add_openai_controls()

	var hint := Label.new()
	hint.text = "Right-click the canvas to add an asset. Middle-drag to pan. Scroll to zoom. Select one asset and press Delete to remove it."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)

	var workspace_controls := HBoxContainer.new()
	add_child(workspace_controls)
	var style := Label.new()
	style.text = "Style preset: " + OpenAIService.STYLE_PRESET
	style.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace_controls.add_child(style)
	var refresh := Button.new()
	refresh.text = "Refresh Images"
	refresh.pressed.connect(_refresh_images)
	workspace_controls.add_child(refresh)
	_workspace_status = Label.new()
	_workspace_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_workspace_status.hide()
	add_child(_workspace_status)

	_graph = GraphEdit.new()
	_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph.show_zoom_label = true
	_graph.show_arrange_button = false
	_graph.minimap_enabled = false
	_graph.show_minimap_button = false
	_graph.snapping_enabled = false
	_graph.show_grid_buttons = false
	_graph.popup_request.connect(_show_canvas_menu)
	_graph.delete_nodes_request.connect(_request_node_removal)
	_graph.scroll_offset_changed.connect(func(_offset: Vector2) -> void: _queue_save())
	add_child(_graph)

	_menu = PopupMenu.new()
	_menu.add_item("New Asset")
	_menu.id_pressed.connect(_add_asset)
	add_child(_menu)

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.4
	_save_timer.timeout.connect(_save_workspace)
	add_child(_save_timer)
	_restore_workspace()


func shutdown() -> void:
	if _openai == null or _closed:
		return
	cancel_pending_requests()
	_save_workspace()
	_closed = true
	_openai.shutdown()
	_key_entry.text_changed.disconnect(_on_key_entry_changed)
	_key_entry.clear()


func _add_openai_controls() -> void:
	var row := HBoxContainer.new()
	add_child(row)

	_key_entry = LineEdit.new()
	_key_entry.placeholder_text = "OpenAI API key"
	_key_entry.secret = true
	_key_entry.virtual_keyboard_enabled = false
	_key_entry.drag_and_drop_selection_enabled = false
	_key_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_key_entry.text_changed.connect(_on_key_entry_changed)
	_key_entry.text_submitted.connect(_accept_session_key)
	row.add_child(_key_entry)

	_clear_key = Button.new()
	_clear_key.text = "Clear Session Key"
	_clear_key.pressed.connect(_clear_session_key)
	row.add_child(_clear_key)

	_check_connection = Button.new()
	_check_connection.text = "Check Connection"
	_check_connection.pressed.connect(_begin_connection_check)
	row.add_child(_check_connection)

	_credential_status = Label.new()
	_credential_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_credential_status)
	_connection_status = Label.new()
	_connection_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_connection_status.text = "Connection not checked."
	add_child(_connection_status)
	_refresh_credential_status()

	var disclosure := Label.new()
	disclosure.text = "Run sends your prompt to OpenAI for review and requests one PNG. Variation runs also send their fixed source image. Both requests may incur charges."
	disclosure.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(disclosure)


func _on_key_entry_changed(_text: String) -> void:
	_connection_status.text = "Connection not checked."
	_refresh_credential_status()


func _accept_session_key(text: String) -> void:
	if _is_busy() or text.strip_edges().is_empty():
		return
	_openai.set_session_key(text)
	_key_entry.clear()
	_refresh_credential_status()


func _clear_session_key() -> void:
	if _is_busy():
		return
	_openai.set_session_key("")
	_key_entry.clear()
	_connection_status.text = "Session key cleared. Connection not checked."
	_refresh_credential_status()


func _refresh_credential_status() -> void:
	_key_entry.placeholder_text = "OpenAI API key"
	match _openai.credential_source():
		OpenAIService.CredentialSource.SESSION:
			_key_entry.placeholder_text = "Replace OpenAI session key"
			_credential_status.text = "Credential source: session key."
		OpenAIService.CredentialSource.ENVIRONMENT:
			_credential_status.text = "Credential source: OPENAI_API_KEY environment fallback."
		OpenAIService.CredentialSource.NONE:
			_credential_status.text = "No OpenAI credential. Enter a session key or set OPENAI_API_KEY before launching Godot."
	if not _key_entry.text.strip_edges().is_empty():
		_credential_status.text = "Press Enter, Check Connection or Run to use the entered key for this session."


func _begin_connection_check() -> void:
	if _is_busy():
		return
	_accept_session_key(_key_entry.text)
	_refresh_credential_status()
	_set_checking(true)
	_prompt_model_status = ""
	_check_model(OpenAIService.PROMPT_MODEL)


func _check_model(model: String) -> void:
	_connection_status.text = _prompt_model_status + "Checking %s…" % model
	var start_error := _openai.check_model(model, _on_model_checked.bind(model))
	if not start_error.is_empty():
		_connection_status.text = _prompt_model_status + start_error
		_set_checking(false)


func _on_model_checked(response: Dictionary, model: String) -> void:
	var message: String = response["error"]
	if message.is_empty():
		message = "%s available." % model
	else:
		message = "%s — %s" % [model, message]
	if model == OpenAIService.PROMPT_MODEL:
		if response["error"].is_empty() or response["http_status"] in [403, 404]:
			_prompt_model_status = message + "\n"
			_check_model(OpenAIService.IMAGE_MODEL)
			return
		message += "\n%s was not checked." % OpenAIService.IMAGE_MODEL
	_connection_status.text = _prompt_model_status + message
	_set_checking(false)


func _set_checking(checking: bool) -> void:
	_checking = checking
	_refresh_busy_controls()


func _is_busy() -> bool:
	return _closed or _checking or _running_asset != null


func _refresh_busy_controls() -> void:
	var busy := _is_busy()
	_key_entry.editable = not busy
	_check_connection.disabled = busy
	_clear_key.disabled = busy
	for asset in _assets.values():
		asset.run_button.disabled = busy or _save_blocked


func _show_canvas_menu(at_position: Vector2) -> void:
	_spawn_position = (at_position + _graph.scroll_offset) / _graph.zoom
	_menu.position = Vector2i(_graph.get_screen_transform() * at_position)
	_menu.reset_size()
	_menu.popup()


func _add_asset(_id: int) -> void:
	_create_asset(_spawn_position)
	_queue_save()


func _create_asset(at_position: Vector2, record := {}) -> AssetNode:
	var asset := ASSET_NODE.instantiate() as AssetNode
	asset.asset_id = record["id"] if record.has("id") else _new_asset_id()
	asset.parent_id = record.get("parent_id", "")
	asset.source_id = record.get("source_id", "")
	asset.undo_redo = undo_redo
	asset.name = "Asset_" + asset.asset_id
	asset.title = "Asset %d" % (_assets.size() + 1)
	asset.position_offset = at_position
	_graph.add_child(asset)
	_assets[asset.asset_id] = asset
	asset.asset_name.text = record.get("asset_name", "")
	asset.prompt.text = record.get("prompt", "")
	asset.background.select(OpenAIService.BACKGROUNDS.find(record.get("background", "transparent")))
	asset.image_size.select(OpenAIService.IMAGE_SIZES.keys().find(record.get("image_size", OpenAIService.DEFAULT_SIZE)))
	asset.quality.select(OpenAIService.IMAGE_QUALITIES.find(record.get("image_quality", OpenAIService.DEFAULT_QUALITY)))
	asset.run_button.disabled = _is_busy() or _save_blocked
	asset.run_button.pressed.connect(_begin_run.bind(asset))
	asset.variation_button.pressed.connect(_create_variation.bind(asset))
	asset.tree_exiting.connect(_on_asset_exiting.bind(asset))
	asset.workspace_changed.connect(_queue_save)
	return asset


func _create_variation(parent: AssetNode) -> void:
	var source := parent.selected_attempt()
	var error := _source_error(Store.load_attempt_png(source), source)
	if not error.is_empty():
		parent.set_status("Cannot create variation", error)
		parent.refresh_preview()
		return
	var position_to_right := parent.position_offset + Vector2(parent.size.x + 80, 0)
	var settings: Dictionary = source.get("image_settings", {})
	var source_size: Variant = settings.get("size")
	var source_quality: Variant = settings.get("quality")
	var child := _create_asset(position_to_right, {
		"parent_id": parent.asset_id,
		"source_id": source["id"],
		"background": settings.get("background", OpenAIService.BACKGROUNDS[parent.background.selected]),
		"image_size": source_size if source_size in OpenAIService.IMAGE_SIZES else OpenAIService.DEFAULT_SIZE,
		"image_quality": source_quality if source_quality in OpenAIService.IMAGE_QUALITIES else OpenAIService.DEFAULT_QUALITY,
	})
	_show_source(child, source, "")
	_connect_parent(child)
	_queue_save()


func _new_asset_id() -> String:
	var id := Store.new_id()
	while _assets.has(id) or _saved_records.has(id):
		id = Store.new_id()
	return id


func _connect_parent(child: AssetNode) -> void:
	var parent: AssetNode = _assets.get(child.parent_id)
	if parent != null:
		_graph.connect_node(parent.name, 0, child.name, 0, true)


func _pinned_attempt(child: AssetNode) -> Dictionary:
	var parent: AssetNode = _assets.get(child.parent_id)
	if parent != null:
		return parent.attempt_by_id(child.source_id)
	var record: Dictionary = _saved_records.get(child.parent_id, {})
	for attempt: Dictionary in record.get("attempts", []):
		if attempt["id"] == child.source_id:
			return attempt
	return {}


func _source_error(bytes: PackedByteArray, attempt: Dictionary) -> String:
	if attempt.get("state") != "completed":
		return "The stored source attempt is unavailable. Restore the workspace containing that attempt."
	if bytes.is_empty():
		return "Source PNG is missing, unreadable or changed. %s\n%s" % [_RESTORE_PNG, attempt["path"]]
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK or image.is_empty():
		return "Source PNG cannot be decoded. %s\n%s" % [_RESTORE_PNG, attempt["path"]]
	return _openai.reference_error(bytes)


func _show_source(child: AssetNode, source: Dictionary, error: String) -> void:
	var parent: AssetNode = _assets.get(child.parent_id)
	var label := "Fixed source: node %s · attempt %s" % [child.parent_id.left(8), child.source_id.left(8)]
	if parent != null and not source.is_empty():
		label = "Fixed source: %s · Attempt %d (%s)" % [
			parent.title, parent.attempt_number(child.source_id), child.source_id.left(8)]
	child.source_label.text = label if error.is_empty() else label + "\n" + error
	child.source_label.tooltip_text = "%s\n%s\n%s" % [child.parent_id, child.source_id, source.get("path", "")]
	child.source_label.show()


func _refresh_images() -> void:
	for asset in _assets.values():
		asset.refresh_preview()
		_refresh_source(asset)


func _refresh_source(asset: AssetNode) -> void:
	if not asset.source_id.is_empty():
		var source := _pinned_attempt(asset)
		_show_source(asset, source, _source_error(Store.load_attempt_png(source), source))


func _restore_workspace() -> void:
	var path := Store.WORKSPACE
	if not FileAccess.file_exists(path):
		path = Store.BACKUP
		if not FileAccess.file_exists(path):
			_restoring = false
			if FileAccess.file_exists(Store.PENDING):
				_block_saves("An interrupted workspace save remains at .spritebranch/workspace.json.tmp. Review or recover it before reopening.")
			return
	var saved := Store.read_workspace(path)
	if saved.is_empty() or saved["style_preset"] != OpenAIService.STYLE_PRESET:
		_restoring = false
		_block_saves("Cannot read this SpriteBranch workspace. Check the JSON or restore a valid backup, then reopen. The saved files are unchanged.")
		return
	var interrupted := false
	for record: Dictionary in saved["nodes"]:
		# Compare a legacy node against the defaults it displays after reopening.
		_saved_records[record["id"]] = {
			"asset_name": "",
			"image_size": OpenAIService.DEFAULT_SIZE,
			"image_quality": OpenAIService.DEFAULT_QUALITY,
		}.merged(record, true).duplicate(true)
		for attempt: Dictionary in record["attempts"]:
			_attempt_ids[attempt["id"]] = true
		if record.get("removed", false):
			continue
		var asset := _create_asset(_vector(record["position"]), record)
		interrupted = asset.restore_attempts(record["attempts"], record["selected_id"]) or interrupted
	# Both endpoints exist before connecting their native ports.
	for asset in _assets.values():
		_connect_parent(asset)
		_refresh_source(asset)
	if path == Store.BACKUP:
		_show_workspace_message("Recovered the last intact workspace from .spritebranch/workspace.json.bak.")
	_restore_view.call_deferred(float(saved["zoom"]), _vector(saved["scroll"]), interrupted or path == Store.BACKUP)


func _restore_view(zoom: float, scroll: Vector2, needs_save: bool) -> void:
	if _closed:
		return
	_graph.zoom = zoom
	_graph.scroll_offset = scroll
	_saved_zoom = _graph.zoom
	_saved_scroll = _graph.scroll_offset
	_restoring = false
	if needs_save:
		_queue_save()


func _vector(values: Array) -> Vector2:
	return Vector2(values[0], values[1])


func _block_saves(message: String) -> void:
	_save_blocked = true
	_show_workspace_message(message)
	_refresh_busy_controls()


func _show_workspace_message(message: String) -> void:
	_workspace_status.text = message
	_workspace_status.show()


func _queue_save() -> void:
	if _restoring or _save_blocked or _closed:
		return
	_dirty = true
	_save_timer.start()


func _save_workspace(removing: AssetNode = null, retained := {}) -> bool:
	if _restoring or _save_blocked or _closed:
		return false
	var scroll := _graph.scroll_offset
	var zoom := _graph.zoom
	if removing == null and not _dirty and scroll.is_equal_approx(_saved_scroll) and is_equal_approx(zoom, _saved_zoom):
		return true
	_save_timer.stop()
	var records: Dictionary[String, Dictionary] = {}
	for record in _saved_records.values():
		if record.get("removed", false):
			records[record["id"]] = record
	for asset in _assets.values():
		if asset != removing:
			records[asset.asset_id] = asset.snapshot().duplicate(true)
	if not retained.is_empty():
		records[removing.asset_id] = retained
	var error := Store.save_workspace({
		"version": Store.VERSION,
		"nodes": records.values(),
		"style_preset": OpenAIService.STYLE_PRESET,
		"scroll": [scroll.x, scroll.y],
		"zoom": zoom,
	})
	if error != OK:
		_show_workspace_message("Could not save .spritebranch/workspace.json. Check write access and free space (%s)." % error_string(error))
		return false
	_dirty = false
	_saved_records = records
	_saved_scroll = scroll
	_saved_zoom = zoom
	_workspace_status.hide()
	return true


func _request_node_removal(names: Array[StringName]) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	if _closed or _restoring or _save_blocked or _remove_dialog != null:
		return
	if names.size() != 1:
		_show_workspace_message("Select one asset to remove.")
		return
	var asset := _graph.get_node_or_null(NodePath(names[0])) as AssetNode
	if asset == null or asset.is_queued_for_deletion():
		return
	if _running_asset != null:
		_show_workspace_message("Wait for the active generation to finish before removing an asset.")
		return

	var record := asset.snapshot()
	var saved: Dictionary = _saved_records.get(asset.asset_id, {})
	if record["prompt"].is_empty() and record["attempts"].is_empty() and record["asset_name"].is_empty() \
			and saved.get("prompt", "").is_empty() and saved.get("asset_name", "").is_empty():
		_remove_asset(asset, {})
		return

	var unsaved := JSON.stringify(record, "", true, true) != JSON.stringify(saved, "", true, true)
	var dialog := ConfirmationDialog.new()
	_remove_dialog = dialog
	var asset_label := asset.asset_name.text.strip_edges()
	dialog.title = "Remove %s?" % (asset.title if asset_label.is_empty() else asset_label)
	dialog.dialog_autowrap = true
	dialog.dialog_text = "Remove this node from the canvas? Saved attempts and PNGs remain in the local workspace."
	dialog.ok_button_text = "Remove"
	if unsaved:
		dialog.dialog_text += "\nThis node has unsaved changes."
		dialog.ok_button_text = "Save & Remove"
		dialog.add_button("Remove Without Saving", false, &"discard")
		dialog.custom_action.connect(func(_action: StringName) -> void: _confirm_node_removal(asset, false))
	dialog.confirmed.connect(_confirm_node_removal.bind(asset, true))
	dialog.canceled.connect(_close_remove_dialog)
	add_child(dialog)
	_save_timer.stop()
	dialog.popup_centered(Vector2i(480, 0))
	dialog.get_cancel_button().grab_focus()


func _close_remove_dialog() -> void:
	_remove_dialog.hide()
	_remove_dialog.queue_free()
	_remove_dialog = null
	if _dirty:
		_save_timer.start()


func _confirm_node_removal(asset: AssetNode, keep_changes: bool) -> void:
	_close_remove_dialog()
	if _closed or _running_asset != null or not is_instance_valid(asset) or asset.is_queued_for_deletion():
		return
	var record := asset.snapshot()
	if not keep_changes:
		var current_attempts: Array = record["attempts"]
		var saved: Dictionary = _saved_records.get(asset.asset_id, {})
		record = saved.duplicate(true)
		# A generation can write its PNG before its final workspace save succeeds.
		# Keep its attempt metadata so the stored bytes and any source pins survive.
		if not record.is_empty():
			var attempts: Array = record["attempts"]
			for attempt: Dictionary in current_attempts:
				if attempt["state"] != "completed":
					continue
				var index := attempts.find_custom(func(previous: Dictionary) -> bool: return previous["id"] == attempt["id"])
				if index == -1:
					attempts.append(attempt.duplicate(true))
				elif attempts[index]["state"] != "completed":
					attempts[index] = attempt.duplicate(true)
	_remove_asset(asset, record)


func _remove_asset(asset: AssetNode, record: Dictionary) -> void:
	var retained := record.duplicate(true)
	if not retained.is_empty():
		retained["removed"] = true
	if not _save_workspace(asset, retained):
		return
	for connection in _graph.get_connection_list():
		if connection["from_node"] == asset.name or connection["to_node"] == asset.name:
			_graph.disconnect_node(connection["from_node"], connection["from_port"],
				connection["to_node"], connection["to_port"])
	_assets.erase(asset.asset_id)
	_graph.remove_child(asset)
	asset.queue_free()
	for child in _assets.values():
		if child.parent_id == asset.asset_id:
			_refresh_source(child)


func _begin_run(asset: AssetNode) -> void:
	if _is_busy() or _restoring or _save_blocked or _remove_dialog != null or not is_visible_in_tree() or asset.is_queued_for_deletion():
		return
	var prompt := asset.prompt.text
	if prompt.strip_edges().is_empty():
		asset.set_status("Failed", "Enter a prompt before running.")
		return
	var settings := asset.image_options()
	var source_png := PackedByteArray()
	if not asset.source_id.is_empty():
		var source := _pinned_attempt(asset)
		source_png = Store.load_attempt_png(source)
		var source_error := _source_error(source_png, source)
		_show_source(asset, source, source_error)
		if not source_error.is_empty():
			asset.set_status("Cannot run variation", source_error)
			return
	_accept_session_key(_key_entry.text)
	var error := _openai.credential_error()
	if not error.is_empty():
		asset.set_status("Failed", error)
		return

	_running_asset = asset
	_refresh_busy_controls()
	var id := Store.new_id()
	while _attempt_ids.has(id) or DirAccess.dir_exists_absolute(Store.image_path(id).get_base_dir()):
		id = Store.new_id()
	_attempt_ids[id] = true
	_running_attempt = {
		"id": id,
		"state": "pending",
		"error": "",
		"original_prompt": prompt,
		"refined_prompt": "",
		"style_preset": OpenAIService.STYLE_PRESET,
		"prompt_model": OpenAIService.PROMPT_MODEL,
		"refinement_max_tokens": OpenAIService.REFINEMENT_MAX_TOKENS,
		"image_model": OpenAIService.IMAGE_MODEL,
		"image_settings": OpenAIService.IMAGE_SETTINGS.merged(settings),
	}
	asset.add_attempt(_running_attempt)
	_dirty = true
	if not _save_workspace():
		_finish_run("failed", "The workspace must save before starting a request.")
		return
	asset.set_status("Reviewing prompt")
	error = _openai.refine_prompt(prompt, settings["background"], _on_prompt_reviewed.bind(asset, source_png))
	if not error.is_empty():
		_finish_run("failed", error)


func _on_prompt_reviewed(result: Dictionary, asset: AssetNode, source_png: PackedByteArray) -> void:
	if not _can_finish_stage(asset):
		return
	var attempt := _running_attempt
	attempt["review_http_status"] = result["http_status"]
	attempt["review_request_id"] = result.get("request_id", "")
	if not result["error"].is_empty():
		_finish_run("failed", result["error"])
		return
	attempt["refined_prompt"] = result["text"]
	_dirty = true
	if not _save_workspace():
		_finish_run("failed", "Could not save the refined prompt. No image request was sent.")
		return
	var settings: Dictionary = attempt["image_settings"]
	var finished := _on_image_generated.bind(asset)
	var error: String
	if source_png.is_empty():
		asset.set_status("Generating image")
		error = _openai.generate_image(attempt["refined_prompt"], settings, finished)
	else:
		asset.set_status("Editing fixed source")
		error = _openai.edit_image(attempt["refined_prompt"], settings, source_png, finished)
	if not error.is_empty():
		_finish_run("failed", error)


func _on_image_generated(result: Dictionary, asset: AssetNode) -> void:
	if not _can_finish_stage(asset):
		return
	var attempt := _running_attempt
	attempt["image_http_status"] = result["http_status"]
	attempt["image_request_id"] = result.get("request_id", "")
	if not result["error"].is_empty():
		_finish_run("failed", result["error"])
		return
	var image: Image = result["image"]
	var size := image.get_size()
	var expected: Vector2i = OpenAIService.IMAGE_SIZES[attempt["image_settings"]["size"]]
	if size != expected:
		_finish_run("failed", "OpenAI returned %d × %d pixels. Expected %d × %d." % [size.x, size.y, expected.x, expected.y])
		return
	var has_transparency := image.detect_alpha() != Image.ALPHA_NONE
	var wants_transparency: bool = attempt["image_settings"]["background"] == "transparent"
	if wants_transparency != has_transparency:
		var detail := "The PNG has no transparent pixels." if wants_transparency else "The PNG contains transparency despite the opaque setting."
		_finish_run("failed", detail)
		return

	asset.set_status("Saving")
	var bytes: PackedByteArray = result["png_bytes"]
	if Store.save_png(attempt["id"], bytes) != OK:
		_finish_run("failed", "Could not save the PNG. Check free space and write access to .spritebranch/attempts.")
		return
	attempt["path"] = Store.image_path(attempt["id"])
	attempt["sha256"] = Store.digest(bytes)
	attempt["width"] = size.x
	attempt["height"] = size.y
	_finish_run("completed")


func _can_finish_stage(asset: AssetNode) -> bool:
	if _closed or asset != _running_asset:
		return false
	if asset.is_queued_for_deletion() or not asset.is_inside_tree():
		_openai.cancel_request()
		_finish_run("interrupted", _CANCELLED)
		return false
	return true


func _finish_run(state: String, detail := "") -> void:
	_running_attempt["state"] = state
	_running_attempt["error"] = detail
	_running_asset.finish_attempt(_running_attempt)
	_running_asset = null
	_running_attempt = {}
	_refresh_busy_controls()
	_dirty = true
	_save_workspace()


func cancel_pending_requests() -> void:
	if _openai == null or _closed:
		return
	_openai.cancel_request()
	if _running_asset != null:
		_finish_run("interrupted", _CANCELLED)
	if _checking:
		_connection_status.text = "Connection check cancelled."
		_set_checking(false)


func _on_asset_exiting(asset: AssetNode) -> void:
	if asset == _running_asset:
		_openai.cancel_request()
		_finish_run("interrupted", _CANCELLED)
