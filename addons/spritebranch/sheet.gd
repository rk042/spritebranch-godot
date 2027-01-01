@tool
extends VBoxContainer

signal changed
const ANIMATIONS := ["Idle", "Walk", "Run", "Jump", "Attack", "Hit Reaction", "Death", "Custom"]
const COUNTS := ["2", "4", "6", "8", "12", "16", "Custom"]
const DIRECTIONS := ["Right", "Left", "Front", "Back"]
var mode := OptionButton.new()
var options := VBoxContainer.new()
var animation := OptionButton.new()
var custom := LineEdit.new()
var count := OptionButton.new()
var frames := SpinBox.new()
var columns := SpinBox.new()
var rows := SpinBox.new()
var facing := OptionButton.new()
var loop := CheckBox.new()
var info := Label.new()
var reference := Label.new()
var output := Vector2i(1024, 1024)
var _updating := false


func _row(caption: String, controls: Array) -> void:
	var row := HBoxContainer.new()
	options.add_child(row)
	var label := Label.new()
	label.text = caption
	row.add_child(label)
	for item: Control in controls:
		row.add_child(item)
		item.size_flags_horizontal = SIZE_EXPAND_FILL


func _ready() -> void:
	add_child(mode)
	mode.add_item("Single Image")
	mode.add_item("Sprite Sheet")
	add_child(options)
	for item in ANIMATIONS:
		animation.add_item(item)
	for item in COUNTS:
		count.add_item(item)
	for item in DIRECTIONS:
		facing.add_item(item)
	for spin: SpinBox in [frames, columns, rows]:
		spin.min_value = 1
		spin.max_value = 128
		spin.rounded = true
	frames.min_value = 2
	frames.value = 4
	count.select(1)
	columns.value = 2
	rows.value = 2
	columns.suffix = "cols"
	rows.suffix = "rows"
	loop.text = "Loop"
	loop.button_pressed = true
	custom.placeholder_text = "Animation name"
	_row("Animation", [animation])
	options.add_child(custom)
	_row("Frames", [count, frames])
	_row("Grid", [columns, rows])
	_row("Facing", [facing, loop])
	for label: Label in [reference, info]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		options.add_child(label)
	mode.item_selected.connect(_update)
	animation.item_selected.connect(_update)
	facing.item_selected.connect(_update)
	count.item_selected.connect(_suggest)
	frames.value_changed.connect(_suggest)
	columns.value_changed.connect(_update)
	rows.value_changed.connect(_update)
	loop.toggled.connect(_update)
	custom.text_changed.connect(_update)
	_update()


func _suggest(_value: Variant) -> void:
	if _updating:
		return
	_updating = true
	if count.text != "Custom":
		frames.value = int(count.text)
	var best := INF
	for x in range(1, 129):
		var y := ceili(frames.value / x)
		if output.x % x or output.y % y:
			continue
		var score := (x * y - frames.value) + absf(log(float(output.x * y) / (output.y * x)))
		if score < best:
			best = score
			columns.value = x
			rows.value = y
	_updating = false
	_update()


func _update(_value: Variant = null) -> void:
	if _updating:
		return
	options.visible = mode.selected == 1
	custom.visible = animation.text == "Custom"
	frames.visible = count.text == "Custom"
	info.text = problem()
	if info.text.is_empty():
		info.text = "%d × %d px per frame · row order" % [output.x / columns.value, output.y / rows.value]
	changed.emit()


func problem() -> String:
	if mode.selected != 1:
		return ""
	if animation.text == "Custom" and custom.text.strip_edges().is_empty():
		return "Enter a custom animation name."
	if columns.value * rows.value < frames.value:
		return "Grid is too small for the frame count."
	if output.x % int(columns.value) or output.y % int(rows.value):
		return "Choose a grid that divides the PNG evenly."
	return ""


func snapshot() -> Dictionary:
	return {"enabled": mode.selected == 1, "preset": animation.text, "custom": custom.text,
		"count": count.text, "frames": int(frames.value), "columns": int(columns.value),
		"rows": int(rows.value), "direction": facing.text, "loop": loop.button_pressed}


func restore(data: Dictionary) -> void:
	if data.is_empty():
		return
	_updating = true
	mode.select(1 if data.enabled else 0)
	animation.select(ANIMATIONS.find(data.preset))
	custom.text = data.custom
	count.select(COUNTS.find(data.count))
	frames.value = data.frames
	columns.value = data.columns
	rows.value = data.rows
	facing.select(DIRECTIONS.find(data.direction))
	loop.button_pressed = data.loop
	_updating = false
	_update()


static func valid(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	for key in ["frames", "columns", "rows"]:
		var n: Variant = data.get(key)
		if not (n is int or n is float) or n < 1 or n > 128 or n != int(n):
			return false
	return data.frames >= 2 and data.get("preset") in ANIMATIONS and data.get("count") in COUNTS \
		and (data.count == "Custom" or int(data.count) == data.frames) and data.get("direction") in DIRECTIONS \
		and data.get("custom") is String and data.get("loop") is bool and data.get("enabled") is bool


static func instruction(data: Dictionary, pixels: Vector2i, background: String) -> String:
	var action: String = data.custom if data.preset == "Custom" else data.preset
	return ("Create a single %dx%d %s sprite sheet. %s, facing %s, %s. " +
		"%d ordered poses, left to right then top to bottom in %d columns and %d rows. " +
		"Each cell is %dx%d px. Leave trailing cells blank. Keep identity, scale and baseline fixed. " +
		"No gutters, labels, borders, clipping or grid lines.") % [pixels.x, pixels.y, background,
		action, data.direction, "seamless loop" if data.loop else "one shot", data.frames,
		data.columns, data.rows, pixels.x / data.columns, pixels.y / data.rows]
