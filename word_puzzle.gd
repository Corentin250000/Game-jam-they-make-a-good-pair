extends Node

signal inventory_changed(letters: Array)
signal board_changed(letters: Array)
signal guess_submitted(word: String, feedback: Array, solved: bool)
signal invalid_guess(reason: String)
signal puzzle_solved(word: String)
signal puzzle_failed(word: String)

enum LetterState { ABSENT, PRESENT, CORRECT }

@export var target_word: String = "OMBRE"
@export_range(1, 20, 1) var max_attempts: int = 6
@export var valid_words: PackedStringArray = []

var collected_letters: Array[String] = []
var guesses: Array[Dictionary] = []
var attempts_used := 0
var is_finished := false

# Each slot stores an index into collected_letters, or -1 when empty.
var _slots: Array[int] = []


func _ready() -> void:
	target_word = target_word.strip_edges().to_upper()
	_reset_slots()
	call_deferred("_connect_existing_pickups")


func set_target_word(word: String, clear_inventory := false) -> bool:
	var normalized_word := word.strip_edges().to_upper()
	if normalized_word.is_empty():
		return false

	target_word = normalized_word
	attempts_used = 0
	is_finished = false
	guesses.clear()
	_reset_slots()

	if clear_inventory:
		collected_letters.clear()
		inventory_changed.emit(collected_letters.duplicate())
	board_changed.emit(get_slot_letters())
	return true


func register_pickup(pickup: Area2D) -> void:
	if pickup.has_signal("collected"):
		var callback := Callable(self, "add_letter")
		if not pickup.is_connected("collected", callback):
			pickup.connect("collected", callback)


func add_letter(letter: String) -> void:
	if is_finished:
		return

	var normalized_letter := letter.to_upper()
	if normalized_letter.length() != 1:
		push_warning("Collected letters must contain exactly one character.")
		return

	collected_letters.append(normalized_letter)
	inventory_changed.emit(collected_letters.duplicate())


func get_collected_letters() -> Array[String]:
	return collected_letters.duplicate()


func get_slot_letters() -> Array[String]:
	var result: Array[String] = []
	for inventory_index in _slots:
		result.append("" if inventory_index < 0 else collected_letters[inventory_index])
	return result


func get_unused_letter_indices() -> Array[int]:
	var result: Array[int] = []
	for inventory_index in range(collected_letters.size()):
		if not _slots.has(inventory_index):
			result.append(inventory_index)
	return result


func place_letter(slot_index: int, inventory_index: int) -> bool:
	if is_finished:
		return false
	if slot_index < 0 or slot_index >= _slots.size():
		return false
	if inventory_index < 0 or inventory_index >= collected_letters.size():
		return false

	# A collected letter tile can only occupy one slot in a single guess.
	for i in range(_slots.size()):
		if _slots[i] == inventory_index:
			_slots[i] = -1

	_slots[slot_index] = inventory_index
	board_changed.emit(get_slot_letters())
	return true


func remove_letter(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= _slots.size():
		return false

	_slots[slot_index] = -1
	board_changed.emit(get_slot_letters())
	return true


func clear_board() -> void:
	_reset_slots()
	board_changed.emit(get_slot_letters())


func submit_guess() -> Dictionary:
	if is_finished:
		return {"accepted": false, "reason": "finished"}

	if _slots.has(-1):
		invalid_guess.emit("incomplete")
		return {"accepted": false, "reason": "incomplete"}

	var result := submit_word(_get_board_word())
	if result["accepted"]:
		_reset_slots()
		board_changed.emit(get_slot_letters())
	return result


func submit_word(word: String) -> Dictionary:
	if is_finished:
		return {"accepted": false, "reason": "finished"}

	var guess := word.strip_edges().to_upper()
	if guess.length() != target_word.length():
		invalid_guess.emit("wrong_length")
		return {"accepted": false, "reason": "wrong_length"}
	if not _is_word_allowed(guess):
		invalid_guess.emit("not_in_word_list")
		return {"accepted": false, "reason": "not_in_word_list"}

	var feedback := _evaluate_guess(guess)
	attempts_used += 1
	guesses.append({"word": guess, "feedback": feedback.duplicate()})

	var solved := guess == target_word
	var failed := not solved and attempts_used >= max_attempts
	guess_submitted.emit(guess, feedback, solved)

	if solved:
		is_finished = true
		puzzle_solved.emit(target_word)
	elif failed:
		is_finished = true
		puzzle_failed.emit(target_word)

	return {
		"accepted": true,
		"word": guess,
		"feedback": feedback,
		"solved": solved,
		"failed": failed,
		"attempts_used": attempts_used,
	}


func _evaluate_guess(guess: String) -> Array[int]:
	var result: Array[int] = []
	result.resize(target_word.length())
	result.fill(LetterState.ABSENT)

	var remaining_letters: Dictionary = {}

	# Mark exact matches first so duplicate letters are counted correctly.
	for i in range(target_word.length()):
		var guessed_letter := guess.substr(i, 1)
		var target_letter := target_word.substr(i, 1)
		if guessed_letter == target_letter:
			result[i] = LetterState.CORRECT
		else:
			remaining_letters[target_letter] = remaining_letters.get(target_letter, 0) + 1

	# Then mark misplaced letters, using each remaining target letter once.
	for i in range(target_word.length()):
		if result[i] == LetterState.CORRECT:
			continue

		var guessed_letter := guess.substr(i, 1)
		if remaining_letters.get(guessed_letter, 0) > 0:
			result[i] = LetterState.PRESENT
			remaining_letters[guessed_letter] -= 1

	return result


func _get_board_word() -> String:
	var word := ""
	for inventory_index in _slots:
		word += collected_letters[inventory_index]
	return word


func _is_word_allowed(word: String) -> bool:
	if valid_words.is_empty():
		return true

	for valid_word in valid_words:
		if valid_word.strip_edges().to_upper() == word:
			return true
	return false


func _reset_slots() -> void:
	_slots.resize(target_word.length())
	_slots.fill(-1)


func _connect_existing_pickups() -> void:
	for pickup in get_tree().get_nodes_in_group("letter_pickups"):
		if pickup is Area2D:
			register_pickup(pickup)
