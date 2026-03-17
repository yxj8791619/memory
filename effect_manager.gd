extends Node

var rect_texture: Texture2D

func _ready() -> void:
	_init_rect_texture()

func _init_rect_texture() -> void:
	if rect_texture:
		return
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	rect_texture = ImageTexture.create_from_image(img)

func _add_to_world(node: Node2D) -> void:
	var world := get_tree().current_scene
	if world:
		world.add_child(node)
	else:
		add_child(node)

func _schedule_free_after(node: Node, time_sec: float) -> void:
	var timer := get_tree().create_timer(time_sec)
	timer.timeout.connect(func ():
		if is_instance_valid(node):
			node.queue_free()
	)

func create_explosion(pos: Vector2, color: Color) -> void:
	_init_rect_texture()

	var p := CPUParticles2D.new()
	p.position = pos
	p.texture = rect_texture
	p.modulate = color

	p.amount = 65
	p.lifetime = 0.6
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = true

	p.direction = Vector2(0, -1)
	p.spread = 360.0

	p.initial_velocity_min = 180.0
	p.initial_velocity_max = 320.0
	p.gravity = Vector2(0, 900.0)
	p.damping_min = 4.0
	p.damping_max = 8.0

	p.angle_min = -180.0
	p.angle_max = 180.0

	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6

	p.z_index = 8

	_add_to_world(p)
	_schedule_free_after(p, p.lifetime + 0.4)

func create_hit_spark(pos: Vector2, normal_dir: Vector2) -> void:
	_init_rect_texture()

	var dir := normal_dir.normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.UP

	var p := CPUParticles2D.new()
	p.position = pos
	p.texture = rect_texture
	p.modulate = Color(1.0, 0.9, 0.5, 1.0)

	p.amount = 6
	p.lifetime = 0.25
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = true

	p.direction = dir
	p.spread = 40.0

	p.initial_velocity_min = 220.0
	p.initial_velocity_max = 360.0
	p.gravity = Vector2(0, 600.0)
	p.damping_min = 5.0
	p.damping_max = 9.0

	p.angle_min = -30.0
	p.angle_max = 30.0

	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.0

	p.z_index = 9

	_add_to_world(p)
	_schedule_free_after(p, p.lifetime + 0.3)

func create_brick_shatter(pos: Vector2) -> void:
	_init_rect_texture()

	var p := CPUParticles2D.new()
	p.position = pos
	p.texture = rect_texture
	p.modulate = Color(0.7, 0.7, 0.7)

	p.amount = 45
	p.lifetime = 0.5
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = true

	p.direction = Vector2(0, -1)
	p.spread = 360.0

	p.initial_velocity_min = 80.0
	p.initial_velocity_max = 180.0
	p.gravity = Vector2(0, 200.0)
	p.damping_min = 2.0
	p.damping_max = 5.0

	p.angle_min = -180.0
	p.angle_max = 180.0

	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.2

	p.z_index = 8

	_add_to_world(p)
	_schedule_free_after(p, p.lifetime + 0.3)
