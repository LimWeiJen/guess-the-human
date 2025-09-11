class_name Character extends Node3D

@export var targeted_char = ""
@export var char_name = "cleopatra"
@export var male_voice = false
@export var voice_id = ""
@export var talking_animation_name = ""
@export var idle_animation_name = ""

@export var is_ai_character = true

#region Real Player
# Sensitivity for mouse movement
var mouse_sensitivity := 0.1

# Store rotation
var rotation_x := 0.0
var rotation_y := 0.0

var can_start_speaking = false
var speaking = false
var speech_res = ""

var is_main_player = false

var is_selection_phase = false
var selection_timer: SceneTreeTimer = null
var suspected_human = null

signal speech_complete

func talk_animation():
	for child in get_children():
		if not child is Camera3D and not child is StaticBody3D and child.name != "Node3D":
			child.get_node("AnimationPlayer").play(talking_animation_name)

func idle_animation():
	for child in get_children():
		if not child is Camera3D and not child is StaticBody3D and child.name != "Node3D":
			child.get_node("AnimationPlayer").play(idle_animation_name)

func _ready():
	GlobalCanvasLayer.get_node("Button").connect("pressed", _on_button_pressed)
	GlobalCanvasLayer.get_node("TextEdit").connect("text_submitted", _on_text_submitted)
	# Hide and lock mouse
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _process(_delta):
	$Node3D/Label3D.text = char_name
	$Node3D/Label3D.pixel_size = 0.0005
	if is_main_player:
		$Camera3D.current = true
	elif has_node("Camera3D"):
		$Camera3D.queue_free()

func transmit_whats_being_said(text: String):
	Server.other_char_text = text

func _on_button_pressed():
	speaking = false
	can_start_speaking = false
	transmit_whats_being_said(GlobalCanvasLayer.get_node("TextEdit").text)
	GlobalCanvasLayer.get_node("Button").disabled = true
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	emit_signal("speech_complete")

func _input(event):
	if can_start_speaking:
		if not speaking:
			speaking = true
			print("speaking...")
			GlobalCanvasLayer.get_node("Button").disabled = false
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if event is InputEventMouseMotion and is_main_player:
		rotation_y -= event.relative.x * mouse_sensitivity
		rotation_x -= event.relative.y * mouse_sensitivity
		rotation_x = clamp(rotation_x, -89, 89)  # Prevent flipping

		var tween = get_tree().create_tween().set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(get_node("Camera3D"), "rotation_degrees", Vector3(rotation_x, rotation_y, 0), 0.2)

		var space_state = get_world_3d().direct_space_state
		var cam: Camera3D = get_node("Camera3D")
		var mouse_pos = get_viewport().get_mouse_position()
		var origin = cam.project_ray_origin(mouse_pos)
		var end = origin + cam.project_ray_normal(mouse_pos) * 1000
		var query = PhysicsRayQueryParameters3D.create(origin, end)
		query.collide_with_bodies = true

		var result = space_state.intersect_ray(query)
		hide_all_outline()
		suspected_human = null
		if result.get("collider") and is_selection_phase:
			var c: Character = result.collider.get_parent()
			suspected_human = c
			_toggle_outline(true, c)
	
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if is_selection_phase:
			if suspected_human != null:
				print(char_name + " suspected " + suspected_human.char_name + " is human")
				update_suspect(char_name, suspected_human.char_name)
				is_selection_phase = false
		else:
			DisplayServer.mouse_set_mode(DisplayServer.MOUSE_MODE_CAPTURED)

func update_suspect(c_name: String, suspect: String):
	Server.suspect_list[c_name] = suspect

func hide_all_outline():
	for c in get_tree().get_nodes_in_group("ai character") + get_tree().get_nodes_in_group("human character"):
		_toggle_outline(false, c)

func _toggle_outline(state: bool, character: Character):
	for child in character.get_children():
		if not child is Camera3D and not child is StaticBody3D and child.name != "Node3D":
			child.get_node("Armature/Skeleton3D").get_child(1).visible = state

func _unhandled_input(event):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# Unlock mouse when clicking
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		# Unlock mouse when pressing ESC
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if event is InputEventKey and event.pressed and event.keycode == KEY_ENTER and speaking and can_start_speaking:
		_on_button_pressed()

func _on_text_submitted(_new_text: String):
	if speaking:
		_on_button_pressed()
#endregion

#region AI Talking
var char_history = []

var personality = ["sarcastic", "logical", "paranoid", "cheerful"]

func interpret_question(question: String):
	var prompt = """
You are %s (the historical figure) with the personality of %s, and you are in a cabin full of other AI characters, but you are suspected to be a human pretending to be the historical figure.
To solve this, you are given a question: %s
You must answer the question in a way that is brief, short, simple and consistent with your character in order to proof that you are an AI and not a human pretending to be the historical figure. Make your answer as short as possible.
Your answer should be within 300 characters.
You should only return your answer in the text form without any formatting like asterisk or underscore.
	""" % [char_name, personality.pick_random(), question]
	Server.characters[char_name] = await Player2.create_chat_completion(char_history, prompt)
	return Server.characters[char_name]

func generate_question_for(target_char: String):
	var prompt = """
You are %s (the historical figure), and you are in a cabin full of other AI characters, but you are suspected to be a human pretending to be the historical figure.
To solve this, you are required to ask %s a very simple, short, and creative question to see if they are an AI or a human. Make your question as short as possible.
You should only return the speech you want to say, so simple text only.
Your question should be within 300 characters.
""" % [char_name, target_char]
	return await Player2.create_chat_completion(char_history, prompt)

func decide_who_is_human():
	var prompt = """
You are %s (the historical figure), and you are in a cabin full of other AI characters, but you are suspected to be a human pretending to be the historical figure.
To solve this, you are required to decide who is the human pretending to be the historical figure and who is the AI.
Here's a list of everyone who's in the cabin and what they have said respectively:
%s
Based on it, decide who is the human, and you cannot suspect yourself.
return the name of the human only.
""" % [char_name, str(Server.characters)]
	return await Player2.create_chat_completion(char_history, prompt)
#endregion
