@tool
extends HFlowContainer

enum { QUIET, GOOD, BUSY, BAD }
const COLORS := ["#98a3ac", "#48cf94", "#ffcb58", "#ff716a"]
const SECONDS := [0.0, 1.0, 0.5, 0.2]
var buttons: Array[Button] = []
var pages: Array[VBoxContainer] = []
var panel := PanelContainer.new()
var active := -1
var _dots: Array[Label] = []
var _states: Array[int] = []
var _tweens: Array[Tween] = []
var _reduced := false


func _ready() -> void:
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("#202832")
	surface.border_color = Color("#77899e")
	surface.set_border_width_all(1)
	surface.set_corner_radius_all(5)
	surface.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", surface)
	panel.top_level = true
	panel.z_index = 100
	panel.hide()
	add_child(panel)
	get_viewport().size_changed.connect(_position_panel)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			close()
	)


func section(title: String) -> VBoxContainer:
	var i := buttons.size()
	var button := Button.new()
	button.text = title if i == 0 else "       " + title
	button.toggle_mode = true
	button.toggled.connect(_toggle.bind(i))
	button.item_rect_changed.connect(_position_panel)
	add_child(button)
	buttons.append(button)
	var dot := Label.new()
	dot.text = "●"
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(dot)
	dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	dot.position.x = 7
	dot.visible = i > 0
	_dots.append(dot)
	_states.append(-1)
	_tweens.append(null)
	var page := VBoxContainer.new()
	page.size.x = 396
	page.hide()
	panel.add_child(page)
	pages.append(page)
	page.minimum_size_changed.connect(_position_panel, CONNECT_DEFERRED)
	status(i, title, QUIET)
	return page


func status(i: int, description: String, state: int) -> void:
	buttons[i].tooltip_text = description
	if i == 3:
		buttons[i].text = "       " + description
	if _states[i] != state:
		_states[i] = state
		_animate(i)


func reduce_motion(enabled: bool) -> void:
	_reduced = enabled
	for i in buttons.size():
		_animate(i)


func _animate(i: int) -> void:
	if _tweens[i] != null:
		_tweens[i].kill()
		_tweens[i] = null
	var dot := _dots[i]
	var state := _states[i]
	dot.modulate = Color.WHITE
	dot.add_theme_color_override("font_color", Color(COLORS[state]))
	if _reduced or state == QUIET:
		return
	var tween := create_tween().set_loops(3 if state == BAD else 0)
	_tweens[i] = tween
	tween.tween_property(dot, "modulate:a", 0.4, SECONDS[state])
	tween.tween_property(dot, "modulate:a", 1.0, SECONDS[state])


func close() -> void:
	if active >= 0:
		buttons[active].button_pressed = false


func _toggle(open: bool, i: int) -> void:
	if open:
		close()
	pages[i].visible = open
	panel.visible = open
	active = i if open else -1
	_position_panel()


func _position_panel() -> void:
	if active < 0 or not is_inside_tree():
		return
	var bounds := get_viewport_rect().grow(-6)
	var anchor := buttons[active].get_global_rect()
	panel.size = Vector2(minf(420, bounds.size.x), 0)
	var limit := bounds.end - panel.size
	var pos := Vector2(anchor.position.x, anchor.end.y + 4)
	if pos.y > limit.y:
		pos.y = anchor.position.y - panel.size.y - 4
	panel.global_position = pos.min(limit).max(bounds.position)


func _input(event: InputEvent) -> void:
	if active < 0:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		if not panel.get_global_rect().has_point(event.position) and not buttons[active].get_global_rect().has_point(event.position):
			close()
