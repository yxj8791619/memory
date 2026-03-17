extends CanvasLayer

## 剧情终端：模态对话框，用于新手引导等剧情演出。
## 设计为 Autoload，命名为 StoryTerminal；调用时使用 StoryTerminal.play_dialog() 与 await StoryTerminal.dialog_finished

signal dialog_finished

const _UI_SCENE: PackedScene = preload("res://story_terminal.tscn")

@onready var _panel: CanvasItem = get_node_or_null("MainControl/DialogFrame") as CanvasItem
@onready var _name_label: Label = get_node_or_null("MainControl/DialogFrame/NameLabel") as Label
@onready var _text_body: RichTextLabel = get_node_or_null("MainControl/DialogFrame/TextBody") as RichTextLabel
@onready var _typing_timer: Timer = get_node_or_null("Timer") as Timer

var _is_waiting_input := false
var _typewriter_tween: Tween
var _typing_active := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_ensure_ui()

	if is_instance_valid(_typing_timer):
		_typing_timer.one_shot = false
		_typing_timer.wait_time = 0.04
		_typing_timer.process_mode = Node.PROCESS_MODE_ALWAYS
		if not _typing_timer.timeout.is_connected(_on_typing_timer_timeout):
			_typing_timer.timeout.connect(_on_typing_timer_timeout)

	visible = false

func _ensure_ui() -> void:
	if is_instance_valid(_panel) and is_instance_valid(_name_label) and is_instance_valid(_text_body):
		return
	if not is_inside_tree():
		return

	# Autoload 可能只加载了脚本（没有场景树）。这里从 story_terminal.tscn 里“搬运”UI 子树进来。
	var inst := _UI_SCENE.instantiate()

	if not has_node("MainControl") and inst.has_node("MainControl"):
		var main_control := inst.get_node("MainControl")
		inst.remove_child(main_control)
		add_child(main_control)

	if not has_node("Timer") and inst.has_node("Timer"):
		var timer := inst.get_node("Timer")
		inst.remove_child(timer)
		add_child(timer)

	inst.queue_free()

	_panel = get_node_or_null("MainControl/DialogFrame") as CanvasItem
	_name_label = get_node_or_null("MainControl/DialogFrame/NameLabel") as Label
	_text_body = get_node_or_null("MainControl/DialogFrame/TextBody") as RichTextLabel
	_typing_timer = get_node_or_null("Timer") as Timer

func _on_typing_timer_timeout() -> void:
	if not _typing_active:
		return
	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sfx"):
		am.play_sfx("Typing", 0.08)

func play_dialog(text: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not is_node_ready():
		await ready
	_ensure_ui()

	_is_waiting_input = false
	_typing_active = false
	if _typing_timer:
		_typing_timer.stop()
	if _typewriter_tween and _typewriter_tween.is_valid():
		_typewriter_tween.kill()

	# 如果 UI 未成功挂载，直接降级为“立即结束”，避免卡住房间流程（room1 会等待 dialog_finished 后继续刷坦克）
	if not (is_instance_valid(_panel) and is_instance_valid(_name_label) and is_instance_valid(_text_body)):
		visible = false
		get_tree().paused = false
		dialog_finished.emit()
		return

	visible = true
	get_tree().paused = true

	var speaker_name := ""
	var dialog_content := text
	if text.contains(": "):
		var parts := text.split(": ", true, 1)
		speaker_name = parts[0] + ":"
		dialog_content = parts[1]
	elif text.contains("]:"):
		var parts := text.split("]:", true, 1)
		speaker_name = parts[0] + "]:"
		dialog_content = parts[1]

	if is_instance_valid(_name_label):
		_name_label.text = speaker_name
	if is_instance_valid(_text_body):
		_text_body.text = dialog_content
		_text_body.visible_characters = 0

	# 入场动画：直接对面板做淡入
	if is_instance_valid(_panel):
		_panel.modulate.a = 0.0
		var enter_tween := create_tween()
		enter_tween.tween_property(_panel, "modulate:a", 1.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		await enter_tween.finished

	# 打字机效果（仅正文）
	if not is_instance_valid(_text_body):
		_is_waiting_input = true
		_stop_typewriter()
		visible = false
		get_tree().paused = false
		dialog_finished.emit()
		return

	var total_chars: int = _text_body.get_total_character_count()
	var duration: float = maxf(0.5, float(total_chars) * 0.03)
	_typing_active = true
	if _typing_timer:
		_typing_timer.start()
	_typewriter_tween = create_tween()
	_typewriter_tween.tween_property(_text_body, "visible_characters", total_chars, duration)
	_typewriter_tween.tween_callback(func() -> void:
		_typing_active = false
		if _typing_timer:
			_typing_timer.stop()
		_is_waiting_input = true
	)

func _stop_typewriter() -> void:
	_typing_active = false
	if _typing_timer:
		_typing_timer.stop()
	if _typewriter_tween and _typewriter_tween.is_valid():
		_typewriter_tween.kill()

func _input(event: InputEvent) -> void:
	# 开发者后门：即使在暂停/打字中，也允许直接跳到下一房间（room1 -> room2）
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_Z:
		get_viewport().set_input_as_handled()
		_is_waiting_input = false
		_stop_typewriter()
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
	_stop_typewriter()
	visible = false
	get_tree().paused = false
	dialog_finished.emit()
