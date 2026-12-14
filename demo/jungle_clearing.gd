extends Node2D

const WALK_SPEED := 224.0
const POINTS_PER_SEED := 100
const SEGMENT_EMPTY := Color(0.28, 0.47, 0.25)
const SEGMENT_FILLED := Color(1.0, 0.74, 0.26)

@onready var player: CharacterBody2D = $Depth/Explorer
@onready var explorer: Sprite2D = $Depth/Explorer/Art
@onready var seeds: Array[Node] = $Depth/Seeds.get_children()
@onready var foreground_fern: Sprite2D = $Foreground/FernRight
@onready var score: Label = %Score
@onready var progress_segments: Array[Node] = %Progress.get_children()
@onready var collection: Label = %Collection
@onready var completion: ColorRect = %Completion
@onready var reward_card: Panel = %RewardCard
@onready var final_seeds: Label = %FinalSeeds
@onready var final_score: Label = %FinalScore
@onready var reward_sparks: CPUParticles2D = %RewardSparks
@onready var play_again: Button = %PlayAgain

var _collected := 0
var _time := 0.0
var _step_phase := 0.0
var _score_tween: Tween


func _ready() -> void:
	var window := get_window()
	window.content_scale_size = Vector2i(1080, 720)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	_update_hud()
	for seed: Area2D in seeds:
		seed.body_entered.connect(_collect.bind(seed))
	play_again.pressed.connect(_restart)
	%Restart.pressed.connect(_restart)


func _physics_process(delta: float) -> void:
	var direction := Vector2.ZERO
	if _collected < seeds.size():
		var left := Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
		var right := Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
		var up := Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
		var down := Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
		direction = Vector2(int(right) - int(left), int(down) - int(up)).normalized()
	player.velocity = direction * WALK_SPEED
	player.move_and_slide()
	if direction.x != 0.0:
		explorer.flip_h = direction.x < 0.0

	var walking := player.get_real_velocity().length_squared() > 100.0
	_step_phase += delta * (16.0 if walking else 3.0)
	var bounce := absf(sin(_step_phase)) * (4.0 if walking else 1.4)
	explorer.position.y = lerpf(explorer.position.y, -bounce, 1.0 - exp(-delta * 20.0))


func _process(delta: float) -> void:
	_time += delta
	foreground_fern.rotation = -0.10 + sin(_time * 0.85) * 0.026
	for index in seeds.size():
		var seed := seeds[index] as Area2D
		var art := seed.get_node("Art") as Sprite2D
		if art.visible:
			art.position.y = -23.0 + sin(_time * 2.9 + float(index) * 0.86) * 4.0


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		get_viewport().set_input_as_handled()
		_restart()


func _collect(body: Node2D, seed: Area2D) -> void:
	if body != player:
		return
	var art := seed.get_node("Art") as Sprite2D
	if not art.visible:
		return
	art.hide()
	(seed.get_node("Shadow") as Sprite2D).hide()
	(seed.get_node("Burst") as CPUParticles2D).restart()
	_collected += 1
	_update_hud()
	if _score_tween:
		_score_tween.kill()
	_score_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_score_tween.tween_method(_display_score, score.text.to_int(), _collected * POINTS_PER_SEED, 0.24)
	if _collected == seeds.size():
		_show_completion()


func _update_hud() -> void:
	collection.text = "%d / %d seeds" % [_collected, seeds.size()]
	for index in progress_segments.size():
		var segment := progress_segments[index] as ColorRect
		segment.color = SEGMENT_FILLED if index < _collected else SEGMENT_EMPTY


func _display_score(points: int) -> void:
	score.text = str(points)


func _show_completion() -> void:
	final_seeds.text = "%d / %d" % [_collected, seeds.size()]
	final_score.text = str(_collected * POINTS_PER_SEED)
	completion.modulate.a = 0.0
	completion.show()
	play_again.grab_focus()
	%Restart.focus_mode = Control.FOCUS_NONE
	reward_card.pivot_offset = reward_card.size * 0.5
	reward_card.scale = Vector2(0.94, 0.94)
	var reveal := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	reveal.tween_property(completion, "modulate:a", 1.0, 0.27)
	reveal.tween_property(reward_card, "scale", Vector2.ONE, 0.30)
	reward_sparks.restart()


func _restart() -> void:
	get_tree().reload_current_scene()
