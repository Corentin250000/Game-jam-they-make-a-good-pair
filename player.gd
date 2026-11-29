extends Area2D

@export var speed: float = 75.0
@export var map_bounds: Rect2 = Rect2()

const SCREEN_MARGIN := Vector2(24.0, 36.0)

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

var target_position: Vector2
var is_moving := false

func _ready() -> void:
	add_to_group("player")
	target_position = global_position
	animated_sprite.stop()


func _process(delta: float) -> void:
	if not is_moving:
		animated_sprite.stop()
		return

	var offset := target_position - global_position
	if offset.length() <= speed * delta:
		global_position = target_position
		is_moving = false
		animated_sprite.stop()
		return

	var direction := offset.normalized()
	global_position += direction * speed * delta

	var walk_animation := _get_walk_animation(direction)
	if animated_sprite.animation != walk_animation or not animated_sprite.is_playing():
		animated_sprite.play(walk_animation)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var requested_target := get_global_mouse_position()
		if _is_destination_on_map(requested_target):
			target_position = requested_target
			is_moving = not global_position.is_equal_approx(target_position)


func _is_destination_on_map(destination: Vector2) -> bool:
	var bounds := map_bounds
	if not bounds.has_area():
		bounds = Rect2(Vector2.ZERO, get_viewport_rect().size)

	var minimum := bounds.position + SCREEN_MARGIN
	var maximum := bounds.end - SCREEN_MARGIN
	return (
		destination.x >= minimum.x
		and destination.y >= minimum.y
		and destination.x <= maximum.x
		and destination.y <= maximum.y
	)


func _get_walk_animation(direction: Vector2) -> StringName:
	if direction.y < 0.0:
		if direction.x < 0.0:
			return &"walk_up_left"
		if direction.x > 0.0:
			return &"walk_up_right"
		return &"walk_up"

	if direction.y > 0.0:
		if direction.x < 0.0:
			return &"walk_down_left"
		if direction.x > 0.0:
			return &"walk_down_right"
		return &"walk_down"

	if direction.x < 0.0:
		return &"walk_left"
	return &"walk_right"
