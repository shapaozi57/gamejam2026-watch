extends RefCounted

const Catalog = preload("res://catalog.gd")
const Logistics = preload("res://logistics.gd")
const PowerGrid = preload("res://power_grid.gd")
const CELL := 64.0
const MAP_SIZE := Vector2i(128, 128)
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

class Building:
	enum State { BLUEPRINT, BUILDING, ACTIVE, UPGRADE_PLAN, UPGRADING }

	var kind: String
	var area: Rect2i
	var rotation: int
	var port_variant: int
	var hp: int
	var stage_max_hp := 1
	var state := State.BLUEPRINT
	var materials := 0
	var extra_materials: Dictionary = {}
	var extra_paid: Dictionary = {}
	var output_filters: Dictionary = {}
	var cost_paid := 0
	var paid_item := "ingot"
	var upgrade_paid := 0
	var construction_left := 0.0
	var input: Dictionary = {}
	var output: Dictionary = {}
	var storage: Array[String] = []
	var cargo := ""
	var next_input := 0
	var next_output := 0
	var cycle_left := 0.0
	var reserved_mine := Vector2i(-1, -1)
	var enabled := true
	var powered := false
	var charge := 0
	var tower_id := 0
	var grid_id := 0
	var upgrade_target := ""
	var recipe_id := ""
	var cargo_count := 0
	var action_delay := 0.0

	func _init(type: String, footprint: Rect2i, heading: int, variant := 0) -> void:
		kind = type
		area = footprint
		rotation = heading
		port_variant = variant
		hp = 1

	func data() -> Dictionary:
		return Catalog.BUILDINGS[kind]

	func is_logistics() -> bool:
		return data().has("inputs")

	func blocks_movement() -> bool:
		return not is_logistics() and kind != "wire"

	func recipe() -> Array:
		return recipes().get(recipe_id, data().get("recipe", []))

	func recipes() -> Dictionary:
		return Catalog.FORGE_RECIPES if kind == "forge" else (Catalog.CHEM_RECIPES if kind == "chem" else {})

	func accepts_item() -> String:
		var selected := recipe()
		return selected[0] if not selected.is_empty() else data().get("accepted", "")

	func accepts(item: String) -> bool:
		return item == accepts_item() or Catalog.ingredients(recipe()).has(item)

	func capacity(key: String) -> int:
		return int(data().get(key, 0))

	func is_running() -> bool:
		return state == State.ACTIVE and enabled

	func upgrade_in_progress() -> bool:
		return state == State.UPGRADE_PLAN or state == State.UPGRADING

	func center_point() -> Vector2:
		return (Vector2(area.position) + Vector2(area.size) * 0.5) * CELL

	func ports(incoming: bool) -> Array[Vector4i]:
		var result: Array[Vector4i] = []
		if is_logistics():
			var sides: Array = data()["inputs" if incoming else "outputs"]
			if kind == "turn" and not incoming:
				sides = Catalog.TURN_OUTPUTS[port_variant]
			elif kind == "split" and not incoming:
				sides = Catalog.SPLIT_OUTPUTS[port_variant]
			elif kind == "merge" and incoming:
				sides = Catalog.MERGE_INPUTS[port_variant]
			for side: int in sides:
				var direction: Vector2i = DIRECTIONS[(rotation + side) % 4]
				result.append(Vector4i(area.position.x, area.position.y, direction.x, direction.y))
		elif kind == "warehouse" and not incoming:
			var local_ports := [Vector4i(0, 1, -1, 0), Vector4i(0, 0, 0, -1), Vector4i(1, 0, 0, -1),
				Vector4i(1, 0, 1, 0), Vector4i(1, 1, 1, 0), Vector4i(0, 1, 0, 1), Vector4i(1, 1, 0, 1)]
			for port: Vector4i in local_ports:
				var local := Vector2i(port.x, port.y)
				var direction := Vector2i(port.z, port.w)
				for turn in rotation:
					local = Vector2i(1 - local.y, local.x)
					direction = Vector2i(-direction.y, direction.x)
				var cell := area.position + local
				result.append(Vector4i(cell.x, cell.y, direction.x, direction.y))
		elif (incoming and (data().has("input") or data().has("storage"))) or (
				not incoming and (data().has("output") or data().has("storage"))):
			var local := Vector2i(0, 0) if incoming else Vector2i(1, 0)
			for turn in rotation:
				local = Vector2i(1 - local.y, local.x)
			var cell := area.position + local
			var direction: Vector2i = DIRECTIONS[(rotation + (2 if incoming else 0)) % 4]
			result.append(Vector4i(cell.x, cell.y, direction.x, direction.y))
		return result

	func name_text() -> String:
		return data()["name"]

var buildings: Array[Building] = []
var occupied: Dictionary = {}
var ore: Dictionary = {}
var resin: Dictionary = {}
var ground: Dictionary = {}
var visible: Dictionary = {}
var require_visibility := false
var spawn_cell := Vector2i(64, 64)
var reach := 5.0
var greenhouse: Building
var greenhouse_lost := false
var constructions := 0
var layout_revision := 0
var tech_completed: Dictionary = {}
var tech_progress: Dictionary = {}
var research := ""
var turret_target: Callable
var player_reservation := Vector2i(-1, -1)
var player_reserved_amount := 0
var player_reserved_item := "ore"
var speed_bonus: Dictionary = {}
var backpack := {"ingot": 200, "armor": 1}
var backpack_capacity := 500
var power := PowerGrid.new()
var logistics := Logistics.new()
var until_transport := Catalog.TRANSPORT_PERIOD
var until_power := 0.0

func _init() -> void:
	for y in range(8, 13):
		for x in range(8, 13):
			ore[Vector2i(x, y)] = Catalog.RESOURCE["stock"]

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
	var size: Vector2i = Catalog.BUILDINGS[kind]["size"]
	if rotation % 2:
		size = Vector2i(size.y, size.x)
	var position := Vector2i((point / CELL - Vector2(size) * 0.5).round())
	return Rect2i(position, size)

func building_at(point: Vector2) -> Building:
	return occupied.get(cell_at(point))

func invalid_reason(kind: String, area: Rect2i, player: Vector2, actors: Array[Vector2]) -> String:
	if not Rect2i(Vector2i.ZERO, MAP_SIZE).encloses(area):
		return "超出地图"
	if distance_to(area, player) > reach * CELL:
		return "超出建造范围"
	var tech: String = Catalog.BUILDINGS[kind].get("tech", "")
	if not tech.is_empty() and not tech_completed.has(tech) and not owns_prefab(kind):
		return "需要完成科技研究"
	if kind == "greenhouse" and (greenhouse != null or not owns_prefab(kind)):
		return "需要人类温室预制件，且每局只能建造一座"
	var has_ore := false
	var has_resin := false
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if require_visibility and not visible.has(cell):
				return "完整占地必须位于视野内"
			if ground.has(cell):
				return "地形无法建造"
			if kind == "greenhouse" and cell.distance_to(spawn_cell) > 20:
				return "温室必须位于出生安全区"
			if occupied.has(cell):
				return "地块已占用"
			has_ore = has_ore or ore.has(cell)
			has_resin = has_resin or resin.has(cell)
	if kind == "mine" and not has_ore:
		return "采矿场须覆盖有储量的废金属堆"
	if kind == "resin_mine" and not has_resin:
		return "树脂采集场须覆盖变异树脂丛"
	if (kind != "mine" and has_ore) or (kind != "resin_mine" and has_resin):
		return "建筑须避开废金属堆"
	if not Catalog.BUILDINGS[kind].has("inputs") and kind != "wire":
		for actor in actors:
			if distance_to(area, actor) < CELL * 0.3:
				return "单位挡住了位置"
	return ""

func place(kind: String, area: Rect2i, rotation: int, player: Vector2, actors: Array[Vector2], variant := 0) -> Building:
	if not invalid_reason(kind, area, player, actors).is_empty():
		return null
	var building := Building.new(kind, area, rotation, variant)
	buildings.append(building)
	layout_revision += 1
	if kind == "greenhouse":
		greenhouse = building
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			occupied[Vector2i(x, y)] = building
	if owns_prefab(kind):
		building.paid_item = Catalog.PREFABS[kind]
		add(backpack, building.paid_item, -1)
		begin_construction(building, 1)
	else:
		building.paid_item = "ore" if kind in Catalog.RAW_BUILDINGS else "ingot"
		auto_start(building)
	return building

func owns_prefab(kind: String) -> bool:
	return int(backpack.get(Catalog.PREFABS.get(kind, ""), 0)) > 0

func project_item(target: Building) -> String:
	return "ingot" if target.upgrade_in_progress() else target.paid_item

func auto_start(target: Building) -> void:
	var cost := project_cost(target)
	if int(backpack.get(project_item(target), 0)) >= cost and has_project_extras(target, backpack):
		supply(target, cost)
		start(target)

func has_project_extras(target: Building, items: Dictionary) -> bool:
	var required: Dictionary = target.data().get("extra_cost", {})
	return required.keys().all(func(item): return int(items.get(item, 0)) >= int(required[item]))

func project_cost(target: Building) -> int:
	return int(Catalog.UPGRADES[target.kind]["cost"]) if target.upgrade_in_progress() else int(target.data()["cost"])

func supply(target: Building, amount: int) -> void:
	if not buildings.has(target) or target.state not in [Building.State.BLUEPRINT, Building.State.UPGRADE_PLAN]:
		return
	var moved := 0
	var item := project_item(target)
	if amount > 0:
		moved = mini(amount, mini(project_cost(target) - target.materials, int(backpack.get(item, 0))))
	else:
		moved = -mini(-amount, mini(target.materials, backpack_free(item)))
	add(backpack, item, -moved)
	target.materials += moved
	if amount > 0:
		var required: Dictionary = target.data().get("extra_cost", {})
		for extra in required:
			var count := mini(amount, mini(int(required[extra]) - int(target.extra_materials.get(extra, 0)), int(backpack.get(extra, 0))))
			add(backpack, extra, -count)
			add(target.extra_materials, extra, count)

func start(target: Building) -> void:
	if not buildings.has(target) or target.state not in [Building.State.BLUEPRINT, Building.State.UPGRADE_PLAN]:
		return
	var cost := project_cost(target)
	if target.materials < cost or not has_project_extras(target, target.extra_materials):
		return
	target.materials -= cost
	target.extra_paid = target.extra_materials.duplicate()
	target.extra_materials.clear()
	if target.state == Building.State.UPGRADE_PLAN:
		target.upgrade_paid = cost
		target.construction_left = Catalog.UPGRADES[target.kind]["time"]
		target.state = Building.State.UPGRADING
	else:
		begin_construction(target, cost)

func begin_construction(target: Building, cost: int) -> void:
	target.cost_paid = cost
	target.construction_left = target.data().get("time", 0.0)
	target.state = Building.State.BUILDING
	if target.construction_left <= 0.0:
		finish_construction(target)

func request_upgrade(target: Building, player: Vector2) -> bool:
	if target == null or not buildings.has(target) or target.state != Building.State.ACTIVE:
		return false
	if not Catalog.UPGRADES.has(target.kind) or distance_to(target.area, player) > reach * CELL:
		return false
	var next_kind: String = Catalog.UPGRADES[target.kind]["target"]
	var next: Dictionary = Catalog.BUILDINGS[next_kind]
	if next["size"] != target.data()["size"]:
		return false
	for capacity in ["input", "output", "storage", "charge"]:
		if next.get(capacity, 0) < target.data().get(capacity, 0):
			return false
	cancel_job(target)
	target.powered = false
	target.upgrade_target = next_kind
	target.state = Building.State.UPGRADE_PLAN
	power.rebuild(buildings, CELL)
	auto_start(target)
	return true

func cancel_upgrade(target: Building) -> bool:
	if not buildings.has(target) or not target.upgrade_in_progress():
		return false
	var refund := target.materials + target.upgrade_paid
	if refund > backpack_free("ingot"):
		return false
	add(backpack, "ingot", refund)
	target.materials = 0
	target.upgrade_paid = 0
	target.construction_left = 0.0
	target.upgrade_target = ""
	target.state = Building.State.ACTIVE
	power.rebuild(buildings, CELL)
	return true

func remove(target: Building, player: Vector2) -> bool:
	if not buildings.has(target) or distance_to(target.area, player) > reach * CELL:
		return false
	if target == greenhouse and target.state == Building.State.ACTIVE:
		return false
	var refund: Dictionary = target.extra_paid.duplicate()
	for item in target.extra_materials:
		add(refund, item, target.extra_materials[item])
	add(refund, target.paid_item, target.cost_paid)
	add(refund, project_item(target), target.materials)
	add(refund, "ingot", target.upgrade_paid)
	for inventory in [target.input, target.output, pending_materials(target)]:
		for item in inventory:
			add(refund, item, inventory[item])
	for item in target.storage:
		add(refund, item, 1)
	if not target.cargo.is_empty():
		add(refund, target.cargo, maxi(1, target.cargo_count))
	if not backpack_can_fit(refund):
		return false
	for item in refund:
		add(backpack, item, refund[item])
	erase_building(target)
	return true

func erase_building(target: Building) -> void:
	if target == greenhouse:
		greenhouse = null
	for y in range(target.area.position.y, target.area.end.y):
		for x in range(target.area.position.x, target.area.end.x):
			occupied.erase(Vector2i(x, y))
	buildings.erase(target)
	layout_revision += 1
	power.rebuild(buildings, CELL)

static func damage_after_armor(attack: int, armor: int) -> int:
	return maxi(1, attack - armor)

func damage_building(target: Building, attack: int) -> void:
	if buildings.has(target):
		target.hp = maxi(0, target.hp - damage_after_armor(attack, target.data().get("armor", 0)))
		if target.hp == 0:
			if target == greenhouse:
				greenhouse_lost = true
			erase_building(target)

static func add(inventory: Dictionary, item: String, amount: int) -> void:
	if amount == 0:
		return
	var total := int(inventory.get(item, 0)) + amount
	if total == 0:
		inventory.erase(item)
	else:
		inventory[item] = total

static func count_items(inventory: Dictionary) -> int:
	var total := 0
	for amount: int in inventory.values():
		total += amount
	return total

static func slots(inventory: Dictionary) -> int:
	var used := 0
	for item in inventory:
		used += ceili(float(inventory[item]) / float(Catalog.STACKS.get(item, 1)))
	return used

static func room(inventory: Dictionary, capacity: int, item: String) -> int:
	var used := slots(inventory)
	if used > capacity:
		return 0
	var stack: int = Catalog.STACKS.get(item, 1)
	return (capacity - used) * stack + posmod(-int(inventory.get(item, 0)), stack)

func backpack_reserved() -> Dictionary:
	var contents := backpack.duplicate()
	add(contents, player_reserved_item, player_reserved_amount)
	return contents

func backpack_free(item := "blade") -> int:
	return room(backpack_reserved(), backpack_capacity, item)

func backpack_can_fit(refund: Dictionary) -> bool:
	if refund.is_empty():
		return true
	var contents := backpack_reserved()
	for item in refund:
		add(contents, item, refund[item])
	return slots(contents) <= backpack_capacity

func pending_materials(target: Building) -> Dictionary:
	var recipe := target.recipe()
	if target.cycle_left <= 0.0 or recipe.is_empty() or recipe[0].is_empty():
		return {}
	return Catalog.ingredients(recipe)

func input_free(target: Building, item := "") -> int:
	var contents := target.input.duplicate()
	var reserved := pending_materials(target)
	for material in reserved:
		add(contents, material, reserved[material])
	if item.is_empty():
		item = target.accepts_item()
	return 0 if item.is_empty() else room(contents, target.capacity("input"), item)

func stock_counts(target: Building) -> Dictionary:
	var contents: Dictionary = {}
	for item in target.storage:
		add(contents, item, 1)
	return contents

func cancel_job(target: Building) -> void:
	var materials := pending_materials(target)
	for item in materials:
		add(target.input, item, materials[item])
	target.cycle_left = 0.0
	target.reserved_mine = Vector2i(-1, -1)

func transfer(target: Building, item: String, deposit: bool, requested: int, from_input := false) -> void:
	if not buildings.has(target) or target.state != Building.State.ACTIVE or requested <= 0 or not Catalog.ITEMS.has(item):
		return
	var available := int(backpack.get(item, 0)) if deposit else backpack_free(item)
	var moved := mini(requested, available)
	if target.data().has("storage"):
		if deposit:
			moved = mini(moved, room(stock_counts(target), target.capacity("storage"), item))
			for index in moved:
				target.storage.append(item)
		else:
			moved = mini(moved, target.storage.count(item))
			for index in moved:
				target.storage.erase(item)
	elif deposit:
		if not target.accepts(item):
			return
		moved = mini(moved, input_free(target, item))
		add(target.input, item, moved)
	else:
		var source := target.input if from_input else target.output
		moved = mini(moved, int(source.get(item, 0)))
		add(source, item, -moved)
	add(backpack, item, -moved if deposit else moved)

func toggle_module(target: Building) -> void:
	if not buildings.has(target) or target.state != Building.State.ACTIVE or target.kind in ["warehouse", "wall", "greenhouse"]:
		return
	target.enabled = not target.enabled
	power.rebuild(buildings, CELL)

func advance(delta: float) -> void:
	while delta > 0.000001:
		if until_power <= 0.000001:
			power.rebuild(buildings, CELL)
			power.settle(buildings, requests_power)
			step_research()
			until_power = Catalog.POWER_PERIOD
		var step := minf(delta, minf(until_transport, until_power))
		for building in buildings:
			if building.state in [Building.State.BUILDING, Building.State.UPGRADING]:
				building.construction_left = maxf(0.0, building.construction_left - step)
				if building.state == Building.State.BUILDING:
					var total_time: float = building.data()["time"]
					var stage := 1 + floori((int(building.data().get("hp", 200)) - 1) * (1.0 - building.construction_left / total_time))
					building.hp += stage - building.stage_max_hp
					building.stage_max_hp = stage
				if building.construction_left <= 0.000001:
					finish_construction(building)
			elif building.is_running() and building.powered:
				produce(building, step)
		delta -= step
		until_power -= step
		until_transport -= step
		if until_transport <= 0.000001:
			logistics.step(buildings, occupied, self)
			until_transport = Catalog.TRANSPORT_PERIOD

func finish_construction(building: Building) -> void:
	if building.state == Building.State.UPGRADING:
		var old_max: int = building.data().get("hp", 200)
		building.kind = building.upgrade_target
		building.hp = maxi(1, building.hp + int(building.data().get("hp", 200)) - old_max)
		building.upgrade_target = ""
		building.upgrade_paid = 0
	else:
		constructions += 1
		var maximum: int = building.data().get("hp", 200)
		building.hp += maximum - building.stage_max_hp
	building.stage_max_hp = building.data().get("hp", 200)
	building.state = Building.State.ACTIVE
	power.rebuild(buildings, CELL)

func resource_stocks(building: Building) -> Dictionary:
	return resin if building.kind == "resin_mine" else ore

func available_ore(building: Building) -> Vector2i:
	var stocks := resource_stocks(building)
	for y in range(building.area.position.y, building.area.end.y):
		for x in range(building.area.position.x, building.area.end.x):
			var cell := Vector2i(x, y)
			if int(stocks.get(cell, 0)) > (player_reserved_amount if cell == player_reservation else 0):
				return cell
	return Vector2i(-1, -1)

func remaining_ore(building: Building) -> int:
	var remaining := 0
	for y in range(building.area.position.y, building.area.end.y):
		for x in range(building.area.position.x, building.area.end.x):
			remaining += int(resource_stocks(building).get(Vector2i(x, y), 0))
	return remaining

func ready_to_produce(building: Building) -> bool:
	var recipe := building.recipe()
	if recipe.is_empty():
		return false
	if building.cycle_left > 0.0:
		return true
	if room(building.output, building.capacity("output"), recipe[2]) < (int(recipe[4]) if recipe.size() > 4 else 1):
		return false
	if building.kind in ["mine", "resin_mine"]:
		return available_ore(building).x >= 0
	var ingredients := Catalog.ingredients(recipe)
	return ingredients.keys().all(func(item): return int(building.input.get(item, 0)) >= int(ingredients[item]))

func produce(building: Building, delta: float) -> void:
	if not ready_to_produce(building):
		return
	var recipe := building.recipe()
	if building.cycle_left <= 0.0:
		building.cycle_left = recipe[3]
		if building.kind in ["mine", "resin_mine"]:
			building.reserved_mine = available_ore(building)
		else:
			var ingredients := Catalog.ingredients(recipe)
			for item in ingredients:
				add(building.input, item, -int(ingredients[item]))
	var bonus: float = speed_bonus.get("gather" if building.kind in ["mine", "resin_mine"] else "industry", 0.0)
	building.cycle_left = maxf(0.0, building.cycle_left - delta * (1.0 + bonus))
	if building.cycle_left > 0.000001:
		return
	building.cycle_left = 0.0
	if building.kind in ["mine", "resin_mine"]:
		var stocks := resource_stocks(building)
		stocks[building.reserved_mine] -= 1
		if stocks[building.reserved_mine] <= 0:
			stocks.erase(building.reserved_mine)
		building.reserved_mine = Vector2i(-1, -1)
	add(building.output, recipe[2], int(recipe[4]) if recipe.size() > 4 else 1)

func requests_power(building: Building) -> bool:
	match building.kind:
		"lab":
			return not research.is_empty() and int(building.input.get("science", 0)) > 0
	if Catalog.ATTACKS.has(building.kind):
		return int(building.input.get(building.accepts_item(), 0)) > 0 and turret_target.is_valid() and turret_target.call(building) != null
	return ready_to_produce(building)

func select_research(id: String) -> void:
	if not Catalog.TECH.has(id) or tech_completed.has(id):
		return
	if research_available(id):
		research = id

func research_available(id: String) -> bool:
	return Catalog.TECH[id][2].all(func(prerequisite): return tech_completed.has(prerequisite))

func step_research() -> void:
	if research.is_empty():
		return
	var id := research
	for building in buildings:
		if building.kind != "lab" or not building.is_running() or not building.powered or int(building.input.get("science", 0)) == 0:
			continue
		add(building.input, "science", -1)
		tech_progress[id] = int(tech_progress.get(id, 0)) + 1
		if tech_progress[id] >= int(Catalog.TECH[id][1]):
			tech_completed[id] = true
			research = ""
			break

func set_recipe(building: Building, id: String) -> void:
	var recipes := building.recipes()
	if building.state != Building.State.ACTIVE or not recipes.has(id):
		return
	var required: String = recipes[id][5]
	if id == building.recipe_id or (not required.is_empty() and not tech_completed.has(required)):
		return
	cancel_job(building)
	building.recipe_id = id
