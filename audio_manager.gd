extends Node

## 全局音频管理器：建议配置为 Autoload，命名为 AudioManager

var sounds: Dictionary = {}
@export var debug_log: bool = true

var _bgm_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _pool_size: int = 10
var _bgm_should_loop := true
var _bgm_current_name := ""

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	_load_all_sounds("res://assets/audio")
	_build_players()
	if debug_log:
		print("AudioManager: loaded sounds=", sounds.size())

func _load_all_sounds(dir_path: String) -> void:
	sounds.clear()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_warning("AudioManager: cannot open dir: %s" % dir_path)
		return
	dir.list_dir_begin()
	var guard := 0
	const MAX_DIR_ITERATIONS := 10000
	while true:
		guard += 1
		if guard > MAX_DIR_ITERATIONS:
			push_warning("AudioManager: directory scan guard tripped at %s" % dir_path)
			break
		var file_name := dir.get_next()
		if file_name == "":
			break
		if debug_log:
			print("AudioManager: scan file=", file_name)
		if dir.current_is_dir():
			continue
		if file_name.begins_with("."):
			continue
		var ext := file_name.get_extension().to_lower()
		if ext not in ["wav", "ogg", "mp3"]:
			continue
		var key := file_name.get_basename()
		var path := dir_path.path_join(file_name)
		var stream: AudioStream = load(path)
		if stream:
			sounds[key] = stream
		else:
			push_warning("AudioManager: failed to load: %s" % path)
	dir.list_dir_end()

func _load_sound_by_name(sound_name: String) -> AudioStream:
	# 兜底：若字典未命中，尝试按常见后缀直接加载
	for ext in ["wav", "ogg", "mp3"]:
		var p := "res://assets/audio/%s.%s" % [sound_name, ext]
		if ResourceLoader.exists(p):
			var s: AudioStream = load(p)
			if s:
				sounds[sound_name] = s
				return s
	return null

func _build_players() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BGMPlayer"
	_bgm_player.bus = "Master"
	_bgm_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm_player.finished.connect(func() -> void:
		# 循环兜底：WAV 不可靠的 loop_end/loop_mode 可能导致瞬间结束，这里统一用 finished 重播。
		if _bgm_should_loop and _bgm_current_name != "":
			_bgm_player.play()
	)
	add_child(_bgm_player)

	_sfx_pool.clear()
	for i in range(_pool_size):
		var p := AudioStreamPlayer.new()
		p.name = "SFX_%d" % i
		p.bus = "Master"
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_sfx_pool.append(p)

func play_bgm(sound_name: String) -> void:
	var stream: AudioStream = sounds.get(sound_name, null)
	if stream == null:
		stream = _load_sound_by_name(sound_name)
		if stream == null:
			if debug_log:
				push_warning("AudioManager: missing BGM '%s'" % sound_name)
			return
	if _bgm_player.stream == stream and _bgm_player.playing:
		return
	_apply_loop_to_stream(stream, true)
	_bgm_player.stream = stream
	_bgm_player.pitch_scale = 1.0
	_bgm_player.volume_db = 0.0
	_bgm_current_name = sound_name
	_bgm_player.play()
	if debug_log:
		print("AudioManager: play_bgm=", sound_name, " stream=", stream)

func stop_bgm() -> void:
	if _bgm_player:
		_bgm_current_name = ""
		_bgm_player.stop()

func _apply_loop_to_stream(stream: AudioStream, should_loop: bool) -> void:
	_bgm_should_loop = should_loop
	# OGG/MP3 通常有 loop 属性；WAV 用 loop_mode
	if stream is AudioStreamOggVorbis:
		stream.loop = should_loop
	elif stream is AudioStreamMP3:
		stream.loop = should_loop
	elif stream is AudioStreamWAV:
		# 重要：不要给 WAV 开 LOOP_FORWARD。若 loop_end 未配置(默认 0)，会导致“瞬间结束→finished→重播”刷屏。
		# WAV 的循环交给 _bgm_player.finished 兜底即可。
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED

func play_sfx(sound_name: String, pitch_variance: float = 0.0) -> void:
	var stream: AudioStream = sounds.get(sound_name, null)
	if stream == null:
		stream = _load_sound_by_name(sound_name)
		if stream == null:
			if debug_log:
				push_warning("AudioManager: missing SFX '%s'" % sound_name)
			return

	var player: AudioStreamPlayer = null
	for p in _sfx_pool:
		if not p.playing:
			player = p
			break
	if player == null:
		# 池满了就抢占第一个，避免“完全没声”
		player = _sfx_pool[0]
		player.stop()

	player.stream = stream
	if pitch_variance > 0.0:
		var min_pitch := maxf(0.1, 1.0 - pitch_variance)
		var max_pitch := 1.0 + pitch_variance
		player.pitch_scale = randf_range(min_pitch, max_pitch)
	else:
		player.pitch_scale = 1.0
	player.volume_db = 0.0
	player.play()
