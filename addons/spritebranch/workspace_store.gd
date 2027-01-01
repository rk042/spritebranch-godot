@tool
extends RefCounted

const Sheet = preload("sheet.gd")
const VERSION := 1
const DIRECTORY := "res://.spritebranch"
const WORKSPACE := DIRECTORY + "/workspace.json"
const BACKUP := WORKSPACE + ".bak"
const PENDING := WORKSPACE + ".tmp"
const ATTEMPTS := DIRECTORY + "/attempts"
const PROJECT_ART := "res://spritebranch_art"
const OpenAIService = preload("openai_service.gd")


static func new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


static func image_path(id: String) -> String:
	return ATTEMPTS.path_join(id).path_join(id + ".png")


static func digest(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()


static func read_workspace(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return {}
	var data: Variant = parser.data
	if not data is Dictionary or not _valid_workspace(data):
		return {}
	return data


static func save_workspace(data: Dictionary) -> Error:
	var error := DirAccess.make_dir_recursive_absolute(DIRECTORY)
	if error != OK:
		return error
	var file := FileAccess.open(PENDING, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_string(JSON.stringify(data, "\t", true, true) + "\n")
	file.close()
	if not written or read_workspace(PENDING).is_empty():
		return ERR_FILE_CANT_WRITE

	if FileAccess.file_exists(WORKSPACE):
		# Godot's Windows rename can remove an existing destination before moving.
		# Move into vacant names and keep one valid copy throughout the rotation.
		if read_workspace(WORKSPACE).is_empty():
			return ERR_FILE_CORRUPT
		if FileAccess.file_exists(BACKUP):
			error = DirAccess.remove_absolute(BACKUP)
			if error != OK:
				return error
		error = DirAccess.rename_absolute(WORKSPACE, BACKUP)
		if error != OK:
			return error
	return DirAccess.rename_absolute(PENDING, WORKSPACE)


static func save_png(id: String, bytes: PackedByteArray) -> Error:
	if DirAccess.make_dir_recursive_absolute(ATTEMPTS) != OK:
		return ERR_CANT_CREATE
	var path := image_path(id)
	var directory := path.get_base_dir()
	# Claim a fresh directory before opening any file with truncating write access.
	var error := DirAccess.make_dir_absolute(directory)
	if error != OK:
		return error
	error = _write_new_png(path, bytes)
	if error != OK:
		DirAccess.remove_absolute(directory)
	return error


static func project_image_path(attempt: Dictionary) -> String:
	# Recognize named copies by their immutable attempt ID, even after a node rename.
	var id: String = attempt["id"]
	var folder := DirAccess.open(PROJECT_ART)
	if folder != null:
		var suffix := "-" + id + ".png"
		for filename in folder.get_files():
			if filename.ends_with(suffix):
				return PROJECT_ART.path_join(filename)
	return PROJECT_ART.path_join(id + ".png")


static func apply_png(attempt: Dictionary, asset_name: String, attempt_number: int) -> Error:
	var bytes := load_attempt_png(attempt)
	var image := Image.new()
	if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK or image.is_empty():
		return ERR_FILE_CORRUPT
	var path := project_image_path(attempt)
	var legacy_name: String = attempt["id"] + ".png"
	if path.get_file() == legacy_name and (not asset_name.strip_edges().is_empty() or not FileAccess.file_exists(path)):
		path = PROJECT_ART.path_join("%s-attempt-%02d-%s.png" % [_filename_stem(asset_name), attempt_number, attempt["id"]])
	if FileAccess.file_exists(path):
		return OK if FileAccess.get_sha256(path) == attempt["sha256"] else ERR_ALREADY_EXISTS
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error != OK:
		return error
	return _write_new_png(path, bytes)


static func export_copy(attempt: Dictionary, image: Image) -> String:
	if image == null or image.is_empty() or load_attempt_png(attempt).is_empty():
		return ""
	var bytes := image.save_png_to_buffer()
	if bytes.is_empty():
		return ""
	var folder := PROJECT_ART.path_join("exports")
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return ""
	var hash_value := digest(bytes)
	var name := "%s-%dx%d-%s.png" % [attempt.id, image.get_width(), image.get_height(), hash_value.left(16)]
	var path := folder.path_join(name)
	if FileAccess.file_exists(path):
		return path if FileAccess.get_sha256(path) == hash_value else ""
	if _write_new_png(path, bytes) != OK:
		return ""
	return path if FileAccess.get_sha256(path) == hash_value else ""


static func _filename_stem(asset_name: String) -> String:
	var stem := ""
	for character in asset_name.to_lower():
		if character in "abcdefghijklmnopqrstuvwxyz0123456789":
			stem += character
		elif not stem.is_empty() and not stem.ends_with("-"):
			stem += "-"
		if stem.length() >= 48:
			break
	# The attempt marker follows this stem, so a name like CON cannot become a device basename.
	stem = stem.trim_suffix("-")
	return "asset" if stem.is_empty() else stem


static func _write_new_png(path: String, bytes: PackedByteArray) -> Error:
	var pending := path + "." + new_id() + ".tmp"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	var written := false
	if file != null:
		written = file.store_buffer(bytes)
		file.close()
	if written and FileAccess.get_size(pending) == bytes.size():
		var error := ERR_ALREADY_EXISTS if FileAccess.file_exists(path) else DirAccess.rename_absolute(pending, path)
		if error == OK:
			return OK
		DirAccess.remove_absolute(pending)
		return error
	DirAccess.remove_absolute(pending)
	return ERR_FILE_CANT_WRITE


static func load_attempt_png(attempt: Dictionary) -> PackedByteArray:
	if attempt.get("state") != "completed":
		return PackedByteArray()
	var path: String = attempt["path"]
	if not FileAccess.file_exists(path):
		return PackedByteArray()
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() or digest(bytes) != attempt["sha256"]:
		return PackedByteArray()
	return bytes


static func _valid_workspace(data: Dictionary) -> bool:
	if data.get("version") != VERSION or not data.get("nodes") is Array:
		return false
	if not data.get("style_preset") is String or not _valid_vector(data.get("scroll")):
		return false
	if not _valid_number(data.get("zoom")) or data["zoom"] <= 0:
		return false
	if data.get("provider", "OpenAI API") not in ["OpenAI API", "Local Codex"]:
		return false
	if not data.get("agent_model", "") is String or not data.get("effort", "") is String:
		return false
	var node_ids := {}
	var attempt_ids := {}
	for node: Variant in data["nodes"]:
		if not node is Dictionary or not _valid_id(node.get("id"), 32) or node_ids.has(node["id"]):
			return false
		if not Sheet.valid(node.get("sheet", {})):
			return false
		if not node.get("removed", false) is bool:
			return false
		node_ids[node["id"]] = true
		if not _valid_vector(node.get("position")) or not node.get("prompt") is String:
			return false
		if not node.get("asset_name", "") is String:
			return false
		if node.get("image_size", OpenAIService.DEFAULT_SIZE) not in OpenAIService.IMAGE_SIZES:
			return false
		if node.get("image_quality", OpenAIService.DEFAULT_QUALITY) not in OpenAIService.IMAGE_QUALITIES:
			return false
		if node.get("background") not in OpenAIService.BACKGROUNDS or not node.get("attempts") is Array:
			return false
		var parent: Variant = node.get("parent_id")
		var source: Variant = node.get("source_id")
		if parent != "" or source != "":
			if not _valid_id(parent, 32) or parent == node["id"] or not _valid_id(source, 32):
				return false
		var selected: Variant = node.get("selected_id")
		var found_selection: bool = selected == "" and node["attempts"].is_empty()
		for attempt: Variant in node["attempts"]:
			if not _valid_attempt(attempt) or attempt_ids.has(attempt["id"]):
				return false
			attempt_ids[attempt["id"]] = true
			found_selection = found_selection or selected == attempt["id"]
		if not found_selection:
			return false
	return true


static func _valid_attempt(attempt: Variant) -> bool:
	if not attempt is Dictionary or not _valid_id(attempt.get("id"), 32):
		return false
	for key in ["original_prompt", "refined_prompt", "style_preset", "prompt_model", "image_model", "error"]:
		if not attempt.get(key) is String:
			return false
	if attempt.get("provider", "OpenAI API") not in ["OpenAI API", "Local Codex"]:
		return false
	if attempt.get("provider") == "Local Codex" and (not attempt.get("effort") is String or not attempt.get("sent_prompt") is String):
		return false
	if not Sheet.valid(attempt.get("sheet", {})):
		return false
	var settings: Variant = attempt.get("image_settings", {})
	if not settings is Dictionary:
		return false
	if attempt.get("sheet", {}).get("enabled", false) and settings.get("size") not in OpenAIService.IMAGE_SIZES:
		return false
	if settings.has("background") and settings["background"] not in OpenAIService.BACKGROUNDS:
		return false
	if attempt.get("state") not in ["pending", "completed", "failed", "interrupted"]:
		return false
	if attempt["state"] == "completed":
		return attempt.get("path") == image_path(attempt["id"]) and _valid_id(attempt.get("sha256"), 64) \
			and _valid_number(attempt.get("width")) and _valid_number(attempt.get("height"))
	return true


static func _valid_id(value: Variant, length: int) -> bool:
	if not value is String or value.length() != length:
		return false
	for character: String in value:
		if character not in "0123456789abcdef":
			return false
	return true


static func _valid_vector(value: Variant) -> bool:
	return value is Array and value.size() == 2 and _valid_number(value[0]) and _valid_number(value[1])


static func _valid_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
