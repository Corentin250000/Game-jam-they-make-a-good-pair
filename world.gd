extends Node2D

const PLAYER_SCENE := preload("res://player.tscn")
const LETTER_PICKUP_SCRIPT := preload("res://letter_pickup.gd")
const AUDIO_MANAGER_SCRIPT := preload("res://audio_manager.gd")
const GAME_MAPS := [
	preload("res://scenes/salle_1.tscn"),
	preload("res://scenes/salle_2.tscn"),
	preload("res://scenes/salle_3.tscn"),
	preload("res://scenes/salle_3b.tscn"),
]
const FINAL_MAP := preload("res://scenes/salle_4.tscn")
const LOGO_TEXTURE: Texture2D = preload("res://assets/logo/epitech_logo_bleu.png")

const BACKGROUND_COLOR := Color("#111720")
const PLAYER_SAFE_DISTANCE := 100.0
const LETTER_SAFE_DISTANCE := 62.0
const PLAYER_CLICK_MARGIN := Vector2(24.0, 36.0)

var _random := RandomNumberGenerator.new()
var _spawned_positions: Array[Vector2] = []
var _walkable_positions: Array[Vector2] = []
var _player_spawn_position := Vector2.ZERO
var _map_bounds := Rect2()
var _wordle_button: Button
var _final_progress_label: Label
var _final_message_label: Label
var _final_screen: Control


func _ready() -> void:
	_random.randomize()

	if not GameState.round_initialized:
		if not GameState.start_game():
			push_error("Could not start a game from liste_mots.txt.")
			return

	var is_final_room := GameState.final_room_active
	if is_final_room:
		_get_audio_manager().call("play_final_room_music")
	else:
		_get_audio_manager().call("play_room_music", GameState.current_word_index)

	if not _load_current_map(is_final_room):
		push_error("Could not load the map for the current word.")
		return

	_spawn_player()
	if is_final_room:
		GameState.final_fruit_progress.connect(_on_final_fruit_progress)
		GameState.final_room_failed.connect(_on_final_room_failed)
		GameState.final_room_completed.connect(_on_final_room_completed)
		_spawn_final_fruits()
		_create_final_hud()
	else:
		var spawn_callback := Callable(self, "_on_letter_spawned")
		if not GameState.letter_spawned.is_connected(spawn_callback):
			GameState.letter_spawned.connect(spawn_callback)
		GameState.inventory_changed.connect(_on_inventory_changed)
		_spawn_existing_letters()
		_create_hud()
	queue_redraw()


func _draw() -> void:
	var viewport_rect := Rect2(Vector2.ZERO, get_viewport_rect().size)
	draw_rect(viewport_rect, BACKGROUND_COLOR)


func _load_current_map(is_final_room: bool) -> bool:
	if GAME_MAPS.is_empty():
		return false

	var viewport_size := get_viewport_rect().size
	var display_rect := Rect2(
		Vector2(48.0, 68.0),
		Vector2(maxf(1.0, viewport_size.x - 96.0), maxf(1.0, viewport_size.y - 100.0))
	)
	var packed_map: PackedScene
	if is_final_room:
		packed_map = FINAL_MAP
	else:
		var map_index := posmod(GameState.current_word_index, GAME_MAPS.size())
		packed_map = GAME_MAPS[map_index]
	var map_root := packed_map.instantiate() as Node2D
	map_root.name = "FinalMap" if is_final_room else "ActiveMap"
	map_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(map_root)

	var floor_layer := map_root.get_node_or_null("Sol") as TileMapLayer
	var wall_layer := map_root.get_node_or_null("Murs") as TileMapLayer
	var objects_layer := map_root.get_node_or_null("Objets") as TileMapLayer
	var spawn_marker := map_root.get_node_or_null("SpawnJoueur") as Marker2D
	if floor_layer == null or wall_layer == null or spawn_marker == null:
		map_root.queue_free()
		return false
	# The map scenes put the floor at z = -1. Keep it above the World's
	# background draw while still letting walls and objects render over it.
	floor_layer.z_index = 0

	var used_rect := wall_layer.get_used_rect()
	if used_rect.size == Vector2i.ZERO:
		map_root.queue_free()
		return false

	var tile_size := floor_layer.tile_set.tile_size
	var map_pixel_size := Vector2(
		used_rect.size.x * tile_size.x,
		used_rect.size.y * tile_size.y
	)
	var scale_factor := minf(
		display_rect.size.x / map_pixel_size.x,
		display_rect.size.y / map_pixel_size.y
	)
	scale_factor = minf(scale_factor, 3.0)
	map_root.scale = Vector2.ONE * scale_factor

	var used_origin := Vector2(
		used_rect.position.x * tile_size.x,
		used_rect.position.y * tile_size.y
	)
	var map_center_local := used_origin + map_pixel_size / 2.0
	map_root.position = display_rect.get_center() - map_center_local * scale_factor
	_map_bounds = Rect2(
		display_rect.get_center() - map_pixel_size * scale_factor / 2.0,
		map_pixel_size * scale_factor
	)
	_player_spawn_position = spawn_marker.global_position
	_collect_walkable_positions(floor_layer, wall_layer, objects_layer)
	return not _walkable_positions.is_empty()


func _collect_walkable_positions(
	floor_layer: TileMapLayer,
	wall_layer: TileMapLayer,
	objects_layer: TileMapLayer
) -> void:
	_walkable_positions.clear()
	for cell in floor_layer.get_used_cells():
		if wall_layer.get_cell_source_id(cell) != -1:
			continue
		if objects_layer != null and objects_layer.get_cell_source_id(cell) != -1:
			continue
		var position := floor_layer.to_global(floor_layer.map_to_local(cell))
		var minimum := _map_bounds.position + PLAYER_CLICK_MARGIN
		var maximum := _map_bounds.end - PLAYER_CLICK_MARGIN
		if position.x < minimum.x or position.y < minimum.y:
			continue
		if position.x > maximum.x or position.y > maximum.y:
			continue
		_walkable_positions.append(position)


func _spawn_player() -> void:
	var player := PLAYER_SCENE.instantiate() as Area2D
	player.position = _player_spawn_position
	player.set("map_bounds", _map_bounds)
	add_child(player)


func _spawn_existing_letters() -> void:
	_spawned_positions.clear()
	for letter in GameState.get_spawned_letters():
		_spawn_letter(letter)


func _spawn_final_fruits() -> void:
	_spawned_positions.clear()
	for word in GameState.words:
		_spawn_word_fruit(word)


func _on_letter_spawned(letter: String, _spawned_count: int, _total_count: int) -> void:
	_spawn_letter(letter)


func _spawn_letter(letter: String) -> void:
	var pickup := Area2D.new()
	pickup.set_script(LETTER_PICKUP_SCRIPT)
	pickup.set("letter", letter)
	pickup.set("fruit_region", GameState.get_fruit_region(letter))
	pickup.position = _get_random_spawn_position()
	pickup.connect("collected", _on_letter_collected)
	add_child(pickup)
	_spawned_positions.append(pickup.position)


func _spawn_word_fruit(word: String) -> void:
	var pickup := Area2D.new()
	pickup.set_script(LETTER_PICKUP_SCRIPT)
	pickup.set("word_token", word)
	pickup.set("fruit_region", GameState.get_word_fruit_region(word))
	pickup.position = _get_random_spawn_position()
	pickup.connect("word_collected", _on_final_word_fruit_collected)
	add_child(pickup)
	_spawned_positions.append(pickup.position)


func _get_random_spawn_position() -> Vector2:
	if _walkable_positions.is_empty():
		return _player_spawn_position

	var candidate := _walkable_positions[0]
	for attempt in range(160):
		candidate = _walkable_positions[_random.randi_range(0, _walkable_positions.size() - 1)]
		if candidate.distance_to(_player_spawn_position) < PLAYER_SAFE_DISTANCE:
			continue

		var overlaps_another_letter := false
		for existing_position in _spawned_positions:
			if candidate.distance_to(existing_position) < LETTER_SAFE_DISTANCE:
				overlaps_another_letter = true
				break
		if not overlaps_another_letter:
			return candidate

	return candidate


func _on_letter_collected(letter: String) -> void:
	GameState.collect_letter(letter)


func _on_final_word_fruit_collected(word: String) -> void:
	GameState.collect_final_fruit(word)


func _on_final_fruit_progress(collected_count: int, total_count: int) -> void:
	if is_instance_valid(_final_progress_label):
		_final_progress_label.text = "Fruits collected: %d / %d" % [collected_count, total_count]


func _on_final_room_failed() -> void:
	_spawned_positions.clear()
	if has_node("Player"):
		$Player.global_position = _player_spawn_position
	_spawn_final_fruits()
	if is_instance_valid(_final_progress_label):
		_final_progress_label.text = "Fruits collected: 0 / %d" % GameState.words.size()
	if is_instance_valid(_final_message_label):
		_final_message_label.text = "You failed to recreate the logo. The room has restarted. Try again."
		_final_message_label.visible = true


func _on_final_room_completed() -> void:
	_show_logo_success_screen()


func _create_hud() -> void:
	var canvas_layer := CanvasLayer.new()
	canvas_layer.name = "HUD"
	add_child(canvas_layer)

	_wordle_button = Button.new()
	_wordle_button.anchor_left = 1.0
	_wordle_button.anchor_right = 1.0
	_wordle_button.offset_left = -226.0
	_wordle_button.offset_top = 6.0
	_wordle_button.offset_right = -16.0
	_wordle_button.offset_bottom = 50.0
	_wordle_button.add_theme_font_size_override("font_size", 17)
	_wordle_button.pressed.connect(_open_wordle)
	canvas_layer.add_child(_wordle_button)
	_update_wordle_button(GameState.collected_letters.size(), GameState.remaining_letters.size())


func _create_final_hud() -> void:
	var canvas_layer := CanvasLayer.new()
	canvas_layer.name = "FinalRoomHUD"
	add_child(canvas_layer)

	var instruction := Label.new()
	instruction.text = "Collect the fruits in the order of the words you solved."
	instruction.position = Vector2(16.0, 8.0)
	instruction.add_theme_font_size_override("font_size", 17)
	instruction.add_theme_color_override("font_color", Color("#f4f5f6"))
	instruction.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_layer.add_child(instruction)

	_final_progress_label = Label.new()
	_final_progress_label.text = "Fruits collected: 0 / %d" % GameState.words.size()
	_final_progress_label.position = Vector2(16.0, 32.0)
	_final_progress_label.add_theme_color_override("font_color", Color("#f1c75b"))
	_final_progress_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_layer.add_child(_final_progress_label)

	_final_message_label = Label.new()
	_final_message_label.position = Vector2(16.0, 54.0)
	_final_message_label.add_theme_color_override("font_color", Color("#ff9b8f"))
	_final_message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_final_message_label.visible = false
	canvas_layer.add_child(_final_message_label)


func _show_logo_success_screen() -> void:
	if is_instance_valid(_final_screen):
		return

	_final_screen = ColorRect.new()
	_final_screen.name = "LogoSuccessScreen"
	_final_screen.color = Color(0.03, 0.04, 0.06, 0.96)
	_final_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_final_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	var canvas_layer := CanvasLayer.new()
	canvas_layer.name = "LogoSuccessLayer"
	add_child(canvas_layer)
	canvas_layer.add_child(_final_screen)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_final_screen.add_child(center)

	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 20)
	center.add_child(content)

	var message := Label.new()
	message.text = "You successfully recreated the logo!"
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_font_size_override("font_size", 30)
	message.add_theme_color_override("font_color", Color("#f1c75b"))
	content.add_child(message)

	var logo := TextureRect.new()
	logo.texture = LOGO_TEXTURE
	logo.custom_minimum_size = Vector2(560.0, 200.0)
	logo.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	content.add_child(logo)

	var restart_button := Button.new()
	restart_button.text = "Play again"
	restart_button.pressed.connect(_restart_game)
	content.add_child(restart_button)


func _restart_game() -> void:
	if GameState.start_game():
		var error := get_tree().change_scene_to_file("res://world.tscn")
		if error != OK:
			push_error("Could not restart the game: %s" % error_string(error))


func _on_inventory_changed(letters: Array, remaining_count: int) -> void:
	_update_wordle_button(letters.size(), remaining_count)


func _update_wordle_button(collected_count: int, remaining_count: int) -> void:
	if is_instance_valid(_wordle_button):
		var total_count := collected_count + remaining_count
		_wordle_button.text = "Open Wordle  (%d / %d)" % [collected_count, total_count]


func _open_wordle() -> void:
	var error := get_tree().change_scene_to_file("res://wordle.tscn")
	if error != OK:
		push_error("Could not open the Wordle scene: %s" % error_string(error))


func _get_audio_manager() -> Node:
	var manager := get_tree().root.get_node_or_null("AudioManager")
	if manager == null:
		manager = AUDIO_MANAGER_SCRIPT.new()
		manager.name = "AudioManager"
		get_tree().root.add_child(manager)
	return manager
