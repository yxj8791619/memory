extends CharacterBody2D

enum GhostType { BLINKY, PINKY, GLITCH }
var current_type: GhostType = GhostType.BLINKY

var base_speed = 60.0
var current_speed = 60.0 
var current_dir = Vector2.LEFT
var grid_size = 8.0 
var player_ref = null
var target_pos_on_grid = Vector2.ZERO 

var is_scared = false
var original_color: Color

# 【修复】：用独立变量计时，完美解决连续吃大力丸的时间覆盖问题！
var scared_timer = 0.0

# 控制状态
var is_frozen = false
var freeze_timer = 0.0

func _ready():
	add_to_group("enemies")
	snap_to_grid()
	target_pos_on_grid = global_position
	current_dir = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT].pick_random()
	update_appearance()
	original_color = $ColorRect.color
	choose_new_direction()

func update_appearance():
	if current_type == GhostType.BLINKY:
		$ColorRect.color = Color.RED
		base_speed = 65.0
	elif current_type == GhostType.PINKY:
		$ColorRect.color = Color.PINK
		base_speed = 65.0
	elif current_type == GhostType.GLITCH:
		$ColorRect.color = Color.DEEP_PINK
		base_speed = 35.0 
		set_collision_layer_value(1, false)
		set_collision_mask_value(1, false)
	current_speed = base_speed

func _physics_process(delta):
	if player_ref == null or not is_instance_valid(player_ref):
		player_ref = get_tree().get_first_node_in_group("player")
		if player_ref == null: return 

	# 【修复】：距离检测放在所有状态判断的最前面！
	# 确保即使幽灵被冻结了，玩家依然能把它吃掉！
	if global_position.distance_to(player_ref.global_position) < 16.0:
		if is_scared:
			get_eaten()
			return
		elif not is_frozen: # 如果幽灵被冻结且未惊吓，它失去杀伤力，你可以挤过去
			if player_ref.has_method("die"):
				player_ref.die()
			return

	# --- 状态计时器处理 ---
	if is_scared:
		scared_timer -= delta
		if scared_timer <= 0:
			is_scared = false
			current_speed = base_speed
			if not is_frozen:
				$ColorRect.color = original_color

	if is_frozen:
		freeze_timer -= delta
		if freeze_timer <= 0:
			is_frozen = false
			$ColorRect.color = Color.BLUE if is_scared else original_color
		else:
			$ColorRect.color = Color.DARK_GRAY
			$ColorRect.scale = Vector2(1, 1)
		return # 冻结时不再执行下方移动逻辑

	# --- 移动逻辑 ---
	if current_type == GhostType.GLITCH:
		var target = get_target_position()
		var target_dir = (target - global_position).normalized()
		if is_scared: target_dir = -target_dir 
		
		velocity = target_dir * current_speed
		global_position += velocity * delta

		# 【核心修复】：用数学夹角函数(Clamp)绝对锁死边界，它绝不可能飞出这个坐标框！
		global_position.x = clamp(global_position.x, 8.0, 248.0)
		global_position.y = clamp(global_position.y, 8.0, 232.0)

		$ColorRect.scale = Vector2(randf_range(0.6, 1.4), randf_range(0.6, 1.4))
		if not is_scared:
			$ColorRect.color = [Color.DEEP_PINK, Color.CYAN, Color.WHITE].pick_random()
		$ColorRect.position = Vector2(-8, -8) + Vector2(randf_range(-2, 2), randf_range(-2, 2))
		return

	$ColorRect.scale = Vector2(1, 1)
	$ColorRect.position = Vector2(-8, -8) 

	var step = current_speed * delta
	var dist = global_position.distance_to(target_pos_on_grid)

	if dist <= step:
		global_position = target_pos_on_grid 
		choose_new_direction() 
		var leftover = step - dist 
		global_position += current_dir * leftover 
	else:
		global_position += current_dir * step

func freeze(duration: float):
	is_frozen = true
	freeze_timer = duration

func become_scared(duration: float):
	# 如果是连续吃大力豆，只重置时间，不再强制掉头！
	if not is_scared and current_type != GhostType.GLITCH:
		current_dir = -current_dir
		target_pos_on_grid = global_position + current_dir * grid_size
		
	is_scared = true
	scared_timer = duration # 重置倒计时！
	current_speed = base_speed * 0.5 
	
	if not is_frozen:
		$ColorRect.color = Color.BLUE 

func get_eaten():
	var gm = get_tree().current_scene
	if gm.has_method("hit_stop"): gm.hit_stop(0.01, 0.1)
	if gm.has_method("show_core_message"):
		var insults = ["拦截成功。物理删除幽灵进程。", "数据粉碎完毕。干得漂亮。", "隔离区已净化一个感染源。"]
		gm.show_core_message(insults.pick_random(), "#00FF00")
	queue_free()

func choose_new_direction():
	var target_pos = get_target_position()
	var possible_dirs = []
	var all_dirs = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
	
	for dir in all_dirs:
		if dir == -current_dir and all_dirs.size() > 1:
			continue 
		if can_move_in_dir(dir):
			possible_dirs.append(dir)
			
	if possible_dirs.is_empty():
		current_dir = -current_dir 
	else:
		var best_dir = possible_dirs[0]
		var max_dist = -INF if is_scared else INF
		
		for dir in possible_dirs:
			var next_tile = global_position + dir * grid_size
			var dist = next_tile.distance_to(target_pos)
			
			if is_scared:
				if dist > max_dist:
					max_dist = dist
					best_dir = dir
			else:
				if dist < max_dist:
					max_dist = dist
					best_dir = dir
					
		if not is_scared and possible_dirs.size() > 1 and randf() < 0.20:
			best_dir = possible_dirs.pick_random()

		current_dir = best_dir

	target_pos_on_grid = global_position + current_dir * grid_size

func get_target_position() -> Vector2:
	var decoys = get_tree().get_nodes_in_group("decoys")
	if decoys.size() > 0 and is_instance_valid(decoys[0]):
		return decoys[0].global_position

	if player_ref == null or not is_instance_valid(player_ref):
		return global_position
	if current_type == GhostType.BLINKY:
		return player_ref.global_position
	elif current_type == GhostType.PINKY:
		var p_dir = player_ref.get("current_dir")
		if p_dir == null or p_dir == Vector2.ZERO: p_dir = Vector2.UP 
		return player_ref.global_position + p_dir * (grid_size * 4.0)
	return player_ref.global_position

func can_move_in_dir(dir: Vector2) -> bool:
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsShapeQueryParameters2D.new()
	var shape = RectangleShape2D.new()
	shape.size = Vector2(14, 14) 
	query.shape = shape
	query.transform = Transform2D(0, global_position + dir * grid_size)
	query.exclude = [self.get_rid()]
	query.collision_mask = 1 
	var result = space_state.intersect_shape(query, 1) 
	return result.is_empty() 

func snap_to_grid():
	global_position.x = round(global_position.x / 8.0) * 8.0
	global_position.y = round(global_position.y / 8.0) * 8.0
