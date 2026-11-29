extends Area2D

signal collected(letter: String)
signal word_collected(word: String)

@export var letter: String = ""
@export var word_token: String = ""
@export var fruit_region: Rect2 = Rect2(Vector2.ZERO, Vector2(16, 16))

var _is_collected := false


func _ready() -> void:
	add_to_group("letter_pickups")
	# The player is on collision layer 2; pickups are on layer 1.
	collision_layer = 1
	collision_mask = 2
	area_entered.connect(_on_area_entered)
	_add_collision_shape_if_needed()
	_add_fruit_sprite_if_needed()


func _on_area_entered(area: Area2D) -> void:
	if area.is_in_group("player"):
		collect()


func collect() -> void:
	if _is_collected:
		return

	if not word_token.is_empty():
		_is_collected = true
		set_deferred("monitoring", false)
		var audio_manager := get_tree().root.get_node_or_null("AudioManager")
		if audio_manager != null:
			audio_manager.call("play_fruit_pickup")
		word_collected.emit(word_token)
		queue_free()
		return

	var normalized_letter := letter.to_upper()
	if normalized_letter.length() != 1:
		push_warning("LetterPickup needs exactly one character.")
		return

	_is_collected = true
	set_deferred("monitoring", false)
	var audio_manager := get_tree().root.get_node_or_null("AudioManager")
	if audio_manager != null:
		audio_manager.call("play_fruit_pickup")
	collected.emit(normalized_letter)
	queue_free()


func _add_collision_shape_if_needed() -> void:
	if get_node_or_null("CollisionShape2D") != null:
		return

	var collision := CollisionShape2D.new()
	collision.name = "CollisionShape2D"
	var circle := CircleShape2D.new()
	circle.radius = 23.0
	collision.shape = circle
	add_child(collision)


func _add_fruit_sprite_if_needed() -> void:
	if get_node_or_null("FruitSprite") != null:
		return

	var fruit_sprite := Sprite2D.new()
	fruit_sprite.name = "FruitSprite"
	fruit_sprite.texture = load("res://assets/fruits/Fruit+.png")
	fruit_sprite.region_enabled = true
	fruit_sprite.region_rect = fruit_region
	fruit_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fruit_sprite.scale = Vector2(2.5, 2.5)
	add_child(fruit_sprite)
