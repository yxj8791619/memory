extends Control

@onready var bg = $Background
@onready var btn_disk = $Node_Disk
@onready var btn_cpu = $Node_CPU
@onready var btn_gpu = $Node_GPU
@onready var btn_ram = $Node_RAM
@onready var dialog_box = $DialogBox
@onready var dialog_text = $DialogBox/DialogText
@onready var fade_rect = $FadeRect

var is_waiting_for_input = false
var current_tween: Tween

func _ready():
	# 1. 初始状态：只留黑屏和对话框
	bg.hide()
	btn_disk.hide()
	btn_cpu.hide()
	btn_gpu.hide()
	btn_ram.hide()
	
	fade_rect.color = Color.BLACK
	fade_rect.modulate.a = 1.0
	dialog_box.show()
	
	btn_disk.pressed.connect(_on_disk_pressed)
	
	# 开始史诗级演出
	play_intro_sequence()

# 监听全局点击事件，用于推进台词
func _input(event):
	if is_waiting_for_input:
		# 如果按下鼠标左键 或 空格键
		if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or \
		   (event is InputEventKey and event.pressed and event.keycode == KEY_SPACE):
			get_viewport().set_input_as_handled() # 吃掉这个输入，防止误触
			is_waiting_for_input = false # 解除等待，让剧情继续！

func play_intro_sequence():
	# 第一句
	await show_dialog_and_wait("[color=#00FF00][SYS] BIOS 引导完毕。扫描到严重逻辑损坏... 感染率: 87.3%\n[C.O.R.E.] 逻辑核心已挂载。正在唤醒应用层助手：小 g。[/color]")
	
	# 第二句
	await show_dialog_and_wait("[color=#00FFFF][ROOT_ADMIN_A]：清理程序已激活。系统正在崩溃边缘。\n我已授予你最高物理破坏权限。进入感染扇区，无视加密，粉碎所有异常数据块。[/color]")
	
	# 第三句
	await show_dialog_and_wait("[color=#00FF00][C.O.R.E.] 权限校验通过。收到绝对指令。\n战术地图已更新。目标锁定：磁盘扇区。正在降维注入武器模块...[/color]")
	
	# 台词播完，收起对话框，黑幕散开
	dialog_box.hide()
	bg.show()
	btn_cpu.show()
	btn_gpu.show()
	btn_ram.show()
	btn_disk.show()
	
	var tw = create_tween()
	tw.tween_property(fade_rect, "modulate:a", 0.0, 1.0) # 1秒内黑幕变透明
	
	# 让磁盘区按钮呼吸闪烁，吸引玩家点击
	var btn_tw = create_tween().set_loops()
	btn_tw.tween_property(btn_disk, "modulate:a", 0.3, 0.6)
	btn_tw.tween_property(btn_disk, "modulate:a", 1.0, 0.6)

# 封装好的打字机+等待工具函数
func show_dialog_and_wait(text: String):
	dialog_text.bbcode_enabled = true
	dialog_text.text = text
	dialog_text.visible_characters = 0
	
	var char_count = dialog_text.get_total_character_count()
	var duration = char_count * 0.05 # 每个字 0.05 秒
	
	if current_tween:
		current_tween.kill()
	current_tween = create_tween()
	current_tween.tween_property(dialog_text, "visible_characters", char_count, duration)
	
	# 等待打字机播放完毕
	await current_tween.finished
	
	# 打完字后，进入等待玩家点击状态
	is_waiting_for_input = true
	while is_waiting_for_input:
		await get_tree().process_frame

func _on_disk_pressed():
	btn_disk.disabled = true # 防止疯狂连点
	
	var tw = create_tween()
	# 屏幕瞬间爆出刺眼的警告红光
	fade_rect.color = Color(1.0, 0.1, 0.1, 1.0) 
	tw.tween_property(fade_rect, "modulate:a", 1.0, 0.1)
	
	# 延迟 0.5 秒后强行切入战场！
	tw.tween_callback(func():
		get_tree().change_scene_to_file("res://game_manager.tscn")
	).set_delay(0.5)
