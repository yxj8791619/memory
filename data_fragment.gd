extends Area2D

func _on_body_entered(body):
	if body.name == "PlayerTank":
		var world = get_tree().current_scene
		
		# 判断是否为绝境转场的终极碎片
		if self.name == "UltimateFragment":
			print("【系统】接触高维异常数据！引发逻辑坍塌！")
			if world.has_method("transform_to_pacman"):
				world.transform_to_pacman()
			queue_free()
			return
			
		# 普通碎片的计分逻辑
		if world.has_method("collect_fragment"):
			world.collect_fragment()
		queue_free()
