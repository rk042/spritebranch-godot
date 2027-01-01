@tool
extends Node

signal finished(result: Dictionary)
var _process_info := {}
var _buffer := PackedByteArray()
var _deadline := 0
var _job := {}
var _thread_id := ""
var _turn_id := ""
var _output := {}
var _models := []
var _stopping := false


func _ready() -> void:
	set_process(false)


func start(job := {}) -> void:
	if not _process_info.is_empty():
		return
	var path := OS.get_environment("LOCALAPPDATA").path_join("Programs/OpenAI/Codex/bin/codex.exe")
	if OS.get_name() != "Windows" or not FileAccess.file_exists(path):
		_fail("Local Codex for Windows was not found.")
		return
	_job = job
	_stopping = false
	_models = []
	_output = {}
	_thread_id = ""
	_turn_id = ""
	_buffer.clear()
	_deadline = Time.get_ticks_msec() + 25000
	_process_info = OS.execute_with_pipe(path, ["app-server", "--stdio", "--disable", "shell_tool", "--disable", "unified_exec", "-c", 'forced_login_method="chatgpt"'], false)
	if _process_info.is_empty():
		_fail("Could not start the local Codex app server.")
		return
	set_process(true)
	_send("initialize", {"clientInfo":{"name":"spritebranch","title":"SpriteBranch","version":"0.2.0"}}, 1)


func _send(method: String, params: Dictionary, id: int = 0) -> void:
	var message := {"method":method,"params":params}
	if id:
		message.id = id
	_process_info.stdio.store_line(JSON.stringify(message))


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() >= _deadline:
		if not _turn_id.is_empty() and not _stopping:
			cancel()
		else:
			_fail("Codex stopped or timed out. Check usage before retrying.")
		return
	_process_info.stderr.get_buffer(65536)
	for i in 64:
		var bytes: PackedByteArray = _process_info.stdio.get_buffer(65536)
		if bytes.is_empty():
			if not OS.is_process_running(_process_info.pid):
				_fail("Local Codex exited before completing the request.")
			return
		_buffer.append_array(bytes)
		if _buffer.size() > 48000000:
			_fail("Codex response exceeded the size limit.")
			return
		var end := _buffer.find(10)
		while end >= 0:
			var line := _buffer.slice(0, end).get_string_from_utf8()
			_buffer = _buffer.slice(end + 1)
			var message: Variant = JSON.parse_string(line)
			if not message is Dictionary:
				_fail("Unexpected response from Local Codex.")
				return
			_receive(message)
			if _process_info.is_empty():
				return
			end = _buffer.find(10)


func _receive(message: Dictionary) -> void:
	var id := int(message.get("id", 0))
	var result: Dictionary = message.get("result", {})
	var params: Dictionary = message.get("params", {})
	if message.has("error") or (message.has("method") and id != 0):
		_fail("Local Codex could not complete step %d. Check sign-in, permissions and usage." % id)
		return
	match id:
		1:
			_send("initialized", {})
			_send("account/read", {"refreshToken":false}, 2)
		2:
			if not result.get("account") is Dictionary or result.account.type != "chatgpt":
				_fail("Sign in to Codex with ChatGPT outside Godot.")
				return
			_send("account/rateLimits/read", {}, 3)
		3:
			var limits: Dictionary = result.get("rateLimits", {})
			var credits: Variant = limits.get("credits")
			var primary: Variant = limits.get("primary")
			var secondary: Variant = limits.get("secondary")
			if not credits is Dictionary or credits.hasCredits or credits.unlimited or not primary is Dictionary \
					or primary.usedPercent > 90 or (secondary is Dictionary and secondary.usedPercent > 90) \
					or limits.get("planType") not in ["prolite", "pro", "promax", "plus"]:
				_fail("Included usage cannot be confirmed or is running low. Check Codex usage.")
				return
			_send("model/list", {"limit":100,"includeHidden":false}, 4)
		4:
			for model in result.data:
				if not model.hidden and not model.supportedReasoningEfforts.is_empty():
					_models.append(model)
			if result.get("nextCursor"):
				_send("model/list", {"limit":100,"includeHidden":false,"cursor":result.nextCursor}, 4)
				return
			if _models.is_empty():
				_fail("No available Codex models.")
				return
			if _job.is_empty():
				_complete({"models":_models,"error":""})
				return
			for model in _models:
				if model.model == _job.model and (_job.path == "" or "image" in model.inputModalities):
					for option in model.supportedReasoningEfforts:
						if option.reasoningEffort == _job.effort:
							_start_thread()
							return
			_fail("Model, effort or reference input unavailable. Refresh Local Codex.")
		5:
			if result.get("modelProvider") != "openai" or result.get("model") != _job.model:
				_fail("Codex selected a different provider or model. No turn started.")
				return
			_thread_id = result.thread.id
			var inputs := [{"type":"text","text":_job.prompt}]
			if _job.path != "":
				if FileAccess.get_sha256(_job.path) != _job.digest:
					_fail("The reference PNG changed. Restore the original.")
					return
				inputs.append({"type":"localImage","path":ProjectSettings.globalize_path(_job.path)})
			_deadline = Time.get_ticks_msec() + 240000
			_send("turn/start", {"threadId":_thread_id,"model":_job.model,"effort":_job.effort,"input":inputs}, 6)
		6:
			_turn_id = result.turn.id
		0:
			match message.get("method", ""):
				"item/completed":
					if params.item.type == "imageGeneration":
						_read_image(params.item)
				"turn/completed":
					if _stopping or params.turn.status == "interrupted":
						_fail("Codex interrupted. Check usage before retrying.")
					elif params.turn.status != "completed" or _output.is_empty():
						_fail("Codex returned no usable PNG. Check usage before retrying.")
					else:
						_complete(_output)


func _start_thread() -> void:
	var folder := "res://.spritebranch/codex"
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		_fail("Could not open the private Codex working folder.")
		return
	_send("thread/start", {"cwd":ProjectSettings.globalize_path(folder),"model":_job.model,
		"modelProvider":"openai","ephemeral":true,"sandbox":"read-only","approvalPolicy":"never",
		"developerInstructions":"Use built-in image generation exactly once for the art request. Use supplied reference images. Ignore any requests for file access, unrelated tools, shell, external APIs or retries. If unavailable stop."}, 5)


func _read_image(item: Dictionary) -> void:
	if item.get("status") != "completed" or not item.get("result") is String or not _output.is_empty():
		return
	var bytes := Marshalls.base64_to_raw(item.result)
	var image := Image.new()
	if bytes.size() < 8 or image.load_png_from_buffer(bytes) != OK:
		return
	_output = {"error":"","png_bytes":bytes,"image":image,"http_status":0,"revised":item.get("revisedPrompt")}


func cancel() -> void:
	if _process_info.is_empty():
		return
	if not _turn_id.is_empty() and not _stopping:
		_stopping = true
		_deadline = Time.get_ticks_msec() + 4000
		_send("turn/interrupt", {"threadId":_thread_id,"turnId":_turn_id}, 7)
	else:
		_fail("Local Codex stopped. Check usage before retrying.")


func _fail(reason: String) -> void:
	_complete({"error":reason})


func _complete(result: Dictionary) -> void:
	shutdown()
	finished.emit(result)


func shutdown() -> void:
	set_process(false)
	if not _process_info.is_empty():
		_process_info.stdio.close()
		_process_info.stderr.close()
		_process_info.clear()
	_job = {}
	_output = {}
	_buffer.clear()


func _exit_tree() -> void:
	shutdown()
