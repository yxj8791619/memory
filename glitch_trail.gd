extends Area2D

@export var is_permanent: bool = false # Controls if it's a permanent level hazard

func _ready():
	add_to_group("cleanup_projectiles")
	if not is_permanent:
		# 毒液的生命周期：5秒后随风消散 (Only if not permanent)
		var tween = create_tween()
		tween.tween_property($ColorRect, "modulate:a", 0.0, 5.0)
		tween.tween_callback(self.queue_free)

func _on_body_entered(body):
	# 如果玩家踩进来了，调用玩家的减速函数
	if body.name == "PlayerTank" and body.has_method("enter_glitch_mud"):
		body.enter_glitch_mud()

func _on_body_exited(body):
	# 玩家离开，恢复正常
	if body.name == "PlayerTank" and body.has_method("exit_glitch_mud"):
		body.exit_glitch_mud()
