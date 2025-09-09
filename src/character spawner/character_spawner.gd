extends Node3D

@export var player_scenes: Array[PackedScene]

func _ready():
	await get_tree().create_timer(1.0).timeout
	spawn_players()

func spawn_players():
	player_scenes.shuffle()

	var own_player: Character = player_scenes[0].instantiate() 
	own_player.is_ai_character = false
	own_player.is_main_player = true
	own_player.add_to_group("human character")
	own_player.remove_from_group("ai character")
	get_parent().add_child(own_player)
	player_scenes.remove_at(0)

	for n in range(Server.no_of_characters):
		var player: Character =	player_scenes[0].instantiate() 

		player.is_ai_character = true
		player.add_to_group("ai character")
		player.remove_from_group("human character")
		
		get_parent().add_child(player)

		player_scenes.remove_at(0)

	var all_characters = get_tree().get_nodes_in_group("human character") + get_tree().get_nodes_in_group("ai character")

	for i in range(1, all_characters.size()):
		all_characters[i - 1].targeted_char = all_characters[i].char_name
	all_characters[all_characters.size() - 1].targeted_char = all_characters[0].char_name

	randomize_position()

	await start_voice()
	await GlobalAudioStreamPlayer.finished

	await Server.start_game_loop()

func start_voice():
	await Player2.speak("Attention, passengers of Cabin Twelve. This is your captain speaking.

We have received intelligence that among the many distinguished AI historical figures traveling with us today… there is one impostor. A human, hidden among you, pretending to be what they are not.

Your task is clear: observe, question, and deduce. Pay attention to slips in logic, inconsistencies in knowledge, or that subtle spark of humanity which no machine can fully replicate.

The train continues its journey, but only when the human is revealed will we truly know who belongs here.

Good luck, passengers… and may your reasoning be sharper than deception.", true)

func randomize_position():
	var characters = get_tree().get_nodes_in_group("human character") + get_tree().get_nodes_in_group("ai character")
	for i in get_child_count():
		if characters.size() <= i: break
		var pos = get_child(i)
		var character = characters[i]
		character.global_position = pos.global_position
		character.global_rotation = pos.global_rotation
