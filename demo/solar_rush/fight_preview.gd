extends Node2D

signal health_changed(kairo_hp: int, veska_hp: int)
signal fight_finished(kairo_hp: int, veska_hp: int)

const Fighter = preload("res://demo/solar_rush/fighter.gd")
const LEFT := 112.0
const RIGHT := 656.0
const GAP := 58.0

@onready var kairo: Fighter = $Ground/Kairo
@onready var veska: Fighter = $Ground/Veska
@onready var effects := $Ground/Effects
@onready var diagnostics := get_node_or_null("Diagnostics") as Label

var cpu_wait := 0.0
var cpu_axis := 0
var ended := false
var last_hit := ""
var stop_ms := 0.0
var embedded := false
var _finish_sent := false


func _ready() -> void:
	if embedded and diagnostics:
		diagnostics.hide()
	var window := get_window()
	window.content_scale_size = Vector2i(768, 512)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	_restart()


func _restart() -> void:
	_finish_sent = false
	stop_ms = 0.0
	effects.reset()
	kairo.reset(229, 1)
	veska.reset(539, -1)
	ended = false
	last_hit = "None"
	cpu_axis = 0
	cpu_wait = randf_range(200, 400)
	_update_diagnostics()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_R and not embedded:
		_restart()
		return
	if ended or stop_ms > 0.0:
		return
	match event.keycode:
		KEY_W: kairo.start(&"jump")
		KEY_S: kairo.start(&"dodge")
		KEY_J: kairo.start(Fighter.KICK)
		KEY_K: kairo.start(Fighter.FLYING)


func _physics_process(delta: float) -> void:
	var axis := int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A))
	# Bound motion and contact samples even if a physics step is unusually long.
	var steps := maxi(1, ceili(delta * 120.0))
	var step_ms := delta * 1000.0 / steps
	for i in steps:
		var ms := step_ms
		# Consume frozen time before either normal combat or death progression.
		if stop_ms > 0.0:
			var frozen := minf(ms, stop_ms)
			stop_ms -= frozen
			ms -= frozen
			if stop_ms <= 0.0:
				effects.release_poses()
			if ms <= 0.0:
				continue
		if ended:
			if kairo.hp == 0:
				kairo.advance(ms, 0)
			if veska.hp == 0:
				veska.advance(ms, 0)
			if not _finish_sent and _settled(kairo) and _settled(veska):
				_finish_sent = true
				fight_finished.emit(kairo.hp, veska.hp)
			continue
		if kairo.free_to_act():
			kairo.face(1)
		if veska.free_to_act():
			veska.face(-1)
		_decide_cpu(ms)
		var was_attacking := veska.action == Fighter.KICK or veska.action == Fighter.FLYING
		var k_time := kairo.elapsed
		var v_time := veska.elapsed
		var old_x := Vector2(kairo.position.x, veska.position.x)
		var dx := kairo.advance(ms, axis)
		var vx := veska.advance(ms, cpu_axis)
		if was_attacking and veska.free_to_act():
			cpu_wait = randf_range(180, 400)
			cpu_axis = 0
		_move_pair(dx, vx)
		effects.motion(kairo, k_time, old_x.x)
		effects.motion(veska, v_time, old_x.y)
		_resolve_contacts()


# Timed poses are selected manually, so animation_finished never signals this hold.
func _settled(fighter: Fighter) -> bool:
	if fighter.hp > 0:
		return true
	return fighter.action == &"death" and fighter.elapsed >= Fighter.DURATION[&"death"] \
		and fighter.sprite.frame == fighter.sprite.sprite_frames.get_frame_count(&"death") - 1


func _decide_cpu(ms: float) -> void:
	if not veska.free_to_act():
		cpu_axis = 0
		return
	var distance := veska.position.x - kairo.position.x
	if cpu_axis < 0 and distance <= 82.0:
		cpu_axis = 0
	cpu_wait -= ms
	if cpu_wait > 0.0:
		return
	cpu_wait = randf_range(200, 400)
	cpu_axis = 0
	var roll := randf()
	if distance > 215.0:
		cpu_axis = -1
	elif distance > 90.0:
		if roll < 0.55:
			cpu_axis = -1
		elif roll < 0.85:
			veska.start(Fighter.FLYING)
		else:
			cpu_wait = randf_range(250, 550)
	elif roll < 0.60:
		veska.start(Fighter.KICK)
	elif roll < 0.75 and veska.dodge_cooldown <= 0.0:
		veska.start(&"dodge")
	else:
		cpu_wait = randf_range(250, 550)


func _move_pair(dx: float, vx: float) -> void:
	var left := clampf(kairo.position.x + dx, LEFT, RIGHT)
	var right := clampf(veska.position.x + vx, LEFT, RIGHT)
	if right - left < GAP:
		# Remove excess only from inward movement, in proportion to each request.
		var a := maxf(0, left - kairo.position.x)
		var b := maxf(0, veska.position.x - right)
		left -= (GAP - (right - left)) * a / maxf(a + b, 0.0001)
		right = left + GAP
	kairo.position.x = left
	veska.position.x = right


func _contact_damage(attacker: Fighter, target: Fighter, area: Rect2) -> int:
	if not area.has_area():
		return 0
	attacker.resolved = true
	if target.evading():
		return 0
	return 25 if attacker.action == Fighter.FLYING else 10


func _resolve_contacts() -> void:
	# Snapshot both results before either hit can interrupt the other action.
	var k_area := kairo.contact_area(veska)
	var v_area := veska.contact_area(kairo)
	var to_veska := _contact_damage(kairo, veska, k_area)
	var to_kairo := _contact_damage(veska, kairo, v_area)
	if to_veska == 0 and to_kairo == 0:
		return
	var hits := PackedStringArray()
	if to_veska:
		hits.append(_hit_text(kairo, to_veska))
	if to_kairo:
		hits.append(_hit_text(veska, to_kairo))
	last_hit = "  /  ".join(hits)
	# Snapshot both poses before take_hit and finish_fight replace them.
	var lethal := to_veska >= veska.hp or to_kairo >= kairo.hp
	if lethal:
		effects.hold_poses()
	if to_veska:
		effects.impact(kairo, veska, k_area.get_center(), to_veska >= veska.hp)
	if to_kairo:
		effects.impact(veska, kairo, v_area.get_center(), to_kairo >= kairo.hp)
	stop_ms = effects.impulse(to_veska, to_kairo, lethal)
	if to_veska:
		veska.take_hit(to_veska, 1)
	if to_kairo:
		kairo.take_hit(to_kairo, -1)
	if kairo.hp == 0 or veska.hp == 0:
		ended = true
		kairo.finish_fight()
		veska.finish_fight()
	health_changed.emit(kairo.hp, veska.hp)
	_update_diagnostics()


func _hit_text(attacker: Fighter, damage: int) -> String:
	return "%s %s (-%d)" % [attacker.name, String(attacker.action).capitalize(), damage]


func _update_diagnostics() -> void:
	if diagnostics == null:
		return
	var status := "Active"
	if ended:
		status = "Double KO" if kairo.hp == 0 and veska.hp == 0 else "KO"
	diagnostics.text = "Kairo  %d HP     |     Veska  %d HP     ·     %s     ·     R  Restart\nLast hit: %s" % [
		kairo.hp, veska.hp, status, last_hit]
