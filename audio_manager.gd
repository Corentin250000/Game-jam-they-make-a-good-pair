extends Node

const ROOM_MUSIC_TRACKS: Array[AudioStream] = [
	preload("res://assets/music/5705087665700864.wav"),
	preload("res://assets/music/6240067751903232.wav"),
]
const FINAL_ROOM_MUSIC: AudioStream = preload("res://assets/music/6676934276284416.wav")

const WORDLE_ENTRY_SOUND: AudioStream = preload(
	"res://assets/music/samuelfjohanns-weird-mysterious-motif-110585.mp3"
)
const FRUIT_PICKUP_SOUND: AudioStream = preload(
	"res://assets/music/u_1cwn0vj1yq-mystical-chime-196405.mp3"
)

var _music_player: AudioStreamPlayer
var _effects_player: AudioStreamPlayer
var _current_music_index := -1


func _ready() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.volume_db = -9.0
	_music_player.finished.connect(_on_music_finished)
	add_child(_music_player)

	_effects_player = AudioStreamPlayer.new()
	_effects_player.name = "EffectsPlayer"
	_effects_player.volume_db = -3.0
	add_child(_effects_player)


func _exit_tree() -> void:
	if is_instance_valid(_music_player):
		_music_player.stop()
	if is_instance_valid(_effects_player):
		_effects_player.stop()


func play_room_music(word_index: int) -> void:
	if ROOM_MUSIC_TRACKS.is_empty():
		return
	var track_index := posmod(word_index, ROOM_MUSIC_TRACKS.size())
	_play_music(ROOM_MUSIC_TRACKS[track_index], track_index)


func play_final_room_music() -> void:
	_play_music(FINAL_ROOM_MUSIC, ROOM_MUSIC_TRACKS.size())


func play_wordle_entry() -> void:
	_play_effect(WORDLE_ENTRY_SOUND)


func play_fruit_pickup() -> void:
	_play_effect(FRUIT_PICKUP_SOUND)


func _play_music(stream: AudioStream, music_id: int) -> void:
	if music_id == _current_music_index and _music_player.playing:
		return

	_current_music_index = music_id
	_music_player.stop()
	_music_player.stream = stream
	_music_player.play()


func _play_effect(stream: AudioStream) -> void:
	_effects_player.stop()
	_effects_player.stream = stream
	_effects_player.play()


func _on_music_finished() -> void:
	if _current_music_index >= 0 and _music_player.stream != null:
		_music_player.play()
