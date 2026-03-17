extends Area2D

# 现在的道具只有一种概念：算力碎块，但分大中小三种面值
var types = ["compute_10", "compute_20", "compute_30"]
var my_type = ""

func _ready():
	# 随机抽一个面值（也可以根据掉落坦克的类型来写死，目前先随机）
	my_type = types.pick_random()
	
	# 根据面值赋予不同深度的赛博色彩
	match my_type:
		"compute_10": $ColorRect.color = Color.CYAN          # 浅青色 (小)
		"compute_20": $ColorRect.color = Color.DODGER_BLUE   # 深蓝色 (中)
		"compute_30": $ColorRect.color = Color.DARK_VIOLET   # 极客紫 (大)
		
	var tween = create_tween().set_loops()
	tween.tween_property($ColorRect, "modulate:a", 0.3, 0.5)
	tween.tween_property($ColorRect, "modulate:a", 1.0, 0.5)

func _on_body_entered(body):
	if body.name == "PlayerTank":
		body.collect_item(my_type)
		queue_free()
