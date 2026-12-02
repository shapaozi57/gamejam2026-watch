extends RefCounted

const ITEMS := {
	"ore": {"name": "废金属", "icon": "◆", "category": "原材料", "color": Color("#e79e67")},
	"ingot": {"name": "废金属锭", "icon": "■", "category": "加工件", "color": Color("#d6ebee")},
	"blade": {"name": "废料刀", "icon": "╱", "category": "武器", "color": Color("#fff09e"),
		"damage": 20, "range": 1.5, "interval": 0.5, "attack_type": "melee"},
	"armor": {"name": "简易铁甲", "icon": "⬟", "category": "护甲", "color": Color("#c5a1d5"), "armor": 5}
}

const RESOURCE := {"name": "废金属堆", "item": "ore", "stock": 1000}
const KINDS := ["mine", "furnace", "forge", "warehouse", "belt", "turn", "split", "merge",
	"generator", "tower", "battery", "advanced_furnace"]
const BUILD_CATEGORIES := ["采集", "生产", "物流", "仓储", "电力"]
const PORT_VARIANT_NAMES := {
	"turn": ["右转", "左转"],
	"merge": ["后方＋左侧", "后方＋右侧", "左右两侧"]
}
const TURN_OUTPUTS := [[1], [3]]
const MERGE_INPUTS := [[2, 3], [2, 1], [3, 1]]

# Heading indices run clockwise from east. Port lists use outward directions.
const BUILDINGS := {
	"mine": {"name": "采矿场", "short": "矿", "category": "采集", "size": Vector2i(2, 2),
		"cost": 10, "power": 1, "output": 100, "recipe": ["", 0, "ore", 1.0], "color": Color("#9e775b")},
	"furnace": {"name": "冶铁炉", "short": "炉", "category": "生产", "size": Vector2i(2, 2),
		"cost": 10, "power": 2, "input": 100, "output": 100, "recipe": ["ore", 1, "ingot", 2.0],
		"color": Color("#b66a49")},
	"advanced_furnace": {"name": "高级冶铁炉", "short": "炉+", "category": "生产", "size": Vector2i(2, 2),
		"cost": 30, "time": 5.0, "level": 2, "hp": 400, "armor": 5, "power": 3,
		"input": 200, "output": 200, "recipe": ["ore", 1, "ingot", 1.0], "color": Color("#d88455")},
	"forge": {"name": "兵器工坊", "short": "坊", "category": "生产", "size": Vector2i(2, 2),
		"cost": 20, "power": 3, "input": 100, "output": 20, "recipe": ["ingot", 5, "blade", 10.0],
		"color": Color("#637d91")},
	"warehouse": {"name": "仓库", "short": "仓", "category": "仓储", "size": Vector2i(2, 2),
		"cost": 10, "storage": 1000, "color": Color("#8d8661")},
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
		"cost": 10, "time": 3.0, "charge": 300, "color": Color("#567f70")}
}

const UPGRADES := {"furnace": {"target": "advanced_furnace", "cost": 20, "time": 5.0}}
const TRANSPORT_PERIOD := 0.5
const TRANSPORT_CAPACITY := 1
const POWER_PERIOD := 1.0

static func item_name(id: String) -> String:
	return ITEMS[id]["name"]
