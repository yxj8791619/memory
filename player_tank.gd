extends CharacterBody2D

var can_fire = true
var base_speed = 80.0
var current_speed = 80.0
const SNAP_GRID = 8.0
var radar_direction = Vector2.ZERO
var facing_direction = Vector2(0, -1)
var god_mode = false
var spawn_position = Vector2.ZERO
var shield_timer_left = 0.0 # 护盾剩余时间
var is_dashing = false
var dash_cooldown = 0.0
var max_dash_cooldown = 0.5
const DASH_DISTANCE = 32.0 # 跃迁距离（大概能穿过 4 个砖块的厚度）
const perfect_dash_time_range = 0.3
const perfect_dash_radius_range = 48
var perfect_dodge_timer_left = 0.0 # 【新增】：完美闪避专属的 1 秒无敌计时器
var is_cheat_god_mode = false # 【新增】：开发者专属的永久上帝模式标记
var is_in_poison = false
var poison_tick_timer = 0.0
var has_seen_anti_dash_warning = false

# --- 开发者后门：猴子测试自动驾驶 ---
var is_auto_pilot = false # 自动驾驶开关
var auto_dir_timer = 0.0  # 自动转向计时器
var auto_input_dir = Vector2.ZERO # 自动驾驶当前的移动方向

# --- 武器系统参数 ---
var fire_cooldown = 0.5 # 射击间隔，数字越小射速越快
var current_fire_timer = 0.0
const BULLET_SCENE = preload("res://bullet.tscn")

# --- 机动资源：I/O 带宽 ---
var max_bandwidth = 100.0
var current_bandwidth = 100.0
var bandwidth_regen_rate = 10.0 # 每秒恢复 10 点
var dash_cost = 30.0 # 每次跃迁消耗 30 点

func _ready():
	add_to_group("player")
	print("【系统】雷达直连系统启动！武器系统已上线！")
	spawn_position = global_position # 记住自己第一天出生的坐标！

# 射击与冷却逻辑
func _process(delta):
	# 枪管冷却计时
	if current_fire_timer > 0:
		current_fire_timer -= delta
	# 闪避冷却倒计时
	if dash_cooldown > 0:
		dash_cooldown -= delta

	# 【新增】：I/O 带宽自动恢复
	if current_bandwidth < max_bandwidth:
		current_bandwidth += bandwidth_regen_rate * delta
		if current_bandwidth > max_bandwidth:
			current_bandwidth = max_bandwidth

	# 毒区持续伤害
	if is_in_poison and not god_mode and not is_dashing:
		poison_tick_timer += delta
		if poison_tick_timer >= 0.5:
			take_poison_damage(5)
			poison_tick_timer = 0.0

	# 如果玩家按住了开火键，且可以开火且冷却完毕
	if Input.is_physical_key_pressed(KEY_J) and can_fire and current_fire_timer <= 0:
		fire_bullet()
		current_fire_timer = fire_cooldown # 开火后，立刻重置枪管热量
		
	# 护盾倒计时系统
	if shield_timer_left > 0:
		shield_timer_left -= delta
		if shield_timer_left <= 0 and perfect_dodge_timer_left <= 0:
			if not is_cheat_god_mode: # 【修复】：如果没有开启作弊模式，才解除无敌
				god_mode = false
				print("【系统】护盾能量耗尽，物理屏障解除！")
				if has_node("Sprite2D"): $Sprite2D.modulate = Color.WHITE

	# 完美闪避无敌倒计时系统
	if perfect_dodge_timer_left > 0:
		perfect_dodge_timer_left -= delta
		if perfect_dodge_timer_left <= 0 and shield_timer_left <= 0:
			if not is_cheat_god_mode: # 【修复】：同上
				god_mode = false
				print("【系统】极限反应算力结束，物理屏障解除！")
				if has_node("Sprite2D"): $Sprite2D.modulate = Color.WHITE

	# ==========================================
	# 自动驾驶：自动开火与随机释放技能
	# ==========================================
	if is_auto_pilot:
		# 1. 只要枪管冷却完毕就疯狂开火
		if can_fire and current_fire_timer <= 0:
			fire_bullet()
			current_fire_timer = fire_cooldown
			
		# 2. 只要有带宽，偶尔抽风闪避一下 (2% 概率/帧)
		if Global.ui_bandwidth_unlocked and randf() < 0.02 and dash_cooldown <= 0 and not is_dashing and current_bandwidth >= dash_cost:
			perform_dash()
			
		# 3. 只要有算力，偶尔放高维射线 (1% 概率/帧)
		if Global.ui_compute_unlocked and randf() < 0.01 and Global.player_energy >= 1:
			fire_laser()
			
		# 4. 偶尔放 EMP (0.5% 概率/帧)
		if Global.ui_compute_unlocked and randf() < 0.005 and Global.player_energy >= 5:
			fire_emp()

# 键盘移动与技能输入监听
func _input(event):
	if event is InputEventKey:
		var is_pressed = event.pressed
				
		# G 键开启/关闭无敌
		if event.keycode == KEY_G and is_pressed and not event.echo:
			is_cheat_god_mode = not is_cheat_god_mode # 切换作弊标记
			god_mode = is_cheat_god_mode # 同步给实际的物理无敌开关
			
			if is_cheat_god_mode:
				print("【控制台】上帝模式：开启 (IDDQD)！")
				if has_node("Sprite2D"): $Sprite2D.modulate = Color.GOLD
			else:
				print("【控制台】上帝模式：关闭！")
				if has_node("Sprite2D"): $Sprite2D.modulate = Color.WHITE

		# T 键开启/关闭自动驾驶测试模式
		if event.keycode == KEY_T and is_pressed and not event.echo:
			is_auto_pilot = not is_auto_pilot
			if is_auto_pilot:
				print("【开发者后门】自动驾驶猴子测试：开启！")
				if has_node("Sprite2D"): $Sprite2D.modulate = Color.GREEN_YELLOW
			else:
				print("【开发者后门】自动驾驶猴子测试：关闭！")
				if has_node("Sprite2D"): $Sprite2D.modulate = Color.WHITE
		
		# K 键发射穿透激光（未学会时不提示，直接忽略）
		if event.keycode == KEY_K and is_pressed and not event.echo:
			if Global.ui_compute_unlocked:
				fire_laser()
		# L 键释放 EMP 震荡波（未学会时不提示）
		elif event.keycode == KEY_L and is_pressed and not event.echo:
			if Global.ui_compute_unlocked:
				fire_emp()
		# 空格键闪避（未学会时不提示）
		elif event.keycode == KEY_SPACE and is_pressed and not event.echo:
			if not Global.ui_bandwidth_unlocked:
				pass  # 不弹 CORE 提示
			elif dash_cooldown <= 0 and not is_dashing:
				if current_bandwidth >= dash_cost:
					perform_dash()
				else:
					print("【系统报错】I/O 带宽不足，跃迁指令被驳回！当前带宽：", int(current_bandwidth))

func fire_laser():
	if Global.player_energy < 1:
		print("【警告】高维能量不足！")
		return

	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sfx"):
		am.play_sfx("HeavyLaserBeam", 0.03)

	Global.player_energy -= 1 
	var space_state = get_world_2d().direct_space_state
	var start_pos = global_position + facing_direction * 4
	
	# 第一步：为探路射线设置忽略列表（拉黑所有敌人和子弹）
	var max_dist = 1000.0
	var ray_query = PhysicsRayQueryParameters2D.create(start_pos, start_pos + facing_direction * max_dist)

	var ignore_list = [self.get_rid()] # 玩家自己加入黑名单
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			ignore_list.append(enemy.get_rid())
	for bullet in get_tree().get_nodes_in_group("bullets"):
		if is_instance_valid(bullet):
			ignore_list.append(bullet.get_rid())

	# 使用独立数组并在每次排除后重新赋值，避免引擎内部复制导致 exclude 不生效
	var exclude_list = ignore_list.duplicate()
	ray_query.exclude = exclude_list
	ray_query.collision_mask = 1

	# === Piercing Raycast Loop: 忽略 "door" 组，射线可穿透门直到碰到实墙 ===
	var hit_pos = start_pos + facing_direction * max_dist # Default end position
	const MAX_PIERCE_ITERATIONS = 36 # 防止异常情况死循环
	var iterations = 0
	while iterations < MAX_PIERCE_ITERATIONS:
		iterations += 1
		var result = space_state.intersect_ray(ray_query)
		if result:
			var collider = result.collider
			if collider.is_in_group("door"):
				exclude_list.append(collider.get_rid())
				ray_query.exclude = exclude_list # 重新赋值确保下一发射线生效
			else:
				hit_pos = result.position
				break
		else:
			break
	# ===============================================================

	var final_end_pos: Vector2 = hit_pos
	var hit_distance: float = start_pos.distance_to(hit_pos)

	# 第二步：在确定的长度内，用矩形收割敌人与子弹
	var laser_shape = RectangleShape2D.new()
	laser_shape.size = Vector2(8, 2) 

	var shape_query = PhysicsShapeQueryParameters2D.new()
	shape_query.shape = laser_shape
	shape_query.transform = Transform2D(facing_direction.angle() + PI/2, start_pos)
	shape_query.motion = facing_direction * hit_distance # 扫描长度直达墙壁
	shape_query.exclude = [self.get_rid()]
	shape_query.collide_with_areas = true 
	shape_query.collide_with_bodies = true

	var results = space_state.intersect_shape(shape_query, 32)
	
	for res in results:
		var collider = res.collider
		if collider.is_in_group("enemies"):
			if collider.has_method("explode"):
				collider.explode()
		elif collider.is_in_group("bullets"):
			if collider.get("shooter") != "player":
				collider.queue_free()

	# 绘制视觉特效
	draw_laser_effect(start_pos, final_end_pos)

	# 高维激光发射时中等震屏
	var world = get_tree().current_scene
	if world:
		var cam = world.get_node_or_null("Camera2D")
		if cam and cam.has_method("apply_shake"):
			cam.apply_shake(0.2)

	# 顿帧与后坐力表现
	Engine.time_scale = 0.05
	await get_tree().create_timer(0.05, true, false, true).timeout
	Engine.time_scale = 1.0 
	
	if has_node("Sprite2D"):
		var visuals = $Sprite2D
		var recoil_tween = create_tween()
		recoil_tween.tween_property(visuals, "position", -facing_direction * 8, 0.05)
		recoil_tween.tween_property(visuals, "position", Vector2.ZERO, 0.1)

# 辅助函数：专门用来精准定位激光撞击墙壁的那一个点
func _get_precise_hit_pos(start, dir) -> Vector2:
	var space_state = get_world_2d().direct_space_state
	var ray_query = PhysicsRayQueryParameters2D.create(start, start + dir * 1000)
	ray_query.exclude = [self.get_rid()]
	var ray_res = space_state.intersect_ray(ray_query)
	if ray_res:
		return ray_res.position # 这里返回的就是精确到像素的撞击点
	return start + dir * 1000

func draw_laser_effect(start_pos, end_pos):
	var laser_line = Line2D.new()
	laser_line.add_point(start_pos)
	laser_line.add_point(end_pos)
	laser_line.width = 10.0 # 刚射出时极度粗壮
	laser_line.default_color = Color.WHITE # 刚射出是刺眼的高维白光
	laser_line.z_index = 10 
	
	get_tree().current_scene.add_child(laser_line)
	
	# 极其暴力的两段式消散动画
	var tween = create_tween()
	# 前 0.05 秒：从 12 像素爆缩到 6 像素，颜色从纯白变成高维紫
	tween.tween_property(laser_line, "width", 6.0, 0.05)
	tween.parallel().tween_property(laser_line, "default_color", Color.PURPLE, 0.05)
	# 后 0.2 秒：紫色光柱缓缓消散为虚无
	tween.tween_property(laser_line, "width", 0.0, 0.2)
	tween.tween_callback(laser_line.queue_free)

func fire_bullet():
	print("【武器】开火！方向：", facing_direction)
	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sfx"):
		am.play_sfx("PlayerShoot", 0.07)
	# 开火微震，增强打击感
	var world = get_tree().current_scene
	if world:
		var cam = world.get_node_or_null("Camera2D")
		if cam and cam.has_method("apply_shake"):
			cam.apply_shake(0.1)

	var new_bullet = BULLET_SCENE.instantiate()
	new_bullet.direction = facing_direction
	new_bullet.global_position = self.global_position + (facing_direction * 4)

	# 设置子弹阵营，防止后续判定缺失
	new_bullet.shooter = "player"

	# 直接挂在当前场景根节点，避免坦克被删除时子弹一并销毁
	get_tree().current_scene.add_child(new_bullet)


# 物理运动与视觉特效
func _physics_process(delta):
	# 闪避过程中跳过常规移动逻辑
	if is_dashing:
		return
		
	# ==========================================
	# 【核心修复】：实时扫描物理键盘状态，彻底解决换向卡顿 Bug！
	# ==========================================
	var input_dir = Vector2.ZERO
	
	if is_auto_pilot:
		# --- 自动驾驶移动逻辑 ---
		auto_dir_timer -= delta
		if auto_dir_timer <= 0 or is_on_wall():
			# 随机挑一个方向走
			var dirs = [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
			auto_input_dir = dirs.pick_random()
			auto_dir_timer = randf_range(0.5, 1.5) # 每 0.5 到 1.5 秒换一次方向
		input_dir = auto_input_dir
	else:
		# --- 原有的玩家手动操作逻辑 ---
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			input_dir.y -= 1
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			input_dir.y += 1
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			input_dir.x -= 1
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			input_dir.x += 1
	radar_direction = input_dir

	var final_move = radar_direction
	if final_move.x != 0 and final_move.y != 0:
		final_move.y = 0 
		
	if final_move != Vector2.ZERO:
		facing_direction = final_move
		# 让贴图旋转以面朝移动方向
		if has_node("Sprite2D"):
			$Sprite2D.rotation = facing_direction.angle() + PI / 2.0

	# 基于输入方向计算速度并移动
	velocity = final_move * current_speed
	move_and_slide()
	
	# 赛博呼吸灯特效
	var breathe = (sin(Time.get_ticks_msec() * 0.005) + 1.0) / 2.0
	if has_node("Sprite2D"):
		$Sprite2D.modulate.a = lerp(0.6, 1.0, breathe)

# 处理吃到的所有道具
func collect_item(type):
	match type:
		"compute_10":
			Global.player_energy += 10
			print("【系统】回收散落数据。当前溢出算力：", Global.player_energy)
		"compute_20":
			Global.player_energy += 20
			print("【系统】提取中型进程。当前溢出算力：", Global.player_energy)
		"compute_30":
			Global.player_energy += 30
			print("【系统】捕获高密核心碎片！当前溢出算力：", Global.player_energy)
	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sfx"):
		am.play_sfx("UIConfirm", 0.02)
	var gm = get_tree().current_scene
	if gm and gm.has_method("on_item_collected"):
		gm.on_item_collected()

# 生命与伤害系统（100 HP）
func take_damage(amount: int):
	if god_mode:
		print("【无敌】致命攻击已被物理屏障吸收！")
		return

	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sfx"):
		am.play_sfx("PlayerDamage")

	Global.player_hp -= amount
	print("【系统宕机】逻辑受损！受到伤害：", amount, " 当前完整度：", Global.player_hp, "%")

	# 屏幕震动：致命伤害强震，普通受伤中震
	var world = get_tree().current_scene
	if world:
		var cam = world.get_node_or_null("Camera2D")
		if cam and cam.has_method("apply_shake"):
			if Global.player_hp <= 0:
				cam.apply_shake(0.8)
			else:
				cam.apply_shake(0.2)

	if Global.player_hp <= 0:
		print("【GAME OVER】算力枯竭！正在格式化磁盘...")
		Global.reset_game()
		get_tree().reload_current_scene()
	else:
		# Damage feedback and brief invincibility
		god_mode = true
		if has_node("Sprite2D"): $Sprite2D.modulate = Color.RED

		# Hit-stop for game feel
		if world and world.has_method("hit_stop"):
			world.hit_stop(0.1, 0.2)

		await get_tree().create_timer(0.5, false).timeout

		# Safe exit from invincibility
		if not is_cheat_god_mode and perfect_dodge_timer_left <= 0 and shield_timer_left <= 0 and not is_dashing:
			god_mode = false
			if has_node("Sprite2D"): $Sprite2D.modulate = Color.WHITE
		elif has_node("Sprite2D"):
			$Sprite2D.modulate = Color.GOLD if is_cheat_god_mode else Color.WHITE

func take_poison_damage(amount: int):
	if god_mode: return # Dashing gives temporary immunity to poison ticks

	Global.player_hp -= amount
	if Global.player_hp <= 0:
		print("【GAME OVER】系统完整度归零！正在格式化...")
		Global.reset_game()
		get_tree().reload_current_scene()
	else:
		# Flash purple briefly, but NO hit-stop and NO i-frames
		if has_node("Sprite2D"):
			$Sprite2D.modulate = Color.PURPLE
			await get_tree().create_timer(0.1, false).timeout
			if not god_mode and not is_cheat_god_mode:
				$Sprite2D.modulate = Color.WHITE

func _tileset_has_custom_layer(tile_set: TileSet, layer_name: String) -> bool:
	if tile_set == null:
		return false
	var cnt: int = tile_set.get_custom_data_layers_count()
	for i in range(cnt):
		if tile_set.get_custom_data_layer_name(i) == layer_name:
			return true
	return false

func _get_world_tilemap_layers() -> Array[TileMapLayer]:
	var root := get_tree().current_scene
	if root == null:
		return []
	var nodes: Array[Node] = root.find_children("", "TileMapLayer", true, false)
	var layers: Array[TileMapLayer] = []
	for n in nodes:
		var tm := n as TileMapLayer
		if tm:
			layers.append(tm)
	return layers

func check_anti_dash_wall(target_pos: Vector2) -> bool:
	# 遍历当前场景内所有 TileMapLayer，检查 target_pos 所在格子的 is_anti_dash
	for tm in _get_world_tilemap_layers():
		if tm == null or tm.tile_set == null:
			continue
		if not _tileset_has_custom_layer(tm.tile_set, "is_anti_dash"):
			continue
		var local := tm.to_local(target_pos)
		var cell := tm.local_to_map(local)
		var td := tm.get_cell_tile_data(cell)
		if td and bool(td.get_custom_data("is_anti_dash")):
			return true
	return false

func _is_solid_tile_at_world_pos(world_pos: Vector2) -> bool:
	# 落点安全检测：只要任意 TileMapLayer 在该格子上有“非空图块”，就视为实心墙体
	for tm in _get_world_tilemap_layers():
		if tm == null:
			continue
		var local := tm.to_local(world_pos)
		var cell := tm.local_to_map(local)
		# get_cell_tile_data 在空格子会返回 null；有图块则为 TileData
		if tm.get_cell_tile_data(cell) != null:
			return true
	return false

func perform_dash():
	# 1. 扣除带宽与进入冷却（惩罚式：即使被阻断也会消耗带宽）
	current_bandwidth -= dash_cost
	is_dashing = true
	dash_cooldown = max_dash_cooldown

	# 2. 起步音效（基础反馈）
	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sfx"):
		am.play_sfx("Dash", 0.04)

	# 3. 起步瞬间检测是否触发“完美闪避”
	var is_perfect = check_perfect_dodge()
	if is_perfect:
		trigger_perfect_dodge_effects()
	
	# 4. 计算目标落点
	var target_pos = global_position + facing_direction * DASH_DISTANCE
	
	# 5. 物理阻断体检测：只阻挡 anti_dash 组（Door 等），普通墙体允许穿透
	var space_state = get_world_2d().direct_space_state
	var exclude_rids: Array[RID] = [self.get_rid()]
	var anti_body_hit := false
	const MAX_ANTI_RAY_PIERCE := 24
	var pierce_iter := 0
	while pierce_iter < MAX_ANTI_RAY_PIERCE:
		pierce_iter += 1
		var rq = PhysicsRayQueryParameters2D.create(global_position, target_pos)
		rq.exclude = exclude_rids
		rq.collision_mask = 1
		var hit = space_state.intersect_ray(rq)
		if not hit:
			break
		var col = hit.collider
		if col and col.is_in_group("anti_dash"):
			anti_body_hit = true
			target_pos = hit.position - facing_direction * 8.0
			break
		# 不是 anti_dash：视为可穿透，加入排除列表继续向前找
		if col and col.has_method("get_rid"):
			exclude_rids.append(col.get_rid())
		else:
			break

	# 5. I/O 阻断墙检测（TileSet 自定义数据层 is_anti_dash）
	# 命中则夹到阻断墙边界前的最后安全点，但仍执行闪避（消耗带宽）
	var anti_triggered := false
	var dash_vec: Vector2 = target_pos - global_position
	var dash_dist: float = dash_vec.length()
	var dash_dir: Vector2 = dash_vec.normalized() if dash_dist > 0.001 else facing_direction
	var steps: int = int(ceil(dash_dist / 4.0))
	steps = clamp(steps, 1, 32)
	var last_safe_pos: Vector2 = global_position
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var sample_pos := global_position + dash_dir * (dash_dist * t)
		if check_anti_dash_wall(sample_pos):
			anti_triggered = true
			target_pos = last_safe_pos
			break
		last_safe_pos = sample_pos
	if anti_triggered:
		var am_err = get_node_or_null("/root/AudioManager")
		if am_err and am_err.has_method("play_sfx"):
			am_err.play_sfx("SystemError", 0.02)
		print("【系统警告】I/O 越界请求被底层防火墙拦截！")
		var world_err = get_tree().current_scene
		if world_err:
			var cam_err = world_err.get_node_or_null("Camera2D")
			if cam_err and cam_err.has_method("apply_shake"):
				cam_err.apply_shake(0.12)

	# 若命中 anti_dash 物理阻断体，也给同样的系统报错反馈（仍执行闪避到门前）
	if anti_body_hit and not anti_triggered:
		var am_err2 = get_node_or_null("/root/AudioManager")
		if am_err2 and am_err2.has_method("play_sfx"):
			am_err2.play_sfx("SystemError", 0.02)
		print("【系统警告】I/O 越界请求被底层防火墙拦截！")
		var world_err2 = get_tree().current_scene
		if world_err2:
			var cam_err2 = world_err2.get_node_or_null("Camera2D")
			if cam_err2 and cam_err2.has_method("apply_shake"):
				cam_err2.apply_shake(0.12)

	# 6. 落点安全检测（防卡墙）：若落点在任何实心图块内，则沿反方向缩短至最后一个空地
	if _is_solid_tile_at_world_pos(target_pos):
		var back_step := 2.0
		var max_back := int(ceil(DASH_DISTANCE / back_step)) + 2
		for _i in range(max_back):
			target_pos -= facing_direction * back_step
			if not _is_solid_tile_at_world_pos(target_pos):
				break
			# 防御：退回起点附近就停
			if target_pos.distance_to(global_position) <= 2.0:
				target_pos = global_position
				break

	var shape_query = PhysicsShapeQueryParameters2D.new()
	var shape = RectangleShape2D.new()
	
	# 把检测框缩小到 8x8，防止紧贴墙壁时因为擦边被拦下
	shape.size = Vector2(8, 8) 
	shape_query.shape = shape
	shape_query.exclude = [self.get_rid()]
	shape_query.collision_mask = 1 # 只检测物理实体墙（用于最终落点退让/兜底）
	
	# 4. 落点防卡死检测：只测最终落点，不管沿途！
	shape_query.transform = Transform2D(0, target_pos)
	var results = space_state.intersect_shape(shape_query, 1)
	
	# 5. 如果发现落点刚好卡在墙里，就沿着反方向一步步退出来
	while results.size() > 0:
		target_pos -= facing_direction * 2.0 # 每次往回退 2 个像素
		
		# 防御性编程：如果退回原点了，就停下（说明贴着一堵极其厚的墙）
		if target_pos.distance_to(global_position) <= 2.0:
			target_pos = global_position
			break
			
		shape_query.transform = Transform2D(0, target_pos)
		results = space_state.intersect_shape(shape_query, 1)
		
	# ==========================================
	# 【化身幽灵】
	# 在 Tween 移动期间，彻底关闭物理碰撞层！防止引擎乱推人！
	# ==========================================
	set_collision_layer_value(1, false)
	set_collision_mask_value(1, false)
	
	var original_god_mode = god_mode
	god_mode = true
	#if has_node("Sprite2D"): 
	#	$Sprite2D.modulate = Color.CYAN 
		
	var tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(self, "global_position", target_pos, 0.25).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	await tween.finished
	
	# ==========================================
	# 动画结束，恢复肉身碰撞！（帮你补上了这两句核心代码）
	# ==========================================
	set_collision_layer_value(1, true)
	set_collision_mask_value(1, true)
	
	# ===============================================
	# 位移结束，玩家可以开始走位，但无敌依然保留！
	# ===============================================
	is_dashing = false # 允许玩家操作了
	
	# 额外附赠 0.25 秒的“残像无敌帧”
	await get_tree().create_timer(0.25, false).timeout
	
	# ===============================================
	# 【核心修复】：终极状态机校验，绝对不会再搞错颜色
	# ===============================================
	if not is_dashing: # 确保在这 0.25 秒内，玩家没有再次按下闪避
		if is_cheat_god_mode or shield_timer_left > 0 or perfect_dodge_timer_left > 0:
			# 只要有任何一个“保护伞”在，就维持金色无敌状态
			god_mode = true
			if has_node("Sprite2D"):
				$Sprite2D.modulate = Color.GOLD
		else:
			# 所有保护伞都失效了，变回白色凡人
			god_mode = false
			if has_node("Sprite2D"):
				$Sprite2D.modulate = Color.WHITE

func enter_glitch_mud():
	current_speed = 30.0
	dash_cooldown = max_dash_cooldown
	is_in_poison = true
	if has_node("Sprite2D"): $Sprite2D.modulate = Color.PURPLE

func exit_glitch_mud():
	current_speed = base_speed
	is_in_poison = false
	poison_tick_timer = 0.0
	if has_node("Sprite2D"):
		$Sprite2D.modulate = Color.GOLD if god_mode else Color.WHITE

func fire_emp():
	# 资源检测
	if Global.player_energy < 5:
		print("【警告】高维能量不足，无法释放 EMP！")
		return

	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sfx"):
		am.play_sfx("EMPBlast", 0.03)
		
	Global.player_energy -= 5
	print("【武器】释放 EMP 逻辑震荡波！")
	
	draw_emp_circle() # 【新增】：呼叫画圈函数！
	# 震屏与闪烁特效（模拟电磁波爆发）
	var world = get_tree().current_scene
	if world:
		var cam = world.get_node_or_null("Camera2D")
		if cam and cam.has_method("apply_shake"):
			cam.apply_shake(0.3) # EMP 震屏（控制在 1.0 以内）
	if has_node("Sprite2D"):
		var flash = create_tween()
		flash.tween_property($Sprite2D, "modulate", Color.WHITE, 0.05)
		flash.tween_property($Sprite2D, "modulate", Color.GOLD if god_mode else Color.WHITE, 0.2)
		
	# 使用绝对坐标距离探测范围内的目标
	var emp_radius = 80.0
	
	# a. 扫描全场敌军
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy):
			# 只要你在我 80 像素的圆圈里，不管你穿不穿墙，都得死！
			if global_position.distance_to(enemy.global_position) <= emp_radius:
				if enemy.has_method("interrupt_aim"):
					enemy.interrupt_aim()
				if enemy.get("is_ghost"):
					enemy.explode()
					
	# b. 扫描全场子弹
	for bullet in get_tree().get_nodes_in_group("bullets"):
		if is_instance_valid(bullet) and bullet.get("shooter") != "player":
			if global_position.distance_to(bullet.global_position) <= emp_radius:
				var tween = create_tween()
				tween.tween_property(bullet, "scale", Vector2.ZERO, 0.1)
				tween.tween_callback(bullet.queue_free)

func draw_emp_circle():
	var emp_line = Line2D.new()
	var points = []
	var segments = 32
	var radius = 80.0 # 这里的 80.0 要和之前判定的圆半径一致
	
	# 使用离散点近似一个圆
	for i in range(segments + 1):
		var angle = i * PI * 2.0 / segments
		points.append(Vector2(cos(angle), sin(angle)) * radius)
		
	emp_line.points = points
	emp_line.width = 4.0
	emp_line.default_color = Color(0.2, 0.8, 1.0, 1.0) # 刺眼的赛博亮蓝
	emp_line.z_index = 10
	emp_line.global_position = global_position # 以自己为中心
	
	get_tree().current_scene.add_child(emp_line)
	
	# 极其动感的扩散消散动画
	emp_line.scale = Vector2(0.1, 0.1)
	var tween = create_tween()
	# 0.3秒内，圆圈瞬间扩张到最大，并且逐渐变透明
	tween.tween_property(emp_line, "scale", Vector2(1.0, 1.0), 0.3).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(emp_line, "default_color:a", 0.0, 0.3)
	tween.tween_callback(emp_line.queue_free)
	
# 危险扫描雷达（真实威胁检测）
func check_perfect_dodge() -> bool:
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsShapeQueryParameters2D.new()
	var circle = CircleShape2D.new()
	
	# 半径可以稍微缩小一点，比如 24，让判定更极限一点
	circle.radius = perfect_dash_radius_range
	query.shape = circle
	query.transform = global_transform
	query.exclude = [self.get_rid()]
	# ==========================================
	# 【核心修复】：强行开启 Area2D 检测！
	# 子弹和激光都是 Area2D，没有这两句，雷达就是瞎的！
	# ==========================================
	query.collide_with_areas = true
	query.collide_with_bodies = true

	var results = space_state.intersect_shape(query, 32)
	for res in results:
		var collider = res.collider
		
		# 情况 A：检测敌方子弹
		if collider.is_in_group("bullets") and collider.get("shooter") != "player":
			# 获取子弹当前的飞行方向 (bullet.gd 里有 direction 变量)
			var bullet_dir = collider.get("direction")
			if bullet_dir != null:
				# 计算子弹到玩家的方向
				var dir_to_player = (global_position - collider.global_position).normalized()
				
				# 利用向量点乘判断子弹是否在危险扇形区域内
				## 这里也是个完美闪避的参数，关于危险来源方向的判定，如果太容易触发，就调大一点
				if bullet_dir.dot(dir_to_player) > 0.3:
					return true
				else:
					pass
					
		# 情况 B：检测贴脸的敌人（例如幽灵）
		if collider is CharacterBody2D and collider.is_in_group("enemies"):
			# 【核心新增】：如果是正在蓄力红线的重装坦克，只要你在它判定圈内闪避，直接算完美闪避！白嫖算力！
			# 贴脸的重型坦克，任意闪避都能白嫖完美闪避
			if collider.get("is_aiming") == true:
				return true
			# 如果是幽灵，或者高速坦克直接撞过来，也算完美闪避
			var enemy_dir = collider.get("direction")
			if enemy_dir != null:
				var dir_to_player = (global_position - collider.global_position).normalized()
				if enemy_dir.dot(dir_to_player) > 0.0: # 只要敌人稍微朝着你的方向移动就算
					return true
			else:
				return true # 没有移动方向的敌人贴脸，直接算完美闪避
			
	return false
	
# 完美闪避的演出效果
func trigger_perfect_dodge_effects():
	print("【系统】极限反应！完美闪避触发！能量涌动！")
	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_sfx"):
		am.play_sfx("PerfectDodge", 0.03)
	
	# 【新增】：瞬间重置 I/O 带宽
	current_bandwidth = max_bandwidth
	print("【系统】时钟中断溢出！I/O 带宽已瞬间回满！")

	# ==========================================
	# 【新增】：激活 1 秒完美闪避无敌时间
	# ==========================================
	perfect_dodge_timer_left = 1.0
	god_mode = true
	if has_node("Sprite2D"): $Sprite2D.modulate = Color.GOLD

	# 演出 A：生成残影
	leave_afterimage()

	# 演出 B：完美闪避顿帧时中度震屏
	var world = get_tree().current_scene
	if world:
		var cam = world.get_node_or_null("Camera2D")
		if cam and cam.has_method("apply_shake"):
			cam.apply_shake(0.4)

	# 演出 C：短暂停止世界流动（Hit-Stop）
	get_tree().paused = true

	# 创建一个无视暂停的计时器，0.15 秒后恢复世界流转
	var unpause_timer = get_tree().create_timer(0.15, true, false, true)
	await unpause_timer.timeout
	get_tree().paused = false

# 残影的视觉演出
func leave_afterimage():
	if not has_node("Sprite2D"): return
	
	var ghost = Sprite2D.new()
	ghost.texture = $Sprite2D.texture
	ghost.hframes = $Sprite2D.hframes
	ghost.vframes = $Sprite2D.vframes
	ghost.frame = $Sprite2D.frame
	ghost.global_position = global_position
	ghost.rotation = rotation
	
	# 继承本体缩放
	ghost.scale = $Sprite2D.scale 
	
	ghost.modulate = Color(1.0, 0.8, 0.0, 0.7)
	# 保持与玩家相同或略高的渲染层级
	ghost.z_index = z_index + 1 
	# ==========================================
	# 【修复 C】：把残影加到当前房间(Room)里，而不是全局！
	# 这样只要你进了传送门，房间被摧毁，残影会跟着立刻灰飞烟灭。
	# ==========================================
	get_parent().add_child(ghost)
	
	var tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	
	# 【修复 D】：将 Tween 绑定在残影节点上。如果节点被提前销毁，动画自动安全停止，防止报错。
	tween.bind_node(ghost)
	
	var target_scale = $Sprite2D.scale * 1.5
	tween.tween_property(ghost, "scale", target_scale, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(ghost, "modulate:a", 0.0, 1.0)
	tween.tween_callback(ghost.queue_free)
