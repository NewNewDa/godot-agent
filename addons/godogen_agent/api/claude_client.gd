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

func _init() -> void:
	_client = HTTPClient.new()

func reload_settings() -> void:
	pass

func send_message(prompt: String, history: Array = []) -> void:
	if not settings or settings.api_key.is_empty():
		error_occurred.emit("Claude API key not configured. Please set your API key in the top bar.")
		return
	
	var messages := _build_messages(prompt, history)
	var body := _build_request_body(messages)
	_request_headers = _build_headers()
	_request_query = "/v1/messages"
	
	var hostname := "api.anthropic.com"
	var err := _client.connect_to_host(hostname, 443, TLSOptions.client())
	if err != OK:
		error_occurred.emit("Failed to initiate connection: " + str(err))
		return
	
	_is_requesting = true
	_request_sent = false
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
			var chunk := _client.read_response_body_chunk()
			if chunk.size() > 0:
				_buffer.append_array(chunk)
				_parse_sse()
				
	elif status == HTTPClient.STATUS_CONNECTED and _request_sent:
		# Done reading the body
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
	# Claude SSE format for text stream: event: content_block_delta \n data: {"type": "content_block_delta", "delta": {"type": "text_delta", "text": "..."}}
	var type: String = json.get("type", "")
	if type == "content_block_delta":
		var delta_dict: Dictionary = json.get("delta", {})
		if delta_dict.get("type", "") == "text_delta":
			var text: String = delta_dict.get("text", "")
			if text != "":
				_current_text += text
				streaming_token.emit(text)

func _finish_success() -> void:
	_is_requesting = false
	set_process(false)
	_client.close()
	if _current_text.is_empty():
		error_occurred.emit("Empty response from API")
	else:
		message_completed.emit(_current_text)

func _finish_with_error(msg: String) -> void:
	_is_requesting = false
	set_process(false)
	_client.close()
	error_occurred.emit(msg)

func cancel_request() -> void:
	if _is_requesting:
		_finish_with_error("Request cancelled.")


func _build_messages(prompt: String, history: Array) -> Array:
	var messages := []
	for msg in history:
		# Claude expects valid alternating roles: user, assistant
		var role: String = msg.get("role", "user")
		if role == "system": 
			continue # Handled separately
			
		messages.append({
			"role": role,
			"content": msg.get("content", "")
		})
	
	messages.append({
		"role": "user",
		"content": prompt
	})
	
	return messages

func _build_request_body(messages: Array) -> Dictionary:
	var model_name: String = settings.model if settings.model else "claude-3-5-sonnet-20241022"
	var max_tokens: int = settings.max_tokens if settings.max_tokens else 4096
	var temperature: float = settings.temperature if settings.temperature else 0.7
	
	return {
		"model": model_name,
		"max_tokens": max_tokens,
		"temperature": temperature,
		"system": _get_system_prompt(),
		"messages": messages,
		"stream": true
	}

func _build_headers() -> PackedStringArray:
	var headers := PackedStringArray()
	headers.append("x-api-key: " + settings.api_key)
	
	var api_version: String = settings.get("api_version") if settings.get("api_version") else "2023-06-01"
	headers.append("anthropic-version: " + api_version)
	headers.append("content-type: application/json")
	return headers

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
