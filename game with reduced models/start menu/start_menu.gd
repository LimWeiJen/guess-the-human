extends CanvasLayer

func _ready():
	DisplayServer.mouse_set_mode(DisplayServer.MOUSE_MODE_VISIBLE)

func _process(_delta):
	$"VBoxContainer/create lobby".disabled = not Player2.can_start_game
	$"VBoxContainer/authenticate".disabled = Player2.server_ok
	$"VBoxContainer/authenticate local".disabled = Player2.server_ok

	# Hide authentication buttons if using cookie auth and can start game
	var should_hide_auth = Player2.can_start_game and Player2.using_cookie_auth
	$"VBoxContainer/authenticate".visible = not should_hide_auth
	$"VBoxContainer/authenticate local".visible = not should_hide_auth
	$"VBoxContainer/Label2".visible = not should_hide_auth

func _on_create_lobby_pressed():
	get_tree().change_scene_to_file("res://main.tscn")

func _on_line_edit_2_text_changed(new_text: String):
	Server.no_of_characters = new_text.to_int()

func _on_authenticate_pressed():
	Player2.p2key = (await Player2.authenticate())["p2Key"]
	Player2.server_ok = true
	push_warning("AI Server is ready!")
	# Test the API with the correct format
	var test_result = await Player2.create_chat_completion([ {"role": "user", "content": "what is your name?"}], "Your name is John Doe")
	if test_result != "":
		push_warning("Test successful: " + test_result)
		Player2.can_start_game = true
	else:
		push_error("Initial test failed - check server queue status")

func _on_authenticate_local_pressed():
	Player2.server_ok = await Player2.get_server_health()
	if Player2.server_ok:
		Player2.p2key = (await Player2.localAuth())
		push_warning("AI Server is ready!")
		# Test the API with the correct format
		var test_result = await Player2.create_chat_completion([ {"role": "user", "content": "what is your name?"}], "Your name is John Doe")
		if test_result != "":
			push_warning("Test successful: " + test_result)
			Player2.can_start_game = true
		else:
			push_error("Initial test failed - check server queue status")
