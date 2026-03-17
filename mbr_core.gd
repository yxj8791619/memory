extends StaticBody2D

func explode():
	print("【致命错误】主引导记录(MBR)被破坏！磁盘彻底瘫痪！")
	# 基地被毁时重置关卡
	var world = get_tree().current_scene
	if world.has_method("hit_stop"):
		world.hit_stop(0.1, 0.5) # 给个大顿帧
	
	# 延迟一段时间后重启关卡
	get_tree().call_deferred("reload_current_scene")
