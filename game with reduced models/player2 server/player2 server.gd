extends Node

@onready var http_request: HTTPRequest = HTTPRequest.new()

var server_ok := false
var game_id = 1
var can_start_game = false

# Rate limiting and queue management for server with queue limit of 2
var last_request_time = 0.0
var min_request_interval = 1.0 # 1 seconds between requests to avoid queue buildup
var active_requests = 0 # Track how many requests are currently active
var max_concurrent_requests = 1 # Only allow 1 request at a time to be safe

var off_player2_web_api_url = "https://api.player2.game/v1"
var on_player2_web_api_url = "https://games.player2.game/_api/v1"
var url = off_player2_web_api_url
var using_cookie_auth = false

var p2key = ""

func _ready():
	add_child(http_request)
	if Engine.has_singleton("JavaScriptBridge"):
		push_warning("In browser")
		var origin = JavaScriptBridge.eval("window.location.origin", true)
		if origin != null:
			if origin.ends_with("player2.game"):
				push_warning("Using cookie auth because you're on player2.game")
				url = on_player2_web_api_url
				using_cookie_auth = true
				can_start_game = true

func localAuth():
	# Wait for concurrent request limit
	await _wait_for_request_slot()

	# Mark request as active
	active_requests += 1

	var result = ""
	var max_retries = 3

	for attempt in range(max_retries):
		# Wait for rate limiting
		await _wait_for_rate_limit()

		# Convert to JSON string properly
		var headers = ["Content-Type: application/json", "Accept: application/json"]

		push_warning("Making AI request attempt %d/%d" % [attempt + 1, max_retries])

		# Make the request
		http_request.set_accept_gzip(false)
		http_request.request("http://127.0.0.1:4315/v1/login/web/0198bd4a-12de-7b6a-a1f0-1bbdfc249f8f", headers, HTTPClient.METHOD_POST)
		var http_result = await http_request.request_completed

		# Update last request time for rate limiting
		last_request_time = Time.get_unix_time_from_system()

		# Process the result
		var json = _process_result(http_result)

		# Check if we got a valid response
		if json.has("p2Key"):
			result = json["p2Key"]
			break # Success, exit retry loop

		# Check if it was a 429 error (queue full)
		var response_code = http_result[1]
		if response_code == 429:
			if attempt < max_retries - 1:
				var wait_time = (attempt + 1) * 2.0 # Exponential backoff: 5s, 10s, 15s
				push_warning("Queue full (429), waiting %.1f seconds before retry %d/%d" % [wait_time, attempt + 2, max_retries])
				await get_tree().create_timer(wait_time).timeout
			else:
				push_error("Failed after %d attempts due to server queue being full. Consider upgrading Patron tier." % max_retries)
		else:
			# Other error, don't retry
			break

	# Mark request as completed
	active_requests -= 1

	if str(result) == "":
		push_error("localAuth: AI request failed after all retry attempts")

	return result

func authenticate():
	# Wait for concurrent request limit
	await _wait_for_request_slot()

	# Mark request as active
	active_requests += 1

	var result = ""
	var max_retries = 3

	for attempt in range(max_retries):
		# Wait for rate limiting
		await _wait_for_rate_limit()

		# Create request body exactly as shown in API documentation
		var request_body = {
			"client_id": "0198bd4a-12de-7b6a-a1f0-1bbdfc249f8f"
		}

		# Convert to JSON string properly
		var json_string = JSON.stringify(request_body)
		var headers = ["Content-Type: application/json", "Accept: application/json"]

		push_warning("Making AI request attempt %d/%d" % [attempt + 1, max_retries])

		# Make the request
		http_request.set_accept_gzip(false)
		http_request.request(url + "/login/device/new", headers, HTTPClient.METHOD_POST, json_string)
		var http_result = await http_request.request_completed

		# Update last request time for rate limiting
		last_request_time = Time.get_unix_time_from_system()

		# Process the result
		var json = _process_result(http_result)

		# Check if we got a valid response
		if json.has("verificationUriComplete"):
			request_body = {
				"client_id": "0198bd4a-12de-7b6a-a1f0-1bbdfc249f8f",
				"device_code": json["deviceCode"],
				"grant_type": "urn:ietf:params:oauth:grant-type:device_code"
			}
			OS.shell_open(json["verificationUriComplete"])
			json_string = JSON.stringify(request_body)
			http_request.set_accept_gzip(false)
			http_request.request(url + "/login/device/token", headers, HTTPClient.METHOD_POST, json_string)
			http_result = await http_request.request_completed
			json = _process_result(http_result)
			while not json:
				await get_tree().create_timer(1.0).timeout
				print("trying to connect")
				http_request.set_accept_gzip(false)
				http_request.request(url + "/login/device/token", headers, HTTPClient.METHOD_POST, json_string)
				http_result = await http_request.request_completed
				json = _process_result(http_result)
			result = json
			break

		# Check if it was a 429 error (queue full)
		var response_code = http_result[1]
		if response_code == 429:
			if attempt < max_retries - 1:
				var wait_time = (attempt + 1) * 2.0 # Exponential backoff: 5s, 10s, 15s
				push_warning("Queue full (429), waiting %.1f seconds before retry %d/%d" % [wait_time, attempt + 2, max_retries])
				await get_tree().create_timer(wait_time).timeout
			else:
				push_error("Failed after %d attempts due to server queue being full. Consider upgrading Patron tier." % max_retries)
		else:
			# Other error, don't retry
			break

	# Mark request as completed
	active_requests -= 1

	if str(result) == "":
		push_error("authenticate: AI request failed after all retry attempts")

	return result

func get_server_health() -> bool:
	http_request.set_accept_gzip(false)
	http_request.request("http://127.0.0.1:4315/v1/health")
	var result = await http_request.request_completed
	var json = _process_result(result)
	return json.has("client_version") and json["client_version"] is String

# Queue-aware implementation to handle server queue limit of 2
func create_chat_completion(character_history: Array = [], additional_context: String = ""):
	# Wait for concurrent request limit
	await _wait_for_request_slot()

	# Mark request as active
	active_requests += 1

	var result = ""
	var max_retries = 3

	for attempt in range(max_retries):
		# Wait for rate limiting
		await _wait_for_rate_limit()

		# Build messages array according to API documentation
		var messages = []

		# Add system context first if provided
		if additional_context != "":
			messages.append({"role": "system", "content": additional_context})

		# Add character history
		for message in character_history:
			messages.append(message)

		# Create request body exactly as shown in API documentation
		var request_body = {
			"messages": messages,
			"stream": false
		}

		# Convert to JSON string properly
		var json_string = JSON.stringify(request_body)
		var headers = ["Content-Type: application/json", "player2-game-key: monarch-of-the-machine"]
		if !using_cookie_auth:
			headers.append("Authorization: Bearer " + p2key)

		push_warning(p2key)

		push_warning("Making AI request attempt %d/%d with %d messages" % [attempt + 1, max_retries, messages.size()])

		# Make the request
		http_request.set_accept_gzip(false)
		http_request.request(url + "/chat/completions", headers, HTTPClient.METHOD_POST, json_string)
		var http_result = await http_request.request_completed

		# Update last request time for rate limiting
		last_request_time = Time.get_unix_time_from_system()

		# Process the result
		var json = _process_result(http_result)

		# Check if we got a valid response
		if json.has("choices") and json["choices"].size() > 0:
			var choice = json["choices"][0]
			if choice.has("message") and choice["message"].has("content"):
				result = choice["message"]["content"]
				break # Success, exit retry loop

		# Check if it was a 429 error (queue full)
		var response_code = http_result[1]
		if response_code == 429:
			if attempt < max_retries - 1:
				var wait_time = (attempt + 1) * 2.0 # Exponential backoff: 5s, 10s, 15s
				push_warning("Queue full (429), waiting %.1f seconds before retry %d/%d" % [wait_time, attempt + 2, max_retries])
				await get_tree().create_timer(wait_time).timeout
			else:
				push_error("Failed after %d attempts due to server queue being full. Consider upgrading Patron tier." % max_retries)
		else:
			# Other error, don't retry
			break

	# Mark request as completed
	active_requests -= 1

	if result == "":
		push_error("chat completion: AI request failed after all retry attempts")

	return result

func speak(text: String, male_voice: bool, voice_id: String = "01955d76-ed5b-74af-a2be-9302077075b8"):
	# Wait for concurrent request limit
	await _wait_for_request_slot()

	# Mark request as active
	active_requests += 1

	var result = null
	var max_retries = 3

	for attempt in range(max_retries):
		# Wait for rate limiting
		await _wait_for_rate_limit()

		# Create request body for TTS API
		var request_body = {
			"audio_format": "mp3",
			"speed": 1,
			"text": text,
			"voice_gender": "male" if male_voice else "female",
			"voice_ids": [
				voice_id
			],
			"voice_language": "en_US"
		}

		# Convert to JSON string properly
		var json_string = JSON.stringify(request_body)
		var headers = ["Content-Type: application/json", "player2-game-key: monarch-of-the-machine"]
		if !using_cookie_auth:
			headers.append("Authorization: Bearer " + p2key)

		push_warning("Making TTS request attempt %d/%d for text: %s" % [attempt + 1, max_retries, text])

		# Make the request
		http_request.set_accept_gzip(false) # Prevent gzip compression issues in WebGL
		var error = http_request.request(url + "/tts/speak", headers, HTTPClient.METHOD_POST, json_string)
		if error != OK:
			push_error("TTS request failed: " + str(error))
			continue # Retry instead of breaking

		var http_result = await http_request.request_completed
		last_request_time = Time.get_unix_time_from_system()

		# Process the result
		var json = _process_result(http_result)

		# Check if we got a valid response
		var response_code = http_result[1]
		if response_code == 200 or response_code == 201:
			if json and json.has("data") and json["data"]:
				push_warning("TTS request successful")

				# Process the audio data
				var base64_data = json["data"].split(",")[1]
				var byte_array = Marshalls.base64_to_raw(base64_data)
				var mp3_stream = AudioStreamMP3.new()
				mp3_stream.data = byte_array

				GlobalAudioStreamPlayer.stream = mp3_stream
				GlobalAudioStreamPlayer.play()

				result = json
				break # Success, exit retry loop
			else:
				push_error("TTS response missing data field")
				continue

		# Handle specific error codes
		if response_code == 429:
			if attempt < max_retries - 1:
				var wait_time = (attempt + 1) * 2.0 # Exponential backoff: 2s, 4s, 6s
				push_warning("Queue full (429), waiting %.1f seconds before retry %d/%d" % [wait_time, attempt + 2, max_retries])
				await get_tree().create_timer(wait_time).timeout
			else:
				push_error("TTS failed after %d attempts due to server queue being full" % max_retries)
		else:
			# Other error, don't retry
			push_error("TTS request failed with code %d" % response_code)
			break

	# Mark request as completed
	active_requests -= 1

	if result == null:
		push_error("TTS request failed after all retry attempts")

	return result

# Wait for available request slot to prevent queue overflow
func _wait_for_request_slot():
	while active_requests >= max_concurrent_requests:
		push_warning("Waiting for request slot (currently %d/%d active)" % [active_requests, max_concurrent_requests])
		await get_tree().create_timer(1.0).timeout

# Rate limiting with better messaging
func _wait_for_rate_limit():
	var current_time = Time.get_unix_time_from_system()
	var time_since_last = current_time - last_request_time

	if time_since_last < min_request_interval:
		var wait_time = min_request_interval - time_since_last
		push_warning("Rate limiting: waiting %.1f seconds" % wait_time)
		await get_tree().create_timer(wait_time).timeout

func _process_result(result: Array) -> Variant:
	# Validate result array format
	if result.size() < 4:
		push_error("Invalid HTTP result format: expected 4 elements, got %d" % result.size())
		return null

	var response_code = result[1]
	var body_bytes = result[3]

	# Validate body bytes
	if body_bytes == null:
		push_error("HTTP response body is null")
		return null

	var body_text = body_bytes.get_string_from_utf8()

	# Enhanced error handling with proper push_error/push_warning
	if response_code != 200 and response_code != 201:
		if response_code == 429:
			push_error("ERROR 429: Server queue full! Response: %s" % body_text)
		elif response_code == 401:
			push_error("ERROR 401: Authentication required in Player2 App")
		elif response_code == 402:
			push_error("ERROR 402: Insufficient credits")
		elif response_code == 500:
			push_error("ERROR 500: Internal server error")
		else:
			push_error("HTTP Error %d: %s" % [response_code, body_text])
		return null

	# Check if body_text is empty
	if body_text.is_empty():
		push_error("HTTP response body is empty")
		return null

	var parsed = JSON.parse_string(body_text)
	if parsed == null:
		push_error("JSON Parse Error. Response body: %s" % body_text)
		return null

	return parsed
