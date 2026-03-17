extends Area2D

func _ready():
	# 简单的呼吸闪烁动画，吸引玩家开进去
	var tween = create_tween().set_loops()
	tween.tween_property(self, "modulate:a", 0.3, 0.5)
	tween.tween_property(self, "modulate:a", 1.0, 0.5)

func _on_body_entered(body):
	# 吃豆人关卡真结局：踩入终极传送门 -> 蓝屏死机
	if body.name == "PlayerPacman":
		get_tree().change_scene_to_file("res://bsod_screen.tscn")
		return
	if body.name == "PlayerTank":
		print("【系统】玩家进入传送点！")
		var gm = get_tree().current_scene
		if gm.has_method("go_to_next_room"):
			gm.go_to_next_room()
		queue_free()
