extends Area2D

func _ready():
	# 给能量豆加一个急促的呼吸闪烁特效，提高可见度
	var tween = create_tween().set_loops()
	tween.tween_property($ColorRect, "modulate:a", 0.3, 0.2)
	tween.tween_property($ColorRect, "modulate:a", 1.0, 0.2)

func _on_body_entered(body):
	# 只要物理碰到的是玩家坦克
	if body.name == "PlayerTank":
		print("【系统】吞噬高维能量豆！底层法则开始坍塌！")
		
		var world = get_tree().current_scene
		# 呼叫 GameManager 执行史诗级转场
		if world.has_method("transform_to_pacman"):
			world.transform_to_pacman()
			
		# 吃完豆子销毁自己
		queue_free()
