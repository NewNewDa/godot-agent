extends SceneTree

func _init() -> void:
	print("Starting AgentPanel send test...")
	var scene = load("res://addons/godogen_agent/ui/agent_panel.tscn")
	var node = scene.instantiate()
	root.add_child(node)
	
	await process_frame
	
	var settings = load("res://addons/godogen_agent/ui/settings.gd").new()
	node.settings = settings
	
	print("Simulating input...")
	node.input_field.text = "Test Message"
	
	print("Calling _send_message...")
	node._send_message()
	
	await process_frame
	
	print("Checking if message was added to container...")
	var container = node.chat_container
	print("Child count: ", container.get_child_count())
	if container.get_child_count() >= 2:
		print("SUCCESS: Input was correctly sent to UI bubbles.")
		quit(0)
	else:
		print("FAILURE: UI bubble was not created.")
		quit(1)
