extends Camera2D

# ==========================================
# 屏幕震动（Screen Shake）—— 基于 Trauma 的果汁感系统
# ==========================================
# trauma：创伤值，范围 0.0～1.0。外部通过 apply_shake(amount) 累加。
# 震动强度由 trauma 的平方决定，使衰减时更平滑、爆发时更有冲击感。

var trauma: float = 0.0
## 每秒衰减的 trauma 量，越大恢复越快
var trauma_decay_rate: float = 1.2
## 最大震动像素范围（单轴），实际偏移 = trauma² * max_offset * 随机
var max_offset: float = 16.0

## 对外接口：将 amount 累加到 trauma，用于受伤、开火、技能等触发震屏
func apply_shake(amount: float) -> void:
	trauma += amount
	trauma = clampf(trauma, 0.0, 1.0)

func _process(delta: float) -> void:
	# 非线性衰减：trauma 随时间平滑减小
	if trauma > 0.0:
		trauma -= trauma_decay_rate * delta
		if trauma < 0.0:
			trauma = 0.0

	# 实际震动强度 = trauma²，使高 trauma 时更猛、低 trauma 时迅速变柔和
	var strength: float = trauma * trauma
	if strength <= 0.0:
		offset = Vector2.ZERO
		return

	var shake_range: float = strength * max_offset
	offset = Vector2(
		randf_range(-shake_range, shake_range),
		randf_range(-shake_range, shake_range)
	)
