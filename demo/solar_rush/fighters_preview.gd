extends ColorRect

const STATES := [&"idle", &"walk", &"jump", &"dodge", &"kick", &"flying_kick", &"hit", &"death"]

@onready var fighters := [$Center/Left/Kairo, $Center/Right/Veska]
@onready var status: Label = $Center/Status
var selected: StringName = &"idle"
var paused := false


func _ready() -> void:
	for fighter in fighters:
		fighter.animation_finished.connect(_on_finished.bind(fighter))
	_play_selected()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.keycode
	if key >= KEY_1 and key <= KEY_8:
		selected = STATES[key - KEY_1]
		_play_selected()
	elif key == KEY_R:
		_play_selected()
	elif key == KEY_F:
		for fighter in fighters:
			fighter.face_left(not fighter.flip_h)
	elif key == KEY_SPACE:
		paused = not paused
		for fighter in fighters:
			fighter.speed_scale = 0.0 if paused else 1.0
		_update_status()


func _play_selected() -> void:
	for fighter in fighters:
		fighter.stop()
		fighter.play(selected)
	_update_status()


func _on_finished(fighter: AnimatedSprite2D) -> void:
	if fighter.animation != &"death":
		fighter.play(&"idle")
	_update_status()


func _update_status() -> void:
	var current: StringName = fighters[0].animation
	status.text = String(current).capitalize()
	if paused:
		status.text += "   ·   Paused"
	if current != selected:
		status.text += "   ·   R replays " + String(selected).capitalize()
