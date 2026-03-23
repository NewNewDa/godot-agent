extends PanelContainer

signal settings_applied

@onready var api_key_field: LineEdit = $VBox/Grid/ApiKeyLineEdit
@onready var model_field: LineEdit = $VBox/Grid/ModelLineEdit
@onready var max_tokens_slider: SpinBox = $VBox/Grid/MaxTokensSpinBox
@onready var temperature_slider: HSlider = $VBox/Grid/TempHSlider
@onready var temp_value_label: Label = $VBox/Grid/TempLabel
@onready var skill_dir_field: LineEdit = $VBox/Grid/SkillDirLineEdit

var settings: RefCounted

func _ready() -> void:
	$VBox/Grid/ApiKeyLineEdit.secret = true
	temperature_slider.value_changed.connect(_on_temp_changed)

func setup(p_settings: RefCounted) -> void:
	settings = p_settings
	_update_ui()

func _update_ui() -> void:
	if not settings:
		return
	api_key_field.text = settings.api_key
	model_field.text = settings.model
	max_tokens_slider.value = settings.max_tokens
	temperature_slider.value = settings.temperature
	temp_value_label.text = "%.1f" % settings.temperature
	skill_dir_field.text = settings.skill_dir

func _on_temp_changed(value: float) -> void:
	temp_value_label.text = "%.1f" % value

func _on_apply_pressed() -> void:
	if not settings:
		return
	settings.api_key = api_key_field.text
	settings.model = model_field.text
	settings.max_tokens = int(max_tokens_slider.value)
	settings.temperature = temperature_slider.value
	settings.skill_dir = skill_dir_field.text
	settings.save_settings()
	settings_applied.emit()

func _on_reset_pressed() -> void:
	_update_ui()
