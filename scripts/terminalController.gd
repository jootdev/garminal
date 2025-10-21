extends Control

@onready var input = $Panel/LineEdit
@onready var output = $Panel/RichTextLabel
@onready var sfx_pool := [$Panel/keySFX, $Panel/keySFX2, $Panel/keySFX3, $Panel/keySFX4]
@onready var garden = $"../garden"

const ROW_MAP := {"a": 1, "b": 2, "c": 3}
var _pool_i := 0
var _prev_text := ""

# ---- history state ----
var _history: Array[String] = []
var _history_pos: int = -1
const MAX_HISTORY := 100

func _ready():
	input.connect("text_submitted", Callable(self, "_on_command_entered"))
	input.connect("gui_input", Callable(self, "_on_input_gui"))
	input.connect("text_changed", Callable(self, "_on_input_text_changed"))
	input.grab_focus()
	input.keep_editing_on_text_submit = true
	print_line("[color=green]Welcome to Garminal. Type 'help' for a list of commands. Type 'how' to read the tutorial guide[/color]")
	
func _on_command_entered(command: String):
	if command.strip_edges() == "":
		return
		
	# append to history (avoid consecutive duplicates)
	if _history.is_empty() or _history.back() != command:
		_history.append(command)
		if _history.size() > MAX_HISTORY:
			_history.pop_front()

	_history_pos = -1  # reset browsing when a command is run	
	
	print_line("[color=green]%s[/color]" %command) # displays inputted text in output
	handle_command(command)
	input.text = "" # clears input
		
# function used to print lines to terminal output
func print_line(text: String):
	output.append_text("[color=white]> %s[/color]\n" % text)
	_play_enter_sound()
	output.scroll_to_line(output.get_line_count())

func handle_command(cmd: String):
	var args = cmd.strip_edges().split(" ")
	match args[0].to_lower():
		"help":
			print_line(
				"\nplant <coordinates> - Sow a seed (e.g., a1 or b2)\n" +
				"harvest <coordinates> - Harvest nectar at a coordinate\n" +
				"burn <coordinates> - Burn the plant at a coordinate\n" +
				"ashes - Show total ashes collected\n" +
				"shop - Open the shop menu\n" +
				"buy <number> - Buy upgrade\n" +
				"select <seed name> - Select seed\n" +
				"clear - Clear the terminal\n" +
				"settings - View list of settings commands\n"
			)
		"settings":
			print_line(
				"\nhow - How to Play" +
				"mute - Mute music\n" +
				"unmute - Unmute music\n" +
				"credits - View credits\n" +
				"exit - Close game"
			)
		"plant":
			if args.size() < 2:
				print_line("Incorrect command - Use a1 or b2 - can pass multiple coordinates")
				return
			# ==== dev command ====
			#if args[1].to_lower() == "all":
				#var planted = garden.plant_all()
				#print_line("Planted %d plot(s)." % planted)
				#return
			else:
				# Multiple coords path
				var tokens := _gather_coord_tokens(args)
				var coords: Array = []
				var bad: Array = []
				
				for t in tokens:
					var v = _parse_coord(t)
					if v == null:
						bad.append(t)
					else:
						coords.append(v)
				
				if bad.size() > 0:
					print_line("Invalid coord(s): " + ", ".join(bad))
					# continue with valid ones anyway
				
				#
				var coords_str = args[1].to_lower()
				
				coords = _dedupe_coords(coords)
				
				if coords.size() == 0:
					print_line("No valid coordinates.")
					return
					
				var planted_ok := 0
				for v in coords:
					var result = garden.plant_at(v.x, v.y)
					print_line(result)
					# Optional: you can increment only if it starts with "Planted"
					if result.begins_with("Planted"):
						planted_ok += 1
		
				#print_line("Done. Planted %d/%d requested plot(s)." % [planted_ok, coords.size()])
		"harvest":
			if args.size() < 2:
				print_line("Use: harvest <A1 ...> | harvest all")
				return
			
			# ==== dev command ====
			#if args[1].to_lower() == "all":
				#var n = garden.harvest_all()
				#print_line("Harvested %d plot(s)." % n)
				#return

			var tokens := _gather_coord_tokens(args)  # same helper you used for plant/burn
			var coords: Array = []
			for t in tokens:
				var v = _parse_coord(t)
				if v != null:
					coords.append(v)

			if coords.size() == 0:
				print_line("No valid coordinates.")
				return

			var ok := 0
			for v in _dedupe_coords(coords):
				var msg = garden.harvest_at(v.x, v.y)
				print_line(msg)
				if msg.begins_with("Harvested"):
					ok += 1
			#print_line("Done. Harvested %d/%d requested plot(s)." % [ok, coords.size()])
		"burn":
			if args.size() < 2:
				print_line("Incorrect command — Use A1 or B2 (you can pass multiple), or 'burn all'")
				return

			# ==== dev command ====
			#if args[1].to_lower() == "all":
				#var burned = garden.burn_all()
				#print_line("Burned %d plot(s)." % burned)
				#return

			var tokens := _gather_coord_tokens(args)
			var coords: Array = []
			var bad: Array = []

			for t in tokens:
				var v = _parse_coord(t)
				if v == null:
					bad.append(t)
				else:
					coords.append(v)

			if bad.size() > 0:
				print_line("Invalid coord(s): " + ", ".join(bad))

			coords = _dedupe_coords(coords)

			if coords.size() == 0:
				print_line("No valid coordinates.")
				return

			var burned_ok := 0
			for v in coords:
				var result = garden.burn_at(v.x, v.y)
				print_line(result)
				if result.begins_with("Burned"):
					burned_ok += 1

			#print_line("Done. Burned %d/%d requested plot(s)." % [burned_ok, coords.size()])
		"ashes":
			print_line("You currently have %d ashes" % garden.ashes)
		"nectar":
			print_line("You currently have %d nectar" % garden.nectar)
		"shop":
			print_line(garden.shop_list())
		"buy":
			if args.size() < 2:
				print_line("Usage: buy <id or exact name>")
			else:
				# Join the rest so you can do: buy Faster Growth
				var wanted := String(" ").join(args.slice(1, args.size()))
				var msg = garden.buy_item(wanted)
				print_line(msg)
		"seeds":
			print_line("select: " + ", ".join(garden.unlocked_seeds.keys()))
			print_line("Active: " + garden.active_seed)
		"select":
			if args.size() < 2:
				print_line("Usage: select <seed name>")
			else:
				var name = args[1].to_lower()
				if garden.unlocked_seeds.has(name):
					garden.active_seed = name
					print_line("Selected seed: " + name)
				else:
					print_line("Unknown Seed.")
		"mute":
			$"../Music".stream_paused = true
		"unmute":
			$"../Music".stream_paused = false
		"how":
			print_line(
				"\n- Plant seeds in the plots and watch them grow.\n- Burn or Harvest your plants at any stage after seedlings, and receive ashes or nectar.\n- Use ashes or nectar to buy upgrades and plant new type of plants.\n- Watch out for weeds have a chance of spawning and will ruin your burn or harvest which prevent you from being able to earn any ashes or nectar."
			)
		"credits":
			print_line(
				"\nshoutout to wangfire & mangozteen for being the push i needed to create this!\n" +
				"shoutout to WinterMuteDigital - i took HEAVY inspiration from their game maelstrom.exe - check out all their work! :)\n" +
				"thank you jacksepticeye for hosting this jam!\n" +
				"jootdev - 10/05/2025"
				
			)
		"clear":
			output.clear()
		"exit":
			get_tree().quit()
		_:
			print_line("Unknown")

func _parse_coord(token: String) -> Variant:
	# Returns Vector2i(x, y) on success; null on failure.
	var t := token.strip_edges().to_lower()
	# allow tokens like "a1", "b2"
	if t.length() != 2:
		return null
	var row_letter := t[0]
	var col_char := t[1]
	if not ROW_MAP.has(row_letter):
		return null
	if not col_char.is_valid_int():
		return null
	var x = ROW_MAP[row_letter]
	var y = int(col_char)  # 1-based to 0-based
	if y < 0:
		return null
	return Vector2i(x, y)

func _gather_coord_tokens(args: Array) -> Array:
	# Collect tokens from args[1:] and split further on commas.
	var tokens: Array = []
	for i in range(1, args.size()):
		for part in String(args[i]).split(","):
			var p = part.strip_edges()
			if p != "":
				tokens.append(p)
	return tokens

func _dedupe_coords(coords: Array) -> Array:
	# coords is an Array of Vector2i; dedupe while keeping order
	var seen = {}
	var out: Array = []
	for v in coords:
		var key = Vector2i(v.x, v.y)
		if not seen.has(key):
			seen[key] = true
			out.append(key)
	return out

func _play_enter_sound():
	if has_node("audioEnter"):
		$audioEnter.play()
	
func _on_input_text_changed(new_text: String) -> void:
	var diff := new_text.length() - _prev_text.length()
	if diff > 0:
		var p: AudioStreamPlayer = sfx_pool[_pool_i]
		_pool_i = (_pool_i + 1) % sfx_pool.size()
		p.stop() # ensure from start
		p.pitch_scale = randf_range(0.96, 1.04)
		p.play()
	_prev_text = new_text
	
# cycle history with Up/Down
func _on_input_gui(event: InputEvent) -> void:
	if !(event is InputEventKey) or !event.pressed or event.echo:
		return

	if event.is_action_pressed("ui_up"):
		print("up")
		_history_prev()
		accept_event()  # stop default handling
	elif event.is_action_pressed("ui_down"):
		print("down")
		_history_next()
		accept_event()

func _history_prev():
	if _history.size() == 0:
		return
	if _history_pos == -1:
		_history_pos = _history.size()  # start "one past the end"
	if _history_pos > 0:
		_history_pos -= 1
		input.text = _history[_history_pos]
		input.caret_column = input.text.length()

func _history_next():
	if _history.size() == 0 or _history_pos == -1:
		return
	if _history_pos < _history.size() - 1:
		_history_pos += 1
		input.text = _history[_history_pos]
	else:
		# went past newest -> clear
		_history_pos = -1
		input.text = ""
	input.caret_column = input.text.length()
