extends Area2D

@export var fragment_id: String = "MF_001"
@export_multiline var comment_text: String = "[color=#888888][i]// 2024-03-15 凌晨3点：\n// 这里的碰撞体又有Bug了！为什么子弹老是穿墙？\n// 算了，先加个硬编码补丁，反正这游戏也没人玩...[/i][/color]"

@onready var _coll: CollisionShape2D = $CollisionShape2D
@onready var _rect: ColorRect = $ColorRect

func _ready() -> void:
	# 让碎片位于地图砖块下方：被砖块遮挡时自然不可见（更像“砸砖意外发现”）
	z_as_relative = false
	z_index = 0

	# 故障呼吸（透明度闪烁）
	var flicker := create_tween().set_loops()
	flicker.tween_property(_rect, "modulate:a", 0.3, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	flicker.tween_property(_rect, "modulate:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# 悬浮（轻微上下移动）
	var base_pos: Vector2 = _rect.position
	var hover := create_tween().set_loops()
	hover.tween_property(_rect, "position", base_pos + Vector2(0, -2), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	hover.tween_property(_rect, "position", base_pos + Vector2(0, 2), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _on_body_entered(body: Node) -> void:
	if body == null or body.name != "PlayerTank":
		return

	# 防止重复触发
	if _coll:
		_coll.set_deferred("disabled", true)

	# 收集音效
	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sfx"):
		am.play_sfx("UIConfirm", 0.02)

	# 呼出剧情终端（StoryTerminal 内部会暂停游戏）
	var terminal = get_node_or_null("/root/StoryTerminal")
	if terminal and terminal.has_method("play_dialog"):
		terminal.play_dialog(comment_text)
		await terminal.dialog_finished

	# 记录收集（方便后续做收集册/剧情分支）
	Global.mark_memory_fragment_collected(fragment_id, comment_text)

	queue_free()

