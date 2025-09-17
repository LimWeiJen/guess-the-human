extends CanvasLayer

func _ready():
	DisplayServer.mouse_set_mode(DisplayServer.MOUSE_MODE_VISIBLE)
	# Check if running on local web page
	if _is_hosted_on_player2_site():
		Player2.server_ok = true
		Player2.can_start_game = true
		Player2.hosted_on_player2_site = true
		$"VBoxContainer/authenticate".hide()
		$"VBoxContainer/authenticate local".hide()
		$"VBoxContainer/Popup Info Label".hide()

func _process(_delta):
	$"VBoxContainer/create lobby".disabled = not Player2.can_start_game
	$"VBoxContainer/authenticate".disabled = Player2.server_ok
	$"VBoxContainer/authenticate local".disabled = Player2.server_ok

func _on_create_lobby_pressed():
	get_tree().change_scene_to_file("res://main.tscn")

func _on_line_edit_2_text_changed(new_text:String):
	Server.no_of_characters = new_text.to_int()

func _on_authenticate_pressed():
	Player2.p2key = (await Player2.authenticate())["p2Key"]
	Player2.server_ok = true
	push_warning("AI Server is ready!")
	# Test the API with the correct format
	var test_result = await Player2.create_chat_completion([{"role": "user", "content": "what is your name?"}], "Your name is John Doe")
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
		var test_result = await Player2.create_chat_completion([{"role": "user", "content": "what is your name?"}], "Your name is John Doe")
		if test_result != "":
			push_warning("Test successful: " + test_result)
			Player2.can_start_game = true
		else:
			push_error("Initial test failed - check server queue status")

# Whether we're hosted on the Player2 web site.
# Authentication is auto handled there.
func _is_hosted_on_player2_site() -> bool:
	if Engine.has_singleton("JavaScriptBridge"):
		var origin = JavaScriptBridge.eval("window.location.origin", true)
		if origin is String and origin.ends_with('player2.game'):
			# We are in the internal site. OVERRIDE
			print("hosted auth: Found that we're hosted on player2 site.")
			return true
		else:
			print("hosted auth: not hosted on player2 site: ", origin)
	else:
		print("hosted auth: (no js bridge)")
	return false
