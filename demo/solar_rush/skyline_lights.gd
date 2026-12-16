extends Node2D

# Logical pixels inside existing lit panes of Sunset Heights 03.
const WINDOWS := [
	Rect2(49, 161, 3, 3), Rect2(176, 242, 4, 2),
	Rect2(295, 270, 2, 5), Rect2(354, 315, 5, 3),
	Rect2(454, 289, 5, 4), Rect2(700, 212, 2, 2),
]

var elapsed := 0.0


func _process(delta: float) -> void:
	elapsed += delta
	queue_redraw()


func _draw() -> void:
	for i in 2:
		var center := Vector2(616.5 + 14.0 * i, 219)
		var pulse := pow(maxf(0.0, cos(TAU * (elapsed - 0.16 * i) / 3.2)), 6.0)
		draw_circle(center, 5.0, Color(1, 0.1, 0.04, 0.12 * pulse))
		draw_circle(center, 3.0, Color(1, 0.17, 0.05, 0.28 * pulse))
		draw_circle(center, 1.5, Color(1, 0.87, 0.54, 0.8 * pulse))

	for i in WINDOWS.size():
		var phase := TAU * elapsed / (6.5 + 0.9 * i) + 2.4 * i
		var glow := pow(0.5 + 0.5 * sin(phase), 3.0)
		draw_rect(WINDOWS[i], Color(1, 0.88, 0.51, 0.46 * glow))
