extends AnimatedSprite2D

# The parent is the fighter's ground origin. Each atlas anchor is cell-local.
func _ready() -> void:
	frame_changed.connect(_align_pose)
	animation_changed.connect(_align_pose)
	_align_pose()


func face_left(left: bool) -> void:
	flip_h = left
	_align_pose()


func _align_pose() -> void:
	var pose := sprite_frames.get_frame_texture(animation, frame)
	var anchor: Vector2 = pose.get_meta(&"ground_anchor")
	var factor: float = pose.get_meta(&"pose_scale")
	scale = Vector2.ONE * factor
	position = (pose.get_size() * 0.5 - anchor) * factor
	if flip_h:
		position.x = -position.x
