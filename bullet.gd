extends Area2D

const SPEED = 250.0
var direction = Vector2(0, -1)
var shooter = "player" # 默认发射者是玩家

func _tileset_has_custom_layer(tile_set: TileSet, layer_name: String) -> bool:
	if tile_set == null:
		return false
	var cnt: int = tile_set.get_custom_data_layers_count()
	for i in range(cnt):
		if tile_set.get_custom_data_layer_name(i) == layer_name:
			return true
	return false

func _ready():
	# 子弹一出生就加入 bullets 分组，便于识别
	add_to_group("bullets")

func _physics_process(delta):
	position += direction * SPEED * delta

# ==========================================
# 子弹相撞抵消逻辑
# ==========================================
func _on_area_entered(area):
	# 如果撞到的另一个东西也是子弹
	if area.is_in_group("bullets"):
		var other_shooter = area.get("shooter")
		if other_shooter == null:
			return
		# 并且！只有敌我的子弹才会互相抵消（防止同阵营的子弹连发时撞在一起）
		if other_shooter != self.shooter:
			print("【高能预警】铛！两发子弹在空中对撞湮灭！")
			queue_free() # 销毁自己（对方子弹也会运行同样的代码销毁自己，同归于尽）

func _on_body_entered(body):
	# 1. 阵营防误伤判定
	if shooter == "player" and body.name == "PlayerTank":
		return # 玩家子弹不伤玩家自己
	if shooter == "enemy" and body.is_in_group("enemies"):
		return # 敌人子弹不伤敌人自己

	# 2. 核心击杀（玩家用 take_damage，其他用 explode）
	if body.name == "PlayerTank" and body.has_method("take_damage"):
		body.take_damage(20)
		EffectManager.create_hit_spark(global_position, direction)
		queue_free()
		return
	if body.has_method("explode"):
		if body.is_in_group("enemies"):
			EffectManager.create_hit_spark(global_position, direction)
		body.explode()
		queue_free()
		return

	# 3. 撞墙判定与消除
	if body is TileMapLayer:
		var has_is_brick_layer := _tileset_has_custom_layer(body.tile_set, "is_brick")
		var local_pos = body.to_local(global_position)
		
		# 探针深度保持浅层 (2.0) 防止穿透到下一层砖
		var forward_offset = direction * 2.0 
		var side_dir = Vector2(direction.y, -direction.x) 
		
		# 横向少量探针：仅在较居中命中时才倾向于同时打掉相邻两块 8x8 砖
		# 偏移过大时只会命中单格，避免“太极端”地无脑开 16x16 通道
		var check_points = [
			local_pos + forward_offset,                           # 中心
			local_pos + forward_offset + side_dir * 4.0,          # 中左
			local_pos + forward_offset - side_dir * 4.0           # 中右
		]
		
		var hit_brick = false
		var destroyed_coords = [] # 记录这发子弹这一帧打碎了哪些坐标，防止重复触发特效
		
		for pos in check_points:
			var map_coord = body.local_to_map(pos)
			
			# 如果这个坐标已经在这帧被当前子弹打碎过，跳过
			if map_coord in destroyed_coords:
				continue
				
			var tile_data = body.get_cell_tile_data(map_coord)
			if tile_data:
				if has_is_brick_layer and tile_data.get_custom_data("is_brick"):
					body.set_cell(map_coord, -1, Vector2i(-1, -1), -1)
					hit_brick = true
					destroyed_coords.append(map_coord)
					
					var brick_world_pos = body.to_global(body.map_to_local(map_coord))
					if get_node_or_null("/root/EffectManager"):
						get_node("/root/EffectManager").create_brick_shatter(brick_world_pos)
						
		# --- 注意：这里去掉了 break，允许一发子弹同时摧毁横向并排的多块砖 ---
					
		# 音效：碎砖 / 撞墙
		var am = get_node_or_null("/root/AudioManager")
		if am and am.has_method("play_sfx"):
			if hit_brick:
				am.play_sfx("BrickBreak", 0.06)
			else:
				am.play_sfx("BulletDeflect", 0.04)

		# 如果成功击碎了砖块，触发震屏
		if hit_brick and shooter == "player":
			var world = get_tree().current_scene
			if world:
				var cam = world.get_node_or_null("Camera2D")
				if cam and cam.has_method("apply_shake"):
					cam.apply_shake(0.2)
					
		# 触发火花特效
		if get_node_or_null("/root/EffectManager"):
			get_node("/root/EffectManager").create_hit_spark(global_position, -direction)
			
		queue_free()
	elif not body is CharacterBody2D and not body is StaticBody2D:
		queue_free()
