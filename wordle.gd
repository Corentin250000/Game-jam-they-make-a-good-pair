extends Control

const WordPuzzleScript = preload("res://word_puzzle.gd")
const AUDIO_MANAGER_SCRIPT = preload("res://audio_manager.gd")

const COLOR_BACKGROUND := Color("#181d25")
const COLOR_TEXT := Color("#f4f5f6")
const COLOR_MUTED := Color("#aab3bf")
const COLOR_EMPTY := Color("#303945")
const COLOR_SELECTED := Color("#b99a35")
const COLOR_TOKEN := Color("#485464")
const COLOR_TOKEN_USED := Color("#303640")
const COLOR_ABSENT := Color("#343a40")
const COLOR_PRESENT := Color("#b99a35")
const COLOR_CORRECT := Color("#568b53")

var puzzle: Node
var current_target := ""
var selected_slot := 0
var current_word_solved := false

var progress_label: Label
var solved_fruit_row: HBoxContainer
var solved_fruit_sprite: TextureRect
var attempts_label: Label
var collected_count_label: Label
var status_label: Label
var board_grid: GridContainer
var inventory_grid: GridContainer
var history_rows: VBoxContainer
var next_word_button: Button


func _ready() -> void:
	if not GameState.round_initialized and not GameState.start_game():
		push_error("Could not start Wordle from liste_mots.txt.")
		return

	_get_audio_manager().call("play_wordle_entry")

	_build_interface()

	puzzle = WordPuzzleScript.new()
	puzzle.max_attempts = 6
	add_child(puzzle)
	puzzle.guess_submitted.connect(_on_guess_submitted)
	puzzle.invalid_guess.connect(_on_invalid_guess)
	puzzle.puzzle_failed.connect(_on_puzzle_failed)
	puzzle.board_changed.connect(_on_board_changed)
	puzzle.inventory_changed.connect(_on_inventory_changed)

	current_target = GameState.target_word
	puzzle.set_target_word(current_target, true)
	for letter in GameState.get_collected_letters():
		puzzle.add_letter(letter)

	_update_labels()
	_refresh_board()
	_refresh_inventory()


func _build_interface() -> void:
	var background := ColorRect.new()
	background.color = COLOR_BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)

	var title := Label.new()
	title.text = "WORDLE - LETTERS RECOVERED"
	title.add_theme_font_size_override("font_size", 27)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	layout.add_child(title)

	progress_label = Label.new()
	progress_label.add_theme_color_override("font_color", Color("#f1c75b"))
	layout.add_child(progress_label)

	solved_fruit_row = HBoxContainer.new()
	solved_fruit_row.add_theme_constant_override("separation", 10)
	solved_fruit_row.visible = false
	layout.add_child(solved_fruit_row)

	var solved_fruit_label := Label.new()
	solved_fruit_label.text = "Fruit for this word:"
	solved_fruit_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	solved_fruit_label.add_theme_color_override("font_color", COLOR_TEXT)
	solved_fruit_row.add_child(solved_fruit_label)

	solved_fruit_sprite = TextureRect.new()
	solved_fruit_sprite.custom_minimum_size = Vector2(60, 60)
	solved_fruit_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	solved_fruit_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	solved_fruit_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	solved_fruit_row.add_child(solved_fruit_sprite)

	var attempts_row := HBoxContainer.new()
	layout.add_child(attempts_row)

	attempts_label = Label.new()
	attempts_label.add_theme_color_override("font_color", COLOR_MUTED)
	attempts_row.add_child(attempts_label)

	collected_count_label = Label.new()
	collected_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	collected_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	collected_count_label.add_theme_color_override("font_color", COLOR_MUTED)
	attempts_row.add_child(collected_count_label)

	var history_scroll := ScrollContainer.new()
	history_scroll.custom_minimum_size = Vector2(0, 105)
	history_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	history_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	layout.add_child(history_scroll)

	history_rows = VBoxContainer.new()
	history_rows.add_theme_constant_override("separation", 4)
	history_scroll.add_child(history_rows)

	var board_title := Label.new()
	board_title.text = "Assemble a guess from the recovered letter tiles:"
	board_title.add_theme_color_override("font_color", COLOR_TEXT)
	layout.add_child(board_title)

	var board_scroll := ScrollContainer.new()
	board_scroll.custom_minimum_size = Vector2(0, 74)
	board_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	board_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(board_scroll)

	board_grid = GridContainer.new()
	board_grid.add_theme_constant_override("h_separation", 5)
	board_grid.add_theme_constant_override("v_separation", 5)
	board_scroll.add_child(board_grid)

	var board_buttons := HBoxContainer.new()
	board_buttons.add_theme_constant_override("separation", 8)
	layout.add_child(board_buttons)

	var submit_button := Button.new()
	submit_button.text = "Guess"
	submit_button.pressed.connect(_submit_guess)
	board_buttons.add_child(submit_button)

	var clear_button := Button.new()
	clear_button.text = "Clear guess"
	clear_button.pressed.connect(_clear_guess)
	board_buttons.add_child(clear_button)

	next_word_button = Button.new()
	next_word_button.text = "Next word"
	next_word_button.disabled = true
	next_word_button.pressed.connect(_start_next_word)
	board_buttons.add_child(next_word_button)

	var inventory_header := HBoxContainer.new()
	layout.add_child(inventory_header)

	var inventory_title := Label.new()
	inventory_title.text = "Recovered letters"
	inventory_title.add_theme_color_override("font_color", COLOR_TEXT)
	inventory_header.add_child(inventory_title)

	var inventory_scroll := ScrollContainer.new()
	inventory_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inventory_scroll.custom_minimum_size = Vector2(0, 78)
	inventory_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	inventory_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	layout.add_child(inventory_scroll)

	inventory_grid = GridContainer.new()
	inventory_grid.columns = 13
	inventory_grid.add_theme_constant_override("h_separation", 5)
	inventory_grid.add_theme_constant_override("v_separation", 5)
	inventory_scroll.add_child(inventory_grid)

	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_color", COLOR_MUTED)
	layout.add_child(status_label)

	var back_button := Button.new()
	back_button.text = "Back to map"
	back_button.pressed.connect(_return_to_map)
	layout.add_child(back_button)


func _refresh_board() -> void:
	for child in board_grid.get_children():
		child.queue_free()

	var slot_count := current_target.length()
	board_grid.columns = mini(slot_count, 12)
	var letters: Array[String] = puzzle.get_slot_letters()
	var cell_size := clampf(520.0 / maxf(1.0, slot_count), 30.0, 54.0)

	for i in range(slot_count):
		var slot := Button.new()
		slot.custom_minimum_size = Vector2(cell_size, cell_size)
		slot.text = _display_letter(letters[i]) if not letters[i].is_empty() else "·"
		slot.add_theme_font_size_override("font_size", 20)
		slot.pressed.connect(_on_slot_pressed.bind(i))
		var fill := COLOR_SELECTED if i == selected_slot else COLOR_EMPTY
		slot.add_theme_stylebox_override("normal", _box_style(fill))
		slot.add_theme_stylebox_override("hover", _box_style(fill.lightened(0.12)))
		slot.add_theme_color_override("font_color", COLOR_TEXT)
		board_grid.add_child(slot)


func _refresh_inventory() -> void:
	for child in inventory_grid.get_children():
		child.queue_free()

	var letters: Array[String] = puzzle.get_collected_letters()
	var unused_indices: Array[int] = puzzle.get_unused_letter_indices()
	for i in range(letters.size()):
		var token := Button.new()
		token.text = _display_letter(letters[i])
		token.tooltip_text = "Collected space token #%d" % (i + 1) if letters[i] == " " else "Collected letter token #%d" % (i + 1)
		token.custom_minimum_size = Vector2(52 if letters[i] == " " else 42, 38)
		token.add_theme_font_size_override("font_size", 18)
		token.pressed.connect(_on_letter_token_pressed.bind(i))
		var fill := COLOR_TOKEN if unused_indices.has(i) else COLOR_TOKEN_USED
		token.add_theme_stylebox_override("normal", _box_style(fill))
		token.add_theme_stylebox_override("hover", _box_style(fill.lightened(0.12)))
		token.add_theme_color_override("font_color", COLOR_TEXT)
		inventory_grid.add_child(token)


func _on_slot_pressed(slot_index: int) -> void:
	selected_slot = slot_index
	_refresh_board()


func _on_letter_token_pressed(inventory_index: int) -> void:
	if selected_slot < 0 or selected_slot >= current_target.length():
		selected_slot = _find_next_empty_slot()
		if selected_slot == -1:
			selected_slot = 0

	puzzle.place_letter(selected_slot, inventory_index)
	selected_slot = _find_next_empty_slot(selected_slot + 1)
	_refresh_board()
	_refresh_inventory()


func _find_next_empty_slot(start_index := 0) -> int:
	var slots: Array[String] = puzzle.get_slot_letters()
	for i in range(start_index, slots.size()):
		if slots[i].is_empty():
			return i
	for i in range(mini(start_index, slots.size())):
		if slots[i].is_empty():
			return i
	return -1


func _clear_guess() -> void:
	puzzle.clear_board()
	selected_slot = 0
	_refresh_board()
	_refresh_inventory()


func _submit_guess() -> void:
	var result: Dictionary = puzzle.submit_guess()
	if not result.get("accepted", false):
		match result.get("reason", ""):
			"incomplete":
				_set_status("Place a recovered letter in every slot first.")
			"finished":
				_set_status("This round is over. Choose the next word to continue.")
			_:
				_set_status("That guess could not be submitted.")
		return

	selected_slot = 0
	_refresh_board()
	_refresh_inventory()


func _on_guess_submitted(word: String, feedback: Array, solved: bool) -> void:
	_add_feedback_row(word, feedback)
	attempts_label.text = "Attempts: %d / %d" % [puzzle.attempts_used, puzzle.max_attempts]
	if solved:
		current_word_solved = true
		_show_solved_word_fruit()
		if GameState.is_last_word():
			next_word_button.text = "Enter final room"
			next_word_button.disabled = false
			_set_status("All words solved. The final room awaits.")
		else:
			next_word_button.text = "Next word"
			next_word_button.disabled = false
			_set_status("Correct! Remember this fruit, then continue to the next word.")
	else:
		_set_status("Not quite. %d attempts remain." % (puzzle.max_attempts - puzzle.attempts_used))


func _on_puzzle_failed(word: String) -> void:
	next_word_button.text = "Retry word"
	next_word_button.disabled = false
	_set_status("No attempts left. Return to the map to try this word again.")


func _on_invalid_guess(reason: String) -> void:
	if reason == "incomplete":
		_set_status("Place a recovered letter in every slot first.")


func _on_board_changed(_letters: Array) -> void:
	_refresh_board()
	_refresh_inventory()


func _on_inventory_changed(_letters: Array) -> void:
	_refresh_inventory()
	_update_labels()


func _update_labels() -> void:
	progress_label.text = "Word %d of %d  •  %d slots" % [
		GameState.current_word_index + 1,
		GameState.words.size(),
		current_target.length(),
	]
	attempts_label.text = "Attempts: %d / %d" % [puzzle.attempts_used, puzzle.max_attempts]
	collected_count_label.text = "Collected: %d / %d" % [
		GameState.collected_letters.size(),
		GameState.letter_pool.size(),
	]
	if puzzle.collected_letters.is_empty():
		_set_status("No letters collected yet. Return to the map and walk over a letter.")
	elif puzzle.collected_letters.size() < current_target.length():
		_set_status("Collect at least %d letters to make a guess." % current_target.length())
	else:
		_set_status("Select a slot, then click a recovered tile. Space tiles are shown as ␣.")


func _add_feedback_row(word: String, feedback: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var available_width := maxf(200.0, get_viewport_rect().size.x - 90.0)
	var cell_size := clampf((available_width - (word.length() - 1) * 4.0) / word.length(), 22.0, 50.0)

	for i in range(word.length()):
		var fill := COLOR_ABSENT
		match int(feedback[i]):
			WordPuzzleScript.LetterState.PRESENT:
				fill = COLOR_PRESENT
			WordPuzzleScript.LetterState.CORRECT:
				fill = COLOR_CORRECT

		var cell := PanelContainer.new()
		cell.custom_minimum_size = Vector2(cell_size, cell_size)
		cell.add_theme_stylebox_override("panel", _box_style(fill))
		row.add_child(cell)

		var label := Label.new()
		label.text = _display_letter(word.substr(i, 1))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 18)
		label.add_theme_color_override("font_color", COLOR_TEXT)
		cell.add_child(label)

	history_rows.add_child(row)


func _start_next_word() -> void:
	if not puzzle.is_finished:
		_set_status("Solve the current word first.")
		return

	if current_word_solved:
		if GameState.is_last_word():
			if not GameState.start_final_room():
				_set_status("Could not enter the final room.")
				return
		elif not GameState.start_next_word():
			_set_status("There is no next word.")
			return
	else:
		if not GameState.restart_current_round():
			_set_status("Could not restart this word.")
			return
	_change_scene("res://world.tscn")


func _show_solved_word_fruit() -> void:
	var atlas := AtlasTexture.new()
	atlas.atlas = load("res://assets/fruits/Fruit+.png")
	atlas.region = GameState.get_word_fruit_region(current_target)
	solved_fruit_sprite.texture = atlas
	solved_fruit_row.visible = true


func _display_letter(letter: String) -> String:
	return "␣" if letter == " " else letter


func _return_to_map() -> void:
	_change_scene("res://world.tscn")


func _change_scene(scene_path: String) -> void:
	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		push_error("Could not open %s: %s" % [scene_path, error_string(error)])


func _get_audio_manager() -> Node:
	var manager := get_tree().root.get_node_or_null("AudioManager")
	if manager == null:
		manager = AUDIO_MANAGER_SCRIPT.new()
		manager.name = "AudioManager"
		get_tree().root.add_child(manager)
	return manager


func _box_style(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(5)
	style.content_margin_left = 4
	style.content_margin_right = 4
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


func _set_status(message: String) -> void:
	status_label.text = message
