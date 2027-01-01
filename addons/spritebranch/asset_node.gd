@tool
extends GraphNode

signal workspace_changed

const Sheet = preload("sheet.gd")
var review := preload("sheet_review.gd").new()
var inspect_button := Button.new()
var sheet := Sheet.new()
var tabs := TabContainer.new()
var generation := VBoxContainer.new()
var node_page := VBoxContainer.new()

const Store = preload("workspace_store.gd")
const OpenAIService = preload("openai_service.gd")

@onready var asset_name: LineEdit = $AssetName
@onready var prompt: TextEdit = $Prompt
@onready var background: OptionButton = $Background
@onready var image_size: OptionButton = $ImageOptions/ImageSize
@onready var quality: OptionButton = $ImageOptions/Quality
@onready var run_button: Button = $Run
@onready var variation_button: Button = $Variation
@onready var source_label: Label = $Source
@onready var _status: Label = $Status
@onready var _attempt_picker: OptionButton = $AttemptControls/Attempts
@onready var _details_button: Button = $AttemptControls/Details
@onready var _preview: TextureRect = $Preview/Image
@onready var _empty_preview: Label = $Preview/EmptyPreview
@onready var _image_info: Label = $ImageInfo
@onready var _apply: Button = $Apply
@onready var _create_sprite: Button = $ProjectActions/CreateSprite
@onready var _reveal: Button = $ProjectActions/Reveal
@onready var _apply_status: Label = $ApplyStatus
@onready var _import_timer: Timer = $ImportTimer
@onready var _details: AcceptDialog = $AttemptDetails
@onready var _details_text: TextEdit = $AttemptDetails/Text

var asset_id := ""
var parent_id := ""
var source_id := ""
var undo_redo: EditorUndoRedoManager
var _attempts: Array[Dictionary] = []
var _project_path := ""
var _scan_requested := false
var _import_deadline := 0


func _ready() -> void:
	var port_color := Color(0.56, 0.78, 0.66)
	set_slot(0, not parent_id.is_empty(), 0, port_color, true, 0, port_color)
	for dimensions: String in OpenAIService.IMAGE_SIZES:
		image_size.add_item(dimensions.replace("x", " × "))
	for level: String in OpenAIService.IMAGE_QUALITIES:
		quality.add_item(level.capitalize() + " quality")
	_attempt_picker.item_selected.connect(_select_attempt)
	_details_button.pressed.connect(_show_attempt_details)
	_apply.pressed.connect(_apply_selected)
	_create_sprite.pressed.connect(_create_scene_sprite)
	_reveal.pressed.connect(_reveal_texture)
	_import_timer.timeout.connect(_check_project_import)
	minimum_size_changed.connect(_fit_content_height, CONNECT_DEFERRED)
	position_offset_changed.connect(func() -> void: workspace_changed.emit())
	prompt.text_changed.connect(func() -> void: workspace_changed.emit())
	asset_name.text_changed.connect(func(_text: String) -> void: workspace_changed.emit())
	background.item_selected.connect(func(_index: int) -> void: workspace_changed.emit())
	image_size.item_selected.connect(func(_index: int) -> void: workspace_changed.emit())
	quality.item_selected.connect(func(_index: int) -> void: workspace_changed.emit())
	add_child(review)
	review.apply_requested.connect(_export_frames)
	review.export_requested.connect(_export_copy)
	image_size.tooltip_text = "Provider request only. Codex may return different dimensions. Use Export after generation."
	for i in image_size.item_count:
		image_size.set_item_text(i, "Request " + image_size.get_item_text(i))
	inspect_button.text = "Review sheet / Apply SpriteFrames"
	inspect_button.pressed.connect(_review_sheet)
	inspect_button.hide()
	add_child(inspect_button)
	move_child(inspect_button, _apply.get_index())
	_apply.text = "Apply original PNG"
	custom_minimum_size.x = 350
	generation.name = "Generation"
	node_page.name = "Node"
	add_child(tabs)
	move_child(tabs, 0)
	tabs.use_hidden_tabs_for_min_size = false
	tabs.add_child(generation)
	tabs.add_child(node_page)
	for control: Control in [$PromptLabel, prompt]:
		control.reparent(generation, false)
	generation.add_child(sheet)
	for control: Control in [background, $ImageOptions, run_button]:
		control.reparent(generation, false)
	asset_name.reparent(node_page, false)
	$ProjectActions.reparent(node_page, false)
	source_label.reparent(node_page, false)
	var identity := Label.new()
	identity.text = "Asset ID\n" + asset_id
	identity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node_page.add_child(identity)
	sheet.reference.text = "Reference: " + ("Create a variation to pin a PNG." if source_id.is_empty() else "Fixed attempt " + source_id)
	sheet.changed.connect(func() -> void: workspace_changed.emit())
	image_size.item_selected.connect(func(_index: int) -> void: update_dimensions())
	_fit_content_height.call_deferred()


func update_dimensions() -> void:
	sheet.output = OpenAIService.IMAGE_SIZES[image_options()["size"]]
	sheet._update()


func _fit_content_height() -> void:
	# GraphNode grows to fit, but retains extra height when the content minimum drops.
	size.y = get_combined_minimum_size().y


func set_status(state: String, detail := "") -> void:
	_status.text = state if detail.is_empty() else state + "\n" + detail


func image_options() -> Dictionary:
	return {
		"background": OpenAIService.BACKGROUNDS[background.selected],
		"size": OpenAIService.IMAGE_SIZES.keys()[image_size.selected],
		"quality": OpenAIService.IMAGE_QUALITIES[quality.selected],
	}


func snapshot() -> Dictionary:
	var options := image_options()
	return {
		"id": asset_id,
		"parent_id": parent_id,
		"source_id": source_id,
		"position": [position_offset.x, position_offset.y],
		"prompt": prompt.text,
		"sheet": sheet.snapshot(),
		"asset_name": asset_name.text,
		"background": options["background"],
		"image_size": options["size"],
		"image_quality": options["quality"],
		"attempts": _attempts,
		"selected_id": selected_attempt().get("id", ""),
	}


func restore_attempts(records: Array, selected_id: String) -> bool:
	var interrupted := false
	for record: Dictionary in records:
		if record["state"] == "pending":
			record["state"] = "interrupted"
			record["error"] = "Run stopped before a result was recorded. Check OpenAI usage before retrying."
			interrupted = true
		_attempts.append(record)
	_update_attempt_picker(selected_id)
	if not _attempts.is_empty():
		var last: Dictionary = _attempts.back()
		set_status(attempt_state_label(last["state"]), last["error"])
	return interrupted


func selected_attempt() -> Dictionary:
	if _attempts.is_empty():
		return {}
	return _attempts[_attempt_picker.selected]


func attempt_by_id(id: String) -> Dictionary:
	for attempt in _attempts:
		if attempt["id"] == id:
			return attempt
	return {}


func attempt_number(id: String) -> int:
	return _attempts.find(attempt_by_id(id)) + 1


func add_attempt(attempt: Dictionary) -> void:
	var selection: String = selected_attempt().get("id", attempt["id"])
	_attempts.append(attempt)
	_update_attempt_picker(selection)


func finish_attempt(attempt: Dictionary) -> void:
	var selection: String = selected_attempt()["id"]
	if attempt["state"] == "completed":
		selection = attempt["id"]
	_update_attempt_picker(selection)
	set_status(attempt_state_label(attempt["state"]), attempt["error"])


func _update_attempt_picker(selected_id: String) -> void:
	if _attempts.is_empty():
		return
	_attempt_picker.clear()
	for index in _attempts.size():
		var attempt := _attempts[index]
		_attempt_picker.add_item("Attempt %d · %s" % [index + 1, attempt_state_label(attempt["state"])])
		if attempt["id"] == selected_id:
			_attempt_picker.select(index)
	_attempt_picker.disabled = false
	_details_button.disabled = false
	run_button.text = "Retry"
	refresh_preview()


func _select_attempt(_index: int) -> void:
	refresh_preview()
	workspace_changed.emit()


func refresh_preview() -> void:
	var attempt := selected_attempt()
	var image := Image.new()
	var bytes := Store.load_attempt_png(attempt)
	var available := not bytes.is_empty() and image.load_png_from_buffer(bytes) == OK and not image.is_empty()
	variation_button.disabled = not available
	_apply.disabled = not available
	inspect_button.visible = available
	inspect_button.text = "Review sheet / Apply SpriteFrames" if attempt.get("sheet", {}).get("enabled", false) else "Export resized PNG…"
	if review.visible and (not available or attempt.id != review.attempt_id):
		review.hide()
	_empty_preview.visible = not available
	_image_info.visible = available
	_import_timer.stop()
	_project_path = ""
	_set_project_status("", false)
	if available:
		_preview.texture = ImageTexture.create_from_image(image)
		_empty_preview.tooltip_text = ""
		_image_info.text = _describe_image(image, attempt.get("image_settings", {}))
		if Engine.is_editor_hint():
			_track_project_image(attempt)
		return
	_preview.texture = null
	match attempt.get("state"):
		"completed":
			_empty_preview.text = "Saved PNG missing or changed.\nRestore the original file, then Refresh."
			_empty_preview.tooltip_text = attempt["path"]
		null:
			_empty_preview.text = "No image to preview"
		_:
			_empty_preview.text = attempt_state_label(attempt["state"]) + " · See Details"
	if attempt.get("state") != "completed":
		_empty_preview.tooltip_text = ""


static func _describe_image(image: Image, settings: Dictionary) -> String:
	var has_transparency := image.detect_alpha() != Image.ALPHA_NONE
	var text := "Actual: %d × %d px · %s" % [
		image.get_width(), image.get_height(), "Contains transparency" if has_transparency else "Opaque"]
	var requested := PackedStringArray()
	var size: Variant = settings.get("size")
	var background_mode: String = settings.get("background", "")
	if size is String and not size.is_empty():
		requested.append(size.replace("x", " × ") + " px")
	if not background_mode.is_empty():
		requested.append(background_mode.capitalize())
	var quality_level: String = settings.get("quality", "")
	if not quality_level.is_empty():
		requested.append(quality_level.capitalize() + " quality")
	if not requested.is_empty():
		text += "\nRequested: " + " · ".join(requested)
	if background_mode == "transparent" and not has_transparency:
		text += "\nReview: Transparency was requested. The saved PNG is opaque."
	elif background_mode == "opaque" and has_transparency:
		text += "\nReview: An opaque background was requested. The saved PNG contains transparency."
	return text


func _review_sheet() -> void:
	var attempt := selected_attempt()
	if Store.load_attempt_png(attempt).is_empty():
		refresh_preview()
		return
	review.requested_size = OpenAIService.IMAGE_SIZES.get(attempt.get("image_settings", {}).get("size", ""), Vector2i.ZERO)
	review.inspect(_preview.texture, attempt)
	review.popup_centered_clamped(Vector2i(850, 640), 0.9)


func _export_copy() -> String:
	var attempt := selected_attempt()
	if not review.ready_to_export() or review.export_png.disabled or attempt.get("id") != review.attempt_id:
		return ""
	var path := Store.export_copy(attempt, review.source.get_image())
	if path.is_empty():
		review.notice.text = "Could not save a separate copy. Check the original PNG and project write access."
		return ""
	var filesystem := EditorInterface.get_resource_filesystem()
	if not filesystem.is_scanning() and not filesystem.is_importing():
		filesystem.update_file(path)
		if not ResourceLoader.exists(path):
			filesystem.scan()
	review.notice.text = "Exported " + path
	return path


func _export_frames() -> void:
	if not review.ready_to_export() or review.apply.disabled:
		return
	var attempt := selected_attempt()
	if attempt.get("id") != review.attempt_id or Store.load_attempt_png(attempt).is_empty():
		review.notice.text = "Restore the saved PNG and reopen the review."
		return
	var png_path := ""
	var texture: Texture2D
	if review.method_picker.selected == 0:
		_apply_selected()
		if _create_sprite.disabled:
			review.notice.text = _apply_status.text + " Once imported, press Apply SpriteFrames again."
			return
		texture = _ready_project_texture()
		png_path = _project_path
	else:
		png_path = _export_copy()
		if png_path.is_empty():
			return
		if ResourceLoader.exists(png_path, "Texture2D"):
			texture = ResourceLoader.load(png_path, "Texture2D") as Texture2D
	if texture == null:
		review.notice.text = "Waiting for PNG import. Press Apply SpriteFrames again after import."
		return
	var path := review.save_frames(texture, png_path)
	if path.is_empty():
		review.notice.text = "Could not save SpriteFrames. Check dimensions and write access."
		return
	EditorInterface.get_resource_filesystem().update_file(path)
	review.notice.text = "Saved " + path + ". Assign it to AnimatedSprite2D → Sprite Frames."


func _apply_selected() -> void:
	var attempt := selected_attempt()
	var error := Store.apply_png(attempt, asset_name.text, _attempt_picker.selected + 1)
	if error == ERR_FILE_CORRUPT:
		refresh_preview()
		_set_project_status("Restore the original saved PNG, then select Refresh.", false)
	elif error == ERR_ALREADY_EXISTS:
		_set_project_status("The project PNG contains different bytes. Restore or move it before applying.", false)
	elif error != OK:
		_set_project_status("Could not apply the PNG (%s)." % error_string(error), false)
	else:
		_track_project_image(attempt)


func _track_project_image(attempt: Dictionary) -> void:
	_import_timer.stop()
	_project_path = Store.project_image_path(attempt)
	if not FileAccess.file_exists(_project_path):
		return
	if FileAccess.get_sha256(_project_path) != attempt["sha256"]:
		_set_project_status("The project PNG contains different bytes. Restore or move it before applying.", false)
		return
	_scan_requested = false
	_import_deadline = Time.get_ticks_msec() + 15000
	_check_project_import()


func _check_project_import() -> void:
	if not FileAccess.file_exists(_project_path):
		_import_timer.stop()
		_set_project_status("The project PNG is missing. Apply the saved attempt again.", false)
		return
	var filesystem := EditorInterface.get_resource_filesystem()
	if not filesystem.is_scanning() and not filesystem.is_importing():
		if _imported_texture() != null:
			_import_timer.stop()
			_set_project_status("Applied · Node tab for actions: " + _project_path.get_file(), true)
			_apply_status.tooltip_text = _project_path
			return
		if not _scan_requested:
			_scan_requested = true
			filesystem.scan()
	if Time.get_ticks_msec() >= _import_deadline:
		_import_timer.stop()
		_set_project_status("PNG import is unavailable. Check Godot’s Import dock, then select Apply again.", false)
	else:
		_set_project_status("Waiting for Godot to import the PNG…", false)
		if _import_timer.is_stopped():
			_import_timer.start()


func _imported_texture() -> Texture2D:
	var filesystem := EditorInterface.get_resource_filesystem()
	if filesystem.is_scanning() or filesystem.is_importing() or not FileAccess.file_exists(_project_path):
		return null
	var directory := filesystem.get_filesystem_path(_project_path.get_base_dir())
	if directory == null:
		return null
	var index := directory.find_file_index(_project_path.get_file())
	if index < 0 or not directory.get_file_import_is_valid(index):
		return null
	if not ResourceLoader.exists(_project_path, "Texture2D"):
		return null
	return ResourceLoader.load(_project_path, "Texture2D") as Texture2D


func _ready_project_texture() -> Texture2D:
	var attempt := selected_attempt()
	if not FileAccess.file_exists(_project_path) or FileAccess.get_sha256(_project_path) != attempt["sha256"]:
		_set_project_status("The project PNG is missing or changed. Check it before applying again.", false)
		return null
	var texture := _imported_texture()
	if texture == null:
		_track_project_image(attempt)
	return texture


func _set_project_status(message: String, applied: bool) -> void:
	_apply_status.text = message
	_apply_status.visible = not message.is_empty()
	_apply_status.tooltip_text = ""
	_create_sprite.disabled = not applied
	_reveal.disabled = not applied


func _create_scene_sprite() -> void:
	var texture := _ready_project_texture()
	if texture == null:
		return
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null or not (scene is CanvasItem or scene.get_class() == "Node"):
		_set_project_status("Open a compatible 2D scene to create a Sprite2D.", true)
		return
	var sprite := Sprite2D.new()
	sprite.name = "%sAttempt%d" % [title.replace(" ", ""), _attempt_picker.selected + 1]
	sprite.texture = texture
	sprite.position = Vector2.ZERO
	undo_redo.create_action("Create Sprite2D from SpriteBranch", UndoRedo.MERGE_DISABLE, scene)
	undo_redo.add_do_method(scene, &"add_child", sprite, true)
	undo_redo.add_do_property(sprite, &"owner", scene)
	undo_redo.add_undo_method(scene, &"remove_child", sprite)
	undo_redo.add_do_reference(sprite)
	undo_redo.commit_action()
	_set_project_status("Created " + sprite.name + ".", true)


func _reveal_texture() -> void:
	if _ready_project_texture() != null:
		EditorInterface.select_file(_project_path)


func _show_attempt_details() -> void:
	var attempt := selected_attempt()
	_details_text.text = (
		"Attempt %s · %s\n%s\n\nOriginal prompt\n%s\n\nRefined prompt\n%s\n\n"
		+ "Style preset\n%s\n\nModels\n%s → %s\n\nImage settings\n%s"
	) % [attempt["id"], attempt_state_label(attempt["state"]), attempt["error"],
		attempt["original_prompt"], attempt["refined_prompt"], attempt["style_preset"],
		attempt["prompt_model"], attempt["image_model"], JSON.stringify(attempt.get("image_settings", {}))]
	_details_text.text += "\n\nProvider\n" + attempt.get("provider", "OpenAI API")
	if attempt.has("effort"):
		_details_text.text += "\nReasoning: " + attempt.effort + "\nSent prompt\n" + attempt.sent_prompt
	if attempt.has("sheet"):
		_details_text.text += "\n\nSheet request\n" + JSON.stringify(attempt.sheet)
	if not source_id.is_empty():
		_details_text.text += "\n\nFixed source\nNode %s\nAttempt %s" % [parent_id, source_id]
	if attempt["state"] == "completed":
		_details_text.text += "\n\nSaved PNG\n" + attempt["path"]
		if _image_info.visible:
			_details_text.text += "\n\n" + _image_info.text
	_details.popup_centered(Vector2i(560, 370))


static func attempt_state_label(state: String) -> String:
	return "In progress" if state == "pending" else state.capitalize()
