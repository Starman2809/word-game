extends Node
## Звук игры: фоновая музыка и эффекты на раздельных шинах Music/SFX.

const SAVE_PATH := "user://progress.cfg"
const MUSIC_PATH := "res://assets/music.wav"
const SFX_DIR := "res://assets/sfx/"
const SFX_NAMES := ["pick", "letter", "word", "error", "coin", "hint", "win"]
const SFX_VOICES := 6

const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"

const DEFAULT_MUSIC_VOLUME := 0.63  # 0.7 минус 10%
const DEFAULT_SFX_VOLUME := 0.85

var music_volume := DEFAULT_MUSIC_VOLUME
var sfx_volume := DEFAULT_SFX_VOLUME

var music_player: AudioStreamPlayer
var sfx_players: Array[AudioStreamPlayer] = []
var sfx_streams := {}
var sfx_cursor := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_load_settings()
	_build_players()
	_apply_volumes()
	_start_music()


func _ensure_buses() -> void:
	for bus_name in [BUS_MUSIC, BUS_SFX]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var index := AudioServer.bus_count
			AudioServer.add_bus(index)
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")


func _build_players() -> void:
	var music_stream: AudioStream = load(MUSIC_PATH)
	if music_stream is AudioStreamWAV and music_stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		music_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		music_stream.loop_begin = 0
		music_stream.loop_end = int(round(music_stream.get_length() * music_stream.mix_rate))

	music_player = AudioStreamPlayer.new()
	music_player.stream = music_stream
	music_player.bus = BUS_MUSIC
	add_child(music_player)

	for sfx_name: String in SFX_NAMES:
		var path: String = SFX_DIR + sfx_name + ".wav"
		if ResourceLoader.exists(path):
			sfx_streams[sfx_name] = load(path)

	for i in SFX_VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = BUS_SFX
		add_child(player)
		sfx_players.append(player)


func _start_music() -> void:
	if music_player == null or music_player.stream == null:
		return
	if music_volume > 0.001 and not music_player.playing:
		music_player.play()


func play_sfx(sfx_name: String, pitch_variation := 0.03) -> void:
	var stream: AudioStream = sfx_streams.get(sfx_name)
	if stream == null or sfx_players.is_empty():
		return

	var player: AudioStreamPlayer = null
	for candidate in sfx_players:
		if not candidate.playing:
			player = candidate
			break
	if player == null:
		player = sfx_players[sfx_cursor % sfx_players.size()]
		sfx_cursor += 1

	player.stream = stream
	player.pitch_scale = randf_range(1.0 - pitch_variation, 1.0 + pitch_variation)
	player.play()


func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	_apply_volumes()
	_save_settings()
	if music_player == null:
		return
	if music_volume <= 0.001:
		if music_player.playing:
			music_player.stop()
	elif not music_player.playing:
		music_player.play()


func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	_apply_volumes()
	_save_settings()


func _apply_volumes() -> void:
	_set_bus_volume(BUS_MUSIC, music_volume)
	_set_bus_volume(BUS_SFX, sfx_volume)


func _set_bus_volume(bus_name: String, value: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_mute(index, value <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(clampf(value, 0.001, 1.0)))


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", DEFAULT_MUSIC_VOLUME)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", DEFAULT_SFX_VOLUME)), 0.0, 1.0)
	# Совместимость со старым переключателем «Музыка: вкл/выкл».
	if not cfg.has_section_key("audio", "music_volume") and cfg.get_value("audio", "music", true) == false:
		music_volume = 0.0


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	# Убираем ключ старого переключателя «Музыка: вкл/выкл».
	if cfg.has_section_key("audio", "music"):
		cfg.erase_section_key("audio", "music")
	cfg.save(SAVE_PATH)
