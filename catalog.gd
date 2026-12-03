extends RefCounted

const ITEMS := {
	"ore": {"name": "废金属", "icon": "◆", "category": "原材料", "color": Color("#e79e67")},
	"ingot": {"name": "废金属锭", "icon": "■", "category": "加工件", "color": Color("#d6ebee")},
	"blade": {"name": "废料刀", "icon": "╱", "category": "武器", "color": Color("#fff09e"),
		"damage": 20, "range": 1.5, "interval": 0.5, "attack_type": "melee"},
	"armor": {"name": "简易铁甲", "icon": "⬟", "category": "护甲", "color": Color("#c5a1d5"), "armor": 5},
	"crossbow": {"name": "复合弩", "icon": "弩", "category": "武器", "damage": 30, "range": 6, "interval": 1.2},
	"bolt": {"name": "弩矢", "icon": "↑", "category": "弹药"},
	"repair": {"name": "简易修复包", "icon": "+", "category": "消耗品"},
	"science": {"name": "基础科研组件", "icon": "研", "category": "科研物品"},
	"greenhouse_kit": {"name": "人类温室预制件", "icon": "温", "category": "建筑预制件"},
	"furnace_kit": {"name": "冶铁炉预制件", "icon": "炉", "category": "建筑预制件"},
	"turret_kit": {"name": "弩车塔预制件", "icon": "弩", "category": "建筑预制件"},
	"storage_mod": {"name": "空间存储模块", "icon": "容", "category": "功能模块"},
	"engineer_mod": {"name": "工程辅助模块", "icon": "工", "category": "功能模块"},
	"gather_mod": {"name": "采集强化模块", "icon": "采", "category": "功能模块"},
	"speed_mod": {"name": "机动强化模块", "icon": "速", "category": "功能模块"},
	"health_mod": {"name": "生存强化模块", "icon": "生", "category": "功能模块"}
}
const STACKS := {"ore": 50, "ingot": 100, "bolt": 200, "repair": 20, "science": 100, "furnace_kit": 20, "turret_kit": 20}
const RAW_BUILDINGS := ["mine", "furnace", "generator", "tower", "battery", "belt", "turn", "split", "merge"]
const PREFABS := {"greenhouse": "greenhouse_kit", "furnace": "furnace_kit", "turret": "turret_kit"}
const TECH := {
	"military": ["基础军事技术", 20, ""],
	"defense": ["自动防御技术", 30, "military"],
	"core": ["AI核心强化", 20, ""]
}
const FORGE_RECIPES := {
	"blade": ["ingot", 5, "blade", 10.0, 1, ""],
	"crossbow": ["ingot", 8, "crossbow", 8.0, 1, "military"],
	"bolt": ["ingot", 1, "bolt", 2.0, 10, "military"],
	"repair": ["ingot", 2, "repair", 3.0, 1, ""],
	"science": ["ingot", 1, "science", 1.0, 1, ""],
	"storage_mod": ["ingot", 5, "storage_mod", 5.0, 1, ""],
	"engineer_mod": ["ingot", 5, "engineer_mod", 5.0, 1, ""],
	"gather_mod": ["ingot", 3, "gather_mod", 3.0, 1, ""],
	"speed_mod": ["ingot", 5, "speed_mod", 5.0, 1, ""],
	"health_mod": ["ingot", 8, "health_mod", 8.0, 1, ""]
}

const RESOURCE := {"name": "废金属堆", "item": "ore", "stock": 1000}
const KINDS := ["mine", "furnace", "forge", "warehouse", "belt", "turn", "split", "merge",
	"generator", "tower", "battery", "advanced_furnace", "wall", "turret", "wire", "lab", "greenhouse"]
const BUILD_CATEGORIES := ["采集", "生产", "物流", "仓储", "电力", "防御", "陷阱", "科研", "特殊"]
const PORT_VARIANT_NAMES := {
	"turn": ["右转", "左转"],
	"split": ["前方＋右侧", "前方＋左侧", "左右两侧"],
	"merge": ["后方＋左侧", "后方＋右侧", "左右两侧"]
}
const TURN_OUTPUTS := [[1], [3]]
const SPLIT_OUTPUTS := [[0, 1], [0, 3], [3, 1]]
const MERGE_INPUTS := [[2, 3], [2, 1], [3, 1]]

# Heading indices run clockwise from east. Port lists use outward directions.
const BUILDINGS := {
	"mine": {"name": "采矿场", "short": "矿", "category": "采集", "size": Vector2i(2, 2),
		"cost": 10, "power": 1, "output": 8, "recipe": ["", 0, "ore", 1.0], "color": Color("#9e775b")},
	"furnace": {"name": "冶铁炉", "short": "炉", "category": "生产", "size": Vector2i(2, 2),
		"cost": 10, "power": 2, "input": 8, "output": 8, "recipe": ["ore", 1, "ingot", 2.0],
		"color": Color("#b66a49")},
	"advanced_furnace": {"name": "高级冶铁炉", "short": "炉+", "category": "生产", "size": Vector2i(2, 2),
		"cost": 30, "time": 5.0, "level": 2, "hp": 400, "armor": 5, "power": 3,
		"input": 16, "output": 16, "recipe": ["ore", 1, "ingot", 1.0], "color": Color("#d88455")},
	"forge": {"name": "兵器工坊", "short": "坊", "category": "生产", "size": Vector2i(2, 2),
		"cost": 20, "power": 3, "input": 8, "output": 8,
		"color": Color("#637d91")},
	"warehouse": {"name": "仓库", "short": "仓", "category": "仓储", "size": Vector2i(2, 2),
		"cost": 10, "storage": 60, "color": Color("#8d8661")},
	"belt": {"name": "直线物流", "short": "直", "category": "物流", "size": Vector2i.ONE,
		"cost": 1, "hp": 100, "inputs": [2], "outputs": [0], "color": Color("#747b55")},
	"turn": {"name": "转弯物流", "short": "弯", "category": "物流", "size": Vector2i.ONE,
		"cost": 1, "hp": 100, "inputs": [2], "outputs": [1], "color": Color("#7b7855")},
	"split": {"name": "分流物流", "short": "分", "category": "物流", "size": Vector2i.ONE,
		"cost": 1, "hp": 100, "inputs": [2], "outputs": [0, 1], "color": Color("#666d8b")},
	"merge": {"name": "汇流物流", "short": "汇", "category": "物流", "size": Vector2i.ONE,
		"cost": 1, "hp": 100, "inputs": [2, 3], "outputs": [0], "color": Color("#816a89")},
	"generator": {"name": "基础发电机", "short": "电", "category": "电力", "size": Vector2i(2, 2),
		"cost": 20, "time": 3.0, "generation": 10, "color": Color("#a6773e")},
	"tower": {"name": "基础电塔", "short": "塔", "category": "电力", "size": Vector2i.ONE,
		"cost": 5, "time": 1.0, "hp": 100, "radius": 10.0, "link": 10.0, "color": Color("#408286")},
	"battery": {"name": "基础蓄电池", "short": "蓄", "category": "电力", "size": Vector2i(2, 2),
		"cost": 10, "time": 3.0, "charge": 300, "color": Color("#567f70")},
	"wall": {"name": "铁皮墙", "short": "墙", "category": "防御", "size": Vector2i.ONE, "cost": 2,
		"hp": 300, "armor": 5, "time": 1.0, "color": Color("#999991")},
	"turret": {"name": "弩车塔", "short": "弩", "category": "防御", "size": Vector2i(2,2), "cost": 15,
		"input": 8, "accepted": "bolt", "power": 2, "time": 3.0, "tech": "defense", "color": Color("#aa794d")},
	"wire": {"name": "铁丝网", "short": "网", "category": "陷阱", "size": Vector2i.ONE, "cost": 2,
		"hp": 50, "time": 1.0, "color": Color("#a8a174")},
	"lab": {"name": "基础科研站", "short": "研", "category": "科研", "size": Vector2i(2,2), "cost": 15,
		"input": 8, "accepted": "science", "power": 2, "time": 3.0, "color": Color("#6b668e")},
	"greenhouse": {"name": "人类温室", "short": "温", "category": "特殊", "size": Vector2i(3,3), "cost": 1,
		"hp": 1000, "armor": 5, "sight": 5, "time": 3.0, "color": Color("#659477")}
}

const UPGRADES := {"furnace": {"target": "advanced_furnace", "cost": 20, "time": 5.0}}
const TRANSPORT_PERIOD := 0.5
const TRANSPORT_CAPACITY := 1
const POWER_PERIOD := 1.0

static func item_name(id: String) -> String:
	return ITEMS[id]["name"]
