@tool
extends EditorPlugin

const AgentPanel := preload("res://addons/godogen_agent/ui/agent_panel.tscn")

var agent_panel: Control
var settings: RefCounted
var dock_slot: int = 1

func _enter_tree() -> void:
	settings = load("res://addons/godogen_agent/ui/settings.gd").new()
	settings.load_settings()
	print("[Godogen] Settings loaded.")
	
	print("[Godogen] Instantiating AgentPanel...")
	agent_panel = AgentPanel.instantiate()
	agent_panel.set("settings", settings)
	agent_panel.set("plugin", self)
	
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, agent_panel)
	print("[Godogen] Plugin loaded into dock.")

func _exit_tree() -> void:
	if agent_panel:
		remove_control_from_docks(agent_panel)
		agent_panel.free()
	if settings:
		settings.save_settings()

func get_plugin_icon() -> Texture2D:
	return null

func get_plugin_name() -> String:
	return "Godogen Agent"
