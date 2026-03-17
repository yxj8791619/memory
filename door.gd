extends StaticBody2D

func _ready():
	add_to_group("anti_dash") # Marks this object as impassable by dash
	add_to_group("door") # So player laser can pierce doors but not normal walls

func open_door():
	print("【系统】权限验证通过，隔离门开启！")
	# Add a simple fade out animation before destroying
	var tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	tween.tween_callback(self.queue_free)
