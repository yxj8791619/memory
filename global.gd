extends Node

# 剧情/引导与 UI 解锁
var can_spawn_ghost = false  # 暂时关闭幽灵变异
var ui_compute_unlocked = false  # 算力 UI 是否解锁
var ui_bandwidth_unlocked = false  # 带宽 UI 是否解锁

# Meta 叙事：核心记忆碎片收集记录
# 格式：{ "MF_001": {"collected": true, "text": "..."} }
var collected_memory_fragments: Dictionary = {}

func mark_memory_fragment_collected(fragment_id: String, text: String = "") -> void:
	if fragment_id.strip_edges() == "":
		return
	collected_memory_fragments[fragment_id] = {
		"collected": true,
		"text": text,
	}

# 玩家的跨局资产
var player_hp = 100
var player_max_hp = 100
var player_energy = 999
var current_weapon_level = 0 # 0=初始, 1=快射速, 2=双发, 3=碎铁

# 重置游戏（彻底 Game Over 时调用）
func reset_game():
	player_hp = player_max_hp
	player_energy = 0
	current_weapon_level = 0
