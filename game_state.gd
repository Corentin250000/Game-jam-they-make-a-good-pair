extends Node

signal round_started(word: String, total_letters: int)
signal inventory_changed(letters: Array, remaining_count: int)
signal letter_collected(letter: String, collected_count: int)
signal letter_spawned(letter: String, spawned_count: int, total_count: int)
signal game_finished
signal final_fruit_progress(collected_count: int, total_count: int)
signal final_room_failed
signal final_room_completed

const ALPHABET := "ABCDEFGHIJKLMNOPQRSTUVWXYZ "
const SPAWN_DURATION_SECONDS := 60.0
const FRUIT_COLUMNS := 38
const FRUIT_ROWS := 6
const FRUIT_CELL_SIZE := 16

var target_word := ""
var words: Array[String] = []
var word_fruit_regions: Dictionary = {}
var final_collected_words: Array[String] = []
var current_word_index := -1
var letter_pool: Array[String] = []
var remaining_letters: Array[String] = []
var unspawned_letters: Array[String] = []
var spawned_letters: Array[String] = []
var collected_letters: Array[String] = []
var fruit_regions_by_letter: Dictionary = {}
var round_initialized := false
var game_completed := false
var final_room_active := false
var round_elapsed_seconds := 0.0
var spawned_count := 0

var _random := RandomNumberGenerator.new()
var _spawn_schedule: Array[float] = []
var _next_spawn_index := 0


func _ready() -> void:
	_random.randomize()


func _process(delta: float) -> void:
	if not round_initialized or game_completed or final_room_active or unspawned_letters.is_empty():
		return

	round_elapsed_seconds = minf(
		SPAWN_DURATION_SECONDS,
		round_elapsed_seconds + delta
	)
	while (
		_next_spawn_index < _spawn_schedule.size()
		and round_elapsed_seconds >= _spawn_schedule[_next_spawn_index]
	):
		var letter: String = unspawned_letters.pop_front()
		spawned_letters.append(letter)
		spawned_count += 1
		_next_spawn_index += 1
		letter_spawned.emit(letter, spawned_count, letter_pool.size())


func start_game() -> bool:
	words = _load_word_list()
	if words.is_empty():
		push_error("No valid words found in res://liste_mots.txt.")
		return false

	current_word_index = 0
	game_completed = false
	final_room_active = false
	final_collected_words.clear()
	_build_random_word_fruit_mapping()
	return _prepare_round(words[current_word_index])


func start_next_word() -> bool:
	if game_completed or not has_next_word():
		return false

	current_word_index += 1
	return _prepare_round(words[current_word_index])


func restart_current_round() -> bool:
	if current_word_index < 0 or current_word_index >= words.size():
		return false
	game_completed = false
	return _prepare_round(words[current_word_index])


func has_next_word() -> bool:
	return current_word_index >= 0 and current_word_index + 1 < words.size()


func is_last_word() -> bool:
	return current_word_index >= 0 and current_word_index == words.size() - 1


func finish_game() -> void:
	game_completed = true
	game_finished.emit()


func start_final_room() -> bool:
	if not is_last_word() or game_completed:
		return false
	final_room_active = true
	final_collected_words.clear()
	return true


func collect_final_fruit(word: String) -> int:
	if not final_room_active or game_completed or not words.has(word):
		return -1

	final_collected_words.append(word)
	if final_collected_words.size() < words.size():
		final_fruit_progress.emit(final_collected_words.size(), words.size())
		return 0

	if final_collected_words == words:
		game_completed = true
		final_room_active = false
		game_finished.emit()
		final_room_completed.emit()
		return 1

	final_collected_words.clear()
	final_fruit_progress.emit(0, words.size())
	final_room_failed.emit()
	return 2


func _prepare_round(word: String) -> bool:
	var normalized_word := word.strip_edges().to_upper()
	if normalized_word.is_empty():
		return false

	for i in range(normalized_word.length()):
		if not ALPHABET.contains(normalized_word.substr(i, 1)):
			push_warning("The target word must contain A-Z letters only.")
			return false

	target_word = normalized_word
	final_room_active = false
	final_collected_words.clear()
	letter_pool.clear()
	remaining_letters.clear()
	unspawned_letters.clear()
	spawned_letters.clear()
	collected_letters.clear()
	fruit_regions_by_letter.clear()
	_spawn_schedule.clear()
	round_elapsed_seconds = 0.0
	spawned_count = 0
	_next_spawn_index = 0

	for i in range(target_word.length()):
		letter_pool.append(target_word.substr(i, 1))

	# Add one random extra letter per target letter.
	for i in range(target_word.length()):
		var random_index := _random.randi_range(0, ALPHABET.length() - 1)
		letter_pool.append(ALPHABET.substr(random_index, 1))

	_shuffle_letters(letter_pool)
	_build_random_fruit_mapping()
	remaining_letters = letter_pool.duplicate()
	unspawned_letters = letter_pool.duplicate()
	_build_spawn_schedule(letter_pool.size())
	round_initialized = true

	round_started.emit(target_word, letter_pool.size())
	inventory_changed.emit(collected_letters.duplicate(), remaining_letters.size())
	return true


func _load_word_list() -> Array[String]:
	var result: Array[String] = []
	var file := FileAccess.open("res://liste_mots.txt", FileAccess.READ)
	if file == null:
		push_error("Could not open res://liste_mots.txt.")
		return result

	for raw_line in file.get_as_text().split("\n"):
		var word := raw_line.strip_edges()
		if word.is_empty() or word.begins_with("#"):
			continue

		if word.length() >= 2:
			var first_character := word.substr(0, 1)
			var last_character := word.substr(word.length() - 1, 1)
			if (first_character == "\"" and last_character == "\"") or (first_character == "'" and last_character == "'"):
				word = word.substr(1, word.length() - 2).strip_edges()

		word = word.to_upper()
		var valid_word := not word.is_empty()
		for i in range(word.length()):
			if not ALPHABET.contains(word.substr(i, 1)):
				valid_word = false
				break

		if valid_word:
			result.append(word)
		else:
			push_warning("Ignoring unsupported word in liste_mots.txt: %s" % raw_line)

	file.close()
	return result


func collect_letter(letter: String) -> bool:
	var normalized_letter := letter.to_upper()
	var spawned_index := spawned_letters.find(normalized_letter)
	var pool_index := remaining_letters.find(normalized_letter)
	if spawned_index == -1 or pool_index == -1:
		return false

	spawned_letters.remove_at(spawned_index)
	remaining_letters.remove_at(pool_index)
	collected_letters.append(normalized_letter)
	letter_collected.emit(normalized_letter, collected_letters.size())
	inventory_changed.emit(collected_letters.duplicate(), remaining_letters.size())
	return true


func get_remaining_letters() -> Array[String]:
	return remaining_letters.duplicate()


func get_spawned_letters() -> Array[String]:
	return spawned_letters.duplicate()


func get_collected_letters() -> Array[String]:
	return collected_letters.duplicate()


func get_fruit_region(letter: String) -> Rect2:
	return fruit_regions_by_letter.get(letter.to_upper(), Rect2(Vector2.ZERO, Vector2(FRUIT_CELL_SIZE, FRUIT_CELL_SIZE)))


func get_word_fruit_region(word: String) -> Rect2:
	return word_fruit_regions.get(word, Rect2(Vector2.ZERO, Vector2(FRUIT_CELL_SIZE, FRUIT_CELL_SIZE)))


func _shuffle_letters(letters: Array[String]) -> void:
	for i in range(letters.size() - 1, 0, -1):
		var j := _random.randi_range(0, i)
		var temporary := letters[i]
		letters[i] = letters[j]
		letters[j] = temporary


func _build_spawn_schedule(letter_count: int) -> void:
	for i in range(letter_count):
		var interval_start := SPAWN_DURATION_SECONDS * float(i) / letter_count
		var interval_end := SPAWN_DURATION_SECONDS * float(i + 1) / letter_count
		_spawn_schedule.append(_random.randf_range(interval_start, interval_end))
	_spawn_schedule.sort()


func _build_random_fruit_mapping() -> void:
	var fruit_cells: Array[Vector2i] = []
	for y in range(FRUIT_ROWS):
		for x in range(FRUIT_COLUMNS):
			fruit_cells.append(Vector2i(x, y))

	for i in range(fruit_cells.size() - 1, 0, -1):
		var j := _random.randi_range(0, i)
		var temporary := fruit_cells[i]
		fruit_cells[i] = fruit_cells[j]
		fruit_cells[j] = temporary

	var assigned_letters: Dictionary = {}
	var fruit_index := 0
	for letter in letter_pool:
		if assigned_letters.has(letter):
			continue
		assigned_letters[letter] = true
		var cell := fruit_cells[fruit_index]
		fruit_regions_by_letter[letter] = Rect2(
			Vector2(cell.x * FRUIT_CELL_SIZE, cell.y * FRUIT_CELL_SIZE),
			Vector2(FRUIT_CELL_SIZE, FRUIT_CELL_SIZE)
		)
		fruit_index += 1


func _build_random_word_fruit_mapping() -> void:
	word_fruit_regions.clear()
	var fruit_cells: Array[Vector2i] = []
	for y in range(FRUIT_ROWS):
		for x in range(FRUIT_COLUMNS):
			fruit_cells.append(Vector2i(x, y))

	for i in range(fruit_cells.size() - 1, 0, -1):
		var j := _random.randi_range(0, i)
		var temporary := fruit_cells[i]
		fruit_cells[i] = fruit_cells[j]
		fruit_cells[j] = temporary

	var fruit_index := 0
	for word in words:
		if word_fruit_regions.has(word):
			continue
		var cell := fruit_cells[fruit_index]
		word_fruit_regions[word] = Rect2(
			Vector2(cell.x * FRUIT_CELL_SIZE, cell.y * FRUIT_CELL_SIZE),
			Vector2(FRUIT_CELL_SIZE, FRUIT_CELL_SIZE)
		)
		fruit_index += 1
