extends Area2D

const SPEED = 600.0
const SPEED_ENEMY = 450
var direction = Vector2(0, -1)
var shooter = "player" 

func _ready():
	add_to_group("bullets")
	# 绘制在地图砖块之上（TileMapLayer 为 10）
	z_index = 15
	# Dynamically connect the area_entered signal to detect the Switch (Area2D)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)

func _physics_process(delta):
	if shooter == "player":
		position += direction * SPEED * delta
	elif shooter == "enemy":
		position += direction * SPEED_ENEMY * delta

func _on_body_entered(body):
	# --- 1. Terrain Collision Logic ---
	if body is StaticBody2D or body is TileMap or body is TileMapLayer:
		if shooter == "player":
			# Player laser pierces doors, but gets destroyed by normal walls
			if body.is_in_group("door"):
				return # Pierce!
			else:
				queue_free() # Destroyed by normal wall
				return
		else:
			# Enemy heavy lasers pierce ALL terrain
			return

	# --- 2. Damage Logic ---
	if body.has_method("take_damage"):
		# Prevent friendly fire
		if shooter == "player" and body.name == "PlayerTank": return
		if shooter != "player" and body.is_in_group("enemies"): return

		# Deal damage
		body.take_damage(40)

		# Neither player's K-Laser nor enemy's Heavy Laser is destroyed when hitting characters
		# They pierce through characters!
	elif body.has_method("explode"):
		# e.g. enemies that use explode() instead of take_damage()
		if shooter == "player" and body.is_in_group("enemies"):
			body.explode() 

# 4. 碰到其他 Area2D（开关 / 子弹）
func _on_area_entered(area):
	# If the player's laser hits the Switch area, activate it
	if shooter == "player" and area.has_method("explode"):
		area.explode()
		return
	if area.is_in_group("bullets") and area.shooter != self.shooter:
		area.queue_free() # 瞬间蒸发对方的普通子弹，自身继续穿透
