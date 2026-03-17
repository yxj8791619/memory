extends CharacterBody2D

# ==========================================
# 坦克图纸与组件
# ==========================================
@export var bullet_scene: PackedScene
@export var item_scene: PackedScene
@export var tex_normal: Texture2D
@export var tex_fast: Texture2D
@export var tex_heavy: Texture2D
## 高清贴图时缩小显示；(0.25, 0.25) 约为 1/4 大小，贴图若仍很大可再调小
@export var sprite_scale: Vector2 = Vector2(0.04, 0.04)
const TRAIL_SCENE = preload("res://glitch_trail.tscn")
var trail_timer = 0.0
# ==========================================
# 坦克类型枚举与核心属性
# ==========================================
enum TankType { NORMAL, FAST, HEAVY }
var current_type: TankType = TankType.NORMAL
var hp: int = 1
var is_gold: bool = false
var base_speed: float = 50.0
var flash_tween: Tween # 记录闪烁动画的补间
const ENEMY_LASER_SCENE = preload("res://laser.tscn")
var is_aiming = false
var aim_timer = 0.0
var aim_line: Line2D = null
var laser_cooldown = 3.0
var is_invincible = false # 是否受底层逻辑保护（无敌）
# ==========================================
# AI 与移动状态变量
# ==========================================
var fire_timer = 0.0
var direction = Vector2.ZERO
var move_timer = 0.0
var change_dir_interval = 2.0
var facing_direction = Vector2(0, 1)
var smart_level = 0.8
var is_stunned = false
var stun_timer = 0.0
var is_ghost = false
var player_ref = null 

func _ready():
	add_to_group("enemies")
	
	# 0. 若被标记为强制普通怪（如房间 1 前五只），跳过随机
	if get_meta("force_normal", false):
		current_type = TankType.NORMAL
		hp = 1
		base_speed = 50.0
		is_gold = false
		update_appearance()
		pick_smart_direction()
		aim_line = Line2D.new()
		aim_line.width = 2.0
		aim_line.default_color = Color(1, 0, 0, 0.5)
		aim_line.z_index = 5
		add_child(aim_line)
		aim_line.hide()
		return
	
	# 1. 随机分配坦克型号：50%普通，25%高速，25%重装
	var type_roll = randf()
	if type_roll < 0.5:
		current_type = TankType.NORMAL
		hp = 1
		base_speed = 50.0
	elif type_roll < 0.75:
		current_type = TankType.FAST
		hp = 1
		base_speed = 90.0 # 高速飙车
	else:
		current_type = TankType.HEAVY
		hp = 4 # 经典 4 滴血
		base_speed = 35.0 # 重装移速慢
		
	# 2. 判定是否为携带高维能量的“土豪金” (25%概率)
	if randf() < 0.25:
		is_gold = true

	# 3. 初始化外观和寻路
	update_appearance()
	pick_smart_direction()
	
	# 无论什么类型的坦克，出厂统一揣上一根红外线备用！
	aim_line = Line2D.new()
	aim_line.width = 2.0
	aim_line.default_color = Color(1, 0, 0, 0.5) # 半透明的危机红线
	aim_line.z_index = 5
	add_child(aim_line)
	aim_line.hide()

func update_appearance():
	if is_ghost:
		$Sprite2D.modulate = Color.DEEP_PINK
		return
		
	# 1. 根据类型切换贴图并应用缩放（高清贴图可在编辑器里调小 sprite_scale）
	if current_type == TankType.NORMAL and tex_normal:
		$Sprite2D.texture = tex_normal
	elif current_type == TankType.FAST and tex_fast:
		$Sprite2D.texture = tex_fast
	elif current_type == TankType.HEAVY and tex_heavy:
		$Sprite2D.texture = tex_heavy
	if has_node("Sprite2D"):
		$Sprite2D.scale = sprite_scale

	var base_color = Color.WHITE
	
	# 2. 普通状态直接使用贴图原色
	if not is_gold:
		$Sprite2D.modulate = base_color
		return
		
	# 3. 黄金掉落怪的闪烁状态保留
	if flash_tween:
		flash_tween.kill()
		
	flash_tween = create_tween().set_loops()
	flash_tween.tween_property($Sprite2D, "modulate", Color.GOLD, 0.2)
	flash_tween.tween_property($Sprite2D, "modulate", base_color, 0.2)


func _physics_process(delta):
	if is_ghost:
		# 幽灵的追踪逻辑保持原样
		if player_ref == null:
			player_ref = get_tree().get_first_node_in_group("player")
		if player_ref:
			var target_dir = (player_ref.global_position - global_position).normalized()
			velocity = target_dir * (base_speed * 0.8) 
			global_position += velocity * delta
			if global_position.distance_to(player_ref.global_position) < 15:
				handle_player_collision()
	else:
		# 瘫痪状态下禁止移动和开火
		if is_stunned:
			velocity = Vector2.ZERO
			stun_timer -= delta
			
			# 特效：疯狂闪烁，像漏电一样
			$Sprite2D.modulate.a = (sin(Time.get_ticks_msec() * 0.05) + 1.0) / 2.0
			
			if stun_timer <= 0:
				is_stunned = false
				$Sprite2D.modulate.a = 1.0
				update_appearance() # 从灰色恢复成原本的绿色
			return # ⚠️直接return，禁止移动和开火！
		# 重型坦克的大招蓄力与释放逻辑
		if current_type == TankType.HEAVY:
			if is_aiming:
				# 蓄力期间停止移动并绘制红线
				velocity = Vector2.ZERO 
				aim_timer -= delta
				
				if player_ref == null:
					player_ref = get_tree().get_first_node_in_group("player")
					
				if player_ref and is_instance_valid(player_ref):
					aim_line.clear_points()
					aim_line.add_point(Vector2.ZERO)
					aim_line.add_point(to_local(player_ref.global_position))
					# 危险闪烁特效
					aim_line.default_color.a = (sin(Time.get_ticks_msec() * 0.02) + 1.0) / 2.0
					
				# 蓄力结束后开火
				if aim_timer <= 0:
					fire_heavy_laser()
					
				# 蓄力期间直接 return，不执行后续移动与普通开火逻辑
				return 
			else:
				# 没有蓄力时，倒计时冷却
				laser_cooldown -= delta
				# 冷却完毕后，在接下来的每一帧有小概率触发大招蓄力
				if laser_cooldown <= 0 and randf() < 0.02:
					start_aiming()

		# 所有坦克的基础走位与普通开火逻辑
		move_timer += delta
		if is_on_wall(): pick_smart_direction()
		elif move_timer >= change_dir_interval: pick_smart_direction()
		
		velocity = direction * base_speed

		# 让敌方贴图面朝移动方向 (幽灵除外，因为幽灵有自己的疯狂旋转动画)
		if direction != Vector2.ZERO and not is_ghost:
			if has_node("Sprite2D"):
				$Sprite2D.rotation = direction.angle() + PI / 2.0

		move_and_slide()
		if current_type == TankType.FAST:
			trail_timer -= delta
			if trail_timer <= 0:
				var trail = TRAIL_SCENE.instantiate()
				trail.global_position = global_position
				# 把毒液排泄在世界根节点上，别挂在坦克自己身上
				get_tree().current_scene.add_child(trail)
				trail_timer = 0.1 # 每 0.15 秒漏一滴
		# 自动开火 AI
		fire_timer -= delta
		if fire_timer <= 0 and randf() < 0.05:
			fire_bullet() # 这是发普通子弹
			fire_timer = randf_range(1.0, 2.0)

func interrupt_aim():
	if current_type == TankType.HEAVY and is_aiming:
		is_aiming = false
		if aim_line:
			aim_line.hide()
			
		# 中断蓄力并进入瘫痪状态
		is_stunned = true
		stun_timer = 3.0 # 强行让它原地发呆 3 秒
		laser_cooldown = 4.0
		
		# 视觉反馈：变成烧焦的灰色
		$Sprite2D.modulate = Color.DIM_GRAY
		print("【系统】敌方重装坦克防火墙被瘫痪，陷入短路！")

func explode():
	# 无敌状态下忽略伤害
	if is_invincible:
		print("【警告】目标受底层协议保护，无法摧毁！")
		# 被打到时闪烁一下纯黑色作为反馈
		$Sprite2D.modulate = Color.BLACK
		var tween = create_tween()
		tween.tween_property($Sprite2D, "modulate", Color.DARK_RED, 0.2)
		return
	# 幽灵被打中直接销毁
	if is_ghost:
		queue_free()
		return 
		
	# 金色坦克死亡时掉落道具
	if is_gold:
		is_gold = false
		if flash_tween:
			flash_tween.kill()
			flash_tween = null
		if item_scene:
			var item = item_scene.instantiate()
			item.global_position = global_position
			get_tree().current_scene.call_deferred("add_child", item)	
			
	# 扣血与受击表现
	hp -= 1
	if hp > 0:
		update_appearance()
		position -= direction * 4
		return
		
	# 普通坦克的变异亡语（一定概率变成幽灵）
	if current_type == TankType.NORMAL and randf() < 0.20 and Global.can_spawn_ghost:
		become_ghost()
		hp = 1 # 变异后只剩 1 滴血
		# 幽灵形态不再挡子弹，关闭物理碰撞层，全靠 Area2D 判定
		set_collision_layer_value(1, false)
		set_collision_mask_value(1, false)
		return

	# 彻底死亡逻辑（含顿帧和震屏特效）
	set_collision_layer_value(1, false)
	set_collision_mask_value(1, false)
	
	var world = get_tree().current_scene
	if world.has_method("hit_stop"):
		world.hit_stop(0.05, 0.05)
		
	var cam = world.get_node_or_null("Camera2D")
	if cam and cam.has_method("apply_shake"):
		cam.apply_shake(0.2)

	# 爆炸碎片粒子（颜色继承当前精灵）
	if has_node("Sprite2D"):
		EffectManager.create_explosion(global_position, $Sprite2D.modulate)
	else:
		EffectManager.create_explosion(global_position, Color.WHITE)

	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sfx"):
		am.play_sfx("EnemyExplosion", 0.06)
		
	# 【核心新增 2】：上报击杀！
	var gm = get_tree().current_scene
	if gm.has_method("on_enemy_killed"):
		gm.on_enemy_killed()
	queue_free()

func become_ghost():
	is_ghost = true
	hp = 1
	
	# 幽灵孵化期间强制钉在原地
	var original_speed = base_speed
	base_speed = 0 
	
	$Sprite2D.modulate = Color.DEEP_PINK
	
	# 将孵化时间设为 1.2 秒，为玩家预留反应时间
	var morph_tween = create_tween()
	morph_tween.tween_property($Sprite2D, "scale", Vector2(1.5, 0.3), 0.2)
	morph_tween.tween_property($Sprite2D, "scale", Vector2(0.3, 1.5), 0.2)
	morph_tween.tween_property($Sprite2D, "scale", Vector2(1.2, 1.2), 0.2)
	morph_tween.tween_property($Sprite2D, "scale", Vector2(0.5, 0.5), 0.2)
	morph_tween.tween_property($Sprite2D, "scale", Vector2(1.5, 1.5), 0.4) # 最后一下深呼吸
	
	morph_tween.parallel().tween_property($Sprite2D, "rotation", PI * 8, 1.2) # 疯狂转圈
	
		# 孵化结束后恢复移动速度并进入循环呼吸动画
	morph_tween.tween_callback(func():
		base_speed = 90.0 # 恢复恶犬速度
		var loop_tween = create_tween().set_loops()
		loop_tween.tween_property($Sprite2D, "scale", Vector2(1.2, 0.8), 0.15)
		loop_tween.tween_property($Sprite2D, "scale", Vector2(0.8, 1.2), 0.15)
	)
	
	print("【警告】检测到致命病毒实体泄露！")

func pick_smart_direction():
	var all_directions = [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
	var valid_dirs = []
	
	for dir in all_directions:
		var transform_to_test = global_transform
		if not test_move(transform_to_test, dir * 16):
			valid_dirs.append(dir)
			
	if valid_dirs.is_empty():
		direction = Vector2.ZERO
		return

	var forward_dirs = []
	for dir in valid_dirs:
		if dir != -direction: 
			forward_dirs.append(dir)
			
	var choices = forward_dirs if forward_dirs.size() > 0 else valid_dirs

	var base_node = get_tree().get_first_node_in_group("base")
	if base_node and randf() < smart_level:
		var best_dir = choices[0]
		var min_dist = INF
		for dir in choices:
			var future_pos = global_position + dir * 16
			var dist = future_pos.distance_to(base_node.global_position)
			if dist < min_dist:
				min_dist = dist
				best_dir = dir
		direction = best_dir
	else:
		direction = choices.pick_random()
		
	facing_direction = direction
	change_dir_interval = randf_range(1.5, 3.0)
	move_timer = 0.0

func fire_bullet():
	if bullet_scene == null:
		return
	var b = bullet_scene.instantiate()
	b.global_position = global_position + facing_direction * 4
	b.direction = facing_direction
	b.shooter = "enemy" 
	get_tree().current_scene.add_child(b)

func handle_player_collision():
	print("【系统崩溃】捕获玩家数据...")
	var tree = get_tree()
	if tree:
		tree.call_deferred("reload_current_scene")

func start_aiming():
	is_aiming = true
	aim_timer = 1.5 # 给玩家 1.5 秒的死亡倒计时
	if aim_line:
		aim_line.show()

	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sfx"):
		am.play_sfx("EnemyChargeUp", 0.03)

func fire_heavy_laser():
	is_aiming = false
	if aim_line:
		aim_line.hide()
		
	# 【关键】：开完大招后，进入 4 ~ 6 秒的技能冷却期！
	laser_cooldown = randf_range(8.0, 12.0) 
		
	if player_ref == null or not is_instance_valid(player_ref):
		return
		
	var shoot_dir = (player_ref.global_position - global_position).normalized()
	
	var laser = ENEMY_LASER_SCENE.instantiate()
	laser.global_position = global_position + shoot_dir * 8
	laser.direction = shoot_dir
	laser.shooter = "enemy"
	
	var rect = laser.get_node_or_null("ColorRect")
	if rect:
		rect.color = Color.RED
		
	get_tree().current_scene.add_child(laser)
	
	# 开炮后坐力
	position -= shoot_dir * 8
