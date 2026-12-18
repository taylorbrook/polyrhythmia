extends Control

@onready var input_button_scene = preload("res://scenes/input_button.tscn")
@onready var action_list = $PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/ActionList

var is_remapping = false
var action_to_remap = null
var remapping_button = null

var input_actions = {
	"button1": "Left Button",
	"button2": "Right Button",
}

@onready var offset_slider: HSlider = $PanelContainer/MarginContainer/VBoxContainer/Calibration/OffsetSlider
@onready var offset_label: Label = $PanelContainer/MarginContainer/VBoxContainer/Calibration/OffsetLabel

func _ready():
	_create_action_list()
	offset_slider.value = Globals.audio_offset_ms
	_update_offset_label(Globals.audio_offset_ms)
	offset_slider.value_changed.connect(_on_offset_changed)

# Calibration: if your hits are judged late, your audio arrives later than the
# game assumes; raise the offset.
func _on_offset_changed(value: float):
	Globals.audio_offset_ms = value
	_update_offset_label(value)
	Globals.save_settings()

func _update_offset_label(value: float):
	offset_label.text = "audio offset: %+d ms" % int(value)

func _create_action_list():
	InputMap.load_from_project_settings()
	for item in action_list.get_children():
		item.queue_free()

	for action in input_actions:
		var button = input_button_scene.instantiate()
		var action_label = button.find_child("LabelAction")
		var input_label = button.find_child("LabelInput")

		action_label.text = input_actions[action]
		
		var events = InputMap.action_get_events(action)
		if events.size() > 0:
			input_label.text = events[0].as_text()
		else:
			input_label.text = ""
			
		action_list.add_child(button)
		button.pressed.connect(_on_input_button_pressed.bind(button, action))
		
func _on_input_button_pressed(button, action):
	if !is_remapping:
		is_remapping = true
		action_to_remap = action
		remapping_button = button
		button.find_child("LabelInput").text = "Press key to bind"

func _input(event):
	if is_remapping:
		if (
			event is InputEventKey ||
			(event is InputEventMouseButton && event.pressed)
		):
			#InputMap.action_erase_events(action_to_remap)
			InputMap.action_add_event(action_to_remap, event)
			_update_action_list(remapping_button, event)
			
			is_remapping = false
			action_to_remap = null
			remapping_button = null

func _update_action_list(button, event):
	button.find_child("LabelInput").text = event.as_text()
