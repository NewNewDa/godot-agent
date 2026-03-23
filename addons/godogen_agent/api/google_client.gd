@tool
extends Node

signal message_completed(response: String)
signal error_occurred(error: String)
signal streaming_token(token: String)

var settings: RefCounted
var _client: HTTPClient
var _is_requesting := false
var _buffer := PackedByteArray()
var _current_text := ""

var _request_query: String = ""
var _request_headers: PackedStringArray = []
var _request_body: String = ""
var _request_sent := false
var _response_code := 0

func _init() -> void:
	_client = HTTPClient.new()

func reload_settings() -> void:
	pass

func send_message(prompt: String, history: Array = []) -> void:
	if not settings or settings.api_key.is_empty():
		error_occurred.emit("Google API key not configured. Please set your API key in the top bar.")
		return
	
	var body := _build_request_body(prompt, history)
	_request_headers = ["Content-Type: application/json"]
	var hostname := "generativelanguage.googleapis.com"
	var port := 443
	
	if settings and not settings.api_base_url.is_empty():
		var url: String = settings.api_base_url
		# Only override if it's NOT the default Claude URL and NOT already a google URL
		if "anthropic.com" not in url and "googleapis.com" not in url:
			hostname = url.replace("https://", "").replace("http://", "").split("/")[0]
			if ":" in hostname:
				var parts = hostname.split(":")
				hostname = parts[0]
				port = int(parts[1])
	
	_request_query = "/v1beta/models/gemini-2.5-flash:streamGenerateContent?alt=sse&key=" + settings.api_key
	_request_body = JSON.stringify(body)
	
	print("[Godogen] Connecting to: ", hostname, " (port: ", port, ")")
	print("[Godogen] Query: ", _request_query.split("?")[0]) # 不打印 key
	
	var err := _client.connect_to_host(hostname, port, TLSOptions.client() if port == 443 else null)
	if err != OK:
		error_occurred.emit("Failed to initiate connection: " + str(err))
		return
	
	_is_requesting = true
	_request_sent = false
	_response_code = 0
	_buffer.clear()
	_current_text = ""
	set_process(true)

func _process(_delta: float) -> void:
	if not _is_requesting:
		set_process(false)
		return
		
	_client.poll()
	var status := _client.get_status()
	
	if status == HTTPClient.STATUS_DISCONNECTED or status == HTTPClient.STATUS_CANT_RESOLVE or status == HTTPClient.STATUS_CANT_CONNECT or status == HTTPClient.STATUS_CONNECTION_ERROR:
		_finish_with_error("Connection error: " + str(status))
		return
		
	if status == HTTPClient.STATUS_RESOLVING or status == HTTPClient.STATUS_CONNECTING:
		pass # 正在连接，继续等待
		
	elif status == HTTPClient.STATUS_CONNECTED and not _request_sent:
		var err := _client.request(HTTPClient.METHOD_POST, _request_query, _request_headers, _request_body)
		if err != OK:
			_finish_with_error("Request failed to send: " + str(err))
			return
		_request_sent = true
		
	elif status == HTTPClient.STATUS_REQUESTING:
		pass # 正在发送请求，继续等待
		
	elif status == HTTPClient.STATUS_BODY:
		if _client.has_response():
			if _response_code == 0:
				_response_code = _client.get_response_code()
				print("[Godogen] HTTP response code: ", _response_code)
			var chunk := _client.read_response_body_chunk()
			if chunk.size() > 0:
				_buffer.append_array(chunk)
				if _response_code == 200:
					_parse_sse()
				
	elif status == HTTPClient.STATUS_CONNECTED and _request_sent:
		# Done reading the body
		if _response_code != 200 and _response_code != 0:
			var error_body := _buffer.get_string_from_utf8()
			_finish_with_error("HTTP " + str(_response_code) + ": " + error_body)
		else:
			_finish_success()

func _parse_sse() -> void:
	while true:
		var nl_idx := -1
		for i in range(_buffer.size() - 1):
			if _buffer[i] == 10 and _buffer[i+1] == 10: # \n\n
				nl_idx = i
				break
				
		if nl_idx == -1:
			break
			
		var chunk_bytes := _buffer.slice(0, nl_idx)
		_buffer = _buffer.slice(nl_idx + 2)
		
		var chunk_str := chunk_bytes.get_string_from_utf8().strip_edges()
		if chunk_str.begins_with("data: "):
			var json_str := chunk_str.substr(6).strip_edges()
			if json_str == "[DONE]":
				continue
				
			var json = JSON.parse_string(json_str)
			if json and typeof(json) == TYPE_DICTIONARY:
				_extract_delta(json)

func _extract_delta(json: Dictionary) -> void:
	var candidates: Array = json.get("candidates", [])
	if candidates.size() > 0:
		var parts: Array = candidates[0].get("content", {}).get("parts", [])
		if parts.size() > 0:
			var text: String = parts[0].get("text", "")
			if text != "":
				_current_text += text
				streaming_token.emit(text)

func _finish_success() -> void:
	_is_requesting = false
	set_process(false)
	_client.close()
	if _current_text.is_empty():
		if _buffer.size() > 0:
			print("[Godogen] 200 OK but NO content. Raw body: ", _buffer.get_string_from_utf8())
		error_occurred.emit("Empty response from API")
	else:
		message_completed.emit(_current_text)

func _finish_with_error(msg: String) -> void:
	if _buffer.size() > 0:
		print("[Godogen] Raw API Error Body: ", _buffer.get_string_from_utf8())
	_is_requesting = false
	set_process(false)
	_client.close()
	error_occurred.emit(msg)

func cancel_request() -> void:
	if _is_requesting:
		_finish_with_error("Request cancelled.")

func _build_request_body(prompt: String, history: Array) -> Dictionary:
	var contents := []
	
	for msg in history:
		var role: String = msg.get("role", "user")
		var gemini_role: String = "user" if role == "user" else "model"
		contents.append({
			"role": gemini_role,
			"parts": [{"text": msg.get("content", "")}]
		})
	
	contents.append({
		"role": "user",
		"parts": [{"text": prompt}]
	})
	
	return {
		"system_instruction": {
			"parts": [{"text": _get_system_prompt()}]
		},
		"contents": contents
	}

func _get_system_prompt() -> String:
	var base_prompt := """You are an expert Godot game developer assistant. You help users create and modify Godot games through natural language descriptions.

Your capabilities:
- Generate complete game projects from descriptions
- Create scenes (.tscn) and scripts (.gd)
- Modify existing game features
- Provide GDScript code with proper syntax
- Explain Godot concepts and best practices

When generating code, always follow Godot 4.x conventions:
- Use @export for exported variables
- Use func _ready() and func _process(delta)
- Use preload() for resources
- Follow naming conventions: PascalCase for classes, snake_case for variables

Be concise but helpful. Ask clarifying questions if needed."""

	return base_prompt + _load_skills_context()

func _load_skills_context() -> String:
	var skills_text := "\n\n--- Agent Skills & Instructions ---\n"
	skills_text += _scan_skills_dir("res://addons/godogen_agent/skills")
	return skills_text

func _scan_skills_dir(path: String) -> String:
	var content := ""
	var dir := DirAccess.open(path)
	if dir:
		dir.list_dir_begin()
		var file_name := dir.get_next()
		while file_name != "":
			if file_name == "." or file_name == "..":
				file_name = dir.get_next()
				continue
				
			var full_path = path + "/" + file_name
			if dir.current_is_dir():
				content += _scan_skills_dir(full_path)
			elif file_name.ends_with(".md"):
				var f := FileAccess.open(full_path, FileAccess.READ)
				if f:
					content += "\n\n[" + file_name + "]\n"
					content += f.get_as_text()
			file_name = dir.get_next()
	return content
