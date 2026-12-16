extends Node2D

const Fight = preload("res://demo/solar_rush/fight_preview.gd")
const MATCH_SCENE := preload("res://demo/solar_rush/fight_preview.tscn")
const SWEEP := preload("res://demo/solar_rush/title_sweep.gdshader")
const NAVY := Color("#101426")
const GOLD := Color("#ffd65a")
const ORANGE := Color("#ff7626")
const CYAN := Color("#27e8ff")
const BLUE := Color("#247aff")
const CREAM := Color("#fff4da")
const WIPE_TIME := 0.19
const RELEASE_TIME := 0.13
const POSE_HOLD := 0.18
const ENTRANCE := 0.28

enum State { HOME, STARTING, FIGHT, RESULT, RETURNING }

@onready var home: Node2D = $Home
@onready var menu: Node2D = $Interface/Menu
@onready var logo: Node2D = $Interface/Menu/Logo
@onready var play: Button = $Interface/Menu/Play
@onready var hud: Node2D = $Interface/HUD
@onready var result: Node2D = $Interface/Result
@onready var heading: Node2D = $Interface/Result/Heading
@onready var wipe: Node2D = $Interface/Wipe

var state := State.HOME
var clock := 0.0
var fight: Fight
var bold := FontVariation.new()
var outcome := ""
var accents := [GOLD, ORANGE]
# Only the damage trail needs history. The solid bars and digits read live HP.
var trail_start := [0.0, 0.0]
var trail_age := [1.0, 1.0]
var last_display := [0, 0]


func _ready() -> void:
	var window := get_window()
	window.content_scale_size = Vector2i(768, 512)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 1.2
	_style_word(logo.get_node("Solar"), GOLD, ORANGE)
	_style_word(logo.get_node("Rush"), CYAN, BLUE)
	logo.get_node("Solar").position.x = -140
	logo.get_node("Rush").position.x = 165
	logo.draw.connect(_draw_logo)
	$Home/Embers.draw.connect(_draw_embers)
	play.add_theme_font_override("font", bold)
	for key in ["font_color", "font_focus_color", "font_disabled_color"]:
		play.add_theme_color_override(key, CREAM)
	play.add_theme_color_override("font_hover_color", GOLD)
	play.pressed.connect(_start)
	$Interface/Menu/Play/Plate.draw.connect(_draw_plate)
	hud.draw.connect(_draw_hud)
	result.draw.connect(_draw_result)
	wipe.draw.connect(_draw_wipe)
	_enter_home()


func _enter_home() -> void:
	state = State.HOME
	clock = 0.0
	play.disabled = false
	play.grab_focus()
	_animate_home()


func _start() -> void:
	if state != State.HOME:
		return
	state = State.STARTING
	clock = 0.0
	play.disabled = true
	play.release_focus()


func _process(delta: float) -> void:
	clock += delta
	match state:
		State.HOME:
			_animate_home()
		State.STARTING:
			if clock < RELEASE_TIME:
				play.scale = Vector2.ONE * lerpf(0.91, 1.03, smoothstep(0.0, RELEASE_TIME, clock))
			else:
				_transition(clock - RELEASE_TIME, true)
		State.FIGHT, State.RESULT:
			for i in 2:
				trail_age[i] += delta
			hud.queue_redraw()
			if state == State.RESULT:
				_animate_result()
		State.RETURNING:
			_transition(clock, false)


func _transition(elapsed: float, starting: bool) -> void:
	# Stop at full cover for the swap, even on a long frame.
	var covered_scene_pending := fight == null if starting else fight != null
	if covered_scene_pending:
		wipe.position.x = lerpf(-900, 0, minf(elapsed / WIPE_TIME, 1.0))
		if elapsed >= WIPE_TIME:
			if starting:
				_mount_fight()
			else:
				_restore_home()
			clock = WIPE_TIME + (RELEASE_TIME if starting else 0.0)
		return
	wipe.position.x = lerpf(0, 900, minf((elapsed - WIPE_TIME) / WIPE_TIME, 1.0))
	if elapsed >= 2.0 * WIPE_TIME:
		if starting:
			state = State.FIGHT
			clock = 0.0
			fight.process_mode = Node.PROCESS_MODE_INHERIT
		else:
			_enter_home()


func _mount_fight() -> void:
	home.hide()
	home.process_mode = Node.PROCESS_MODE_DISABLED
	menu.hide()
	fight = MATCH_SCENE.instantiate() as Fight
	fight.embedded = true
	fight.process_mode = Node.PROCESS_MODE_DISABLED
	fight.health_changed.connect(_health_changed)
	fight.fight_finished.connect(_finished)
	$FightContainer.add_child(fight)
	last_display = [fight.kairo.hp, fight.veska.hp]
	for i in 2:
		trail_start[i] = last_display[i]
		trail_age[i] = 1.0
	hud.show()
	hud.queue_redraw()


func _restore_home() -> void:
	fight.process_mode = Node.PROCESS_MODE_DISABLED
	$FightContainer.remove_child(fight)
	fight.queue_free()
	fight = null
	hud.hide()
	trail_start.fill(0.0)
	trail_age.fill(1.0)
	last_display.fill(0)
	result.hide()
	outcome = ""
	home.process_mode = Node.PROCESS_MODE_INHERIT
	home.show()
	menu.show()
	play.scale = Vector2.ONE
	logo.scale = Vector2.ONE * 0.78
	_sweep_logo(-100)


func _trail(i: int) -> float:
	return lerpf(trail_start[i], last_display[i], smoothstep(0.12, 0.42, trail_age[i]))


func _health_changed(kairo_hp: int, veska_hp: int) -> void:
	var values := [kairo_hp, veska_hp]
	for i in 2:
		if values[i] != last_display[i]:
			trail_start[i] = _trail(i)
			last_display[i] = values[i]
			trail_age[i] = 0.0
	hud.queue_redraw()


func _finished(kairo_hp: int, veska_hp: int) -> void:
	if state != State.FIGHT:
		return
	state = State.RESULT
	clock = 0.0
	if kairo_hp == 0 and veska_hp == 0:
		outcome = "DOUBLE KO"
		accents = [ORANGE, CYAN]
	elif veska_hp == 0:
		outcome = "YOU WIN"
		accents = [GOLD, ORANGE]
	else:
		outcome = "YOU LOSE"
		accents = [CREAM, Color("#ff3924")]
	_style_word(heading, accents[0], accents[1])
	result.queue_redraw()


func _pop(t: float) -> float:
	if t < 0.68:
		return lerpf(0.78, 1.045, 1.0 - pow(1.0 - t / 0.68, 3))
	return lerpf(1.045, 1.0, smoothstep(0.68, 1.0, t))


func _animate_result() -> void:
	var t := clock - POSE_HOLD
	if t < 0:
		return
	result.show()
	heading.scale.y = _pop(t / ENTRANCE)
	heading.scale.x = heading.scale.y
	heading.material.set_shader_parameter("sweep_x", lerpf(-100, 1000, smoothstep(0.24, 1.1, t)))
	if t >= ENTRANCE + 2.2:
		state = State.RETURNING
		clock = 0.0
		wipe.position.x = -900


func _animate_home() -> void:
	logo.scale = Vector2.ONE * _pop(clock / 0.42)
	logo.position.y = 108 + 2 * sin(clock * 2.6)
	_sweep_logo(lerpf(-100, 1000, smoothstep(0.4, 1.14, fmod(clock, 3.0))))
	var size := 1.0 + 0.013 * sin(clock * 3.4)
	if play.is_hovered():
		size += 0.045
	play.scale = Vector2.ONE * (0.93 if play.button_pressed else size)
	$Interface/Menu/Play/Plate.queue_redraw()
	$Home/Embers.queue_redraw()


func _sweep_logo(x: float) -> void:
	for word in logo.get_children():
		word.material.set_shader_parameter("sweep_x", x)


func _style_word(node: Node2D, top: Color, bottom: Color) -> void:
	if not node.material:
		var ink := ShaderMaterial.new()
		ink.shader = SWEEP
		node.material = ink
		node.draw.connect(_draw_word.bind(node))
	node.material.set_shader_parameter("top_ink", top)
	node.material.set_shader_parameter("bottom_ink", bottom)
	node.material.set_shader_parameter("sweep_x", -100)
	node.queue_redraw()


func _draw_word(node: Node2D) -> void:
	var label := outcome if node == heading else String(node.name).to_upper()
	if label.is_empty():
		return
	var width := bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 90).x
	var target := 300.0 if label == "SOLAR" else 250.0
	if node == heading:
		target = minf(552.0, width)
	node.draw_set_transform(Vector2.ZERO, 0, Vector2(target / width, 1))
	var origin := Vector2(-width * 0.5, 32)
	node.draw_string_outline(bold, origin + Vector2(0, 7), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 90, 10, NAVY)
	node.draw_string_outline(bold, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 90, 8, NAVY)
	node.draw_string_outline(bold, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 90, 2, Color.WHITE)
	node.draw_string(bold, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 90, Color.WHITE)


# Slanted plates share the same cut across the title, controls and HUD.
func _plate(node: Node2D, x: float, y: float, w: float, h: float, cut: float, color: Color) -> void:
	node.draw_colored_polygon(PackedVector2Array([
		Vector2(x + cut, y), Vector2(x + w, y),
		Vector2(x + w - cut, y + h), Vector2(x, y + h)
	]), color)


func _draw_logo() -> void:
	_plate(logo, -315, -39, 630, 92, 28, NAVY)
	_plate(logo, -330, -45, 344, 6, 9, GOLD)
	_plate(logo, 32, -45, 288, 6, 9, CYAN)
	_plate(logo, -298, 53, 308, 7, 10, ORANGE)
	_plate(logo, 13, 53, 305, 7, 10, BLUE)
	_plate(logo, -220, 63, 426, 3, 8, CREAM)
	for i in 3:
		_plate(logo, -343 + 9*i, -27 + 19*i, 62, 8, 13, ORANGE)
		_plate(logo, 281 - 9*i, 19 - 19*i, 62, 8, 13, CYAN)
	_plate(logo, 1, -60, 46, 132, 40, CREAM)


func _draw_embers() -> void:
	var embers: Node2D = $Home/Embers
	for i in 22:
		var phase := fmod(clock * (0.16 + 0.025 * (i % 4)) + i * 0.618, 1.0)
		var x := 22 + (i * 79) % 318 + 8 * sin(phase * TAU)
		var p := Vector2(x if i % 2 else 768 - x, 410 - phase * 260).round()
		embers.draw_rect(Rect2(p, Vector2(2 + i % 3, 2)), Color(GOLD if i % 2 else CYAN, 0.72 * sin(phase * PI)))


func _draw_plate() -> void:
	var face: Node2D = $Interface/Menu/Play/Plate
	var hot := play.is_hovered() or play.button_pressed
	_plate(face, -115, -35, 230, 77, 19, NAVY)
	_plate(face, -110, -32, 220, 64, 17, CREAM if hot else GOLD)
	_plate(face, -106, -29, 212, 58, 16, Color("#332249") if hot else NAVY)
	_plate(face, -93, 31, 112, 5, 6, ORANGE)
	_plate(face, 23, 31, 68, 5, 6, CYAN)
	for side in [-1, 1]:
		var x: float = side * (68 + 3 * sin(clock * 5))
		var color := GOLD if side < 0 else CYAN
		face.draw_polyline(PackedVector2Array([Vector2(x, -9), Vector2(x - side * 9, 0), Vector2(x, 9)]), color, 5)
		if play.has_focus():
			_plate(face, side * 118 - 9, -14, 18, 28, 8, color)


func _caption(label: String, x: float, y: float, size: int, color: Color, align: float = 0.0) -> void:
	var width := bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	hud.draw_string(bold, Vector2(roundf(x - width * align), y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw_hud() -> void:
	if not fight:
		return
	for i in 2:
		var hp := fight.kairo.hp if i == 0 else fight.veska.hp
		var accent := GOLD if i == 0 else CYAN
		var base := ORANGE if i == 0 else BLUE
		if hp > 0 and hp < 25:
			accent = accent.lerp(Color("#ff4837"), 0.48 + 0.2 * sin(clock * 7))
		# Mirror geometry only. Both bars drain from the center outward.
		hud.draw_set_transform(Vector2(20 if i == 0 else 748, 14), 0, Vector2(1 if i == 0 else -1, 1))
		_plate(hud, -4, -2, 344, 49, 12, NAVY)
		_plate(hud, 8, 0, 44, 22, 6, accent)
		hud.draw_rect(Rect2(0, 25, 324, 18), Color("#392e4b"))
		hud.draw_rect(Rect2(0, 25, _trail(i) * 3.24, 18), Color("#ff917d"))
		var flash := 1.0 - smoothstep(0, 0.09, trail_age[i])
		hud.draw_rect(Rect2(0, 25, hp * 3.24, 18), base.lerp(CREAM, flash))
		hud.draw_rect(Rect2(0, 25, hp * 3.24, 11), accent.lerp(Color.WHITE, flash))
		hud.draw_rect(Rect2(0, 25, hp * 3.24, 2), Color(1, 1, 1, 0.58))
		for tick in range(1, 10):
			hud.draw_rect(Rect2(roundf(32.4 * tick), 25, 2, 18), Color(NAVY, 0.42))
		hud.draw_set_transform(Vector2.ZERO)
		_caption("P1" if i == 0 else "CPU", 50 if i == 0 else 718, 31, 14, NAVY, 0.5)
		_caption("KAIRO" if i == 0 else "VESKA", 79 if i == 0 else 689, 32, 18, CREAM, i)
		_caption(str(hp), 344 if i == 0 else 424, 32, 19, accent, 1 - i)
	_plate(hud, 355, 16, 58, 40, 10, NAVY)
	_caption("VS", 384, 43, 20, CREAM, 0.5)


func _draw_result() -> void:
	result.draw_rect(Rect2(-384, -192, 768, 512), Color(NAVY, 0.32))
	_plate(result, -315, -43, 630, 96, 30, NAVY)
	for i in 2:
		_plate(result, -330 + i * 60, -50 + i * 105, 600, 6, 12, accents[i])
		_plate(result, -355 + i * 606, -33 + i * 58, 104, 12, 16, accents[i])


func _draw_wipe() -> void:
	# The slant costs 104 px on opposite corners. Leave 8 px beyond both edges.
	_plate(wipe, -112, 0, 992, 512, 104, NAVY)
	for i in 2:
		var x := -124 + i * 900
		_plate(wipe, x, 0, 116, 512, 104, ORANGE if i == 0 else CYAN)
		_plate(wipe, x - 9, 0, 108, 512, 104, CREAM)
