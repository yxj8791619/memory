extends CanvasLayer

## 剧情终端：模态对话框，用于新手引导等剧情演出。
## 设计为 Autoload，命名为 StoryTerminal；调用时使用 StoryTerminal.play_dialog() 与 await StoryTerminal.dialog_finished

signal dialog_finished

var _bg_rect: ColorRect
var _text_label: RichTextLabel
var _is_waiting_input := false
var _typewriter_tween: Tween
var _typing_timer: Timer
var _typing_active := false

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

const _PANEL_HEIGHT: float = 96.0  # 底部黑框高度：保证 2~3 行文字完整显示
const _RIGHT_MARGIN: float = 82.0  # 右侧留空，避免被「系统/算力/带宽」等 UI 遮挡

func _ready() -> void:
	# 底部半透明黑色背景（左侧区域，右侧留空给系统信息）
	_bg_rect = ColorRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_bg_rect.set_anchor(SIDE_TOP, 1.0)
	_bg_rect.set_anchor(SIDE_BOTTOM, 1.0)
	_bg_rect.set_anchor(SIDE_RIGHT, 1.0)
	_bg_rect.set_offset(SIDE_TOP, -_PANEL_HEIGHT)
	_bg_rect.set_offset(SIDE_LEFT, 0.0)
	_bg_rect.set_offset(SIDE_RIGHT, -_RIGHT_MARGIN)
	_bg_rect.set_offset(SIDE_BOTTOM, 0.0)
	_bg_rect.color = Color(0.0, 0.0, 0.0, 0.88)
	add_child(_bg_rect)

	# 打字机文字（不伸入右侧 AI 区）
	_text_label = RichTextLabel.new()
	_text_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_text_label.set_anchor(SIDE_TOP, 1.0)
	_text_label.set_anchor(SIDE_BOTTOM, 1.0)
	_text_label.set_anchor(SIDE_RIGHT, 1.0)
	_text_label.set_offset(SIDE_LEFT, 16.0)
	_text_label.set_offset(SIDE_TOP, -_PANEL_HEIGHT + 10.0)
	_text_label.set_offset(SIDE_RIGHT, -_RIGHT_MARGIN - 8.0)
	_text_label.set_offset(SIDE_BOTTOM, -10.0)
	_text_label.bbcode_enabled = false
	_text_label.fit_content = false
	_text_label.scroll_active = false
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.clip_contents = true
	_text_label.add_theme_font_size_override("normal_font_size", 12)
	_text_label.add_theme_color_override("default_color", Color(0.95, 0.95, 0.95))
	add_child(_text_label)

	_typing_timer = Timer.new()
	_typing_timer.one_shot = false
	_typing_timer.wait_time = 0.04
	_typing_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_typing_timer.timeout.connect(func() -> void:
		if not _typing_active:
			return
		var am = get_node_or_null("/root/AudioManager")
		if am and am.has_method("play_sfx"):
			am.play_sfx("Typing", 0.08)
	)
	add_child(_typing_timer)

	visible = false

func play_dialog(text: String) -> void:
	_is_waiting_input = false
	_typing_active = false
	if _typing_timer:
		_typing_timer.stop()
	if _typewriter_tween and _typewriter_tween.is_valid():
		_typewriter_tween.kill()

	visible = true
	get_tree().paused = true

	_text_label.text = text
	_text_label.visible_characters = 0

	# 入场动画：从透明 + 略偏下 滑入并淡入
	_bg_rect.modulate.a = 0.0
	_text_label.modulate.a = 0.0
	var enter_tween := create_tween()
	enter_tween.set_parallel(true)
	enter_tween.tween_property(_bg_rect, "modulate:a", 1.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	enter_tween.tween_property(_text_label, "modulate:a", 1.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await enter_tween.finished

	# 打字机效果
	var total_chars: int = _text_label.get_total_character_count()
	var duration: float = maxf(0.5, float(total_chars) * 0.03)
	_typing_active = true
	if _typing_timer:
		_typing_timer.start()
	_typewriter_tween = create_tween()
	_typewriter_tween.tween_property(_text_label, "visible_characters", total_chars, duration)
	_typewriter_tween.tween_callback(func() -> void:
		_typing_active = false
		if _typing_timer:
			_typing_timer.stop()
		_is_waiting_input = true
	)

func _input(event: InputEvent) -> void:
	# 开发者后门：即使在暂停/打字中，也允许直接跳到下一房间（room1 -> room2）
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_Z:
		get_viewport().set_input_as_handled()
		_is_waiting_input = false
		_typing_active = false
		if _typing_timer:
			_typing_timer.stop()
		visible = false
		get_tree().paused = false
		dialog_finished.emit()
		var gm = get_tree().current_scene
		# 跳过 room1 时，补齐原流程应解锁的能力（算力 / 带宽）
		if gm and "current_room_index" in gm and int(gm.current_room_index) == 0:
			Global.ui_compute_unlocked = true
			Global.ui_bandwidth_unlocked = true
		if gm and gm.has_method("go_to_next_room"):
			gm.go_to_next_room()
		return

	if not _is_waiting_input:
		return
	var advance := false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			advance = true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance = true
	if not advance:
		return
	get_viewport().set_input_as_handled()
	_is_waiting_input = false
	_typing_active = false
	if _typing_timer:
		_typing_timer.stop()
	visible = false
	get_tree().paused = false
	dialog_finished.emit()
