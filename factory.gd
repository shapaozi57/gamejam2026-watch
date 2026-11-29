extends RefCounted

const CELL := 64.0
const MAP_SIZE := Vector2i(64, 64)
const ITEMS := {
	"ore": "铁矿石", "ingot": "铁锭", "blade": "铁刀", "armor": "简易铁甲"
}
const KINDS := ["mine", "furnace", "forge", "warehouse", "belt"]
const TICK := 0.5
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const DEFINITIONS := {
	"mine": {"name": "采矿场", "short": "矿", "size": Vector2i(2, 2), "cost": 10,
		"recipe": ["", 0, "ore", 100, 1.0], "color": Color("#9e775b")},
	"furnace": {"name": "冶铁炉", "short": "炉", "size": Vector2i(2, 2), "cost": 10,
		"recipe": ["ore", 1, "ingot", 100, 2.0], "color": Color("#b66a49")},
	"forge": {"name": "兵器工坊", "short": "坊", "size": Vector2i(2, 2), "cost": 20,
		"recipe": ["ingot", 5, "blade", 20, 10.0], "color": Color("#637d91")},
	"warehouse": {"name": "仓库", "short": "仓", "size": Vector2i(2, 2), "cost": 10,
		"recipe": [], "color": Color("#8d8661")},
	"belt": {"name": "基础物流", "short": "", "size": Vector2i.ONE, "cost": 1,
		"recipe": [], "color": Color("#747b55")}
}

class Building:
	enum State { BLUEPRINT, BUILDING, ACTIVE }

	var kind: String
	var area: Rect2i
	var rotation: int
	var state := State.BLUEPRINT
	var materials := 0
	var cost_paid := 0
	var construction_left := 0.0
	var input: Dictionary = {}
	var output: Dictionary = {}
	var storage: Array[String] = []
	var cargo := ""
	var cycle_left := 0.0
	var reserved_mine := Vector2i(-1, -1)

	func _init(type: String, footprint: Rect2i, heading: int) -> void:
		kind = type
		area = footprint
		rotation = heading

	func direction() -> Vector2i:
		return DIRECTIONS[rotation]

	func port(incoming: bool) -> Vector2i:
		var local := Vector2i(0, 0) if incoming else Vector2i(1, 0)
		for turn in rotation:
			local = Vector2i(1 - local.y, local.x)
		return area.position + local

	func name_text() -> String:
		return DEFINITIONS[kind]["name"]

var buildings: Array[Building] = []
var occupied: Dictionary = {}
var ore: Dictionary = {}
var backpack := {"ingot": 200, "armor": 1}
var construction_times: Dictionary = {}
var elapsed := 0.0

func _init() -> void:
	for y in range(8, 13):
		for x in range(8, 13):
			ore[Vector2i(x, y)] = 1000

static func center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * CELL

static func cell_at(point: Vector2) -> Vector2i:
	return Vector2i((point / CELL).floor())

static func world_rect(area: Rect2i) -> Rect2:
	return Rect2(Vector2(area.position) * CELL, Vector2(area.size) * CELL)

static func distance_to(area: Rect2i, point: Vector2) -> float:
	var rect := world_rect(area)
	return point.distance_to(point.clamp(rect.position, rect.end))

static func footprint(kind: String, point: Vector2, rotation: int) -> Rect2i:
	var size: Vector2i = DEFINITIONS[kind]["size"]
	if rotation % 2:
		size = Vector2i(size.y, size.x)
	var position := Vector2i((point / CELL - Vector2(size) * 0.5).round())
	return Rect2i(position, size)

func building_at(point: Vector2) -> Building:
	return occupied.get(cell_at(point))

func invalid_reason(kind: String, area: Rect2i, player: Vector2, actors: Array[Vector2]) -> String:
	if not Rect2i(Vector2i.ZERO, MAP_SIZE).encloses(area):
		return "超出地图"
	if distance_to(area, player) > 5.0 * CELL:
		return "超出建造范围"
	var has_ore := false
	var overlaps_ore := false
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if occupied.has(cell):
				return "地块已占用"
			overlaps_ore = overlaps_ore or ore.has(cell)
			has_ore = has_ore or int(ore.get(cell, 0)) > 0
	if kind == "mine" and not has_ore:
		return "采矿场须覆盖有储量的矿格"
	if kind != "mine" and kind != "belt" and overlaps_ore:
		return "实体建筑须避开矿格"
	if kind != "belt":
		for actor in actors:
			if distance_to(area, actor) < CELL * 0.3:
				return "单位挡住了位置"
	return ""

func place(kind: String, area: Rect2i, rotation: int, player: Vector2, actors: Array[Vector2]) -> Building:
	if not invalid_reason(kind, area, player, actors).is_empty():
		return null
	var building := Building.new(kind, area, rotation)
	buildings.append(building)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			occupied[Vector2i(x, y)] = building
	return building

func supply(target: Building, amount: int) -> void:
	if not buildings.has(target) or target.state != Building.State.BLUEPRINT:
		return
	var needed: int = DEFINITIONS[target.kind]["cost"] - target.materials
	var moved := mini(clampi(amount, 0, needed), int(backpack.get("ingot", 0)))
	if moved > 0:
		add(backpack, "ingot", -moved)
		target.materials += moved

func start(target: Building) -> void:
	if not buildings.has(target) or target.state != Building.State.BLUEPRINT:
		return
	var cost: int = DEFINITIONS[target.kind]["cost"]
	if target.materials < cost:
		return
	target.materials -= cost
	target.cost_paid = cost
	target.construction_left = maxf(0.0, float(construction_times.get(target.kind, 0.0)))
	target.state = Building.State.BUILDING if target.construction_left > 0.0 else Building.State.ACTIVE

func remove(target: Building, player: Vector2) -> void:
	if not buildings.has(target) or distance_to(target.area, player) > 5 * CELL:
		return
	add(backpack, "ingot", target.materials + target.cost_paid)
	for inventory in [target.input, target.output]:
		for item in inventory:
			add(backpack, item, inventory[item])
	for item in target.storage:
		add(backpack, item, 1)
	if not target.cargo.is_empty():
		add(backpack, target.cargo, 1)
	var recipe: Array = DEFINITIONS[target.kind]["recipe"]
	if target.cycle_left > 0.0 and not recipe[0].is_empty():
		add(backpack, recipe[0], recipe[1])
	for y in range(target.area.position.y, target.area.end.y):
		for x in range(target.area.position.x, target.area.end.x):
			occupied.erase(Vector2i(x, y))
	buildings.erase(target)

static func add(inventory: Dictionary, item: String, amount: int) -> void:
	if amount == 0:
		return
	var total := int(inventory.get(item, 0)) + amount
	if total == 0:
		inventory.erase(item)
	else:
		inventory[item] = total

func transfer(target: Building, item: String, deposit: bool, requested: int) -> void:
	if not buildings.has(target) or target.state != Building.State.ACTIVE:
		return
	var moved := 0
	if target.kind == "warehouse":
		if deposit:
			moved = mini(requested, mini(int(backpack.get(item, 0)), 1000 - target.storage.size()))
			for index in moved:
				target.storage.append(item)
		else:
			while moved < requested and target.storage.has(item):
				target.storage.erase(item)
				moved += 1
	elif deposit:
		var recipe: Array = DEFINITIONS[target.kind]["recipe"]
		if not recipe.is_empty() and recipe[0] == item:
			moved = mini(requested, mini(int(backpack.get(item, 0)), 100 - int(target.input.get(item, 0))))
			add(target.input, item, moved)
	else:
		moved = mini(requested, int(target.output.get(item, 0)))
		add(target.output, item, -moved)
	if moved > 0:
		add(backpack, item, -moved if deposit else moved)

func advance(delta: float) -> void:
	for building in buildings:
		if building.state == Building.State.BUILDING:
			building.construction_left -= delta
			if building.construction_left <= 0.0:
				building.state = Building.State.ACTIVE
		if building.state == Building.State.ACTIVE:
			produce(building, delta)
	elapsed += delta
	while elapsed >= TICK:
		elapsed -= TICK
		transport()

func produce(building: Building, delta: float) -> bool:
	var recipe: Array = DEFINITIONS[building.kind]["recipe"]
	if recipe.is_empty():
		return false
	var completed := false
	if building.cycle_left > 0.0:
		building.cycle_left -= delta
		if building.cycle_left > 0.00001:
			return false
		building.cycle_left = 0.0
		if building.kind == "mine":
			ore[building.reserved_mine] -= 1
		add(building.output, recipe[2], 1)
		completed = true
	# Only this job writes to production output, so one active job owns the free slot.
	if int(building.output.get(recipe[2], 0)) >= int(recipe[3]):
		return completed
	if building.kind == "mine":
		for y in range(building.area.position.y, building.area.end.y):
			for x in range(building.area.position.x, building.area.end.x):
				var cell := Vector2i(x, y)
				if int(ore.get(cell, 0)) > 0:
					building.reserved_mine = cell
					building.cycle_left = recipe[4]
					return true
	elif int(building.input.get(recipe[0], 0)) >= int(recipe[1]):
		add(building.input, recipe[0], -int(recipe[1]))
		building.cycle_left = recipe[4]
		return true
	return completed

func transport() -> bool:
	var belts: Array[Building] = []
	var outputs: Array[Building] = []
	for building in buildings:
		if building.state != Building.State.ACTIVE:
			continue
		if building.kind == "belt":
			belts.append(building)
		else:
			outputs.append(building)
	belts.sort_custom(func(a: Building, b: Building) -> bool:
		return a.area.position.y * MAP_SIZE.x + a.area.position.x < b.area.position.y * MAP_SIZE.x + b.area.position.x)

	var contenders: Dictionary = {}
	var ready: Array[Building] = []
	var moves: Dictionary = {}
	for belt in belts:
		if belt.cargo.is_empty():
			ready.append(belt)
			continue
		var next_cell := belt.area.position + belt.direction()
		var target: Building = occupied.get(next_cell)
		if target == null or target.state != Building.State.ACTIVE:
			continue
		if target.kind == "belt":
			if not contenders.has(target):
				contenders[target] = []
			contenders[target].append(belt)
		elif target.kind != "mine" and target.port(true) == next_cell and target.direction() == belt.direction():
			if accepts(target, belt.cargo):
				moves[belt] = target
				ready.append(belt)

	# Propagate vacancies upstream before committing any cargo changes.
	var claimed: Dictionary = {}
	var index := 0
	while index < ready.size():
		var destination := ready[index]
		index += 1
		if contenders.has(destination):
			var source: Building = contenders[destination][0]
			moves[source] = destination
			claimed[destination] = true
			ready.append(source)

	var arrivals: Dictionary = {}
	for source: Building in moves:
		var target: Building = moves[source]
		if target.kind == "belt":
			arrivals[target] = source.cargo
		elif target.kind == "warehouse":
			target.storage.append(source.cargo)
		else:
			add(target.input, source.cargo, 1)
		source.cargo = ""

	var sent := false
	for building in outputs:
		var outside := building.port(false) + building.direction()
		var belt: Building = occupied.get(outside)
		if belt == null or belt.kind != "belt" or belt.state != Building.State.ACTIVE:
			continue
		if belt.direction() == -building.direction() or not belt.cargo.is_empty() or claimed.has(belt):
			continue
		if building.kind == "warehouse":
			# The arriving item may not cross a second boundary in this tick.
			if building.storage.is_empty() or (building.storage.size() == 1 and moves.values().has(building)):
				continue
			arrivals[belt] = building.storage.pop_front()
		elif not building.output.is_empty():
			var item: String = building.output.keys()[0]
			add(building.output, item, -1)
			arrivals[belt] = item
		else:
			continue
		claimed[belt] = true
		sent = true
	for belt: Building in arrivals:
		belt.cargo = arrivals[belt]
	return not moves.is_empty() or sent

func accepts(target: Building, item: String) -> bool:
	if target.kind == "warehouse":
		return target.storage.size() < 1000
	var recipe: Array = DEFINITIONS[target.kind]["recipe"]
	return recipe[0] == item and int(target.input.get(item, 0)) < 100
