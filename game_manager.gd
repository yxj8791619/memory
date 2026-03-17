extends Node2D

# 留给编辑器拖拽图纸的插槽
@export var fragment_scene: PackedScene
@export var tank_level_scene: PackedScene
@export var pacman_level_scene: PackedScene
@export var power_pill_scene: PackedScene 
@export var ghost_scene: PackedScene # 吃豆人幽灵场景插槽
@export var tank_rooms: Array[PackedScene]
@export var portal_scene: PackedScene

var current_level_node = null
var current_room_index = 0 # 【新增】：记录当前打到第几个房间了
var is_transitioning = false # 关卡切换锁，防止并发加载
# 记录总共有多少个碎片，以及吃掉了多少个
var total_fragments = 0
var collected_fragments = 0

@export var enemy_scene: PackedScene

# ==========================================
# UI 监控器链接
# ==========================================
@onready var mode_label = $UIManager/ColorRect/VBoxContainer/ModeLabel
@onready var progress_label = $UIManager/ColorRect/VBoxContainer/ProgressLabel
@onready var life_label = $UIManager/ColorRect/VBoxContainer/LifeLabel
@onready var compute_and_bandwidth_label = $UIManager/ColorRect/VBoxContainer/ComputeAndBandwidthLabel
@onready var enemy_label = $UIManager/ColorRect/VBoxContainer/EnemyLabel
@onready var core_visual = $UIManager/ColorRect/VBoxContainer/CoreVisual
@onready var core_text = $UIManager/ColorRect/VBoxContainer/CoreText

var core_visual_tween: Tween
var core_text_tween: Tween

var max_enemies_on_screen = 4 # 同屏最大病毒数
var total_enemies_to_spawn = 20 # 本关总病毒数
var enemies_killed = 0
var target_kills_for_survival = 20 # ⚠️为了你方便测试，先设成 2 杀！测试爽了再改成 20 杀！
var survival_phase_active = false
var spawn_timer = 0.0
var spawn_interval = 3.0 # 每 3 秒尝试刷一次


func _ready():
	# 游戏刚开始，初始化 UI
	
	mode_label.text = "[系统]: 战斗模式"
	progress_label.text = "FRAGMENTS: N/A"
	
	# 初始化第一个房间（异步流程，房间 1 含剧情终端引导）
	current_room_index = 0

	# 第一关战斗音乐：在最早时机强制切换，避免主菜单底噪残留
	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_bgm"):
		am.play_bgm("Level1CombatMusic")
	await load_current_room()
	
	# 非房间 1 时仍用 C.O.R.E. 开机自检
	if current_room_index != 0:
		show_core_message("系统开机自检完成。逻辑核心已挂载。\n等待执行清理协议...", "#00FFFF")

# 【核心新增】：根据当前进度，加载对应的房间和剧本
func load_current_room() -> void:
	if current_room_index >= tank_rooms.size():
		print("【系统报错】所有房间已通关，但未触发绝境？")
		return

	# 关卡 BGM（若未配置 AudioManager 则跳过）
	var am = get_node_or_null("/root/AudioManager")
	if am and am.has_method("play_bgm"):
		if current_room_index == 0:
			am.play_bgm("Level1CombatMusic")
		else:
			am.play_bgm("CombatMusicBackup1")
		
	# 1. 物理挂载新场景
	await load_level(tank_rooms[current_room_index])
	
	# 2. 重置本房间的击杀数据
	enemies_killed = 0
	survival_phase_active = false
	
	# 3. 剧本分发器 (Phase State Machine)
	match current_room_index:
		0: # 房间 1：外围引导扇区（新手引导 + 剧情终端）
			total_enemies_to_spawn = 0
			target_kills_for_survival = 5
			spawn_interval = 3.0
			# 剧情：开机引导（若未配置 StoryTerminal 则跳过）
			var terminal = get_node_or_null("/root/StoryTerminal")
			if terminal and terminal.has_method("play_dialog"):
				terminal.play_dialog("[C.O.R.E.]: 系统开机自检完成。我们已进入外围引导扇区。\n尝试使用 [W/A/S/D] 移动，按 [J] 键发射基础指令清理冗余数据。")
				await terminal.dialog_finished
			await get_tree().create_timer(3.0).timeout
			# 刷出一只固定掉落的普通坦克（算力道具）
			_spawn_room1_guide_enemy()
		1: # 房间 2：碎片乱码区
			total_enemies_to_spawn = 8
			target_kills_for_survival = 8
			spawn_interval = 2.5
			show_core_message("前方存在内存泄漏。\n按空格键跃迁跨越，注意你的 I/O 带宽。", "#FF00FF") # 紫色警告
		2: # 房间 3：加密隔离区
			total_enemies_to_spawn = 10
			target_kills_for_survival = 10
			spawn_interval = 2.0
			show_core_message("遭遇重度加密锁块。\n建议消耗算力释放 EMP(L键) 或 高维射线(K键)。", "#FFA500") # 橙色警告
		3: # 房间 4：核心感染区
			total_enemies_to_spawn = 15
			target_kills_for_survival = 15 # 杀够15只触发绝境
			spawn_interval = 1.5
			show_core_message("核心区已突破。若被重装锁定，\n在爆发前瞬间跃迁，可引发时钟中断(弹反)！", "#FF0000") # 红色极度危险

# 【核心功能】：拔掉旧卡带，插入新卡带！
func load_level(level_scene: PackedScene):
	# 0. 防止传送门瞬间多次触发，造成场景叠加
	if is_transitioning:
		return
	is_transitioning = true
	
	# 1. 如果当前有卡带在运行，拔掉销毁它
	if current_level_node != null:
		current_level_node.queue_free()
		
	# 2. 彻底清场：清理所有“偷渡”在根节点的投射物和残留敌人
	for b in get_tree().get_nodes_in_group("bullets"):
		if is_instance_valid(b): b.queue_free()
	for p in get_tree().get_nodes_in_group("cleanup_projectiles"):
		if is_instance_valid(p): p.queue_free()
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e): e.queue_free() # 兜底防止孤儿敌人
		
	# 额外提醒：如果有激光(laser)或拖尾(trail)，请确保它们所在的脚本 _ready 中也加入了对应的 group（如 bullets 或特效专属 group），或者在这里一并寻找销毁。

	# 3. 等待两帧，确保物理引擎将旧节点及其碰撞体彻底从内存中抹除
	await get_tree().process_frame 
	await get_tree().process_frame
		
	# 4. 插入新卡带
	if level_scene != null:
		current_level_node = level_scene.instantiate()

		# ==========================================
		# 【新增】：如果是坦克关卡，专属注入坦克背景图
		# ==========================================
		if level_scene in tank_rooms:
			var bg_rect := TextureRect.new()
			bg_rect.name = "TankLevelBackground"
			var bg_tex: Texture2D = null
			if ResourceLoader.exists("res://assets/images/ui/tankLevelBackground.webp"):
				bg_tex = load("res://assets/images/ui/tankLevelBackground.webp")
			bg_rect.texture = bg_tex
			bg_rect.stretch_mode = TextureRect.STRETCH_TILE
			
			# 【关键修复 1】：必须在代码里强制开启材质的重复（Repeat），否则无法平铺，只会画在屏幕外！
			bg_rect.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED 
			
			bg_rect.size = Vector2(2000, 2000)
			bg_rect.position = Vector2(-500, -500)
			bg_rect.z_index = -100 # 强制在迷宫的最底层
			bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

			current_level_node.add_child(bg_rect)
			current_level_node.move_child(bg_rect, 0) # 确保是场景树的第一个节点
			
			# 【关键修复 2】：动态销毁场景原本自带的灰色 ColorRect，防止它遮挡 -100 层级的背景图！
			var old_bg = current_level_node.get_node_or_null("ColorRect")
			if old_bg:
				old_bg.queue_free()
		# ==========================================

		add_child(current_level_node)
		move_child(current_level_node, 0)
		print("【系统】新关卡加载完毕！物理空间已重置。")

	# 5. 解锁
	is_transitioning = false

func transform_to_pacman():
	if current_level_node == null: return
	print("【系统】捕捉当前物理空间坐标... 空间折叠开始！")
	
	var tank_map = current_level_node.get_node_or_null("TileMapLayer") 
	if tank_map == null: return
	var wall_cells = tank_map.get_used_cells() 
	
	# 【修复】：提取老巢(MBR)的坐标范围，设为禁区，避免在里面刷豆子！
	var core_cells = []
	var mbr_core = current_level_node.get_node_or_null("MBR_Core")
	if mbr_core:
		var center_cell = tank_map.local_to_map(mbr_core.global_position)
		# 将老巢中心及周围一圈的网格都标记为禁区
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				core_cells.append(center_cell + Vector2i(dx, dy))
	
	# 1. 记住老坦克的遗愿坐标
	var old_player = current_level_node.get_node_or_null("PlayerTank")
	var soul_position = old_player.global_position if old_player else Vector2(170, 120)
	
	# ==========================================
	# 提取敌人数据，准备转换为幽灵
	# ==========================================
	var surviving_enemies = get_tree().get_nodes_in_group("enemies")
	var ghost_spawns = [] 
	
	for e in surviving_enemies:
		var g_type = 0 # 默认红幽灵
		if e.get("current_type") != null:
			var t_type = e.get("current_type")
			if t_type == 1: g_type = 1 # 高速 -> 粉幽灵
			elif t_type == 2: g_type = 2 # 重装 -> 乱码幽灵
		ghost_spawns.append({"type": g_type, "pos": e.global_position})
		
	# 拔出坦克卡带，插入吃豆人卡带
	current_level_node.queue_free()
	await get_tree().process_frame 
	
	current_level_node = pacman_level_scene.instantiate()
	add_child(current_level_node)
	move_child(current_level_node, 0)
	
	# 2. 转移玩家灵魂
	var new_player = current_level_node.get_node_or_null("PlayerPacman")
	if new_player:
		new_player.global_position = soul_position
		
	# ==========================================
	# 先获取吃豆人地图，再生成幽灵
	# ==========================================
	var pacman_map = current_level_node.get_node_or_null("NeonMaze")
	
	if ghost_scene and pacman_map:
		for spawn_info in ghost_spawns:
			var new_ghost = ghost_scene.instantiate()
			new_ghost.current_type = spawn_info["type"]
			
			var map_coord = pacman_map.local_to_map(spawn_info["pos"])
			if pacman_map.get_cell_source_id(map_coord) != -1:
				for offset in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
					if pacman_map.get_cell_source_id(map_coord + offset) == -1:
						map_coord += offset
						break 
						
			new_ghost.global_position = pacman_map.map_to_local(map_coord)
			current_level_node.add_child(new_ghost)

	# ==========================================
	# 3. 铺设墙壁与黄豆
	# ==========================================
	if pacman_map:
		for cell in wall_cells:
			pacman_map.set_cell(cell, 0, Vector2i(0, 0))
			
		# 把老巢的禁区传给铺豆子算法
		spawn_pacman_dots(wall_cells, pacman_map, core_cells)

# ==========================================
# 辅助机能：智能铺豆子算法 (加入了漫水填充寻路，100%防死角)
# ==========================================
func spawn_pacman_dots(wall_cells: Array[Vector2i], tile_map: Node2D, core_cells: Array = []):
	var cell_size = 8 
	var cols = 256 / 8  
	var rows = 240 / 8  
	
	# 1. 获取玩家灵魂转移后的准确位置，作为算法的起始坐标
	var start_cell = Vector2i(170 / 8, 120 / 8) # 默认备用值
	var player_node = current_level_node.get_node_or_null("PlayerPacman")
	if player_node:
		start_cell = tile_map.local_to_map(player_node.global_position)
		
	# 2. 核心大招：漫水填充算法 (Flood Fill) —— 像水流一样，只在连通的地方放豆子！
	var valid_cells = []
	var queue = [start_cell]
	var visited = {}
	visited[start_cell] = true
	
	var dirs = [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
	
	while queue.size() > 0:
		var current = queue.pop_front()
		
		# 防止扫出地图外
		if current.x < 0 or current.x >= cols or current.y < 0 or current.y >= rows:
			continue
			
		# 如果是空地，且不是老巢禁区，才加入有效豆子列表
		if not wall_cells.has(current) and not core_cells.has(current):
			valid_cells.append(current)
			
			# 向东南西北四个方向流水探测
			for d in dirs:
				var neighbor = current + d
				if not visited.has(neighbor):
					visited[neighbor] = true
					queue.append(neighbor)
					
	# 经过漫水算法，现在的 valid_cells 绝对 100% 是玩家能走过去吃到的！
	valid_cells.shuffle()
	var power_pill_cells = valid_cells.slice(0, 4)
	
	total_fragments = valid_cells.size()
	collected_fragments = 0
	
	for cell in valid_cells:
		var area = Area2D.new()
		area.add_to_group("pacman_dots")
		
		var coll = CollisionShape2D.new()
		var shape = RectangleShape2D.new()
		shape.size = Vector2(24, 24)
		coll.shape = shape
		area.add_child(coll)
		
		var is_power_pill = power_pill_cells.has(cell)
		var dot = ColorRect.new()
		dot.color = Color.YELLOW
		if is_power_pill:
			dot.size = Vector2(6, 6)
			dot.position = Vector2(-3, -3)
			var tw = create_tween().set_loops()
			tw.tween_property(dot, "modulate:a", 0.3, 0.2)
			tw.tween_property(dot, "modulate:a", 1.0, 0.2)
		else:
			dot.size = Vector2(2, 2)
			dot.position = Vector2(-1, -1)
			dot.color = Color(1.0, 1.0, 0.6)
			
		area.add_child(dot)
		area.global_position = Vector2(cell.x * cell_size, cell.y * cell_size) + Vector2(4, 4) 
		current_level_node.add_child(area)
		area.set_meta("is_collected", false)
		area.body_entered.connect(func(body):
			if body.name == "PlayerPacman":
				# 【核心修复】：如果已经吃过了，直接 return，绝不触发第二次！
				if area.get_meta("is_collected"): return
				area.set_meta("is_collected", true)
				
				var coll_shape = area.get_node_or_null("CollisionShape2D")
				if coll_shape: coll_shape.set_deferred("disabled", true)
				
				collected_fragments += 1
				update_progress_ui()
				if is_power_pill:
					activate_power_mode()
				if collected_fragments >= total_fragments:
					show_core_message("[系统提示] 碎片重组完毕。前往下一扇区的数据总线已开启。", "#00FF00")
					spawn_ending_portal(body.global_position)
				
				# 【动画修复】：延长至 0.25秒，使用 BACK 和 EASE_IN，营造真实的“吸力”感
				var tw = create_tween()
				tw.tween_property(area, "global_position", body.global_position, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
				tw.parallel().tween_property(area, "scale", Vector2.ZERO, 0.25)
				tw.tween_callback(area.queue_free) 
		)

# 吃豆人关卡吃满碎片后生成「真结局」传送门（红色、放大，踩入后进入蓝屏）
func spawn_ending_portal(near_position: Vector2) -> void:
	if portal_scene == null or current_level_node == null:
		return
	var portal = portal_scene.instantiate()
	# 放在玩家附近略偏上，方便走进去
	portal.global_position = near_position + Vector2(0, -24)
	portal.modulate = Color.RED
	portal.scale = Vector2(2, 2)
	portal.set_meta("is_ending_portal", true)
	current_level_node.add_child(portal)

# 【新增】：进入反杀模式！
func activate_power_mode():
	show_core_message("[C.O.R.E.] 警告：底层防火墙被篡改！\n幽灵协议陷入[脆弱]状态。立刻执行反向吞噬！", "#FF00FF") # 紫色警告
	var ghosts = get_tree().get_nodes_in_group("enemies")
	for g in ghosts:
		if g.has_method("become_scared"):
			g.become_scared(8.0) # 无敌 8 秒

# ==========================================
# [C.O.R.E.] 系统文本播报与视觉表现
# ==========================================
func show_core_message(text_content: String, color_hex: String = "#00FFFF"):
	if core_text == null or core_visual == null:
		return
	
	if core_text_tween:
		core_text_tween.kill()
		core_text_tween = null
	if core_visual_tween:
		core_visual_tween.kill()
		core_visual_tween = null
	
	core_text.bbcode_enabled = true
	
	# 分离标题和正文
	var title = "[color=#00FFFF]> C.O.R.E. TERMINAL _[/color]\n\n"
	var content = "[indent][color=%s]%s[/color][/indent]" % [color_hex, text_content]
	core_text.text = title + content
	
	# 【核心修复】：标题字符数(含换行)精确为 23 个。我们从第 23 个字符开始打字机效果！
	core_text.visible_characters = 23 
	var total_chars = core_text.get_total_character_count()
	
	var duration: float = max(0.2, float(text_content.length()) * 0.05)
	core_text_tween = create_tween()
	# 动画只控制 23 到 总字符数
	core_text_tween.tween_property(core_text, "visible_characters", total_chars, duration)
	
	var tech_blue: Color = Color(0.0, 0.4, 0.8, 1.0) 
	var bright_cyan: Color = Color(0.0, 1.0, 1.0, 1.0)
	core_visual.modulate = bright_cyan
	core_visual_tween = create_tween().set_loops()
	core_visual_tween.tween_property(core_visual, "modulate", tech_blue, 0.08)
	core_visual_tween.tween_property(core_visual, "modulate", bright_cyan, 0.08)
	
	await core_text_tween.finished
	
	if core_visual == null: return
	if core_visual_tween: core_visual_tween.kill()
	
	core_visual.modulate = bright_cyan
	core_visual_tween = create_tween().set_loops()
	core_visual_tween.tween_property(core_visual, "modulate:a", 0.7, 1.0)
	core_visual_tween.tween_property(core_visual, "modulate:a", 1.0, 1.0)

func _process(delta):
	# 每帧刷新 UI 数据
	update_ui()
	# 如果吃豆人模式开启了，停止刷怪！（你肯定不想在逃跑时前面突然刷个坦克）
	if collected_fragments > 0 or $UIManager/ColorRect/VBoxContainer/ModeLabel.text.contains("GLITCH"):
		return 

	if total_enemies_to_spawn > 0:
		spawn_timer -= delta
		if spawn_timer <= 0:
			spawn_timer = spawn_interval # 重置计时器
			
			# 清点场上现存的红坦克数量
			var current_enemies = get_tree().get_nodes_in_group("enemies").size()
			if current_enemies < max_enemies_on_screen:
				spawn_enemy()

# 第一关引导：刷出一只固定掉落的普通坦克（算力道具）
func _spawn_room1_guide_enemy() -> void:
	if enemy_scene == null or current_level_node == null:
		return
	var points = get_tree().get_nodes_in_group("spawn_points")
	if points.is_empty():
		return
	var sp = points.pick_random()
	var e = enemy_scene.instantiate()
	e.global_position = sp.global_position
	e.set_meta("force_normal", true)  # _ready 里会设为普通且 is_gold=false
	current_level_node.add_child(e)
	e.is_gold = true  # 第一只固定掉算力道具
	if e.has_method("update_appearance"):
		e.update_appearance()
	print("【系统】引导目标已部署：击毁后可获取算力模块。")

# 敌人生成逻辑
func spawn_enemy():
	if enemy_scene == null: return
	
	# 从刚才设置的三个出生点里随机挑一个
	var points = get_tree().get_nodes_in_group("spawn_points")
	if points.is_empty(): return
	var sp = points.pick_random()
	
	var e = enemy_scene.instantiate()
	e.global_position = sp.global_position
	# 房间 1：前 5 只强制为普通坦克（在敌人 _ready 里根据 meta 生效）
	if current_room_index == 0:
		e.set_meta("force_normal", true)
	current_level_node.add_child(e)
	
	total_enemies_to_spawn -= 1
	print("【警告】侦测到新病毒注入！剩余感染源: ", total_enemies_to_spawn)


func update_progress_ui():
	var percent = 0
	if total_fragments > 0:
		percent = int((float(collected_fragments) / total_fragments) * 100)
	# 【核心修复】：无论如何，UI 显示最高只能是 100%
	percent = min(percent, 100)
	progress_label.text = "CLEANING: " + str(percent) + "%"

# 在整个地图上生成碎片
func spawn_fragments():
	var tilemap = $TankLevel/TileMapLayer
	# 获取当前迷宫的“使用范围”（它会自动框出你画了地图的矩形区域）
	var used_rect = tilemap.get_used_rect()
	
	# 像扫雷一样，逐个格子扫描
	for x in range(used_rect.position.x, used_rect.end.x):
		for y in range(used_rect.position.y, used_rect.end.y):
			var cell_pos = Vector2i(x, y)
			
			# 核心判断：如果这个格子里什么图块都没有（既不是灰砖也不是白铁）
			if tilemap.get_cell_source_id(cell_pos) == -1:
				# 制造一个碎片
				var frag = fragment_scene.instantiate()
				# map_to_local 是一句神级代码：把网格坐标转换成画面里的真实坐标！
				frag.global_position = tilemap.map_to_local(cell_pos)
				# 把它放到世界里
				current_level_node.add_child(frag)
				# 计数器加一
				total_fragments += 1
				
	print("【系统】全图扫描完毕，共生成 ", total_fragments, " 个待清理碎片！")

# 碎片收集与计分接口
func collect_fragment():
	collected_fragments += 1
	print("【清理进度】 ", collected_fragments, " / ", total_fragments)
	update_progress_ui()
	
	# 如果全部吃完了...
	if collected_fragments >= total_fragments:
		print("【系统通告】警告解除！所有冗余数据已彻底清空！过关大门即将开启！")
		# 以后这里就会呼叫下一关的逻辑
		
# ==========================================
# 卡肉顿帧（Hit-Stop）：通过全局时间缩放增强打击感
# ==========================================
# time_scale：顿帧期间的时间流速，如 0.05 表示近乎静止
# duration：顿帧持续时长（秒），使用【真实时间】计时，不受 time_scale 影响
# 逻辑：先压低流速 → 用“不受缩放影响”的计时器等待 duration → 恢复流速，确保每次都能正确恢复
func hit_stop(time_scale: float = 0.05, duration: float = 0.05):
	# 1. 压低全局时间流速，营造卡肉感
	Engine.time_scale = time_scale

	# 2. 定时器在缩放后的时间下运行，duration 为“游戏内秒数”；用 process_in_tree_when_paused=true 确保暂停时也能恢复
	await get_tree().create_timer(duration, true, false, true).timeout

	# 3. 恢复正常时间流速，防止影响后续逻辑
	Engine.time_scale = 1.0
	
# 【开发者后门】监听全局快捷键
func _input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		# 当按下 P 键时，瞬间执行跨界转换！
		if event.keycode == KEY_P:
			transform_to_pacman()

		# 当按下 O 键时，直接空降最后一个房间的绝境阶段！
		if event.keycode == KEY_O:
			print("【开发者后门】跳过流程，直接空降核心感染区绝境阶段！")
			# 1. 强制设定为最后一个房间
			current_room_index = tank_rooms.size() - 1
			# 2. 加载房间
			load_current_room()
			# 3. 极其重要：因为 load_level 里面有 await，我们需要在这里等两帧，确保新地图的 TileMapLayer 已经被添加到场景树中
			await get_tree().process_frame
			await get_tree().process_frame
			# 4. 直接触发绝境，刷出无敌坦克和能量豆
			trigger_survival_phase()
			
# ==========================================
# 动态 UI 刷新系统
# ==========================================
# ==========================================
# 动态 UI 刷新系统
# ==========================================
func update_ui():
	# 确保节点存在
	if life_label and compute_and_bandwidth_label and enemy_label:
		# 1. 刷新生命值
		life_label.text = "系统完整度: " + str(Global.player_hp) + "%"

		# 2. 刷新双资源（未解锁时显示 [未挂载]）
		var compute_text := "算力: [未挂载]" if not Global.ui_compute_unlocked else ("算力: %d" % Global.player_energy)
		var bw_text := "带宽: [未挂载]"
		if Global.ui_bandwidth_unlocked:
			var player = get_tree().get_first_node_in_group("player")
			if player and "current_bandwidth" in player:
				bw_text = "带宽: %s" % str(int(player.current_bandwidth))
			else:
				bw_text = "带宽: N/A"
		compute_and_bandwidth_label.text = compute_text + "\n" + bw_text

		# 3. 剩余威胁：暂时隐藏（当前口径未统一，避免误导）
		enemy_label.visible = false

# 拾取道具回调（第一关：首次拾取算力后解锁算力 UI 并刷出剩余 4 只怪）
func on_item_collected() -> void:
	if current_room_index != 0:
		return
	if Global.ui_compute_unlocked:
		return
	Global.ui_compute_unlocked = true
	var terminal = get_node_or_null("/root/StoryTerminal")
	if terminal and terminal.has_method("play_dialog"):
		terminal.play_dialog("[C.O.R.E.]: 侦测到数据碎片。算力模块已激活。\n你可以按 [K] 键消耗算力释放高维射线，穿透并擦除目标。")
		await terminal.dialog_finished
	total_enemies_to_spawn = 4

# 监听击杀，触发绝境阶段
func on_enemy_killed() -> void:
	enemies_killed += 1
	print("【系统】当前清理进度：", enemies_killed, "/", target_kills_for_survival)
	
	if enemies_killed >= target_kills_for_survival and not survival_phase_active:
		survival_phase_active = true
		# 第一关达成 5 杀：先解锁带宽剧情，再生成传送门
		if current_room_index == 0:
			Global.ui_bandwidth_unlocked = true
			var terminal = get_node_or_null("/root/StoryTerminal")
			if terminal and terminal.has_method("play_dialog"):
				terminal.play_dialog("[C.O.R.E.]: 当前区块清理完毕，数据总线已暴露。\nI/O 带宽已解锁，你可以按 [空格键] 消耗带宽进行短距离物理跃迁(闪避)。")
				await terminal.dialog_finished
			spawn_portal()
			return
		# 判断：如果这是最后一个房间，触发绝境吃豆人
		if current_room_index == tank_rooms.size() - 1:
			trigger_survival_phase()
		else:
			# 否则，生成下个房间的传送门
			spawn_portal()

# 生成传送门的函数
func spawn_portal():
	if portal_scene == null or current_level_node == null: return
	
	show_core_message("当前扇区已净空。\n数据总线传送点已激活，前往下一区域。", "#00FF00")
	
	var portal = portal_scene.instantiate()
	
	# 你可以在地图里放一个叫 "PortalSpawn" 的 Marker2D 来指定传送门位置
	var spawn_marker = current_level_node.get_node_or_null("PortalSpawn")
	if spawn_marker:
		portal.global_position = spawn_marker.global_position
	else:
		# 如果没放 Marker，就默认刷在地图靠上的中心位置
		portal.global_position = Vector2(128, 40) 

	# 房间 1：传送门位置强制为 (120, 120)
	if current_room_index == 0:
		portal.global_position = Vector2(130, 120)
		
	current_level_node.add_child(portal)

# 玩家踩到传送门后，由 portal.gd 呼叫此函数
func go_to_next_room():
	if is_transitioning: return # 防止疯狂连踩
	print("【系统】开始折叠空间，注入下一扇区...")
	
	# 可以加一个全屏白光的转场动画（这里省略详细的 Tween 代码）
	
	current_room_index += 1
	load_current_room() # 加载下一个房间

# ==========================================
# 绝境演出：无敌敌人与高维能量豆
# ==========================================
func trigger_survival_phase():
	survival_phase_active = true
	print("【严重警告】底层防火墙激怒！无敌守卫已部署！")
	
	# 停止普通刷怪
	total_enemies_to_spawn = 0
	# 让全场只剩下你和 3 只无敌死神，压迫感拉满！
	# ==========================================
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	var tilemap = current_level_node.get_node_or_null("TileMapLayer")
	if not tilemap: return
	
	# 2. 像扫雷一样找出所有空地
	var empty_cells = []
	var used_rect = tilemap.get_used_rect()
	for x in range(used_rect.position.x, used_rect.end.x):
		for y in range(used_rect.position.y, used_rect.end.y):
			# -1 代表这个格子里没有墙壁
			if tilemap.get_cell_source_id(Vector2i(x, y)) == -1:
				empty_cells.append(tilemap.map_to_local(Vector2i(x, y)))
				
	empty_cells.shuffle() # 把空地坐标打乱
	if empty_cells.size() < 4: return
	
	# 3. 生成 3 个无敌坦克 (普通、高速、重装各一个)
	var types = [0, 1, 2] 
	var speeds = [50.0, 90.0, 35.0] # 分别对应普通、高速、重装的速度
	
	for i in range(3):
		var e = enemy_scene.instantiate()
		e.global_position = empty_cells[i]
		current_level_node.add_child(e)
		
		# 设置坦克类型与速度
		e.current_type = types[i]
		e.base_speed = speeds[i]
		e.is_invincible = true 
		
		if e.has_node("Sprite2D"):
			e.get_node("Sprite2D").modulate = Color.DARK_RED
	
	# 4. 【核心点】：刷出“唯一的生路”—— 异次元能量豆 (Power Pill)
	if power_pill_scene:
		var pill = power_pill_scene.instantiate()
		pill.global_position = empty_cells[3] # 放在第4个空地上
		pill.scale = Vector2(2.0, 2.0) # 强行放大2倍！在一堆坦克废墟里极其违和！
		current_level_node.add_child(pill)
	else:
		print("【报错】你忘记把 power_pill.tscn 拖到 GameManager 右边的插槽里了！")
