extends CanvasLayer

func _process(_delta):
	$"VBoxContainer/create lobby".disabled = not Player2.can_start_game

func _on_create_lobby_pressed():
	get_tree().change_scene_to_file("res://main.tscn")

func _on_line_edit_2_text_changed(new_text:String):
	Server.no_of_characters = new_text.to_int()
