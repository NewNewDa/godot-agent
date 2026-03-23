extends RefCounted

signal settings_changed

const SETTINGS_FILE := "res://addons/godogen_agent/settings.cfg"

var api_base_url: String = "https://api.anthropic.com/v1"
var api_key: String = ""
var model: String = "claude-sonnet-4-20250514"
var max_tokens: int = 4096
var temperature: float = 0.7
var skill_dir: String = ""
var provider: String = "google"

func _init() -> void:
	skill_dir = OS.get_environment("CLAUDE_SKILL_DIR")
	if skill_dir.is_empty():
		var plugin_dir := DirAccess.open("res://addons/godogen_agent/")
		if plugin_dir:
			skill_dir = plugin_dir.get_current_dir().get_base_dir() + "/skills"

func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(SETTINGS_FILE)
	if err == OK:
		api_base_url = cfg.get_value("api", "base_url", api_base_url)
		api_key = cfg.get_value("api", "api_key", api_key)
		provider = cfg.get_value("api", "provider", provider)
		model = cfg.get_value("api", "model", model)
		max_tokens = cfg.get_value("api", "max_tokens", max_tokens)
		temperature = cfg.get_value("api", "temperature", temperature)
		skill_dir = cfg.get_value("paths", "skill_dir", skill_dir)

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("api", "base_url", api_base_url)
	cfg.set_value("api", "api_key", api_key)
	cfg.set_value("api", "provider", provider)
	cfg.set_value("api", "model", model)
	cfg.set_value("api", "max_tokens", max_tokens)
	cfg.set_value("api", "temperature", temperature)
	cfg.set_value("paths", "skill_dir", skill_dir)
	cfg.save(SETTINGS_FILE)
