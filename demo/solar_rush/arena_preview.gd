extends Node2D

const STATES := [&"idle", &"walk", &"jump", &"dodge", &"kick", &"flying_kick", &"hit", &"death"]
const EDGES := Vector2(112, 656)

@onready var kairo := $Ground/Kairo
@onready var veska := $Ground/Veska
@onready var fighters := [$Ground/Kairo/Sprite, $Ground/Veska/Sprite]
@onready var starts := Vector2(kairo.position.x, veska.position.x)
var selection := 0


func _ready() -> void:
	var window := get_window()
	window.content_scale_size = Vector2i(768, 512)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	for fighter in fighters:
		fighter.animation_finished.connect(_on_finished.bind(fighter))


func _draw() -> void:
	for root in [kairo, veska]:
		draw_set_transform($Ground.position + root.position, 0.0, Vector2(32, 5))
		draw_circle(Vector2.ZERO, 1.0, Color(0.035, 0.05, 0.15, 0.27))


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1:
			_place(starts)
			_play(0)
		KEY_2:
			_place(EDGES)
		KEY_3:
			_place(Vector2(EDGES.y, EDGES.x))
		KEY_F:
			for fighter in fighters:
				fighter.face_left(not fighter.flip_h)
		KEY_SPACE:
			_play((selection + 1) % STATES.size())


func _place(positions: Vector2) -> void:
	kairo.position.x = positions.x
	veska.position.x = positions.y
	fighters[0].face_left(positions.x > positions.y)
	fighters[1].face_left(positions.y > positions.x)
	queue_redraw()


func _play(index: int) -> void:
	selection = index
	for fighter in fighters:
		fighter.stop()
		fighter.play(STATES[index])


func _on_finished(fighter: AnimatedSprite2D) -> void:
	if fighter.animation != &"death":
		fighter.play(&"idle")
