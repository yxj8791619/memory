extends Control

var _story_label: RichTextLabel
var _typewriter_tween: Tween
var _can_quit := false

func _ready() -> void:
	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sfx"):
		am.play_sfx("BSOD")
	_build_ui()
	# 防止踩传送门时还按着方向键，一进来就误触退出：延迟约 2 秒后才响应“按任意键退出”
	var allow_quit_timer := get_tree().create_timer(2.0)
	allow_quit_timer.timeout.connect(_on_allow_quit)
	# 下方剧情文本打字机：延迟一小段时间后开始
	var timer := get_tree().create_timer(0.8)
	timer.timeout.connect(_start_typewriter)

func _on_allow_quit() -> void:
	_can_quit = true

func _build_ui() -> void:
	var vp := get_viewport_rect().size
	var margin := 16
	var w := int(vp.x) - margin * 2
	# 小视口下用更小字号，保证整屏文字都能显示
	var font_top := 11
	var font_mid := 11
	var font_story := 11

	# 顶部白字：固定像素矩形，确保自动换行后完整显示
	var top := Label.new()
	top.text = "A problem has been detected and C.O.R.E. has been shut down to prevent damage to your computer."
	top.add_theme_font_size_override("font_size", font_top)
	top.add_theme_color_override("font_color", Color.WHITE)
	top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top.offset_left = float(margin)
	top.offset_top = 12.0
	top.offset_right = float(margin + w)
	top.offset_bottom = 72.0
	add_child(top)

	# 中间错误码：一行放不下就换行，用固定宽度
	var mid := Label.new()
	mid.text = "MEMORY_MANAGEMENT_OVERFLOW"
	mid.add_theme_font_size_override("font_size", font_mid)
	mid.add_theme_color_override("font_color", Color.WHITE)
	mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.set_anchors_preset(Control.PRESET_TOP_LEFT)
	mid.offset_left = float(margin)
	mid.offset_top = 78.0
	mid.offset_right = float(margin + w)
	mid.offset_bottom = 102.0
	add_child(mid)

	# 下方剧情文本（打字机）：固定区域，保证在可视范围内
	var story_text := "[ 核心记忆已备份至安全扇区 ]\n[ 开发者模式已离线 ]\nDemo 通关感谢！\n敬请期待完整版《Project: Memory.log》"
	_story_label = RichTextLabel.new()
	_story_label.bbcode_enabled = true
	_story_label.text = "[color=white]" + story_text + "[/color]"
	_story_label.fit_content = true
	_story_label.add_theme_font_size_override("normal_font_size", font_story)
	_story_label.visible_characters = 0
	_story_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_story_label.offset_left = float(margin)
	_story_label.offset_top = 108.0
	_story_label.offset_right = float(margin + w)
	_story_label.offset_bottom = float(int(vp.y) - 28)
	add_child(_story_label)

	# 底部提示
	var hint := Label.new()
	hint.text = "Press any key to exit."
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7, 1))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hint.offset_left = float(margin)
	hint.offset_top = float(int(vp.y) - 22)
	hint.offset_right = float(margin + w)
	hint.offset_bottom = float(int(vp.y) - 8)
	add_child(hint)

func _start_typewriter() -> void:
	var total: int = _story_label.get_total_character_count()
	var duration: float = max(1.5, total * 0.04)
	if _typewriter_tween:
		_typewriter_tween.kill()
	_typewriter_tween = create_tween()
	_typewriter_tween.tween_property(_story_label, "visible_characters", total, duration)

func _input(event: InputEvent) -> void:
	if not _can_quit:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_tree().quit()
