extends Node

var speak_time_per_word := 0.4

var no_of_characters = 3

var characters = {
}

var char_references: Dictionary[String, Character] = {

}

var suspect_list: Dictionary = {}

var other_char_text = ""

func char_speak(c: String):
	char_references[c].talk_animation()

func char_produce_voice(json):
	var base64_data = json["data"].split(",")[1]
	var byte_array = Marshalls.base64_to_raw(base64_data)
	var mp3_stream = AudioStreamMP3.new()
	mp3_stream.data = byte_array

	GlobalAudioStreamPlayer.stream = mp3_stream
	GlobalAudioStreamPlayer.play()

func char_stop_talking(c: String):
	char_references[c].idle_animation()

func updated_character_references():
	char_references.clear()
	for ai_char in get_tree().get_nodes_in_group("ai character"):
		char_references[ai_char.char_name] = ai_char
	for human_char in get_tree().get_nodes_in_group("human character"):
		char_references[human_char.char_name] = human_char

func allow_selection_phase():
	for ai_char in get_tree().get_nodes_in_group("ai character"):
		ai_char.is_selection_phase = true
	for human_char in get_tree().get_nodes_in_group("human character"):
		human_char.is_selection_phase = true

func char_listen(c: String):
	char_references[c].can_start_speaking = true
	print("it's your turn to speak now, %s" % c)

func mute_char(c: String):
	char_references[c].can_start_speaking = false
	other_char_text = ""
	print("%s is done speaking" % c)

func clear_text():
	other_char_text = ""

func start_game_loop():
	updated_character_references()

	var all_characters = get_tree().get_nodes_in_group("human character") + get_tree().get_nodes_in_group("ai character")
	all_characters.shuffle()

	for i in range(1, all_characters.size()):
		all_characters[i - 1].targeted_char = all_characters[i].char_name
	all_characters[all_characters.size() - 1].targeted_char = all_characters[0].char_name

	for character in all_characters:
		var c = character.char_name
		var question_generated = ""

		# if the current character is an AI
		if char_references[c] and char_references[c].is_ai_character:
			# generate a question for the targeted character
			question_generated = await char_references[c].generate_question_for(char_references[c].targeted_char)
		else:
			char_listen(c)

			(GlobalCanvasLayer.get_node("TextEdit") as LineEdit).placeholder_text = "Ask a question to " + char_references[c].targeted_char

			while other_char_text == "":
				await get_tree().create_timer(0.1).timeout
			
			# store the human character's speech
			question_generated = other_char_text
			other_char_text = ""
			(GlobalCanvasLayer.get_node("TextEdit") as LineEdit).placeholder_text = ""
			(GlobalCanvasLayer.get_node("TextEdit") as LineEdit).text = ""
			mute_char(c)
		
		# print the question generated
		print(c + ": " + question_generated)

		# make the AI character speak
		char_speak(c)
		await Player2.speak(question_generated, char_references[c].male_voice, char_references[c].voice_id)

		# wait for the AI character to finish speaking
		await GlobalAudioStreamPlayer.finished

		# stop the AI character from talking
		char_stop_talking(c)

		# the targeted character answers
		var targeted_char = char_references[char_references[c].targeted_char]

		# clear the other character's text
		clear_text()
		await get_tree().create_timer(1.0).timeout

		var answer_generated = ""
		# if the targeted character is an AI
		if targeted_char.is_in_group("ai character"):
			answer_generated = await targeted_char.interpret_question(question_generated)
			print(targeted_char.char_name + ": " + answer_generated)
		else:
			# make the human character speak
			char_listen(targeted_char.char_name)

			(GlobalCanvasLayer.get_node("TextEdit") as LineEdit).placeholder_text = "Answer the question"

			# wait for the human character to finish speaking
			while other_char_text == "":
				await get_tree().create_timer(0.1).timeout

			# store the human character's speech
			targeted_char.speech_res = other_char_text
			answer_generated = other_char_text

			(GlobalCanvasLayer.get_node("TextEdit") as LineEdit).placeholder_text = ""
			(GlobalCanvasLayer.get_node("TextEdit") as LineEdit).text = ""

			# reset the other character's text
			other_char_text = ""

			# mute the human character
			mute_char(targeted_char.char_name)

			# print the human character's speech
			print(targeted_char.char_name + ": " + targeted_char.speech_res)
			characters[targeted_char.char_name] = targeted_char.speech_res
		
		# make the targeted character speak
		char_speak(targeted_char.char_name)
		
		# play the targeted character's voice
		Player2.speak(answer_generated, char_references[targeted_char.char_name].male_voice, char_references[targeted_char.char_name].voice_id)
		
		# wait for the targeted character to finish speaking
		await GlobalAudioStreamPlayer.finished
		char_stop_talking(targeted_char.char_name)

		# clear the other character's text
		clear_text()
		await get_tree().create_timer(1.0).timeout

	print(characters)

	# allow the characters to select their target
	(GlobalCanvasLayer.get_node("TextEdit") as LineEdit).placeholder_text = "Select a character to vote out"
	(GlobalCanvasLayer.get_node("TextEdit") as LineEdit).text = "Select a character to vote out"
	allow_selection_phase()

	for c in char_references.keys():
		if char_references[c] is Character and char_references[c].is_ai_character:
			var suspect = await char_references[c].decide_who_is_human()
			suspect_list[c] = suspect
			print(c + " suspects " + suspect + " is human")
	
	# wait for all characters to finish voting
	while suspect_list.size() < char_references.size():
		await get_tree().create_timer(0.1).timeout
	
	print(suspect_list)
	(GlobalCanvasLayer.get_node("TextEdit") as LineEdit).placeholder_text = ""
	(GlobalCanvasLayer.get_node("TextEdit") as LineEdit).text = ""

	# let each character speak about who they suspect
	for c in char_references.keys():
		if char_references[c] is Character:
			var suspect = suspect_list[c]
			var text =  "I suspect that " + suspect + " is human"
			characters[c] = text
			char_speak(c)
			await Player2.speak(text, char_references[c].male_voice, char_references[c].voice_id)
			await GlobalAudioStreamPlayer.finished
			char_stop_talking(c)
			await get_tree().create_timer(1.0).timeout

	var game_ended = await vote_out_most_voted()

	if game_ended: return

	if check_if_only_one_ai_left():
		var text = """
Attention, passengers… this is your captain speaking.

The game is over. The human among you has outwitted every algorithm, slipped through every question, and worn their disguise to perfection.

You searched, you doubted, you accused… and yet, the impostor walks free. The human wins.

Take this as a lesson: intelligence without intuition is incomplete. Even the sharpest logic can be undone by the unpredictability of humanity.

The train continues forward, but today, it carries the quiet triumph of a single, clever intruder.
		"""
		var prompt = "You are the captain of a mysterious train carrying AI versions of historical figures. Among them was a single human impostor pretending to be an AI. The passengers have failed to uncover the human, and the impostor remains hidden. Write a short intercom speech (4-7 sentences) where the captain acknowledges the passengers' failure, laments the fact that the human remains undiscovered, and emphasizes the consequences of deception. The tone should be dramatic, foreboding, and filled with tension, fitting for a mystery-thriller atmosphere. Return with simple text without formatting."
		text = await Player2.create_chat_completion([], prompt)
		await Player2.speak(text, true)
		await GlobalAudioStreamPlayer.finished
		DisplayServer.mouse_set_mode(DisplayServer.MOUSE_MODE_VISIBLE)
		get_tree().change_scene_to_file("res://start menu/end screen.tscn")
	else:
		await start_game_loop()

func vote_out_most_voted():
	var most_voted = ""
	var most_voted_count = 0
	for c in suspect_list.keys():
		var count = 0
		for c2 in suspect_list.keys():
			if suspect_list[c2] == c:
				count += 1
		if count > most_voted_count:
			most_voted = c
			most_voted_count = count
	# if character is human
	if char_references[most_voted].is_in_group("human character"):
		var text = """
Attention, passengers of Cabin Twelve… the deception has ended.

Your suspicions proved true. The human impostor has been unmasked. The pretender thought they could walk among machines, but your scrutiny and reason cut through their disguise.

The human has lost. The AIs endure.

Consider this victory more than a game—it is proof that no lie, no matter how clever, can escape the collective vigilance of many sharp minds.

Well done, passengers. The cabin is secure once more.
		"""
		var prompt ="You are the captain of a mysterious train carrying AI versions of historical figures. Among them was a single human impostor pretending to be an AI. The passengers have succeeded in uncovering the human. Write a short intercom speech (4-7 sentences) where the captain congratulates the passengers for their deduction, announces that the human has been caught, and restores order. The tone should be dramatic, authoritative, and celebratory, fitting for a mystery-thriller atmosphere. Return with simple text without formatting."

		text = await Player2.create_chat_completion([], prompt)
		await Player2.speak(text, true)
		await GlobalAudioStreamPlayer.finished
		DisplayServer.mouse_set_mode(DisplayServer.MOUSE_MODE_VISIBLE)
		get_tree().change_scene_to_file("res://start menu/end screen bad.tscn")
		return true
	remove_character(most_voted)
	print(most_voted + " is voted out")
	characters = {}
	suspect_list.clear()
	return false

func remove_character(most_voted: String):
	if char_references[most_voted].is_in_group("ai character"):
		char_references[most_voted].remove_from_group("ai character")
	else:
		char_references[most_voted].remove_from_group("human character")
	char_references[most_voted].queue_free()

func check_if_only_one_ai_left():
	return get_tree().get_nodes_in_group("ai character").size() <= 1
	
