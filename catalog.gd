extends RefCounted

const ITEMS := {
	"resin": {"name": "变异树脂", "icon": "◆", "category": "原材料"},
	"fuel": {"name": "燃料", "icon": "罐", "category": "弹药"},
	"bullet": {"name": "机枪弹", "icon": "弹", "category": "弹药"},
	"grenade": {"name": "榴弹", "icon": "弹", "category": "弹药"},
	"lance_cell": {"name": "光矛能量弹", "icon": "能", "category": "弹药"},
	"mg": {"name": "机枪", "icon": "枪", "category": "武器", "damage": 13, "range": 6, "interval": 0.15},
	"flame": {"name": "喷火器", "icon": "火", "category": "武器", "damage": 12, "range": 3, "interval": 0.35},
	"grenade_weapon": {"name": "榴弹发射器", "icon": "榴", "category": "武器", "damage": 55, "range": 8, "interval": 1.5},
	"lance": {"name": "快子光矛", "icon": "光", "category": "武器", "damage": 180, "range": 12, "interval": 2.2},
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
const STACKS := {"resin": 50, "fuel": 200, "bullet": 200, "grenade": 200, "lance_cell": 200, "ore": 50, "ingot": 100, "bolt": 200, "repair": 20, "science": 100, "furnace_kit": 20, "turret_kit": 20}
const RAW_BUILDINGS := ["resin_mine", "mine", "furnace", "generator", "tower", "battery", "belt", "turn", "split", "merge"]
const PREFABS := {"greenhouse": "greenhouse_kit", "furnace": "furnace_kit", "turret": "turret_kit"}
# Name, research cost, prerequisites, tree position, effect.
const TECH := {
	"military": ["基础军事技术", 20, [], Vector2i(0, 0), "复合弩、弩矢、弩车塔"],
	"defense": ["自动火器技术", 30, ["military"], Vector2i(0, 1), "机枪、机枪弹、机枪塔"],
	"core": ["AI核心强化", 20, [], Vector2i(1, 0), "生命上限 +20%"],
	"chemistry": ["基础化工技术", 25, [], Vector2i(2, 0), "树脂采集场、化工厂、燃料"],
	"fire": ["火焰武器技术", 35, ["military", "chemistry"], Vector2i(1, 1), "喷火器、喷火塔"],
	"explosives": ["爆破武器技术", 50, ["defense", "chemistry"], Vector2i(2, 2), "榴弹发射器、榴弹、榴弹塔"],
	"tachyon": ["快子武器技术", 90, ["fire", "explosives"], Vector2i(1, 3), "快子光矛、能量弹、光矛塔"],
}
const CHEM_RECIPES := {
	"fuel": ["resin", 1, "fuel", 2.0, 10, "chemistry"],
	"grenade": ["ingot", 1, "grenade", 3.0, 4, "explosives", {"resin": 1}],
}
const FORGE_RECIPES := {
	"mg": ["ingot", 15, "mg", 12.0, 1, "defense"],
	"flame": ["ingot", 12, "flame", 10.0, 1, "fire", {"resin": 4}],
	"grenade_weapon": ["ingot", 25, "grenade_weapon", 15.0, 1, "explosives"],
	"lance": ["ingot", 45, "lance", 20.0, 1, "tachyon", {"resin": 10}],
	"bullet": ["ingot", 1, "bullet", 2.0, 20, "defense"],
	"lance_cell": ["ingot", 2, "lance_cell", 4.0, 4, "tachyon", {"resin": 1}],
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
	"generator", "tower", "battery", "advanced_furnace", "wall", "turret", "wire", "lab", "greenhouse", "resin_mine", "chem", "mg_tower", "flame_tower", "grenade_tower", "lance_tower"]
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
	"resin_mine": {"name": "树脂采集场", "category": "采集", "size": Vector2i(2, 2), "hp": 200, "cost": 10, "time": 3.0, "power": 1, "output": 8, "recipe": ["", 0, "resin", 1.0], "tech": "chemistry", "sight": 3},
	"chem": {"name": "化工厂", "category": "生产", "size": Vector2i(2, 2), "hp": 260, "armor": 2, "level": 2, "cost": 25, "time": 5.0, "power": 3, "input": 8, "output": 8, "tech": "chemistry", "sight": 3},
	"mg_tower": {"name": "机枪塔", "category": "防御", "size": Vector2i(2, 2), "hp": 260, "armor": 2, "level": 2, "cost": 25, "time": 5.0, "power": 3, "input": 8, "accepted": "bullet", "tech": "defense", "sight": 3},
	"flame_tower": {"name": "喷火塔", "category": "防御", "size": Vector2i(2, 2), "hp": 300, "armor": 3, "level": 2, "cost": 30, "time": 5.0, "power": 3, "input": 8, "accepted": "fuel", "tech": "fire", "sight": 3},
	"grenade_tower": {"name": "榴弹塔", "category": "防御", "size": Vector2i(2, 2), "hp": 350, "armor": 4, "level": 3, "cost": 40, "time": 7.0, "power": 4, "input": 8, "accepted": "grenade", "tech": "explosives", "sight": 3},
	"lance_tower": {"name": "快子光矛塔", "category": "防御", "size": Vector2i(2, 2), "hp": 450, "armor": 5, "level": 4, "cost": 70, "extra_cost": {"resin": 10}, "time": 10.0, "power": 6, "input": 8, "accepted": "lance_cell", "tech": "tachyon", "sight": 3},
	"mine": {"time": 2.0, "name": "采矿场", "short": "矿", "category": "采集", "size": Vector2i(2, 2),
		"cost": 10, "power": 1, "output": 8, "recipe": ["", 0, "ore", 1.0], "color": Color("#9e775b")},
	"furnace": {"time": 2.0, "name": "冶铁炉", "short": "炉", "category": "生产", "size": Vector2i(2, 2),
		"cost": 10, "power": 2, "input": 8, "output": 8, "recipe": ["ore", 1, "ingot", 2.0],
		"color": Color("#b66a49")},
	"advanced_furnace": {"name": "高级冶铁炉", "short": "炉+", "category": "生产", "size": Vector2i(2, 2),
		"cost": 30, "time": 5.0, "level": 2, "hp": 400, "armor": 5, "power": 3,
		"input": 16, "output": 16, "recipe": ["ore", 1, "ingot", 1.0], "color": Color("#d88455")},
	"forge": {"time": 3.0, "name": "兵器工坊", "short": "坊", "category": "生产", "size": Vector2i(2, 2),
		"cost": 20, "power": 3, "input": 8, "output": 8,
		"color": Color("#637d91")},
	"warehouse": {"time": 2.0, "name": "仓库", "short": "仓", "category": "仓储", "size": Vector2i(2, 2),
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
		"input": 8, "accepted": "bolt", "power": 2, "time": 3.0, "tech": "military", "color": Color("#aa794d")},
	"wire": {"name": "铁丝网", "short": "网", "category": "陷阱", "size": Vector2i.ONE, "cost": 2,
		"hp": 50, "time": 1.0, "color": Color("#a8a174")},
	"lab": {"name": "基础科研站", "short": "研", "category": "科研", "size": Vector2i(2,2), "cost": 15,
		"input": 8, "accepted": "science", "power": 2, "time": 3.0, "color": Color("#6b668e")},
	"greenhouse": {"name": "人类温室", "short": "温", "category": "特殊", "size": Vector2i(3,3), "cost": 1,
		"hp": 1000, "armor": 5, "sight": 5, "time": 3.0, "color": Color("#659477")}
}

# Type, ammunition, damage, range, interval, speed, radius, extra hits.
const ATTACKS := {
	"crossbow": ["bolt", "bolt", 30, 6.0, 1.2, 12.0, 0.08, 2],
	"turret": ["tracking", "bolt", 15, 6.0, 1.0, 8.0, 0.08, 0],
	"mg": ["bolt", "bullet", 13, 6.0, 0.15, 20.0, 0.05, 0],
	"mg_tower": ["bolt", "bullet", 11, 6.0, 0.2, 20.0, 0.05, 0],
	"flame": ["fire", "fuel", 12, 3.0, 0.35, 0.0, 0.0, 0],
	"flame_tower": ["fire", "fuel", 10, 3.0, 0.4, 0.0, 0.0, 0],
	"grenade_weapon": ["blast", "grenade", 55, 8.0, 1.5, 10.0, 0.12, 0],
	"grenade_tower": ["blast", "grenade", 48, 8.0, 1.8, 10.0, 0.12, 0],
	"lance": ["beam", "lance_cell", 180, 12.0, 2.2, 0.0, 0.35, 8],
	"lance_tower": ["beam", "lance_cell", 160, 12.0, 2.5, 0.0, 0.35, 8],
}
const UPGRADES := {"furnace": {"target": "advanced_furnace", "cost": 20, "time": 5.0}}
const TRANSPORT_PERIOD := 0.5
const TRANSPORT_CAPACITY := 1
const POWER_PERIOD := 1.0

static func ingredients(recipe: Array) -> Dictionary:
	if recipe.is_empty() or recipe[0].is_empty():
		return {}
	var items: Dictionary = recipe[6].duplicate() if recipe.size() > 6 else {}
	items[recipe[0]] = recipe[1]
	return items

static func item_name(id: String) -> String:
	return ITEMS[id]["name"]
