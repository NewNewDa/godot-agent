@tool
extends Control

signal message_sent
signal message_received

@onready var chat_container: VBoxContainer = $Panel/VBox/ChatScroll/ChatContainer
@onready var input_field: TextEdit = $Panel/VBox/InputContainer/InputField
@onready var send_button: Button = $Panel/VBox/InputContainer/SendButton
@onready var status_label: Label = $Panel/VBox/StatusBar/StatusLabel
@onready var provider_select: OptionButton = $Panel/VBox/ApiConfig/ApiConfigVBox/ProviderHBox/ProviderSelect
@onready var api_key_input: LineEdit = $Panel/VBox/ApiConfig/ApiConfigVBox/ApiKeyHBox/ApiKeyInput
@onready var clear_btn: Button = $Panel/VBox/InputContainer/ClearButton
@onready var chat_scroll: ScrollContainer = $Panel/VBox/ChatScroll

var settings: RefCounted
var plugin: EditorPlugin

var api_client: Node = null
var message_history: Array = []
var is_processing: bool = false
var skill_pipeline: Node = null

var _current_streaming_message: Dictionary = {}
var _current_streaming_label: Control = null

func _ready() -> void:
	if send_button:
		send_button.pressed.connect(_on_send_pressed)
	
	if clear_btn:
		clear_btn.pressed.connect(_on_clear_pressed)
	if provider_select:
		provider_select.item_selected.connect(_on_provider_selected)
	if api_key_input:
		api_key_input.text_changed.connect(_on_api_key_changed)
	
	_apply_settings_to_ui()
	
	var script_res = load("res://addons/godogen_agent/api/google_client.gd")
	if script_res:
		api_client = script_res.new()
		api_client.set("settings", settings)
		api_client.connect("message_completed", _on_message_completed)
		api_client.connect("error_occurred", _on_api_error)
		if api_client.has_signal("streaming_token"):
			api_client.connect("streaming_token", _on_streaming_token)
		add_child(api_client)
	
	var pipe_res = load("res://addons/godogen_agent/api/skill_pipeline.gd")
	if pipe_res:
		skill_pipeline = pipe_res.new()
		skill_pipeline.setup(settings, api_client)
		skill_pipeline.connect("message_generated", _on_pipeline_message)
		skill_pipeline.connect("task_completed", _on_task_completed)
		add_child(skill_pipeline)
	
	_add_welcome_message()

func _apply_settings_to_ui() -> void:
	if not settings:
		return
	if api_key_input:
		api_key_input.text = settings.api_key
	if provider_select:
		provider_select.selected = 0 if settings.provider == "google" else 1

func _on_provider_selected(index: int) -> void:
	if not settings:
		return
	settings.provider = "google" if index == 0 else "claudecode"
	settings.save_settings()
	_reload_api_client()

func _on_api_key_changed(new_text: String) -> void:
	if not settings:
		return
	settings.api_key = new_text
	settings.save_settings()

func _reload_api_client() -> void:
	if api_client:
		remove_child(api_client)
		api_client.queue_free()
		api_client = null
	
	var provider: String = "google"
	if settings:
		provider = settings.provider
	
	var client_path := "res://addons/godogen_agent/api/google_client.gd"
	if provider != "google":
		client_path = "res://addons/godogen_agent/api/claude_client.gd"
	
	var script_res = load(client_path)
	if script_res:
		api_client = script_res.new()
		api_client.set("settings", settings)
		api_client.connect("message_completed", _on_message_completed)
		api_client.connect("error_occurred", _on_api_error)
		if api_client.has_signal("streaming_token"):
			api_client.connect("streaming_token", _on_streaming_token)
		add_child(api_client)

func _add_welcome_message() -> void:
	var msg := {
		"role": "assistant",
		"content": "Hello! I'm the Godogen Agent. I can help you generate and update Godot games.\n\nTry:\n• Type a message and click Send\n• \"Make a platformer game\"\n• \"Add a pause menu\""
	}
	message_history.append(msg)
	_add_message_to_chat(msg)

func _add_message_to_chat(msg: Dictionary) -> Control:
	var bubble := _create_message_bubble(msg)
	chat_container.add_child(bubble)
	call_deferred("_scroll_to_bottom")
	return bubble

func _scroll_to_bottom() -> void:
	if chat_scroll:
		chat_scroll.scroll_vertical = 9999999

func _create_message_bubble(msg: Dictionary) -> Control:
	var is_user: bool = msg.get("role") == "user"
	
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.15, 0.25, 0.45) if is_user else Color(0.15, 0.35, 0.25)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	panel.add_theme_stylebox_override("panel", style)
	
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.selection_enabled = true
	label.scroll_active = false
	label.text = msg.get("content", "")
	panel.add_child(label)
	
	return panel

func _extract_label(bubble: Control) -> Control:
	if bubble and bubble.get_child_count() > 0:
		return bubble.get_child(0)
	return null

func _on_send_pressed() -> void:
	_send_message()

func _send_message() -> void:
	if is_processing:
		return
	
	var text := input_field.text.strip_edges()
	if text.is_empty():
		return
	
	var user_msg := {"role": "user", "content": text}
	message_history.append(user_msg)
	_add_message_to_chat(user_msg)
	input_field.text = ""
	
	is_processing = true
	_set_status("Processing...")
	_determine_intent_and_respond(text)

func _determine_intent_and_respond(user_input: String) -> void:
	var lower := user_input.to_lower()
	
	if skill_pipeline and (lower.begins_with("/generate") or lower.begins_with("/make") or lower.begins_with("/build")):
		skill_pipeline.start_generation(user_input)
	elif skill_pipeline and (lower.begins_with("/update") or lower.begins_with("/modify")):
		skill_pipeline.update_game(user_input)
	elif skill_pipeline and lower.begins_with("/task"):
		skill_pipeline.execute_task(user_input)
	elif lower.begins_with("/help"):
		_show_help()
	else:
		_call_api(user_input)

func _call_api(user_input: String) -> void:
	if not api_client:
		_on_api_error("No API client available. Check your API key and provider settings.")
		return
	
	_current_streaming_message = {"role": "assistant", "content": ""}
	var bubble := _add_message_to_chat(_current_streaming_message)
	_current_streaming_label = _extract_label(bubble)
	
	var full_prompt := "User: " + user_input
	api_client.send_message(full_prompt, message_history)

func _on_streaming_token(token: String) -> void:
	if _current_streaming_label:
		_current_streaming_message.content += token
		_current_streaming_label.text = _current_streaming_message.content
		call_deferred("_scroll_to_bottom")

func _on_message_completed(response: String) -> void:
	if _current_streaming_label:
		_current_streaming_message.content = response
		_current_streaming_label.text = response
		message_history.append(_current_streaming_message)
		_current_streaming_label = null
	else:
		var msg := {"role": "assistant", "content": response}
		message_history.append(msg)
		_add_message_to_chat(msg)
	
	is_processing = false
	_set_status("Ready")
	
	# Auto-detect intent from AI response if it suggests creating something
	var lower = response.to_lower()
	if "create" in lower or "generate" in lower or "make" in lower:
		if "scene" in lower or "script" in lower or "game" in lower:
			_check_auto_generate_trigger(response)

func _check_auto_generate_trigger(ai_response: String) -> void:
	# If the AI says something like "I will generate a plan for..." 
	# we might want to automatically follow up.
	# This is the intent recognition logic.
	if skill_pipeline:
		var lower_response = ai_response.to_lower()
		if "plan" in lower_response and ("generate" in lower_response or "create" in lower_response):
			# If the AI suggests generating a plan, automatically start generation
			_set_status("AI suggested generation. Starting...")
			skill_pipeline.start_generation(ai_response)
		elif "update" in lower_response and ("game" in lower_response or "project" in lower_response):
			# If the AI suggests updating, automatically start update
			_set_status("AI suggested update. Starting...")
			skill_pipeline.update_game(ai_response)
		else:
			# For other suggestions, just log for now or provide a prompt
			print("AI response suggests action, but no auto-trigger: ", ai_response)
	pass

func _on_api_error(error: String) -> void:
	var display_error = error
	if "429" in error:
		display_error = "配额已耗尽 (HTTP 429)。请检查 Gemini API 账单信息或稍后再试。如果你使用的是免费层级，每分钟有请求频率限制。"
	
	if _current_streaming_label:
		_current_streaming_label.text = "[color=red][Error][/color] " + display_error
		_current_streaming_label = null
	else:
		_add_message_to_chat({"role": "assistant", "content": "[color=red][Error][/color] " + display_error})
	
	is_processing = false
	_set_status("Error")

func _on_pipeline_message(msg: String) -> void:
	message_history.append({"role": "assistant", "content": msg})
	_add_message_to_chat({"role": "assistant", "content": msg})

func _on_task_completed(task_id: String, success: bool) -> void:
	_set_status(("✓ " if success else "✗ ") + task_id)
	is_processing = false

func _set_status(text: String) -> void:
	if status_label:
		status_label.text = text

func _show_help() -> void:
	var help := "Commands:\n/generate <desc> - generate a game\n/update <desc> - update game\n/help - show this help\n\nOr just type naturally!"
	message_history.append({"role": "assistant", "content": help})
	_add_message_to_chat({"role": "assistant", "content": help})
	is_processing = false
	_set_status("Ready")

func _on_clear_pressed() -> void:
	for child in chat_container.get_children():
		child.queue_free()
	message_history.clear()
	_current_streaming_label = null
	_add_welcome_message()
