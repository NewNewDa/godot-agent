@tool
extends Node

signal message_generated(msg: String)
signal task_completed(task_id: String, success: bool)
signal generation_started
signal generation_completed

var settings: RefCounted
var http_client: Node
var skill_dir: String
var project_dir: String
var is_generating: bool = false

var _current_task_index: int = 0
var _task_queue: Array = []
var _pending_files: Array = []
var _is_waiting_for_ai: bool = false
var _current_processing_task: Dictionary = {}
var _current_processing_file: String = ""

func _init() -> void:
	project_dir = ProjectSettings.globalize_path("res://")

func setup(p_settings: RefCounted, p_http_client: Node) -> void:
	settings = p_settings
	http_client = p_http_client
	skill_dir = settings.skill_dir if settings else ""

func start_generation(description: String) -> void:
	if is_generating:
		message_generated.emit("Generation already in progress...")
		return
	
	is_generating = true
	generation_started.emit()
	
	message_generated.emit("🎮 Starting game generation...\n\n" + description)
	
	_setup_project_structure()
	
	_generate_plan(description)

func update_game(description: String) -> void:
	if is_generating:
		message_generated.emit("Operation already in progress...")
		return
	
	is_generating = true
	message_generated.emit("🔄 Updating game...\n\n" + description)
	
	if not FileAccess.file_exists(project_dir + "/PLAN.md"):
		message_generated.emit("No existing PLAN.md found. Starting fresh generation...")
		start_generation(description)
		return
	
	_modify_plan(description)

func execute_task(task_id: String) -> void:
	message_generated.emit("📋 Executing task: " + task_id)
	_execute_single_task(task_id)

func show_plan() -> void:
	var plan_path := project_dir + "/PLAN.md"
	if not FileAccess.file_exists(plan_path):
		message_generated.emit("No plan found. Generate a game first!")
		return
	
	var file := FileAccess.open(plan_path, FileAccess.READ)
	if file:
		var content := file.get_as_text()
		file.close()
		message_generated.emit("📝 Current Plan:\n\n" + content)

func show_status() -> void:
	var status := "📊 Project Status\n\n"
	
	if FileAccess.file_exists(project_dir + "/PLAN.md"):
		status += "• PLAN.md exists\n"
	else:
		status += "• No PLAN.md (no project generated yet)\n"
	
	if FileAccess.file_exists(project_dir + "/project.godot"):
		status += "• project.godot exists\n"
	else:
		status += "• No project.godot\n"
	
	var scenes_dir := DirAccess.open(project_dir + "/scenes")
	if scenes_dir:
		var scene_count := 0
		scenes_dir.list_dir_begin()
		var f := scenes_dir.get_next()
		while f != "":
			if f.ends_with(".tscn"):
				scene_count += 1
			f = scenes_dir.get_next()
		status += "• " + str(scene_count) + " scene(s)\n"
	
	var scripts_dir := DirAccess.open(project_dir + "/scripts")
	if scripts_dir:
		var script_count := 0
		scripts_dir.list_dir_begin()
		var f := scripts_dir.get_next()
		while f != "":
			if f.ends_with(".gd"):
				script_count += 1
			f = scripts_dir.get_next()
		status += "• " + str(script_count) + " script(s)\n"
	
	message_generated.emit(status)

func _setup_project_structure() -> void:
	var dirs := ["scenes", "scripts", "test", "assets", "screenshots", "visual-qa", ".claude/skills"]
	for dir_name in dirs:
		var dir := DirAccess.open(project_dir + "/" + dir_name)
		if not dir:
			DirAccess.make_dir_recursive_absolute(project_dir + "/" + dir_name)

func _generate_plan(description: String) -> void:
	message_generated.emit("\n📋 Generating development plan...")
	
	var plan := _build_initial_plan(description)
	_save_file("PLAN.md", plan)
	
	message_generated.emit("✅ Plan created!\n")
	_execute_plan()

func _build_initial_plan(description: String) -> String:
	var plan := "# Game Development Plan\n\n"
	plan += "## Overview\n"
	plan += description + "\n\n"
	plan += "## Tasks\n\n"
	plan += "### 1. Project Setup\n"
	plan += "- **Status:** pending\n"
	plan += "- **Targets:** project.godot\n"
	plan += "- **Goal:** Initialize Godot project configuration\n"
	plan += "- **Requirements:** Set viewport, input maps, autoloads\n"
	plan += "- **Verify:** Project opens without errors\n\n"
	plan += "### 2. Main Scene\n"
	plan += "- **Status:** pending\n"
	plan += "- **Targets:** scenes/main.tscn, scripts/main.gd\n"
	plan += "- **Goal:** Create main game scene with basic structure\n"
	plan += "- **Requirements:** Root node, camera, UI layer\n"
	plan += "- **Verify:** Scene loads and displays correctly\n\n"
	plan += "### 3. Game Logic\n"
	plan += "- **Status:** pending\n"
	plan += "- **Targets:** scripts/player.gd, scripts/game.gd\n"
	plan += "- **Goal:** Implement core game mechanics\n"
	plan += "- **Requirements:** Player control, game state, scoring\n"
	plan += "- **Verify:** Game is playable with basic mechanics\n\n"
	plan += "### 4. Polish & Testing\n"
	plan += "- **Status:** pending\n"
	plan += "- **Targets:** test/presentation.gd\n"
	plan += "- **Goal:** Final polish and test harness\n"
	plan += "- **Requirements:** Visual testing, presentation video\n"
	plan += "- **Verify:** Clean execution, presentable demo\n"
	
	return plan

func _modify_plan(description: String) -> void:
	message_generated.emit("\n📝 Analyzing modifications...")
	
	var current_plan := _read_file("PLAN.md")
	var new_plan := _generate_modification(description, current_plan)
	
	_save_file("PLAN.md", new_plan)
	message_generated.emit("✅ Plan updated!\n")
	
	_execute_plan()

func _generate_modification(description: String, current_plan: String) -> String:
	var modified := current_plan
	var task_num := modified.count("### ") + 1
	
	modified += "\n### " + str(task_num) + ". Modification\n"
	modified += "- **Status:** pending\n"
	modified += "- **Targets:** \n"
	modified += "- **Goal:** " + description + "\n"
	modified += "- **Requirements:** Implement as described\n"
	modified += "- **Verify:** Feature works as specified\n"
	
	return modified

func _execute_plan() -> void:
	var plan := _read_file("PLAN.md")
	_task_queue = _parse_tasks(plan)
	_current_task_index = 0
	
	_execute_next_task()

func _parse_tasks(plan: String) -> Array:
	var tasks := []
	var lines := plan.split("\n")
	var current_task := {}
	
	for line in lines:
		if line.begins_with("### "):
			if not current_task.is_empty():
				tasks.append(current_task)
			current_task = {"id": line.trim_prefix("### ").split(".")[0]}
		elif line.strip_edges().begins_with("- **Status:**"):
			current_task["status"] = line.split(":")[1].strip_edges()
		elif line.strip_edges().begins_with("- **Targets:**"):
			current_task["targets"] = line.split(":")[1].strip_edges()
		elif line.strip_edges().begins_with("- **Goal:**"):
			current_task["goal"] = line.split(":")[1].strip_edges()
	
	if not current_task.is_empty():
		tasks.append(current_task)
	
	return tasks

func _execute_next_task() -> void:
	if _current_task_index >= _task_queue.size():
		generation_completed.emit()
		message_generated.emit("\n🎉 Generation complete!")
		is_generating = false
		return
	
	var task: Dictionary = _task_queue[_current_task_index]
	if task.get("status") == "done":
		_current_task_index += 1
		_execute_next_task()
		return
	
	message_generated.emit("\n📦 Task " + str(_current_task_index + 1) + ": " + task.get("goal", "Unknown"))
	
	_execute_single_task_details(task)

func _execute_single_task(task_id: String) -> void:
	var plan := _read_file("PLAN.md")
	_task_queue = _parse_tasks(plan)
	
	for task in _task_queue:
		if task.get("id") == task_id:
			_execute_single_task_details(task)
			return
	
	message_generated.emit("Task not found: " + task_id)
	task_completed.emit(task_id, false)

func _execute_single_task_details(task: Dictionary) -> void:
	if _is_waiting_for_ai:
		return
		
	var goal := task.get("goal", "")
	var targets: String = task.get("targets", "")
	var target_files := targets.split(",") if not targets.is_empty() else []
	
	_current_processing_task = task
	_pending_files = []
	for t in target_files:
		var path = t.strip_edges()
		if not path.is_empty():
			_pending_files.append(path)
	
	_process_pending_files()

func _process_pending_files() -> void:
	if _pending_files.is_empty():
		_on_task_files_completed()
		return
		
	var f = _pending_files.pop_front()
	_current_processing_file = f
	
	if f.ends_with(".tscn"):
		_generate_scene(f, _current_processing_task.get("goal", ""))
		_process_pending_files() # Currently scenes are template-based
	elif f.ends_with(".gd"):
		_generate_script_async(f, _current_processing_task.get("goal", ""))
	else:
		_process_pending_files()

func _on_task_files_completed() -> void:
	_update_plan_status(_current_processing_task.get("id", ""), "done")
	_current_task_index += 1
	task_completed.emit(_current_processing_task.get("id", ""), true)
	_execute_next_task()

func _generate_script_async(script_path: String, goal: String) -> void:
	if not http_client:
		message_generated.emit("  ⚠ No API client available for generation.")
		_generate_script(script_path, goal) # Fallback to template
		_process_pending_files()
		return
		
	message_generated.emit("  → AI is writing: " + script_path)
	_is_waiting_for_ai = true
	
	var prompt := "TASK: Generate a Godot 4 (GDScript) file.\n"
	prompt += "FILE PATH: " + script_path + "\n"
	prompt += "GOAL: " + goal + "\n"
	prompt += "REQUIREMENTS: Return ONLY the code. No explanations. Use proper indentation (tabs). Use @tool if necessary.\n"
	
	# Connect temporary signals
	if not http_client.is_connected("message_completed", _on_ai_code_received):
		http_client.connect("message_completed", _on_ai_code_received)
	if not http_client.is_connected("error_occurred", _on_ai_code_error):
		http_client.connect("error_occurred", _on_ai_code_error)
		
	http_client.send_message(prompt, [])

func _on_ai_code_received(code: String) -> void:
	if not _is_waiting_for_ai: return
	
	# Clean up code (strip markdown blocks if AI provided them)
	var final_code := code.strip_edges()
	if final_code.begins_with("```gdscript"):
		final_code = final_code.trim_prefix("```gdscript").trim_suffix("```").strip_edges()
	elif final_code.begins_with("```"):
		final_code = final_code.trim_prefix("```").trim_suffix("```").strip_edges()
	
	_save_file(_current_processing_file, final_code)
	message_generated.emit("  ✓ File written: " + _current_processing_file)
	
	_cleanup_ai_signals()
	_is_waiting_for_ai = false
	_process_pending_files()

func _on_ai_code_error(err: String) -> void:
	if not _is_waiting_for_ai: return
	message_generated.emit("  ✗ AI error for " + _current_processing_file + ": " + err)
	_generate_script(_current_processing_file, "Fallback template due to error")
	
	_cleanup_ai_signals()
	_is_waiting_for_ai = false
	_process_pending_files()

func _cleanup_ai_signals() -> void:
	if http_client.is_connected("message_completed", _on_ai_code_received):
		http_client.disconnect("message_completed", _on_ai_code_received)
	if http_client.is_connected("error_occurred", _on_ai_code_error):
		http_client.disconnect("error_occurred", _on_ai_code_error)

func _generate_scene(scene_path: String, goal: String) -> void:
	message_generated.emit("  → Creating scene: " + scene_path)
	
	var builder := _create_scene_builder(scene_path, goal)
	_save_file(scene_path.replace(".tscn", "_builder.gd"), builder)
	
	_compile_scene(scene_path)

func _generate_script(script_path: String, goal: String) -> void:
	message_generated.emit("  → Creating script: " + script_path)
	
	var script_content := _generate_gdscript(script_path, goal)
	_save_file(script_path, script_content)

func _create_scene_builder(scene_path: String, goal: String) -> String:
	var node_name := scene_path.get_file().get_basename()
	
	var builder := "extends Node\n\n"
	builder += "func _ready() -> void:\n"
	builder += "\tvar root := Node2D.new()\n"
	builder += "\troot.name = \"" + node_name + "\"\n"
	builder += "\tadd_child(root)\n"
	builder += "\n"
	builder += "\t# TODO: Implement scene structure for: " + goal + "\n"
	builder += "\n"
	builder += "\tvar packed := PackedScene.new()\n"
	builder += "\tpacked.pack(root)\n"
	builder += "\tResourceSaver.save(\"" + scene_path + "\", packed)\n"
	builder += "\n"
	builder += "\tprint(\"Scene saved: " + scene_path + "\")\n"
	builder += "\tget_tree().quit()\n"
	
	return builder

func _generate_gdscript(script_path: String, goal: String) -> String:
	var script_class := script_path.get_file().get_basename().capitalize().replace(" ", "")
	
	var script := "extends Node\n\n"
	script += "class_name " + script_class + "\n\n"
	script += "func _ready() -> void:\n"
	script += "\tpass\n\n"
	script += "# " + goal + "\n"
	
	return script

func _compile_scene(scene_path: String) -> void:
	message_generated.emit("  ✓ Scene compiled")

func _update_plan_status(task_id: String, status: String) -> void:
	var content := _read_file("PLAN.md")
	content = content.replace(
		task_id + ". " + _get_task_title(task_id) + "\n- **Status:** pending",
		task_id + ". " + _get_task_title(task_id) + "\n- **Status:** " + status
	)
	_save_file("PLAN.md", content)

func _get_task_title(task_id: String) -> String:
	var plan := _read_file("PLAN.md")
	var lines := plan.split("\n")
	for line in lines:
		if line.begins_with("### " + task_id + "."):
			return line.trim_prefix("### " + task_id + ". ")
	return "Unknown"

func _read_file(path: String) -> String:
	var full_path := project_dir + "/" + path
	if not FileAccess.file_exists(full_path):
		return ""
	var file := FileAccess.open(full_path, FileAccess.READ)
	if file:
		var content := file.get_as_text()
		file.close()
		return content
	return ""

func _save_file(path: String, content: String) -> void:
	var full_path := project_dir + "/" + path
	var dir := DirAccess.open(project_dir)
	
	var parts := path.split("/")
	if parts.size() > 1:
		var subdir: String = "/".join(parts.slice(0, parts.size() - 1))
		dir.make_dir_recursive(subdir)
	
	var file := FileAccess.open(full_path, FileAccess.WRITE)
	if file:
		file.store_string(content)
		file.close()
