@tool
extends AcceptDialog

signal apply_requested
signal export_requested

const Geometry = preload("export_geometry.gd")
var method_picker := OptionButton.new()
var presets := OptionButton.new()
var width_input := SpinBox.new()
var height_input := SpinBox.new()
var controls := HFlowContainer.new()
var geometry := Label.new()
var outcome := Label.new()
var export_png := Button.new()
var original: Texture2D
var single := false
var grid_size := Vector2i.ONE
var _valid := false
var _rendered_mode := -1
var _rendered_target := Vector2i.ZERO
var _redraw_timer := Timer.new()
var _custom := HBoxContainer.new()
var _method_row := HBoxContainer.new()
var _reason := ""
var atlas := TextureRect.new()
var preview := TextureRect.new()
var fps := SpinBox.new()
var repeat := CheckBox.new()
var position_label := Label.new()
var play: Button
var timer := Timer.new()
var notice := Label.new()
var accept_size := CheckBox.new()
var apply := Button.new()
var grid := CheckBox.new()
var requested_size: Vector2i
var frame := 0
var data := {}
var source: Texture2D
var attempt_id := ""


func _ready() -> void:
	title = "Sprite sheet review"
	get_ok_button().text = "Close"
	var body := VBoxContainer.new()
	body.size = Vector2(730, 420)
	add_child(body)
	for label: Label in [geometry, outcome]:
		label.size.x = 740
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(geometry)
	body.add_child(_method_row)
	for caption in ["Original", "Pad cells · no scaling", "Fit · nearest (pixel art)", "Fit · smooth"]:
		method_picker.add_item(caption)
	_method_row.add_child(method_picker)
	_method_row.add_child(presets)
	method_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	presets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	presets.add_item("Requested size")
	for size: Vector2i in Geometry.PRESETS:
		presets.add_item(Geometry.dimensions(size))
	presets.add_item("Custom output")
	presets.add_item("Custom per frame")
	body.add_child(_custom)
	for spin: SpinBox in [width_input, height_input]:
		spin.min_value = 1
		spin.max_value = Geometry.MAX_SIDE
		spin.rounded = true
		spin.prefix = "Width" if spin == width_input else "Height"
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.value_changed.connect(_queue_preview)
		_custom.add_child(spin)
	method_picker.item_selected.connect(_configure)
	presets.item_selected.connect(_configure)
	add_child(_redraw_timer)
	_redraw_timer.one_shot = true
	_redraw_timer.wait_time = 0.2
	_redraw_timer.timeout.connect(_render)
	body.add_child(outcome)
	var images := HBoxContainer.new()
	body.add_child(images)
	for view: TextureRect in [atlas, preview]:
		view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		view.custom_minimum_size = Vector2(220, 220)
		view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		images.add_child(view)
	images.size_flags_vertical = Control.SIZE_EXPAND_FILL
	atlas.draw.connect(_draw_grid)
	controls.size.x = 730
	body.add_child(controls)
	grid.text = "Grid"
	grid.button_pressed = true
	grid.toggled.connect(func(_on: bool) -> void: atlas.queue_redraw())
	controls.add_child(grid)
	for item in ["Previous", "Play", "Next"]:
		var button := Button.new()
		button.text = item
		controls.add_child(button)
		if item == "Play":
			play = button
			button.pressed.connect(_play)
		else:
			button.pressed.connect(_step.bind(1 if item == "Next" else -1))
	controls.add_child(position_label)
	fps.min_value = 1
	fps.max_value = 60
	fps.value = 8
	fps.suffix = "FPS"
	fps.value_changed.connect(func(rate: float) -> void: timer.wait_time = 1.0 / rate)
	controls.add_child(fps)
	repeat.text = "Loop"
	controls.add_child(repeat)
	notice.size.x = 730
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(notice)
	accept_size.toggled.connect(_confirm)
	body.add_child(accept_size)
	apply.text = "Apply SpriteFrames"
	apply.pressed.connect(func() -> void: apply_requested.emit())
	var actions := HBoxContainer.new()
	body.add_child(actions)
	export_png.text = "Export PNG copy"
	export_png.pressed.connect(func() -> void: export_requested.emit())
	actions.add_child(export_png)
	actions.add_child(apply)
	apply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	export_png.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(timer)
	timer.timeout.connect(_tick)
	visibility_changed.connect(_pause)


func inspect(texture: Texture2D, attempt: Dictionary) -> void:
	_pause()
	_redraw_timer.stop()
	original = texture
	attempt_id = attempt.get("id", "")
	single = not attempt.has("sheet")
	title = "Export image" if single else "Sprite sheet review"
	data = {"columns":1, "rows":1, "frames":1} if single else {}
	if attempt.get("sheet") is Dictionary:
		data = attempt.sheet.duplicate(true)
	controls.visible = not single
	preview.visible = not single
	apply.visible = not single
	method_picker.set_item_disabled(Geometry.PAD, single)
	method_picker.select(Geometry.ORIGINAL)
	presets.set_item_disabled(presets.item_count - 1, single)
	presets.select(0)
	grid.button_pressed = true
	fps.value = 8
	repeat.button_pressed = data.get("loop", false)
	frame = 0
	_method_row.show()
	_reason = ""
	if texture == null or not Geometry.valid_grid(data, Vector2i(texture.get_size())) or (not single and data.frames < 2):
		_reason = "Missing or invalid grid, frame count or source. Restore the saved attempt."
		_method_row.hide()
		geometry.text = _reason
		_invalid(_reason)
		return
	grid_size = Vector2i(data.columns, data.rows)
	var actual := Vector2i(original.get_size())
	var request := Geometry.dimensions(requested_size) if requested_size != Vector2i.ZERO else "unknown"
	geometry.text = "Original %s px   ·   Requested %s px" % [Geometry.dimensions(actual), request]
	if requested_size != Vector2i.ZERO and actual != requested_size:
		geometry.text += "   ·   Provider returned a different size."
	if not single:
		geometry.text += "\n%d frames   ·   %d columns × %d rows   ·   Requested cell %s px" % [
			data.frames, grid_size.x, grid_size.y, Geometry.dimensions(requested_size / grid_size)]
		if actual.x % grid_size.x or actual.y % grid_size.y:
			geometry.text += "\nActual cell %s × %s px. Fractional boundaries prevent exact slicing." % [
				str(float(actual.x) / grid_size.x), str(float(actual.y) / grid_size.y)]
		else:
			method_picker.set_item_disabled(Geometry.PAD, true)
	_configure(0)


func _configure(_index: int) -> void:
	presets.visible = method_picker.selected in [Geometry.NEAREST, Geometry.SMOOTH]
	_custom.visible = presets.visible and presets.selected >= presets.item_count - 2
	if _custom.visible:
		var initial := requested_size if requested_size != Vector2i.ZERO else Vector2i(original.get_size())
		if presets.selected == presets.item_count - 1:
			initial = initial / grid_size
		width_input.set_value_no_signal(initial.x)
		height_input.set_value_no_signal(initial.y)
	_redraw_timer.stop()
	_render()


func _target() -> Vector2i:
	var size := Vector2i(original.get_size())
	if method_picker.selected == Geometry.ORIGINAL:
		return size
	if method_picker.selected == Geometry.PAD:
		return Geometry.padded(size, grid_size)
	if presets.selected == 0:
		return requested_size
	if _custom.visible:
		var custom := Vector2i(width_input.value, height_input.value)
		return custom * grid_size if presets.selected == presets.item_count - 1 else custom
	return Geometry.PRESETS[presets.selected - 1]


func _queue_preview(_value: float) -> void:
	_invalid("Updating preview…")
	_redraw_timer.start()


func _invalid(message: String) -> void:
	_pause()
	_valid = false
	source = original
	atlas.texture = original
	preview.texture = null
	preview.hide()
	accept_size.hide()
	accept_size.set_pressed_no_signal(false)
	outcome.text = ""
	notice.text = message
	position_label.text = "Review"
	_confirm(false)
	atlas.queue_redraw()


func _render() -> void:
	_invalid("")
	if not _reason.is_empty():
		notice.text = _reason
		return
	var target := _target()
	var error := Geometry.problem(target, grid_size)
	if not error.is_empty():
		if method_picker.selected == Geometry.ORIGINAL and not single and (target.x % grid_size.x or target.y % grid_size.y):
			notice.text = "Choose Pad cells to keep every pixel, or Fit to resize each frame separately."
		else:
			notice.text = error
		return
	if method_picker.selected != Geometry.ORIGINAL:
		var derived := Geometry.derive(original.get_image(), grid_size, target, method_picker.selected)
		if derived == null:
			notice.text = "Could not create the selected output."
			return
		source = ImageTexture.create_from_image(derived)
	var filter := Control.TEXTURE_FILTER_NEAREST if method_picker.selected == Geometry.NEAREST else Control.TEXTURE_FILTER_LINEAR
	atlas.texture_filter = filter
	preview.texture_filter = filter
	atlas.texture = source
	_rendered_target = target
	_rendered_mode = method_picker.selected
	_valid = true
	frame = 0
	outcome.text = "Output %s px" % Geometry.dimensions(target)
	if not single:
		preview.show()
		outcome.text += "   ·   %s px per frame   ·   Left to right, then down" % Geometry.dimensions(target / grid_size)
		_show_frame()
	if method_picker.selected == Geometry.PAD:
		notice.text = "Transparent padding fills short cells. Rounded boundaries may still cut artwork. Check the grid."
	elif method_picker.selected != Geometry.ORIGINAL:
		notice.text = "Fit preserves proportions with transparent margins. Check the preview for detail loss or clipping."
	else:
		notice.text = "Original remains unchanged. Choose Fit for a resized copy." if single else "Check alignment, clipping and frame order."
	accept_size.visible = not single and (method_picker.selected != Geometry.ORIGINAL or requested_size != target)
	accept_size.text = "I checked the grid. Use these cells for playback and export."
	_confirm(false)
	atlas.queue_redraw()


func _confirm(on: bool) -> void:
	var enabled := _valid and (not accept_size.visible or on)
	if not enabled:
		_pause()
	for button: Control in controls.get_children():
		if button is Button and button != grid:
			button.disabled = not enabled
	apply.disabled = not enabled or single
	export_png.disabled = not enabled or method_picker.selected == Geometry.ORIGINAL


func ready_to_export() -> bool:
	return _valid and (not accept_size.visible or accept_size.button_pressed) and method_picker.selected == _rendered_mode and _target() == _rendered_target


func matches(texture: Texture2D) -> bool:
	return texture != null and source != null and texture.get_size() == source.get_size() \
		and Geometry.valid_grid(data, Vector2i(texture.get_size())) and Geometry.problem(Vector2i(texture.get_size()), grid_size).is_empty()


func _region(i: int) -> Rect2:
	var cell := source.get_size() / Vector2(data.columns, data.rows)
	return Rect2(Vector2(i % int(data.columns), floori(float(i) / data.columns)) * cell, cell)


func _texture(texture: Texture2D, i: int) -> AtlasTexture:
	var part := AtlasTexture.new()
	part.atlas = texture
	part.region = _region(i)
	part.filter_clip = true
	return part


func _draw_grid() -> void:
	if single or source == null or not _reason.is_empty() or not grid.button_pressed:
		return
	var ratio := atlas.size / source.get_size()
	var scale_factor := minf(ratio.x, ratio.y)
	var extent := source.get_size() * scale_factor
	var start := (atlas.size - extent) / 2
	for i in range(int(data.columns) + 1):
		var x := start + Vector2(extent.x * i / data.columns, 0)
		atlas.draw_line(x, x + Vector2(0, extent.y), Color.WHITE)
	for i in range(int(data.rows) + 1):
		var y := start + Vector2(0, extent.y * i / data.rows)
		atlas.draw_line(y, y + Vector2(extent.x, 0), Color.WHITE)
	if not _valid:
		return
	var area := _region(frame)
	atlas.draw_rect(Rect2(start + area.position * scale_factor, area.size * scale_factor), Color.AQUAMARINE, false, 3)


func _show_frame() -> void:
	preview.texture = _texture(source, frame)
	position_label.text = "%d / %d" % [frame + 1, data.frames]
	atlas.queue_redraw()


func _step(delta: int) -> void:
	if not ready_to_export() or single:
		return
	_pause()
	frame = posmod(frame + delta, int(data.frames))
	_show_frame()


func _pause() -> void:
	timer.stop()
	play.text = "Play"


func _play() -> void:
	if not ready_to_export() or single:
		return
	if not timer.is_stopped():
		_pause()
		return
	if frame == data.frames - 1 and not repeat.button_pressed:
		frame = 0
		_show_frame()
	play.text = "Pause"
	timer.start(1.0 / fps.value)


func _tick() -> void:
	if not ready_to_export() or single:
		_pause()
		return
	if frame == data.frames - 1 and not repeat.button_pressed:
		_pause()
		return
	frame = (frame + 1) % int(data.frames)
	_show_frame()


func build(texture: Texture2D) -> SpriteFrames:
	if single or not ready_to_export() or not matches(texture):
		return null
	var resource := SpriteFrames.new()
	var action: String = data.get("custom", "") if data.get("preset") == "Custom" else data.get("preset", "animation")
	var clip := StringName(action.strip_edges().validate_node_name().to_snake_case())
	if clip == &"":
		clip = &"animation"
	if clip != &"default":
		resource.rename_animation(&"default", clip)
	resource.set_animation_speed(clip, fps.value)
	resource.set_animation_loop(clip, repeat.button_pressed)
	for i in int(data.frames):
		resource.add_frame(clip, _texture(texture, i))
	return resource


func save_frames(texture: Texture2D, png_path: String) -> String:
	var resource := build(texture)
	if resource == null:
		return ""
	var path := png_path.get_basename() + ".tres"
	var suffix := 1
	while FileAccess.file_exists(path):
		suffix += 1
		path = png_path.get_basename() + "-%d.tres" % suffix
	if ResourceSaver.save(resource, path) != OK:
		return ""
	return path
