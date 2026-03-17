extends CharacterBody2D

var base_speed = 80.0
var current_dir = Vector2.ZERO

# 【街机手感核心 1】：预输入缓存
var next_dir = Vector2.ZERO 

# 【街机手感核心 2】：弯道吸附容差（像素）
const TURN_TOLERANCE = 5.0 

# 动画与状态变量
var mouth_open: float = 0.0
var is_mouth_closing: bool = false
var is_dead = false

# --- 机动资源：I/O 带宽 ---
var max_bandwidth = 100.0
var current_bandwidth = 100.0
var bandwidth_regen_rate = 10.0
var dash_cost = 30.0

func _ready():
	add_to_group("player")
	# 给主角稍微定个起步方向
	current_dir = Vector2.LEFT 
	next_dir = current_dir
	
	if has_node("ColorRect"):
		$ColorRect.hide()

# 【新增】：技能按键监听
func _input(event):
	if is_dead: return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			skill_pointer_overflow()
		elif event.keycode == KEY_L:
			skill_logic_deadlock()
		elif event.keycode == KEY_K:
			skill_spoofed_process()

func _process(delta):
	if is_dead: return

	# I/O 带宽自动恢复（GameManager 的 UI 会自动读取它）
	if current_bandwidth < max_bandwidth:
		current_bandwidth += bandwidth_regen_rate * delta
		if current_bandwidth > max_bandwidth:
			current_bandwidth = max_bandwidth

func _physics_process(delta):
	if is_dead: return
	
	# --- 嘴巴动画重绘 ---
	if current_dir != Vector2.ZERO and get_slide_collision_count() == 0:
		if is_mouth_closing:
			mouth_open -= delta * 8.0
			if mouth_open <= 0.0: is_mouth_closing = false
		else:
			mouth_open += delta * 8.0
			if mouth_open >= 1.0: is_mouth_closing = true
		queue_redraw()
	elif get_slide_collision_count() > 0:
		# 撞墙时停止嚼动
		mouth_open = 0.5 
		queue_redraw()

	# 1. 实时监听玩家的长按操作，随时存入“缓存大脑”
	var input_dir = Vector2.ZERO
	if Input.is_action_pressed("ui_up") or Input.is_key_pressed(KEY_W): input_dir = Vector2.UP
	elif Input.is_action_pressed("ui_down") or Input.is_key_pressed(KEY_S): input_dir = Vector2.DOWN
	elif Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A): input_dir = Vector2.LEFT
	elif Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D): input_dir = Vector2.RIGHT
	
	if input_dir != Vector2.ZERO:
		next_dir = input_dir

	# 2. 极速掉头特权：想往反方向走，随时允许，立刻执行！
	if next_dir == -current_dir and current_dir != Vector2.ZERO:
		current_dir = next_dir

	# 3. 街机核心：提前试图拐弯
	if next_dir != current_dir and next_dir != Vector2.ZERO:
		if try_corner_snap(next_dir):
			current_dir = next_dir

	# 4. 执行滑动
	velocity = current_dir * base_speed
	move_and_slide()

	if velocity != Vector2.ZERO:
		if has_node("Sprite2D"):
			$Sprite2D.rotation = velocity.angle() + PI / 2.0

# ==========================================
# 弯道吸附魔法引擎 (原汁原味的完美逻辑)
# ==========================================
func try_corner_snap_back(target_dir: Vector2) -> bool:
	var perfect_x = round(global_position.x / 4.0) * 4.0
	var perfect_y = round(global_position.y / 4.0) * 4.0
	var perfect_pos = Vector2(perfect_x, perfect_y)

	if target_dir.x != 0: 
		if abs(global_position.y - perfect_y) > TURN_TOLERANCE:
			return false 
		perfect_pos.x = global_position.x 
	else: 
		if abs(global_position.x - perfect_x) > TURN_TOLERANCE:
			return false 
		perfect_pos.y = global_position.y 

	var space_state = get_world_2d().direct_space_state
	var query = PhysicsShapeQueryParameters2D.new()
	var shape = RectangleShape2D.new()
	
	# 玩家是 15x15，用 14x14 探路
	shape.size = Vector2(14, 14) 
	query.shape = shape
	query.transform = Transform2D(0, perfect_pos + target_dir * 8.0) 
	query.exclude = [self.get_rid()]
	query.collision_mask = 1 

	var result = space_state.intersect_shape(query, 1)

	if result.is_empty():
		global_position = perfect_pos
		return true

	return false

# ==========================================
# 弯道吸附魔法引擎 (基于真实物理探测)
# ==========================================
func try_corner_snap(target_dir: Vector2) -> bool:
	# 1. 探测正前方：如果在当前位置直接转弯不会撞墙，直接允许转弯
	if not test_move(global_transform, target_dir * 2.0):
		return true

	# 2. 探测吸附：如果直接转会撞墙（卡缝隙），我们就往正交方向两边“摸索”
	var orth = Vector2(abs(target_dir.y), abs(target_dir.x))
	
	# 在 TURN_TOLERANCE 范围内，逐像素尝试平移寻找入口
	for step in range(1, int(TURN_TOLERANCE) + 1):
		for sign_dir in [1, -1]:
			var shift = orth * step * sign_dir
			var shifted_transform = global_transform.translated(shift)
			
			# 核心判断：如果把玩家平移这点距离后，转弯方向就不撞墙了...
			if not test_move(shifted_transform, target_dir * 2.0):
				# 并且平移过去的这个动作本身不会穿墙（防止隔山打牛）...
				if not test_move(global_transform, shift):
					# 成功找到通道中心！把玩家吸附对齐过去
					global_position += shift
					return true

	# 摸索了一圈还是撞墙，说明这就是个死胡同，拒绝转弯
	return false

# ==========================================
# 黑客技能库
# ==========================================

# ==========================================
# 技能 1：指针溢出 (穿墙闪现)
# ==========================================
func skill_pointer_overflow():
	# 改为消耗带宽，保持与坦克模式一致的机动资源体系
	if current_bandwidth < dash_cost:
		show_core_msg("[警告] I/O 带宽不足，跃迁指令被驳回！", "#FF0000")
		return
	current_bandwidth -= dash_cost
	show_core_msg("[C.O.R.E.] 内存地址越界。已越过物理屏障。", "#00FF00")

	# 【核心手感优化】：优先读取预输入方向 (next_dir)
	# 如果玩家正贴着墙并按着墙的方向，直接朝墙里闪现！
	var forward = next_dir if next_dir != Vector2.ZERO else (current_dir if current_dir != Vector2.ZERO else Vector2.LEFT)

	# 既然决定向这个方向闪现，强行把当前行进方向也扭过去，实现“穿墙并顺势拐弯”
	current_dir = forward

	var distances = [32.0, 24.0, 16.0]
	var flashed = false

	for d in distances:
		var target = global_position + forward * d

		# 防止飞出宇宙边界
		if target.x < 4 or target.x > 252 or target.y < 4 or target.y > 236:
			continue

		if not _is_wall(target):
			global_position = target
			flashed = true
			break

# 技能 2：逻辑死锁 (范围冻结)
func skill_logic_deadlock():
	if Global.player_energy < 15:
		show_core_msg("[警告] 能量不足以引发死锁！", "#FF0000")
		return
	Global.player_energy -= 15
	show_core_msg("[C.O.R.E.] 注入死循环代码。敌方线程已挂起。", "#00FFFF")
	
	draw_emp_circle(60.0, Color.DARK_GRAY)
	
	var ghosts = get_tree().get_nodes_in_group("enemies")
	for g in ghosts:
		if is_instance_valid(g) and global_position.distance_to(g.global_position) <= 60.0:
			if g.has_method("freeze"):
				var duration = 1.0 if g.get("current_type") == 2 else 3.0
				g.freeze(duration)

# 技能 3：伪造进程 (全息诱饵)
func skill_spoofed_process():
	if Global.player_energy < 20:
		show_core_msg("[警告] 能量不足以伪造进程！", "#FF0000")
		return
	if get_tree().get_nodes_in_group("decoys").size() > 0:
		return
		
	Global.player_energy -= 20
	show_core_msg("[C.O.R.E.] 蜜罐协议已部署。开始全网流量劫持。", "#FF00FF")
	
	var decoy = Area2D.new()
	decoy.add_to_group("decoys")
	
	var rect = ColorRect.new()
	rect.size = Vector2(8, 8)
	rect.position = Vector2(-4, -4)
	rect.color = Color(0, 1, 0, 0.6) 
	decoy.add_child(rect)
	
	var coll = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = Vector2(10, 10)
	coll.shape = shape
	decoy.add_child(coll)
	
	decoy.global_position = global_position
	get_tree().current_scene.add_child(decoy)
	
	var tw = create_tween().set_loops()
	tw.tween_property(rect, "modulate:a", 0.2, 0.3)
	tw.tween_property(rect, "modulate:a", 0.8, 0.3)
	
	get_tree().create_timer(5.0).timeout.connect(decoy.queue_free)
	
	decoy.body_entered.connect(func(body):
		if body.is_in_group("enemies"):
			if body.has_method("freeze"):
				body.freeze(1.0)
			decoy.queue_free()
	)

# ==========================================
# 辅助特效与重绘
# ==========================================

func _is_wall(pos: Vector2) -> bool:
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsShapeQueryParameters2D.new()
	var shape = RectangleShape2D.new()
	# 用 14x14 探测目标点，确保闪现过去后不会被卡死
	shape.size = Vector2(14, 14)
	query.shape = shape
	query.transform = Transform2D(0, pos)
	query.exclude = [self.get_rid()]
	query.collision_mask = 1
	var result = space_state.intersect_shape(query, 1)
	return result.size() > 0

func show_core_msg(text: String, color: String):
	var gm = get_tree().current_scene
	if gm and gm.has_method("show_core_message"):
		gm.show_core_message(text, color)

func draw_emp_circle(radius: float, c: Color):
	var emp_line = Line2D.new()
	var points = []
	for i in range(33):
		var angle = i * PI * 2.0 / 32
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	emp_line.points = points
	emp_line.width = 4.0
	emp_line.default_color = c
	emp_line.z_index = 10
	emp_line.global_position = global_position 
	get_tree().current_scene.add_child(emp_line)
	
	emp_line.scale = Vector2(0.1, 0.1)
	var tw = create_tween()
	tw.tween_property(emp_line, "scale", Vector2(1.0, 1.0), 0.3).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(emp_line, "default_color:a", 0.0, 0.3)
	tw.tween_callback(emp_line.queue_free)

func _draw():
	var radius = 7.0 
	var center = Vector2.ZERO
	var angle_offset = current_dir.angle() if current_dir != Vector2.ZERO else PI
	var mouth_angle = mouth_open * (PI / 4.0) 
	
	var points = PackedVector2Array()
	points.append(center)
	for i in range(32):
		var t = float(i) / 31.0
		var a = angle_offset + mouth_angle + t * (2.0 * PI - 2.0 * mouth_angle)
		points.append(center + Vector2(cos(a), sin(a)) * radius)
		
	draw_polygon(points, PackedColorArray([Color.YELLOW]))

func die():
	if is_dead: return
	is_dead = true
	print("【系统宕机】主角被病毒吞噬！")
	
	var tween = create_tween()
	tween.tween_property(self, "scale", Vector2.ZERO, 0.5)
	tween.tween_property(self, "rotation", PI * 4, 0.5)
	tween.tween_callback(func():
		var gm = get_tree().current_scene
		if gm and gm.has_method("show_core_message"):
			gm.show_core_message("[致命错误] 逻辑崩溃。必须重启系统...", "#FF0000")
	)
