@tool
extends RefCounted

enum { ORIGINAL, PAD, NEAREST, SMOOTH }
const MAX_SIDE := 4096
const MAX_PIXELS := 8388608
const PRESETS := [
	Vector2i(32, 32), Vector2i(64, 64), Vector2i(128, 128), Vector2i(256, 256),
	Vector2i(512, 512), Vector2i(1024, 1024), Vector2i(2048, 2048),
	Vector2i(64, 128), Vector2i(128, 64), Vector2i(256, 512), Vector2i(512, 256),
	Vector2i(512, 1024), Vector2i(1024, 512), Vector2i(1024, 1536), Vector2i(1536, 1024),
	Vector2i(720, 1280), Vector2i(1280, 720), Vector2i(1080, 1920), Vector2i(1920, 1080)
]


static func dimensions(size: Vector2i) -> String:
	return "%d × %d" % [size.x, size.y]


static func valid_grid(data: Dictionary, size: Vector2i) -> bool:
	for key in ["columns", "rows", "frames"]:
		var value: Variant = data.get(key)
		if not (value is int or value is float) or not is_finite(value) or value < 1 or value > 128 or int(value) != value:
			return false
	return data.frames <= data.columns * data.rows and size.x >= data.columns and size.y >= data.rows


static func padded(size: Vector2i, grid: Vector2i) -> Vector2i:
	return Vector2i(ceili(float(size.x) / grid.x), ceili(float(size.y) / grid.y)) * grid


static func problem(target: Vector2i, grid: Vector2i) -> String:
	if grid.x < 1 or grid.y < 1 or target.x < grid.x or target.y < grid.y:
		return "Each cell needs at least one pixel on both axes."
	if target.x > MAX_SIDE or target.y > MAX_SIDE or target.x * target.y > MAX_PIXELS:
		return "Export exceeds 4096 px per side or 8,388,608 pixels total."
	if target.x % grid.x or target.y % grid.y:
		return "The export must divide evenly into the grid. Try a per-frame size."
	return ""


# Split at rounded boundaries so every source pixel belongs to exactly one cell.
static func boundary(index: Vector2i, size: Vector2i, grid: Vector2i) -> Vector2i:
	return Vector2i((Vector2(index * size) / Vector2(grid)).round())


static func derive(original: Image, grid: Vector2i, target: Vector2i, method: int) -> Image:
	if original == null or original.is_empty() or not problem(target, grid).is_empty():
		return null
	var size := original.get_size()
	if grid.x > mini(size.x, 128) or grid.y > mini(size.y, 128):
		return null
	if method == PAD and target != padded(size, grid):
		return null
	if method not in [PAD, NEAREST, SMOOTH]:
		return null
	var result := Image.create(target.x, target.y, false, Image.FORMAT_RGBA8)
	result.fill(Color.TRANSPARENT)
	var cell := target / grid
	for y in grid.y:
		for x in grid.x:
			var index := Vector2i(x, y)
			var start := boundary(index, size, grid)
			var end := boundary(index + Vector2i.ONE, size, grid)
			var patch := original.get_region(Rect2i(start, end - start))
			patch.convert(Image.FORMAT_RGBA8)
			if method != PAD:
				var ratios := Vector2(cell) / Vector2(patch.get_size())
				var fit := Vector2i((Vector2(patch.get_size()) * minf(ratios.x, ratios.y)).round()).clamp(Vector2i.ONE, cell)
				patch.resize(fit.x, fit.y, Image.INTERPOLATE_NEAREST if method == NEAREST else Image.INTERPOLATE_LANCZOS)
			var offset := (cell - patch.get_size()) / 2
			result.blit_rect(patch, Rect2i(Vector2i.ZERO, patch.get_size()), index * cell + offset)
	return result
