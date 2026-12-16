extends Node2D

const Fighter = preload("res://demo/solar_rush/fighter.gd")
const FLASH_SHADER = preload("res://demo/solar_rush/damage_flash.gdshader")
const SOLAR := [Color("#ff681f"), Color("#ffcf45"), Color("#fff4c2")]
const ELECTRIC := [Color("#8855ff"), Color("#16dfff"), Color("#edffff")]
const NORMAL := { "stop": 45, "shift": 2, "settle": 0.09, "flash": 0.065, "core": 16,
	"ring": 0, "count": 8, "life": 0.15, "speed": Vector2(100, 210), "spread": 35, "size": 4 }
const FLYING := { "stop": 85, "shift": 4, "settle": 0.15, "flash": 0.10, "core": 28,
	"ring": 42, "count": 16, "life": 0.22, "speed": Vector2(160, 310), "spread": 48, "size": 6 }
const KO := { "stop": 150, "shift": 6, "settle": 0.22, "flash": 0.14, "core": 38,
	"ring": 58, "count": 26, "life": 0.30, "speed": Vector2(200, 380), "spread": 65, "size": 7 }

@onready var ground: Node2D = get_parent()
@onready var origin := ground.position
@onready var arena: Node2D = $"../../SunsetHeights"
@onready var base_color := arena.modulate
@onready var fighters := [$"../Kairo", $"../Veska"]

var bursts: Array[Dictionary] = []
var echoes: Array[Dictionary] = []
var held: Array[Sprite2D] = []
var trails := {}
var impulse_age := 0.0
var impulse_tier := {}
var impulse_sign := 1


func _ready() -> void:
	for fighter in fighters:
		var material := ShaderMaterial.new()
		material.shader = FLASH_SHADER
		fighter.sprite.material = material


func reset() -> void:
	release_poses()
	for child in get_children():
		child.visible = false
		child.queue_free()
	for fighter in fighters:
		fighter.sprite.material.set_shader_parameter("flash", 0.0)
	bursts.clear()
	echoes.clear()
	trails.clear()
	impulse_tier = {}
	impulse_age = 0.0
	ground.position = origin
	arena.modulate = base_color
	queue_redraw()


func _snapshot(fighter: Fighter) -> Sprite2D:
	var source: AnimatedSprite2D = fighter.sprite
	var copy := Sprite2D.new()
	copy.texture = source.sprite_frames.get_frame_texture(source.animation, source.frame)
	copy.texture_filter = TEXTURE_FILTER_NEAREST
	copy.flip_h = source.flip_h
	copy.offset = source.offset
	copy.centered = source.centered
	copy.transform = global_transform.affine_inverse() * source.global_transform
	add_child(copy)
	return copy


func hold_poses() -> void:
	for fighter in fighters:
		var copy := _snapshot(fighter)
		copy.z_index = -1
		copy.material = fighter.sprite.material
		held.append(copy)
		fighter.sprite.hide()
	trails.clear()


func release_poses() -> void:
	for copy in held:
		copy.hide()
		copy.queue_free()
	held.clear()
	for fighter in fighters:
		fighter.sprite.show()


func impulse(to_veska: int, to_kairo: int, lethal: bool) -> float:
	impulse_tier = KO if lethal else (FLYING if maxi(to_veska, to_kairo) == 25 else NORMAL)
	impulse_sign = signi(to_veska - to_kairo)
	impulse_age = 0.0
	return impulse_tier.stop


func impact(attacker: Fighter, defender: Fighter, point: Vector2, lethal: bool) -> void:
	var tier := KO if lethal else (FLYING if attacker.action == Fighter.FLYING else NORMAL)
	var palette := ELECTRIC if attacker.is_veska else SOLAR
	var material: ShaderMaterial = defender.sprite.material
	material.set_shader_parameter("highlight", palette[2])
	material.set_shader_parameter("flash", 0.86)
	bursts.append({ "point": point.round(), "dir": attacker.facing, "tier": tier,
		"colors": palette, "age": 0.0, "material": material, "electric": attacker.is_veska })
	trails.erase(defender)
	_emit(point, Vector2(attacker.facing, -0.22), palette, tier)
	queue_redraw()


func motion(fighter: Fighter, before: float, old_x: float) -> void:
	var now := fighter.elapsed
	var foot := Vector2(old_x, -1)
	match fighter.action:
		&"jump":
			if before < 100 and now >= 100:
				_dust(foot, 5)
			if before < 500 and now >= 500:
				_dust(foot, 8)
		&"dodge":
			if before < 50 and now >= 50:
				_echo(fighter, 0.12, 0.28)
			if before < 130 and now >= 130:
				_echo(fighter, 0.09, 0.18)
		Fighter.FLYING:
			if before < Fighter.TAKEOFF_MS and now >= Fighter.TAKEOFF_MS:
				_dust(foot, 11)
			if before < Fighter.LAND_MS and now >= Fighter.LAND_MS:
				trails.erase(fighter)
				_dust(fighter.position, 6)
			elif now >= Fighter.TAKEOFF_MS and now < Fighter.LAND_MS:
				var distance := absf(fighter.position.x - old_x)
				if distance > 0.0:
					trails[fighter] = minf(68.0, trails.get(fighter, 0.0) + distance)
				elif trails.has(fighter):
					trails[fighter] = maxf(0.0, trails[fighter] - 0.625 * (now - before))
					if trails[fighter] <= 0.0:
						trails.erase(fighter)


func _echo(fighter: Fighter, life: float, opacity: float) -> void:
	var copy := _snapshot(fighter)
	copy.z_index = -2
	copy.modulate = ELECTRIC[1] if fighter.is_veska else SOLAR[1]
	copy.modulate.a = opacity
	echoes.append({ "sprite": copy, "life": life, "opacity": opacity, "age": 0.0 })


func _dust(point: Vector2, count: int) -> void:
	_emit(point, Vector2.UP, [Color("#79628b66"), Color("#c28e8666"), Color("#ffcc9a99")],
		{ "count": count, "life": 0.23, "speed": Vector2(35, 76), "spread": 70, "size": 5 })


func _emit(point: Vector2, direction: Vector2, palette: Array, spec: Dictionary) -> void:
	var spray := CPUParticles2D.new()
	spray.emitting = false
	spray.one_shot = true
	spray.explosiveness = 1.0
	spray.local_coords = true
	spray.position = point
	spray.amount = spec.count
	spray.direction = direction.normalized()
	spray.spread = spec.spread
	spray.lifetime = spec.life
	spray.initial_velocity_min = spec.speed.x
	spray.initial_velocity_max = spec.speed.y
	spray.gravity = Vector2(0, 260)
	spray.scale_amount_min = 2.0
	spray.scale_amount_max = spec.size
	spray.angle_min = 15.0
	spray.angle_max = 75.0
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([palette[2], palette[1], palette[0], Color(palette[0], 0.0)])
	gradient.offsets = PackedFloat32Array([0.0, 0.32, 0.70, 1.0])
	spray.color_ramp = gradient
	add_child(spray)
	spray.finished.connect(spray.queue_free)
	spray.emitting = true


func _process(delta: float) -> void:
	if not impulse_tier.is_empty():
		impulse_age += delta
		var t := minf(1.0, impulse_age / impulse_tier.settle)
		var axis := Vector2(impulse_sign, -0.36).normalized()
		var shift := axis * float(impulse_tier.shift) * cos(TAU * 1.5 * t) * (1.0 - t)
		ground.position = origin + shift.round().limit_length(impulse_tier.shift)
		if impulse_tier.ring == KO.ring:
			arena.modulate = base_color.lerp(base_color * Color(0.75, 0.76, 0.88), 1.0 - t * t)
		if t >= 1.0:
			ground.position = origin
			arena.modulate = base_color
			impulse_tier = {}

	for echo in echoes.duplicate():
		echo.age += delta
		echo.sprite.modulate.a = echo.opacity * maxf(0.0, 1.0 - echo.age / echo.life)
		if echo.age >= echo.life:
			echo.sprite.queue_free()
			echoes.erase(echo)

	for burst in bursts.duplicate():
		burst.age += delta
		var fade := maxf(0.0, 1.0 - burst.age / burst.tier.flash)
		burst.material.set_shader_parameter("flash", 0.86 * fade)
		if burst.age >= burst.tier.life:
			bursts.erase(burst)

	queue_redraw()


func _draw() -> void:
	for fighter in fighters:
		if fighter.action == Fighter.FLYING and fighter.elapsed < Fighter.TAKEOFF_MS:
			_windup(fighter)
		# A clipped step can leave a subpixel trail with a degenerate rounded tip.
		if trails.get(fighter, 0.0) >= 1.0:
			_trail(fighter, trails[fighter])
	for burst in bursts:
		_burst(burst)


func _windup(fighter: Fighter) -> void:
	var t := fighter.elapsed / Fighter.TAKEOFF_MS
	if t <= 0.0:
		return
	var palette := ELECTRIC if fighter.is_veska else SOLAR
	var point := fighter.position + Vector2(-28 * fighter.facing, -8)
	for i in 5:
		var ray := Vector2.RIGHT.rotated(-0.2 - 0.67 * i)
		var end := point + ray * (3.0 + 24.0 * (1.0 - t))
		draw_line(end.round(), (end + ray * 8).round(), Color(palette[i % 2], t), 2.0)
	draw_circle(point, 3.0 * t, Color(palette[2], t))


func _trail(fighter: Fighter, length: float) -> void:
	var palette := ELECTRIC if fighter.is_veska else SOLAR
	var dir := fighter.facing
	for i in 3:
		var head := fighter.position + fighter.lift.position + Vector2(dir * (5 - i * 7), -76 + i * 11)
		var tail := head - Vector2(dir * length * (1.0 - abs(i - 1) * 0.25), -4)
		var tip := Vector2(0, 3 if i == 1 else 2)
		if fighter.is_veska:
			var bend := head.lerp(tail, 0.55) + Vector2(0, 4)
			draw_polyline(PackedVector2Array([tail.round(), bend.round(), head]), Color(palette[i % 2], 0.8), 2.0)
		else:
			draw_colored_polygon(PackedVector2Array([head - tip, tail.round(), head + tip]), Color(palette[i % 2], 0.72))
		draw_line(head, head.lerp(tail, 0.42).round(), palette[2], 1.0)


func _burst(burst: Dictionary) -> void:
	var tier: Dictionary = burst.tier
	var t: float = burst.age / tier.life
	var center: Vector2 = burst.point
	var palette: Array = burst.colors
	var radius := float(tier.core) * 0.5
	var fade := 1.0 - t
	# Broken ring with a gap on each side keeps the contact pose readable.
	if tier.ring > 0:
		var ring := lerpf(radius, tier.ring, 1.0 - fade * fade)
		for side in [0.0, PI]:
			draw_arc(center, ring, side + 0.28, side + PI - 0.28, 11, Color(palette[1], fade * 0.85), 2.0)
	for i in 5:
		var ray := Vector2.RIGHT.rotated((i - 2) * 0.51 - 0.18)
		ray.x *= burst.dir
		var end := center + ray * radius * (1.3 + (i % 2) * 0.65 + 2.1 * t)
		var start := center.lerp(end, 0.32 + 0.62 * t)
		var color := Color(palette[i % 2], fade)
		if burst.electric:
			var bend := start.lerp(end, 0.55) + ray.orthogonal() * 3.0 * fade
			draw_polyline(PackedVector2Array([start.round(), bend.round(), end.round()]), color, 2.0)
		else:
			var width := ray.orthogonal() * 2.5 * fade
			draw_colored_polygon(PackedVector2Array([start - width, end, start + width]), color)
	if t < 0.48:
		var points := PackedVector2Array()
		for i in 16:
			var size := radius if i % 2 == 0 else radius * 0.4
			points.append(center + Vector2.RIGHT.rotated(PI * i / 8) * size * (1.0 - t))
		draw_colored_polygon(points, palette[2])
