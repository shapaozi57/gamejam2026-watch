extends RefCounted

const Factory = preload("res://factory.gd")
const Map = preload("res://beta_map.gd")
const Catalog = preload("res://catalog.gd")
const CELL := Factory.CELL
const UNIT_DIAMETER := CELL * 0.6
const BUCKET_SIZE := CELL * 4
const PATHS_PER_TICK := 6
enum Route { FOLLOWING, PENDING, UNREACHABLE }
const SPECIES := {
	"grunt": [50, 0, 2.0, 0.3, 8.0, 10, 1.0, 1.0, 60.0],
	"dog": [28, 0, 3.6, 0.18, 8.0, 7, 0.8, 0.6, 60.0],
	"spitter": [55, 0, 1.8, 0.28, 8.0, 12, 5.0, 1.8, 0.0],
	"tank": [240, 3, 1.2, 0.46, 8.0, 24, 1.4, 1.8, 90.0],
	"boss": [1500, 6, 1.5, 0.65, 10.0, 45, 7.0, 2.5, 0.0],
}
const WAVE_GROUPS := [{"grunt": 16, "dog": 8, "spitter": 4, "tank": 2},
	{"boss": 1, "tank": 5, "spitter": 6, "dog": 8, "grunt": 10}]
const WAVES := [300.0, 600.0]
const REWARD_TIMES := [120.0, 240.0, 360.0, 480.0]
const REWARDS := {
	"speed": "机动强化 · 移速 +10%", "health": "生存强化 · 生命上限 +20%",
	"attack": "武器强化 · 攻击力 +20%", "industry": "工业强化 · 生产速度 +20%",
	"gather": "采集强化 · 自动采集速度 +20%", "defense": "防御强化 · 防御建筑攻击力 +20%",
	"turret_kit": "防御支援 · 弩车塔预制件", "furnace_kit": "工业支援 · 冶铁炉预制件",
	"crossbow": "武器支援 · 复合弩"
}
const OPENING := [
	"系统｜系统启动完成，正在恢复核心指令……",
	"系统｜生化灾难已摧毁人类文明。保护最后的纯净人类，是你的最高使命。",
	"主角｜确认任务。建立生产设施，恢复工业能力，确保人类存续。",
	"系统｜请使用 WASD 移动，在废金属堆上长按 F 采集资源，建立基础生产及供电设施。",
	"系统｜人类温室预制件已存入背包。请在做好防御准备后建造温室。温室建成后，怪物将陆续发动进攻。",
	"主角｜明白。行动开始。"
]
const RECRUIT_START := [
	"战斗机器人｜检测到高级人工智能单位。当前小队物资不足，申请补给。",
	"主角｜我可以提供所需物资。你们愿意协助我保护人类吗？",
	"战斗机器人｜请求 20 个废金属锭。补给完成后，本小队将接受你的阵营识别协议。"
]
const RECRUIT_END := [
	"战斗机器人｜补给确认。阵营识别协议更新完成。",
	"战斗机器人｜本小队将自主执行区域防御任务。",
	"主角｜欢迎加入。"
]

class Unit:
	var point: Vector2
	var previous_point: Vector2
	var facing := Vector2.RIGHT
	var stride := 0.0
	var attack_pose := 0.0
	var species := "grunt"
	var max_hp := 50
	var body_radius := 0.3
	var armor := 0
	var fire_left := 0.0
	var fire_tick := 0.0
	var blocked_for := 0.0
	var rvo_layer := 0
	var siege_cell := Vector2i(-1, -1)
	var siege_retry := 0.0
	var home: Vector2
	var patrol: Vector2
	var hp: int
	var faction: String
	var wave: int
	var robot: bool
	var delay := 0.0
	var slow := 0.0
	var wait := 0.0
	var dead_for := 0.0
	var path: Array[Vector2i] = []
	var route_goal := Vector2i(-1, -1)
	var route_task := ""
	var route_endpoint := Vector2i(-1, -1)
	var failed_routes: Dictionary = {}
	var flow_waypoint := Vector2i(-1, -1)
	var nav_revision := -1
	var rvo_agent := RID()
	var rvo_velocity := Vector2.ZERO
	var rvo_ready := false
	var desired_velocity := Vector2.ZERO

	func receive_safe_velocity(velocity: Vector2) -> void:
		rvo_velocity = velocity
		rvo_ready = true

	func _init(place: Vector2, side: String, wave_index: int, is_robot: bool) -> void:
		point = place
		previous_point = place
		home = place
		patrol = place
		faction = side
		wave = wave_index
		robot = is_robot
		max_hp = 100 if robot else 50
		armor = 5 if robot else 0
		hp = max_hp

var map := Map.new()
var units: Array[Unit] = []
var bolts: Array[Dictionary] = []
var time_total := 0.0
var defense_time := 0.0
var defending := false
var outcome := ""
var wave_count := 0
var wave_sites: Dictionary = {}
var wave_warning: Dictionary = {}
var wave_retry := 0.0
var wave_attempts := 0
var flow_error := ""
var remains: Array[Dictionary] = []
const DEFENSE_FLASH_TIME := 0.24
var defense_flashes: Array[Dictionary] = []
var cleared: Dictionary = {}
var reward_events: Dictionary = {}
var reward_queue := 0
var offers: Array = []
var buffs: Dictionary = {}
var kills := 0
var deaths := 0
var respawn_left := 0.0
var quest := 0
var explored: Dictionary = {}
var observed_ore: Dictionary = {}
var observed_resin: Dictionary = {}
var vision_sources: Array[Vector3] = []
var nav := AStarGrid2D.new()
var nav_revision := -1
var paths_left := PATHS_PER_TICK
var buckets: Dictionary = {}
var rvo_map := RID()
var flow_target: Factory.Building
var flow_next: Dictionary = {}
var wide_nav := AStarGrid2D.new()
var wide_flow: Dictionary = {}

func initialize(factory: Factory, seed_value: int) -> bool:
	if not map.generate(seed_value):
		return false
	factory.ground = map.terrain
	factory.ore = map.deposits
	factory.resin = map.resin
	factory.backpack = {"ingot": 10, "armor": 1, "greenhouse_kit": 1}
	factory.backpack_capacity = 30
	factory.spawn_cell = map.spawn
	factory.require_visibility = true
	var reachable := map.reachable_land()
	for point in map.camps:
		spawn_monsters(point, {"grunt": 3, "dog": 1, "spitter": 1}, -1, reachable)
	spawn_group(map.npc, 3, "neutral", -1, true, reachable)
	return true

func spawn_group(center: Vector2i, count: int, side: String, wave: int, robot: bool, reachable: Dictionary) -> void:
	var candidates := map.land_near(center, 4, reachable)
	for unit in units:
		if unit.hp > 0:
			candidates.erase(Factory.cell_at(unit.point))
	for index in mini(count, candidates.size()):
		var selected := map.rng.randi_range(0, candidates.size() - 1)
		var point := Factory.center(candidates[selected])
		candidates.remove_at(selected)
		units.append(Unit.new(point, side, wave, robot))

func spawn_monsters(center: Vector2i, composition: Dictionary, wave: int, reachable: Dictionary) -> bool:
	var candidates := map.land_near(center, 4, reachable)
	var group: Array[Unit] = []
	for species in composition:
		var data: Array = SPECIES[species]
		for index in composition[species]:
			var eligible: Array[Vector2i] = []
			for cell in candidates:
				var point := Factory.center(cell)
				var radius: float = data[3]
				if units.any(func(unit: Unit): return unit.hp > 0 and point.distance_to(unit.point) < (unit.body_radius + radius) * CELL):
					continue
				if group.any(func(unit: Unit): return point.distance_to(unit.point) < (unit.body_radius + radius) * CELL):
					continue
				if radius > 0.5 and not wide_flow.has(cell):
					continue
				eligible.append(cell)
			if eligible.is_empty():
				return false
			var cell := eligible[map.rng.randi_range(0, eligible.size() - 1)]
			candidates.erase(cell)
			var unit := Unit.new(Factory.center(cell), "monster", wave, false)
			unit.species = species
			unit.max_hp = data[0]
			unit.hp = unit.max_hp
			unit.armor = data[1]
			unit.body_radius = data[3]
			group.append(unit)
	units.append_array(group)
	return true

func register_rvo_agent(unit: Unit) -> void:
	if not rvo_map.is_valid():
		rvo_map = NavigationServer2D.map_create()
		NavigationServer2D.map_set_active(rvo_map, true)
	var agent := NavigationServer2D.agent_create()
	unit.rvo_agent = agent
	NavigationServer2D.agent_set_map(agent, rvo_map)
	NavigationServer2D.agent_set_position(agent, unit.point)
	NavigationServer2D.agent_set_radius(agent, unit.body_radius * CELL)
	NavigationServer2D.agent_set_neighbor_distance(agent, CELL * 2.5)
	NavigationServer2D.agent_set_max_neighbors(agent, 12)
	NavigationServer2D.agent_set_time_horizon_agents(agent, 0.5)
	NavigationServer2D.agent_set_max_speed(agent, CELL * 3.6)
	NavigationServer2D.agent_set_avoidance_enabled(agent, true)
	NavigationServer2D.agent_set_avoidance_callback(agent, unit.receive_safe_velocity)

func release_agent(unit: Unit) -> void:
	if unit.rvo_agent.is_valid():
		NavigationServer2D.free_rid(unit.rvo_agent)
		unit.rvo_agent = RID()
		unit.rvo_ready = false

func close() -> void:
	for unit in units:
		release_agent(unit)
	if rvo_map.is_valid():
		NavigationServer2D.free_rid(rvo_map)
		rvo_map = RID()

func bucket_at(point: Vector2) -> Vector2i:
	return Vector2i((point / BUCKET_SIZE).floor())

func nearby(point: Vector2, reach: float) -> Array[Unit]:
	var result: Array[Unit] = []
	var first := bucket_at(point - Vector2.ONE * reach)
	var last := bucket_at(point + Vector2.ONE * reach)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			result.append_array(buckets.get(Vector2i(x, y), []))
	return result

func vision(factory: Factory, player: Vector2, alive: bool) -> void:
	vision_sources.clear()
	if alive:
		vision_sources.append(Vector3(player.x, player.y, 7 * CELL))
	for building in factory.buildings:
		if building.state == Factory.Building.State.ACTIVE or building.upgrade_in_progress():
			var point := building.center_point()
			vision_sources.append(Vector3(point.x, point.y, float(building.data().get("sight", 3)) * CELL))
	for unit in units:
		if unit.hp > 0 and unit.faction == "player":
			vision_sources.append(Vector3(unit.point.x, unit.point.y, 8 * CELL))
	factory.visible.clear()
	for source in vision_sources:
		var center := Vector2(source.x, source.y)
		var first := Factory.cell_at(center - Vector2.ONE * source.z).max(Vector2i.ZERO)
		var last := Factory.cell_at(center + Vector2.ONE * source.z).min(Factory.MAP_SIZE - Vector2i.ONE)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var cell := Vector2i(x, y)
				var farthest := (Factory.center(cell) - center).abs() + Vector2.ONE * CELL * 0.5
				if farthest.length_squared() > source.z * source.z:
					continue
				factory.visible[cell] = true
				explored[cell] = true
				if factory.ore.has(cell):
					observed_ore[cell] = factory.ore[cell]
				else:
					observed_ore.erase(cell)
				if factory.resin.has(cell):
					observed_resin[cell] = factory.resin[cell]
				else:
					observed_resin.erase(cell)

func can_see(point: Vector2) -> bool:
	for source in vision_sources:
		if point.distance_squared_to(Vector2(source.x, source.y)) <= source.z * source.z:
			return true
	return false

func nearest_monster(unit: Unit, reach: float) -> Unit:
	var best: Unit
	var distance := reach
	for enemy in nearby(unit.point, reach):
		if enemy.faction != "monster" or enemy.hp <= 0:
			continue
		var candidate := unit.point.distance_to(enemy.point)
		if candidate <= distance and (candidate <= 1.8 * CELL or not route_failed(unit, enemy.point, "chase")):
			distance = candidate
			best = enemy
	return best

func hit(unit: Unit, damage: int, slows := true) -> void:
	if unit.hp <= 0:
		return
	unit.hp = maxi(0, unit.hp - Factory.damage_after_armor(damage, unit.armor))
	if slows:
		unit.slow = 0.5
	if unit.hp == 0:
		release_agent(unit)
		if unit.faction == "monster":
			kills += 1

func melee(origin: Vector2, direction: Vector2, reach: float, half_angle: float, point: Vector2, radius: float) -> bool:
	var offset := point - origin
	if offset.length_squared() <= radius * radius:
		return true
	var angle := direction.angle_to(offset)
	var nearest := direction.rotated(clampf(angle, -half_angle, half_angle))
	var distance := clampf(offset.dot(nearest), 0.0, reach)
	return offset.distance_squared_to(nearest * distance) <= radius * radius

func shoot(origin: Vector2, heading: Vector2, damage: int, kind := "crossbow", target: Unit = null, game = null) -> void:
	var config: Array = Catalog.ATTACKS[kind]
	var reach: float = config[3] * CELL
	if config[0] == "fire":
		for unit in units:
			if unit.hp > 0 and unit.faction == "monster" and melee(origin, heading, reach, deg_to_rad(32.5), unit.point, unit.body_radius * CELL) and (game == null or line_clear(game.factory, origin, unit.point)):
				hit(unit, damage, false)
				if unit.hp > 0:
					if unit.fire_left <= 0.0:
						unit.fire_tick = 0.5
					unit.fire_left = 3.0
		defense_flashes.append({"point": origin + heading * reach * 0.55, "left": DEFENSE_FLASH_TIME})
		return
	var bolt := {"point": origin, "heading": heading, "left": reach, "damage": damage, "hits": [],
		"config": config, "target": target, "kind": kind}
	bolts.append(bolt)
	if config[0] == "beam":
		defense_flashes.append({"origin": origin, "point": origin + heading * reach, "left": DEFENSE_FLASH_TIME, "beam": true, "friendly": true})
		if game != null:
			advance_bolt(bolt, reach, game.factory, game)

func step_bolts(delta: float, factory: Factory, game = null) -> void:
	for bolt: Dictionary in bolts.duplicate():
		var config: Array = bolt.config
		advance_bolt(bolt, minf(bolt.left, float(config[5]) * CELL * delta), factory, game)

func advance_bolt(bolt: Dictionary, distance: float, factory: Factory, game) -> void:
	if distance <= 0.0:
		return
	var start: Vector2 = bolt.point
	var target: Unit = bolt.target
	if target != null and target.hp > 0 and not target.point.is_equal_approx(start):
		bolt.heading = start.direction_to(target.point)
	var step: Vector2 = bolt.heading * distance
	var config: Array = bolt.config
	var contacts: Array[Dictionary] = []
	var samples := maxi(1, ceili(distance / 4.0))
	var stop := 1.0
	var boundary := false
	var blocked := false
	var enemy: bool = bolt.get("enemy", false)
	var source_cell: Vector2i = bolt.get_or_add("source_cell", Factory.cell_at(start))
	var source: Factory.Building = factory.occupied.get(source_cell)
	for index in range(1, samples + 1):
		var along := float(index) / samples
		var cell := Factory.cell_at(start + step * along)
		if not Map.BOUNDS.has_point(cell):
			stop = along
			boundary = true
			break
		var obstacle: Factory.Building = factory.occupied.get(cell)
		if factory.ground.get(cell) == "ruin" or (not enemy and obstacle != null and obstacle != source and obstacle.kind == "wall"):
			stop = along
			blocked = true
			break
	for unit in units:
		if unit.hp <= 0 or unit.faction != ("player" if enemy else "monster") or unit in bolt.hits:
			continue
		var along := clampf(step.dot(unit.point - start) / step.length_squared(), 0.0, 1.0)
		if along <= stop and unit.point.distance_to(start + step * along) <= CELL * (unit.body_radius + float(config[6])):
			contacts.append({"unit": unit, "along": along})
	if enemy and game != null:
		if game.player_hp > 0:
			var offset: Vector2 = game.player - start
			var along := clampf(step.dot(offset) / step.length_squared(), 0.0, 1.0)
			if along <= stop and offset.distance_to(step * along) <= CELL * (0.3 + float(config[6])):
				contacts.append({"player": true, "along": along})
		for building in factory.buildings:
			var box := Factory.world_rect(building.area).grow(float(config[6]) * CELL)
			for index in range(1, ceili(stop * samples) + 1):
				var along := float(index) / samples
				if box.has_point(start + step * along):
					contacts.append({"building": building, "along": along})
					break
	contacts.sort_custom(func(a, b): return a.along < b.along)
	var burst: bool = config[0] == "blast"
	var impact := blocked or boundary
	for contact in contacts:
		if burst:
			stop = contact.along
			impact = true
			break
		if contact.has("unit"):
			hit(contact.unit, bolt.damage, bolt.kind in ["crossbow", "turret"])
			bolt.hits.append(contact.unit)
		elif contact.has("building"):
			damage_structure(factory, contact.building, start + step * float(contact.along), bolt.damage)
			bolt.hits.append(contact.building)
		else:
			game.hurt_player(bolt.damage)
			bolt.hits.append(game)
		if bolt.hits.size() > int(config[7]):
			impact = true
			stop = float(contact.along)
			break
	bolt.point = start + step * stop
	bolt.left -= distance
	if not impact and bolt.left > 0.001:
		return
	bolts.erase(bolt)
	if burst and not boundary:
		for unit in units:
			if unit.faction == "monster" and unit.hp > 0 and unit.point.distance_to(bolt.point) <= (1.8 + unit.body_radius) * CELL and line_clear(factory, bolt.point, unit.point):
				hit(unit, bolt.damage, false)
		defense_flashes.append({"point": bolt.point, "left": DEFENSE_FLASH_TIME, "blast": true})

func damage_structure(factory: Factory, building: Factory.Building, point: Vector2, damage: int) -> void:
	factory.damage_building(building, damage)
	defense_flashes.append({"point": point, "left": DEFENSE_FLASH_TIME, "core": building.kind == "greenhouse"})
	if building.hp == 0:
		remains.append({"area": Factory.world_rect(building.area), "left": 0.8})

func rebuild_paths(factory: Factory) -> void:
	nav.region = Map.BOUNDS
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	nav.fill_solid_region(nav.region, false)
	for cell in factory.ground:
		nav.set_point_solid(cell)
	for cell in factory.occupied:
		if factory.occupied[cell].blocks_movement():
			nav.set_point_solid(cell)
	wide_nav.region = nav.region
	wide_nav.diagonal_mode = nav.diagonal_mode
	wide_nav.update()
	wide_nav.fill_solid_region(wide_nav.region, false)
	for y in Map.SIZE:
		for x in Map.SIZE:
			var cell := Vector2i(x, y)
			if not is_walkable(cell) or Factory.DIRECTIONS.any(func(edge): return not is_walkable(cell + edge)):
				wide_nav.set_point_solid(cell)
	nav_revision = factory.layout_revision
	flow_target = null
	flow_next.clear()
	wide_flow.clear()
	for unit in units:
		unit.path.clear()
		unit.nav_revision = -1
		unit.failed_routes.clear()
		unit.flow_waypoint = Vector2i(-1, -1)
		unit.siege_cell = Vector2i(-1, -1)
		unit.rvo_ready = false

func is_walkable(cell: Vector2i) -> bool:
	return nav.is_in_boundsv(cell) and not nav.is_point_solid(cell)

func approach_cells(building: Factory.Building, grid: AStarGrid2D = nav, reach := CELL) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var perimeter := building.area.grow(ceili(reach / CELL + 0.5))
	for y in range(perimeter.position.y, perimeter.end.y):
		for x in range(perimeter.position.x, perimeter.end.x):
			var cell := Vector2i(x, y)
			if not building.area.has_point(cell) and grid.is_in_boundsv(cell) and not grid.is_point_solid(cell) and Factory.distance_to(building.area, Factory.center(cell)) <= reach:
				cells.append(cell)
	return cells

func greenhouse_flow(factory: Factory, wide := false) -> Dictionary:
	if nav_revision != factory.layout_revision:
		rebuild_paths(factory)
	if flow_target != factory.greenhouse:
		flow_target = factory.greenhouse
		flow_next.clear()
		wide_flow.clear()
		if flow_target != null:
			build_flow(flow_next, nav, CELL)
			build_flow(wide_flow, wide_nav, CELL * 7.0)
	return wide_flow if wide else flow_next

func build_flow(field: Dictionary, grid: AStarGrid2D, reach: float) -> void:
	var queue := approach_cells(flow_target, grid, reach)
	for cell in queue:
		field[cell] = cell
	var index := 0
	while index < queue.size():
		var cell := queue[index]
		index += 1
		for direction: Vector2i in Factory.DIRECTIONS:
			var neighbor := cell + direction
			if grid.is_in_boundsv(neighbor) and not grid.is_point_solid(neighbor) and not field.has(neighbor):
				field[neighbor] = cell
				queue.append(neighbor)

func choose_attack_cell(unit: Unit, building: Factory.Building, grid: AStarGrid2D) -> Vector2i:
	var start := Factory.cell_at(unit.point)
	if paths_left <= 0 or grid.is_point_solid(start):
		return Vector2i(-1, -1)
	paths_left -= 1
	var reach: float = SPECIES[unit.species][6] * CELL
	var cells := approach_cells(building, grid, reach)
	cells.sort_custom(func(a: Vector2i, b: Vector2i): return a.distance_squared_to(start) < b.distance_squared_to(start))
	for cell in cells:
		var point := Factory.center(cell)
		var occupied := nearby(point, CELL * 1.3).any(func(other: Unit):
			return other != unit and other.hp > 0 and point.distance_to(other.point) < (unit.body_radius + other.body_radius) * CELL)
		if not occupied and not grid.get_id_path(start, cell).is_empty():
			return cell
	return Vector2i(-1, -1)

func route_failed(unit: Unit, goal: Vector2, task: String) -> bool:
	var failures: Dictionary = unit.failed_routes.get(task, {})
	return failures.has(Factory.cell_at(goal))

func move_actor(unit: Unit, goal: Vector2, speed: float, delta: float, game, task: String, building: Factory.Building = null) -> Route:
	if nav_revision != game.factory.layout_revision:
		rebuild_paths(game.factory)
	var start := Factory.cell_at(unit.point)
	var destination := Factory.cell_at(goal)
	var grid := wide_nav if unit.body_radius > 0.5 else nav
	if unit.wave >= 0 and building != null and building == game.factory.greenhouse:
		if unit.blocked_for >= 0.65 and unit.siege_retry <= 0.0:
			unit.siege_retry = 1.0
			unit.siege_cell = choose_attack_cell(unit, building, grid)
			unit.flow_waypoint = Vector2i(-1, -1)
		if unit.siege_cell.x >= 0:
			return move_actor(unit, Factory.center(unit.siege_cell), speed, delta, game, "siege_alternate")
		if unit.blocked_for >= 0.65 and unit.siege_retry > 0.0:
			return Route.PENDING
		var field := greenhouse_flow(game.factory, unit.body_radius > 0.5)
		if field.has(start):
			unit.nav_revision = -1
			if not field.has(unit.flow_waypoint) or unit.point.distance_to(Factory.center(unit.flow_waypoint)) < 3:
				unit.flow_waypoint = field[start]
			steer(unit, Factory.center(unit.flow_waypoint), speed, delta, game)
			return Route.FOLLOWING
	unit.flow_waypoint = Vector2i(-1, -1)

	if route_failed(unit, goal, task):
		return Route.UNREACHABLE
	if unit.nav_revision != nav_revision or unit.route_goal != destination or unit.route_task != task:
		if paths_left <= 0:
			return Route.PENDING
		paths_left -= 1
		unit.nav_revision = nav_revision
		unit.route_goal = destination
		unit.route_task = task
		unit.path.clear()
		var endpoints: Array[Vector2i] = []
		if building != null and building.blocks_movement():
			endpoints = approach_cells(building, grid, float(SPECIES[unit.species][6]) * CELL)
			endpoints.sort_custom(func(a: Vector2i, b: Vector2i): return a.distance_squared_to(start) < b.distance_squared_to(start))
		elif is_walkable(destination):
			endpoints.append(destination)
		if grid.is_in_boundsv(start) and not grid.is_point_solid(start):
			for endpoint in endpoints:
				unit.path = grid.get_id_path(start, endpoint)
				if not unit.path.is_empty():
					unit.route_endpoint = endpoint
					break
		if unit.path.is_empty():
			if not unit.failed_routes.has(task):
				unit.failed_routes[task] = {}
			unit.failed_routes[task][destination] = true
			return Route.UNREACHABLE
	steer(unit, Factory.center(unit.path[0]) if not unit.path.is_empty() else (
		goal if unit.route_endpoint == destination else Factory.center(unit.route_endpoint)), speed, delta, game)
	while not unit.path.is_empty() and unit.point.distance_to(Factory.center(unit.path[0])) < 3:
		unit.path.pop_front()
	return Route.FOLLOWING

func steer(unit: Unit, waypoint: Vector2, speed: float, delta: float, game) -> void:
	if delta <= 0:
		return
	var distance := unit.point.distance_to(waypoint)
	unit.desired_velocity = unit.point.direction_to(waypoint) * minf(speed, distance / delta)
	var velocity := unit.desired_velocity
	# The server callback supplies the velocity for the next physics step.
	if unit.rvo_ready and not velocity.is_zero_approx():
		velocity = unit.rvo_velocity.limit_length(velocity.length())
	var candidate: Vector2 = game.move_unit(unit.point, velocity * delta, game.player, game.player_hp > 0, unit.body_radius * CELL)
	for other in nearby(candidate, (unit.body_radius + 0.65) * CELL):
		if other == unit or other.hp <= 0:
			continue
		var distance_squared := candidate.distance_squared_to(other.point)
		var separation := (unit.body_radius + other.body_radius) * CELL
		if distance_squared < separation * separation and distance_squared < unit.point.distance_squared_to(other.point):
			unit.blocked_for += delta
			return
	var old_bucket := bucket_at(unit.point)
	var new_bucket := bucket_at(candidate)
	if old_bucket != new_bucket:
		buckets[old_bucket].erase(unit)
		if not buckets.has(new_bucket):
			buckets[new_bucket] = []
		buckets[new_bucket].append(unit)
	var movement := candidate - unit.point
	if movement.length() < speed * delta * 0.18 and distance > 7:
		unit.blocked_for += delta
	else:
		unit.blocked_for = 0.0
	if not movement.is_zero_approx():
		unit.facing = movement.normalized()
		unit.stride = fposmod(unit.stride + movement.length() * TAU / (CELL * 0.65), TAU)
	unit.point = candidate

func step_units(delta: float, game) -> void:
	var factory: Factory = game.factory
	if nav_revision != factory.layout_revision:
		rebuild_paths(factory)
	paths_left = PATHS_PER_TICK
	buckets.clear()
	for unit in units:
		if unit.hp > 0:
			var bucket := bucket_at(unit.point)
			if not buckets.has(bucket):
				buckets[bucket] = []
			buckets[bucket].append(unit)
	for wreck in remains.duplicate():
		wreck.left -= delta
		if wreck.left <= 0:
			remains.erase(wreck)
	for unit in units.duplicate():
		unit.previous_point = unit.point
		if unit.hp <= 0:
			release_agent(unit)
			unit.dead_for += delta
			if unit.dead_for >= 5:
				units.erase(unit)
			continue
		if unit.fire_left > 0.0:
			var elapsed := minf(unit.fire_left, delta)
			unit.fire_left -= elapsed
			unit.fire_tick -= elapsed
			while unit.hp > 0 and unit.fire_tick <= 0.00001:
				hit(unit, 6, false)
				unit.fire_tick += 0.5
			if unit.hp <= 0:
				continue
		unit.delay = maxf(0, unit.delay - delta)
		unit.attack_pose = maxf(0, unit.attack_pose - delta)
		unit.siege_retry = maxf(0, unit.siege_retry - delta)
		unit.slow = maxf(0, unit.slow - delta)
		unit.desired_velocity = Vector2.ZERO
		if unit.faction == "monster":
			step_monster(unit, delta, game)
		else:
			var target := nearest_monster(unit, 8 * CELL) if unit.faction == "player" else null
			if target == null:
				patrol_unit(unit, delta, game)
			elif unit.point.distance_to(target.point) <= 1.8 * CELL:
				unit.facing = unit.point.direction_to(target.point)
				if unit.delay == 0:
					hit(target, 20)
					unit.delay = 0.5
					unit.attack_pose = 0.18
			elif move_actor(unit, target.point, (1.5 if unit.slow > 0 else 3.0) * CELL, delta, game, "chase") == Route.UNREACHABLE:
				patrol_unit(unit, delta, game)
		if unit.hp > 0 and (unit.faction == "monster" or unit.faction == "player"):
			if not unit.rvo_agent.is_valid():
				register_rvo_agent(unit)
			var layer := 1 if unit.faction == "monster" else 2
			if unit.rvo_layer != layer:
				unit.rvo_layer = layer
				NavigationServer2D.agent_set_avoidance_layers(unit.rvo_agent, layer)
				NavigationServer2D.agent_set_avoidance_mask(unit.rvo_agent, layer)
			NavigationServer2D.agent_set_position(unit.rvo_agent, unit.point)
			NavigationServer2D.agent_set_velocity(unit.rvo_agent, unit.desired_velocity)

func patrol_unit(unit: Unit, delta: float, game) -> void:
	if unit.point.distance_to(unit.patrol) >= 8:
		var speed: float = (3.0 if unit.robot else float(SPECIES[unit.species][2])) * CELL
		if move_actor(unit, unit.patrol, speed * (0.5 if unit.slow > 0 else 1.0), delta, game, "patrol") != Route.UNREACHABLE:
			return
		unit.patrol = unit.point
	unit.wait += delta
	if unit.wait >= 1.0:
		unit.wait = 0.0
		var candidate := unit.home + Vector2.from_angle(map.rng.randf() * TAU) * map.rng.randf_range(0, 4) * CELL
		if is_walkable(Factory.cell_at(candidate)) and not route_failed(unit, candidate, "patrol"):
			unit.patrol = candidate

func step_monster(unit: Unit, delta: float, game) -> void:
	var factory: Factory = game.factory
	var target = null
	var goal := unit.home
	var closest := INF
	var stats: Array = SPECIES[unit.species]
	var reach: float = CELL * stats[4]
	var attack_range: float = CELL * stats[6]
	if unit.wave < 0 and unit.point.distance_to(unit.home) > 12 * CELL:
		if move_actor(unit, unit.home, 2 * CELL, delta, game, "return") != Route.UNREACHABLE:
			return
	if game.player_hp > 0 and unit.point.distance_to(game.player) <= reach:
		var distance: float = unit.point.distance_to(game.player)
		if distance <= 1.3 * CELL or not route_failed(unit, game.player, "chase"):
			target = game
			goal = game.player
			closest = distance
	for friend in nearby(unit.point, reach):
		if friend.hp <= 0 or friend.faction != "player":
			continue
		var distance := unit.point.distance_to(friend.point)
		if distance <= reach and distance < closest and (distance <= 1.3 * CELL or not route_failed(unit, friend.point, "chase")):
			target = friend
			goal = friend.point
			closest = distance
	for building in factory.buildings:
		var distance := Factory.distance_to(building.area, unit.point)
		if distance <= reach and distance < closest:
			if distance <= CELL or not route_failed(unit, building.center_point(), "siege"):
				var rect := Factory.world_rect(building.area)
				goal = unit.point.clamp(rect.position, rect.end)
				target = building
				closest = distance
	if target == null and unit.wave >= 0 and defense_time >= float(wave_warning.get(unit.wave, INF)) and factory.greenhouse != null:
		target = factory.greenhouse
		var rect := Factory.world_rect(factory.greenhouse.area)
		goal = unit.point.clamp(rect.position, rect.end)
		closest = unit.point.distance_to(goal)
	if target == null:
		if unit.wave < 0:
			patrol_unit(unit, delta, game)
	elif closest <= attack_range + (0.0 if target is Factory.Building or stats[8] == 0 else CELL * 0.3) and (unit.species not in ["spitter", "boss"] or line_clear(factory, unit.point, goal, target as Factory.Building)):
		unit.facing = unit.point.direction_to(goal)
		if unit.delay == 0.0:
			unit.delay = stats[7]
			unit.attack_pose = 0.22
			var heading := unit.point.direction_to(goal)
			var damage: int = stats[5]
			if unit.species in ["spitter", "boss"]:
				var beam := unit.species == "boss"
				var config := ["beam" if beam else "bolt", "", damage, stats[6], stats[7], 8.0, 0.35 if beam else 0.12, 0]
				var bolt := {"point": unit.point, "heading": heading, "left": attack_range, "damage": damage,
					"hits": [], "config": config, "target": null, "kind": unit.species, "enemy": true}
				bolts.append(bolt)
				if beam:
					defense_flashes.append({"origin": unit.point, "point": goal, "left": DEFENSE_FLASH_TIME, "beam": true})
					advance_bolt(bolt, attack_range, factory, game)
				return
			var angle := deg_to_rad(float(stats[8]) * 0.5)
			for friend in nearby(unit.point, attack_range + CELL):
				if friend.hp > 0 and friend.faction == "player" and melee(unit.point, heading, attack_range, angle, friend.point, friend.body_radius * CELL):
					hit(friend, damage)
			if game.player_hp > 0 and melee(unit.point, heading, attack_range, angle, game.player, 0.3 * CELL):
				game.hurt_player(damage)
			for building in factory.buildings.duplicate():
				var rect := Factory.world_rect(building.area)
				var contact := unit.point.clamp(rect.position, rect.end)
				if melee(unit.point, heading, attack_range, angle, contact, 0.001):
					damage_structure(factory, building, contact, damage)

	else:
		var building := target as Factory.Building
		var task := "chase" if building == null else "siege"
		var route_goal := goal if building == null else building.center_point()
		if move_actor(unit, route_goal, float(stats[2]) * (0.5 if unit.slow > 0 else 1.0) * CELL, delta, game, task, building) == Route.UNREACHABLE:
			patrol_unit(unit, delta, game)

func step_defenses(delta: float, factory: Factory, game = null) -> void:
	for index in range(defense_flashes.size() - 1, -1, -1):
		defense_flashes[index].left -= delta
		if defense_flashes[index].left <= 0.0:
			defense_flashes.remove_at(index)
	for building in factory.buildings.duplicate():
		if not building.is_running():
			continue
		building.action_delay = maxf(0, building.action_delay - delta)
		if building.kind == "wire":
			var triggered := false
			for unit in units:
				if unit.hp > 0 and unit.faction == "monster" and building.area.has_point(Factory.cell_at(unit.point)):
					hit(unit, 25)
					triggered = true
			if triggered:
				defense_flashes.append({"point": building.center_point(), "left": DEFENSE_FLASH_TIME})
				factory.erase_building(building)
		elif Catalog.ATTACKS.has(building.kind) and building.powered and building.action_delay == 0:
			var config: Array = Catalog.ATTACKS[building.kind]
			if int(building.input.get(config[1], 0)) <= 0:
				continue
			var enemy := turret_enemy(building, factory)
			if enemy != null:
				Factory.add(building.input, config[1], -1)
				var target: Unit = enemy if config[0] == "tracking" else null
				shoot(building.center_point(), building.center_point().direction_to(enemy.point),
					roundi(float(config[2]) * (1.0 + float(buffs.get("defense", 0)))), building.kind, target, game)
				building.action_delay = config[4]

func turret_enemy(building: Factory.Building, factory: Factory) -> Unit:
	var best: Unit
	var origin := building.center_point()
	var distance: float = Catalog.ATTACKS[building.kind][3] * CELL
	for unit in units:
		if unit.faction != "monster" or unit.hp <= 0:
			continue
		var candidate := origin.distance_to(unit.point)
		if candidate <= distance and line_clear(factory, origin, unit.point):
			best = unit
			distance = candidate
	return best

func line_clear(factory: Factory, origin: Vector2, target: Vector2, destination: Factory.Building = null) -> bool:
	var source := factory.building_at(origin)
	var count := maxi(1, ceili(origin.distance_to(target) / (CELL * 0.2)))
	for index in range(1, count):
		var cell := Factory.cell_at(origin.lerp(target, float(index) / count))
		var building: Factory.Building = factory.occupied.get(cell)
		if factory.ground.get(cell) == "ruin" or (building != null and building != source and building != destination and building.kind == "wall"):
			return false
	return true

func step_flow(delta: float, game) -> void:
	if not outcome.is_empty() or not flow_error.is_empty():
		return
	var factory: Factory = game.factory
	time_total += delta
	if factory.greenhouse_lost:
		outcome = "防守失败 · 人类温室被摧毁"
		return
	if not defending and factory.greenhouse != null and factory.greenhouse.state == Factory.Building.State.ACTIVE:
		defending = true
	if not defending:
		return
	defense_time += delta
	if wave_count < WAVES.size() and defense_time >= WAVES[wave_count] and defense_time >= wave_retry:
		var reachable := greenhouse_flow(factory).duplicate()
		for cell in factory.occupied:
			reachable.erase(cell)
		for unit in units:
			if unit.hp > 0:
				reachable.erase(Factory.cell_at(unit.point))
		reachable.erase(Factory.cell_at(game.player))
		var center := map.edge_spawn(reachable)
		if center.x >= 0 and spawn_monsters(center, WAVE_GROUPS[wave_count], wave_count, reachable):
			wave_sites[wave_count] = center
			wave_warning[wave_count] = defense_time + 30
			wave_count += 1
			wave_attempts = 0
		else:
			wave_attempts += 1
			wave_retry = defense_time + 1
			if wave_attempts >= 10:
				flow_error = "无法找到合法入侵区域 · 种子 %d" % map.seed_value
				return
	for index in wave_count:
		if not cleared.has(index) and not units.any(func(unit: Unit): return unit.wave == index and unit.hp > 0):
			cleared[index] = true
			if index < WAVES.size() - 1:
				reward_queue += 1
	if cleared.size() == WAVES.size():
		outcome = "防守胜利 · 人类温室仍然存活"
		return
	for threshold in REWARD_TIMES:
		if defense_time >= threshold and not reward_events.has(threshold):
			reward_events[threshold] = true
			reward_queue += 1
	if reward_queue > 0 and offers.is_empty():
		var pool := REWARDS.keys()
		for index in 3:
			var choice := map.rng.randi_range(0, pool.size() - 1)
			offers.append(pool.pop_at(choice))

func claim(id: String, factory: Factory) -> void:
	if not id in offers or reward_queue <= 0:
		return
	if Catalog.ITEMS.has(id):
		Factory.add(factory.backpack, id, 1)
	else:
		buffs[id] = float(buffs.get(id, 0)) + (0.1 if id == "speed" else 0.2)
	factory.speed_bonus = buffs
	reward_queue -= 1
	offers.clear()
