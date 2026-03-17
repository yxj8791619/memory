extends Area2D

@export var target_door: StaticBody2D

func _ready():
	add_to_group("enemies") # So the laser detects it

func explode():
	# When the player's K-Laser hits this switch, it calls explode()
	print("【系统】逻辑节点被激活！")
	if target_door and is_instance_valid(target_door):
		if target_door.has_method("open_door"):
			target_door.open_door()

	if has_node("ColorRect"):
		$ColorRect.color = Color.GREEN # Visual feedback
	remove_from_group("enemies") # Can only be hit once
