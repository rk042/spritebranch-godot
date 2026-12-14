@tool
extends Node

const PROMPT_MODEL := "gpt-6-luna"
const IMAGE_MODEL := "gpt-image-2.6-flare"
const IMAGE_SIZES := {
	"1024x1024": Vector2i(1024, 1024),
	"1536x1024": Vector2i(1536, 1024),
	"1024x1536": Vector2i(1024, 1536),
}
const IMAGE_QUALITIES := ["low", "medium", "high"]
const DEFAULT_SIZE := "1024x1024"
const DEFAULT_QUALITY := "low"
const IMAGE_SETTINGS := {"n": 1, "output_format": "png", "stream": false}
const BACKGROUNDS := ["transparent", "opaque"]
const STYLE_PRESET := "Stylized 2D jungle adventure"
const REFINEMENT_MAX_TOKENS := 512
const _REFINEMENT_INSTRUCTIONS := (
	"Refine the user's prompt into a concise image prompt for 2D game artwork. "
	+ "Preserve the subject, requested style, composition, background and every explicit constraint. "
	+ "Where compatible and unspecified, default to stylized 2D jungle adventure art with clear silhouettes, "
	+ "organic forms and a warm tropical palette. Return only the refined image prompt."
)
const _API_ROOT := "https://api.openai.com/v1"
const _KEY_ENV := "OPENAI_API_KEY"
const _PNG_SIGNATURE := [137, 80, 78, 71, 13, 10, 26, 10]
const _PNG_DATA_URL_PREFIX := "data:image/png;base64,"
const _UNCERTAIN_CHARGE := " OpenAI may have completed the request and charged your account. Check usage before retrying."

enum CredentialSource { NONE, SESSION, ENVIRONMENT }
enum Operation { MODEL, REFINE, IMAGE }

var _session_key := ""
var _request: HTTPRequest
var _finished: Callable
var _closed := false


func credential_source() -> CredentialSource:
	if not _session_key.is_empty():
		return CredentialSource.SESSION
	if not OS.get_environment(_KEY_ENV).strip_edges().is_empty():
		return CredentialSource.ENVIRONMENT
	return CredentialSource.NONE


func set_session_key(key: String) -> void:
	_session_key = key.strip_edges()


func credential_error() -> String:
	return _validate_key(_active_key())


func _active_key() -> String:
	return _session_key if not _session_key.is_empty() else OS.get_environment(_KEY_ENV).strip_edges()


func _validate_key(key: String) -> String:
	if key.is_empty():
		return "Enter an OpenAI API key or set OPENAI_API_KEY before launching Godot."
	for index in key.length():
		var character := key.unicode_at(index)
		if character < 33 or character > 126:
			return "The OpenAI API key contains an invalid character. Re-enter the key."
	return ""


# An empty return means the request started. Its callback receives a Dictionary with
# "error" and "http_status", plus "text" or "png_bytes" for successful paid operations.
func check_model(model: String, finished: Callable) -> String:
	if model != PROMPT_MODEL and model != IMAGE_MODEL:
		return "Choose one of SpriteBranch's supported OpenAI models."
	return _start(Operation.MODEL, "/models/" + model, model, {}, finished)


func refine_prompt(prompt: String, background: String, finished: Callable) -> String:
	if prompt.strip_edges().is_empty():
		return "Enter an asset prompt before requesting refinement."
	if background not in BACKGROUNDS:
		return "Choose a supported image background."
	return _start(Operation.REFINE, "/responses", PROMPT_MODEL, {
		"model": PROMPT_MODEL,
		"instructions": _REFINEMENT_INSTRUCTIONS + " The selected output background setting is %s." % background,
		"input": prompt,
		"reasoning": {"effort": "none"},
		"max_output_tokens": REFINEMENT_MAX_TOKENS,
		"store": false,
	}, finished)


func generate_image(prompt: String, settings: Dictionary, finished: Callable) -> String:
	return _request_image("/images/generations", prompt, settings, {}, finished)


func reference_error(source_png: PackedByteArray) -> String:
	if not _has_png_signature(source_png):
		return "Provide the exact source image as PNG bytes."
	# Account for base64 expansion before allocating the encoded image.
	var max_source_bytes := ((20_971_520 - _PNG_DATA_URL_PREFIX.length()) >> 2) * 3
	if source_png.size() > max_source_bytes:
		return "This PNG exceeds OpenAI's reference image data URL limit."
	return ""


func edit_image(prompt: String, settings: Dictionary, source_png: PackedByteArray, finished: Callable) -> String:
	var error := reference_error(source_png)
	if not error.is_empty():
		return error
	return _request_image("/images/edits", prompt, settings, {
		"images": [{"image_url": _PNG_DATA_URL_PREFIX + Marshalls.raw_to_base64(source_png)}],
	}, finished)


func _request_image(path: String, prompt: String, settings: Dictionary, extra: Dictionary, finished: Callable) -> String:
	if prompt.strip_edges().is_empty():
		return "Enter an asset prompt before requesting an image."
	if settings.get("background") not in BACKGROUNDS:
		return "Choose a supported image background."
	if settings.get("size") not in IMAGE_SIZES or settings.get("quality") not in IMAGE_QUALITIES:
		return "Choose a supported image size and quality."
	var payload := IMAGE_SETTINGS.merged({
		"model": IMAGE_MODEL,
		"prompt": prompt,
		"background": settings["background"],
		"size": settings["size"],
		"quality": settings["quality"],
	})
	return _start(Operation.IMAGE, path, IMAGE_MODEL, payload.merged(extra), finished)


func shutdown() -> void:
	_closed = true
	_session_key = ""
	cancel_request()


func cancel_request() -> void:
	_finished = Callable()
	if is_instance_valid(_request):
		_request.cancel_request()
		_request.queue_free()
		_request = null


func _exit_tree() -> void:
	cancel_request()


func _start(
	operation: Operation, path: String, model: String, payload: Dictionary, finished: Callable
) -> String:
	if _closed or not Engine.is_editor_hint() or not is_inside_tree() or not finished.is_valid():
		return "Open the SpriteBranch editor workspace before starting a request."
	if is_instance_valid(_request):
		return "An OpenAI request is already running. Wait for it to finish."

	var key := _active_key()
	var key_error := _validate_key(key)
	if not key_error.is_empty():
		return key_error

	var headers := PackedStringArray(["Authorization: Bearer " + key])
	var method := HTTPClient.METHOD_GET
	var body := ""
	if operation != Operation.MODEL:
		method = HTTPClient.METHOD_POST
		headers.append("Content-Type: application/json")
		body = JSON.stringify(payload)

	_request = HTTPRequest.new()
	_request.max_redirects = 0
	_request.set_tls_options(TLSOptions.client())
	_request.timeout = 15.0 if operation == Operation.MODEL else 180.0
	_request.body_size_limit = 24 * 1024 * 1024
	add_child(_request)
	_request.request_completed.connect(_on_completed.bind(_request, operation, model))
	_finished = finished
	var start_error := _request.request(_API_ROOT + path, headers, method, body)
	if start_error != OK:
		cancel_request()
		return "Could not start the OpenAI request. Check the editor's network access and try again."
	return ""


func _on_completed(
	result: int, status: int, headers: PackedStringArray, body: PackedByteArray,
	request: HTTPRequest, operation: Operation, model: String
) -> void:
	if _closed or request != _request:
		return
	_request.queue_free()
	_request = null
	var finished := _finished
	_finished = Callable()
	if finished.is_valid():
		var response := _parse_result(result, status, body, operation, model)
		for header in headers:
			if header.get_slice(":", 0).to_lower() == "x-request-id":
				var request_id := header.get_slice(":", 1).strip_edges()
				if request_id.begins_with("req_") and request_id.is_valid_identifier() and request_id.length() <= 128:
					response["request_id"] = request_id
				break
		finished.call(response)


func _parse_result(
	result: int, status: int, body: PackedByteArray, operation: Operation, model: String
) -> Dictionary:
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"error": _transport_error(result, operation), "http_status": 0}

	if status < 200 or status >= 300:
		# Only quota/rate limit mapping needs fields from the provider's error body.
		var details: Variant = _decode_json(body) if status == 429 else null
		return {"error": _http_error(status, details, operation), "http_status": status}

	var decoded: Variant = _decode_json(body)
	if decoded is Dictionary:
		match operation:
			Operation.MODEL:
				if decoded.get("object") == "model" and decoded.get("id") == model:
					return {"error": "", "http_status": status}
			Operation.REFINE:
				var refined := _response_text(decoded)
				if not refined.is_empty():
					return {"error": "", "http_status": status, "text": refined}
				return {"error": "OpenAI returned an empty, refused or incomplete prompt review." + _charge_warning(operation), "http_status": status}
			Operation.IMAGE:
				var png := _image_bytes(decoded)
				var image := Image.new()
				if _has_png_signature(png) and image.load_png_from_buffer(png) == OK and not image.is_empty():
					return {"error": "", "http_status": status, "png_bytes": png, "image": image}
				return {"error": "OpenAI returned no valid PNG image." + _charge_warning(operation), "http_status": status}
	return {
		"error": "OpenAI returned a missing or unexpected result." + _charge_warning(operation),
		"http_status": status,
	}


func _decode_json(body: PackedByteArray) -> Variant:
	var parser := JSON.new()
	if parser.parse(body.get_string_from_utf8()) != OK:
		return null
	return parser.data


func _response_text(response: Dictionary) -> String:
	var output: Variant = response.get("output")
	if response.get("status") != "completed" or not output is Array:
		return ""
	var parts := PackedStringArray()
	for item: Variant in output:
		if not item is Dictionary or item.get("type") != "message" or item.get("role") != "assistant":
			continue
		var content: Variant = item.get("content")
		if item.get("status") != "completed" or not content is Array:
			return ""
		for part: Variant in content:
			if not part is Dictionary or part.get("type") != "output_text" or not part.get("text") is String:
				return ""
			parts.append(part["text"])
	return "\n".join(parts).strip_edges()


func _image_bytes(response: Dictionary) -> PackedByteArray:
	var data: Variant = response.get("data")
	if not data is Array or data.size() != 1 or not data[0] is Dictionary:
		return PackedByteArray()
	var encoded: Variant = data[0].get("b64_json")
	if not encoded is String or encoded.is_empty():
		return PackedByteArray()
	return Marshalls.base64_to_raw(encoded)


func _has_png_signature(bytes: PackedByteArray) -> bool:
	return bytes.size() > _PNG_SIGNATURE.size() and bytes.slice(0, _PNG_SIGNATURE.size()) == PackedByteArray(_PNG_SIGNATURE)


func _transport_error(result: int, operation: Operation) -> String:
	match result:
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "Could not verify a secure OpenAI connection. Check the system clock, certificates, and network."
		HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
			return "OpenAI returned a redirect. SpriteBranch blocked it to protect your API key."
		HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CANT_CONNECT:
			return "Could not reach OpenAI. Check the internet connection and DNS."
		HTTPRequest.RESULT_TIMEOUT:
			return "The OpenAI request timed out." + _charge_warning(operation)
		_:
			return "The OpenAI response could not be received. Check your connection." + _charge_warning(operation)


func _http_error(status: int, response: Variant, operation: Operation) -> String:
	match status:
		400:
			return "OpenAI rejected the request (400). Check the prompt, reference image, and request settings."
		401:
			return "OpenAI rejected the credentials (401). Replace the active key and check its project."
		403, 404:
			return "OpenAI denied access or could not find the model (%d). Check model availability and your project permissions." % status
		429:
			var error: Variant = response.get("error") if response is Dictionary else null
			if error is Dictionary:
				var code: Variant = error.get("code")
				if code in ["insufficient_quota", "billing_hard_limit_reached", "credit_balance_exhausted", "project_spend_limit_exceeded", "org_spend_limit_exceeded", "key_spend_limit_exceeded"] or error.get("type") == "insufficient_quota":
					return "OpenAI quota is exhausted (429). Check API billing, credits, and project limits."
				if code == "rate_limit_exceeded":
					return "OpenAI rate limit reached (429). Wait before trying again."
			return "OpenAI returned a usage limit (429). Check API quota and rate limits before trying again."
	if status >= 500 and status < 600:
		return "OpenAI reported a temporary server error (%d)." % status + _charge_warning(operation)
	return "OpenAI returned an unexpected HTTP status (%d)." % status + _charge_warning(operation)


func _charge_warning(operation: Operation) -> String:
	return "" if operation == Operation.MODEL else _UNCERTAIN_CHARGE
