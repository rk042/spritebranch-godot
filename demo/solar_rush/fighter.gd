extends Node2D

# Timings are milliseconds. Only the two locomotion loops use native playback.
const KICK := &"kick"
const FLYING := &"flying_kick"
const TAKEOFF_MS := 100.0
const FLIGHT_MS := 500.0
const LAND_MS := TAKEOFF_MS + FLIGHT_MS
const RECOVERY_MS := 150.0
const FLIGHT_HEIGHT := 70.0
const FLIGHT_DISTANCE := 140.0
const DURATION := {&"jump": 600.0, &"dodge": 360.0, KICK: 360.0,
	FLYING: LAND_MS + RECOVERY_MS, &"death": 380.0}

@export var is_veska := false
@onready var lift: Node2D = $VisualLift
@onready var sprite := $VisualLift/Sprite

var hp := 100
var action: StringName = &"idle"
var elapsed := 0.0
var facing := 1
var dodge_cooldown := 0.0
var resolved := false
var recoil := 0.0
var hit_duration := 0.0
var fall_from := 0.0


func reset(x: float, direction: int) -> void:
	position = Vector2(x, 0)
	hp = 100
	dodge_cooldown = 0.0
	resolved = false
	recoil = 0.0
	hit_duration = 0.0
	fall_from = 0.0
	face(direction)
	sprite.stop()
	_enter(&"idle")


func face(direction: int) -> void:
	facing = direction
	if sprite.flip_h != (direction < 0):
		sprite.face_left(direction < 0)


func free_to_act() -> bool:
	return action == &"idle" or action == &"walk"


func start(move: StringName) -> void:
	if not free_to_act():
		return
	if move == &"dodge":
		if dodge_cooldown > 0.0:
			return
		dodge_cooldown = 650.0
	if move == KICK or move == FLYING:
		resolved = false
	_enter(move)


func _enter(next: StringName) -> void:
	action = next
	elapsed = 0.0
	if free_to_act():
		lift.position.y = 0.0
		sprite.play(action)
	else:
		sprite.pause()
		sprite.frame = 0
		sprite.animation = action


func _phase(first_end: float, second_end: float) -> int:
	return 0 if elapsed < first_end else (1 if elapsed < second_end else 2)


# Integrate only the part of a tick inside the movement interval.
func _fraction(previous: float, from_ms: float, to_ms: float) -> float:
	return (clampf(elapsed, from_ms, to_ms) - clampf(previous, from_ms, to_ms)) / (to_ms - from_ms)


# Return requested horizontal travel. The arena resolves both requests together.
func advance(ms: float, axis: int) -> float:
	dodge_cooldown = maxf(0.0, dodge_cooldown - ms)
	if free_to_act():
		var next := &"walk" if axis != 0 else &"idle"
		if next != action:
			_enter(next)
		return axis * 190.0 * ms / 1000.0

	var previous := elapsed
	var duration: float = hit_duration if action == &"hit" else DURATION[action]
	elapsed = minf(duration, elapsed + ms)
	var travel := 0.0
	var pose := 0
	match action:
		&"jump":
			pose = _phase(100, 500)
			var t := clampf((elapsed - 100.0) / 400.0, 0.0, 1.0)
			lift.position.y = -82.0 * 4.0 * t * (1.0 - t)
			travel = axis * 135.0 * 0.4 * _fraction(previous, 100, 500)
		&"dodge":
			travel = -facing * 48.0 * _fraction(previous, 50, 230)
		KICK:
			pose = _phase(80, 180)
			travel = facing * 8.0 * _fraction(previous, 0, 80)
		FLYING:
			# Facing is locked while acting. Only request this step's travel, even after a block.
			var t := clampf((elapsed - TAKEOFF_MS) / FLIGHT_MS, 0.0, 1.0)
			lift.position.y = -4.0 * FLIGHT_HEIGHT * t * (1.0 - t)
			travel = facing * FLIGHT_DISTANCE * _fraction(previous, TAKEOFF_MS, LAND_MS)
			pose = _phase(TAKEOFF_MS + 80.0, LAND_MS - 70.0)
		&"hit", &"death":
			lift.position.y = fall_from * maxf(0.0, 1.0 - elapsed / 100.0)
			if action == &"death":
				pose = _phase(100, 280)
			else:
				travel = recoil * _fraction(previous, 0, duration)
	if sprite.frame != pose:
		sprite.frame = pose
	if elapsed >= duration and action != &"death":
		_enter(&"idle")
	return travel


func evading() -> bool:
	return action == &"dodge" and elapsed >= 50.0 and elapsed < 230.0


func body_rect() -> Rect2:
	var body := Rect2(-18, -116, 36, 108)
	# Match the raised soles already drawn into M4 and A4 before adding lift.
	if action == &"jump" and sprite.frame == 1:
		body.size.y = 97.0 if is_veska else 99.0
	elif action == FLYING and sprite.frame == 1:
		body.size.y = 87.0 if is_veska else 92.0
	body.position += position + lift.position
	return body


func contact_area(target: Node2D) -> Rect2:
	# Only the timer-selected middle pose of either kick has contact.
	if resolved or hp == 0 or target.hp == 0 or sprite.frame != 1:
		return Rect2()
	var box: Rect2
	match action:
		KICK:
			box = Rect2(55, -92, 26, 27) if is_veska else Rect2(44, -96, 25, 30)
		FLYING:
			# Cover the lower edge of the extended kick. At apex the bottom is
			# 108 px above ground, just inside a standing body's 116 px height.
			box = Rect2(56, -74, 30, 36) if is_veska else Rect2(62, -74, 35, 36)
			box.position += lift.position
		_:
			return Rect2()
	if facing < 0:
		box.position.x = -box.position.x - box.size.x
	box.position += position
	return box.intersection(target.body_rect())


func take_hit(damage: int, direction: int) -> void:
	hp = clampi(hp - damage, 0, 100)
	fall_from = lift.position.y
	if hp == 0:
		_enter(&"death")
		return
	hit_duration = 280.0 if damage == 25 else 180.0
	recoil = direction * (52.0 if damage == 25 else 20.0)
	_enter(&"hit")


func finish_fight() -> void:
	if hp > 0:
		_enter(&"idle")
