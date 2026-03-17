extends Control

@onready var vbox = $MarginContainer/VBoxContainer
@onready var crt_effect = $CRTEffect

func _ready():
	# 主菜单背景底噪（若未配置 AudioManager 则跳过）
	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_bgm"):
		am.play_bgm("MainMenuServerRoomAmbience")

	# 遍历 VBoxContainer 获取所有按钮
	var buttons = []
	for child in vbox.get_children():
		if child is Button:
			buttons.append(child)
			
	if buttons.size() > 0:
		var start_btn = buttons[0]
		# 绑定开始按钮的点击事件
		start_btn.pressed.connect(_on_start_pressed.bind(start_btn, buttons))
		
	if buttons.size() > 3:
		var exit_btn = buttons[3]
		# 绑定退出按钮的点击事件
		exit_btn.pressed.connect(func(): get_tree().quit())

	# 为所有按钮绑定悬停音效/动画预留槽位
	for btn in buttons:
		btn.mouse_entered.connect(func():
			# 这里以后可以播放 "滴" 的机械键盘音效
			btn.modulate = Color(1.5, 1.5, 1.5, 1.0) # 悬停高亮发光
		)
		btn.mouse_exited.connect(func():
			btn.modulate = Color.WHITE
		)

func _on_start_pressed(start_btn: Button, all_btns: Array):
	# 1. 锁死所有按钮，防止重复点击
	for btn in all_btns:
		btn.disabled = true
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 离开主菜单前停止底噪，避免串到关卡里
	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("stop_bgm"):
		am.stop_bgm()
		
	# 2. 骇客转场演出
	var tw = create_tween()
	
	# 其他按钮化为乱码并透明消失
	for btn in all_btns:
		if btn != start_btn:
			btn.text = "[0x0000FF 内存溢出]"
			tw.parallel().tween_property(btn, "modulate:a", 0.0, 0.5)
			
	# 标题闪烁并变红
	var title = vbox.get_child(0)
	if title is Label:
		tw.parallel().tween_property(title, "modulate", Color.RED, 0.5)
			
	# 点击的按钮变成极具压迫感的执行指令
	start_btn.text = "> 警告：强制覆写底层协议... [EXECUTING]"
	start_btn.add_theme_color_override("font_disabled_color", Color.RED)
	
	# 3. 屏幕整体警报红光闪烁
	tw.tween_property(crt_effect, "modulate", Color(2.0, 0.5, 0.5, 1.0), 0.1)
	tw.tween_property(crt_effect, "modulate", Color.WHITE, 0.1)
	tw.tween_property(crt_effect, "modulate", Color(2.0, 0.2, 0.2, 1.0), 0.1)
	tw.tween_property(crt_effect, "modulate", Color.WHITE, 0.1)
	tw.tween_property(crt_effect, "modulate", Color(1.5, 0.0, 0.0, 1.0), 0.8) # 最终定格在压抑的暗红色
	
	# 4. 延迟后切入第一关！
	tw.tween_callback(func():
		get_tree().change_scene_to_file("res://world_map.tscn")
	).set_delay(0.5)
