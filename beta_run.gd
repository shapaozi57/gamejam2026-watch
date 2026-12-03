extends RefCounted

const Factory = preload("res://factory.gd")
const Map = preload("res://beta_map.gd")
const Catalog = preload("res://catalog.gd")
const CELL := Factory.CELL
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
	var route_time := 0.0
	var route_reached := false

	func _init(place: Vector2, side: String, wave_index: int, is_robot: bool) -> void:
		point = place
		home = place
		patrol = place
		faction = side
		wave = wave_index
		robot = is_robot
		hp = 100 if robot else 50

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
var vision_sources: Array[Vector3] = []
var nav := AStarGrid2D.new()
var nav_revision := -1

func initialize(factory: Factory, seed_value: int) -> bool:
	if not map.generate(seed_value):
		return false
	factory.ground = map.terrain
	factory.ore = map.deposits
	factory.backpack = {"ingot": 10, "armor": 1, "greenhouse_kit": 1}
	factory.backpack_capacity = 30
	factory.spawn_cell = map.spawn
	factory.require_visibility = true
	var reachable := map.reachable_land()
	for point in map.camps:
		spawn_group(point, 5, "monster", -1, false, reachable)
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

func can_see(point: Vector2) -> bool:
	for source in vision_sources:
		if point.distance_squared_to(Vector2(source.x, source.y)) <= source.z * source.z:
			return true
	return false

func nearest_monster(point: Vector2, reach: float) -> Unit:
	var best: Unit
	var distance := reach
	for unit in units:
		if unit.faction != "monster" or unit.hp <= 0:
			continue
		var candidate := point.distance_to(unit.point)
		if candidate <= distance:
			distance = candidate
			best = unit
	return best

func hit(unit: Unit, damage: int) -> void:
	if unit.hp <= 0:
		return
	unit.hp = maxi(0, unit.hp - Factory.damage_after_armor(damage, 5 if unit.robot else 0))
	unit.slow = 0.5
	if unit.hp == 0 and unit.faction == "monster":
		kills += 1

func melee(origin: Vector2, direction: Vector2, reach: float, half_angle: float, point: Vector2, radius: float) -> bool:
	var offset := point - origin
	if offset.length_squared() <= radius * radius:
		return true
	var angle := direction.angle_to(offset)
	var nearest := direction.rotated(clampf(angle, -half_angle, half_angle))
	var distance := clampf(offset.dot(nearest), 0.0, reach)
	return offset.distance_squared_to(nearest * distance) <= radius * radius

func shoot(origin: Vector2, heading: Vector2, damage: int) -> void:
	bolts.append({"point": origin, "heading": heading, "left": 6.0 * CELL, "damage": damage, "hits": []})

func step_bolts(delta: float, factory: Factory) -> void:
	for bolt: Dictionary in bolts.duplicate():
		var start: Vector2 = bolt.point
		var distance := minf(bolt.left, 12 * CELL * delta)
		var step: Vector2 = bolt.heading * distance
		var finish := start + step
		var hits: Array[Dictionary] = []
		for unit in units:
			if unit.hp <= 0 or unit.faction != "monster" or unit in bolt.hits:
				continue
			var along := clampf(step.dot(unit.point - start) / maxf(step.length_squared(), 0.001), 0, 1)
			if unit.point.distance_to(start + step * along) <= CELL * 0.38:
				hits.append({"unit": unit, "along": along})
		hits.sort_custom(func(a: Dictionary, b: Dictionary): return a.along < b.along)
		var stop := 1.0
		for index in range(1, maxi(2, ceili(distance / 4.0) + 1)):
			var sampled := float(index) / maxi(1, ceili(distance / 4.0))
			var cell := Factory.cell_at(start.lerp(finish, sampled))
			if factory.ground.get(cell) == "ruin":
				stop = sampled
				break
		for contact in hits:
			if contact.along > stop:
				break
			hit(contact.unit, bolt.damage)
			bolt.hits.append(contact.unit)
			if bolt.hits.size() == 3:
				break
		bolt.point = finish
		bolt.left -= distance
		if bolt.left <= 0 or bolt.hits.size() == 3 or stop < 1.0:
			bolts.erase(bolt)

func rebuild_paths(factory: Factory) -> void:
	nav.region = Map.BOUNDS
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	for cell in factory.ground:
		nav.set_point_solid(cell)
	for cell in factory.occupied:
		if factory.occupied[cell].blocks_movement():
			nav.set_point_solid(cell)
	nav_revision = factory.layout_revision

func move_actor(unit: Unit, goal: Vector2, speed: float, delta: float, game) -> void:
	var destination := Factory.cell_at(goal)
	if unit.route_time <= 0.0 or unit.route_goal != destination:
		unit.route_goal = destination
		unit.route_time = 0.6
		var start := Factory.cell_at(unit.point)
		unit.path.clear()
		unit.route_reached = false
		if nav.is_in_boundsv(start) and nav.is_in_boundsv(destination):
			var endpoint := destination
			if nav.is_point_solid(destination):
				var best := INF
				for heading in Factory.DIRECTIONS:
					var neighbor: Vector2i = destination + heading
					if nav.is_in_boundsv(neighbor) and not nav.is_point_solid(neighbor):
						var score := neighbor.distance_squared_to(start)
						if score < best:
							best = score
							endpoint = neighbor
			unit.path = nav.get_id_path(start, endpoint, true)
			unit.route_reached = not unit.path.is_empty() and unit.path[-1] == endpoint
			if not unit.path.is_empty():
				unit.path.pop_front()
	while not unit.path.is_empty() and unit.point.distance_to(Factory.center(unit.path[0])) < 3:
		unit.path.pop_front()
	if unit.path.is_empty() and not unit.route_reached:
		return
	var next := goal
	if not unit.path.is_empty():
		next = Factory.center(unit.path[0])
	var motion := unit.point.direction_to(next) * minf(speed * delta, unit.point.distance_to(next))
	var candidate: Vector2 = game.move_unit(unit.point, motion, game.player, game.player_hp > 0)
	for other in units:
		if other == unit or other.hp <= 0:
			continue
		if candidate.distance_squared_to(other.point) < pow(0.6 * CELL, 2) and candidate.distance_squared_to(other.point) < unit.point.distance_squared_to(other.point):
			return
	unit.point = candidate

func step_units(delta: float, game) -> void:
	var factory: Factory = game.factory
	if nav_revision != factory.layout_revision:
		rebuild_paths(factory)
	for wreck in remains.duplicate():
		wreck.left -= delta
		if wreck.left <= 0:
			remains.erase(wreck)
	for unit in units.duplicate():
		if unit.hp <= 0:
			unit.dead_for += delta
			if unit.dead_for >= 5:
				units.erase(unit)
			continue
		unit.delay = maxf(0, unit.delay - delta)
		unit.route_time -= delta
		unit.slow = maxf(0, unit.slow - delta)
		if unit.faction == "monster":
			step_monster(unit, delta, game)
		elif unit.faction == "player" and nearest_monster(unit.point, 8 * CELL) != null:
			var target := nearest_monster(unit.point, 8 * CELL)
			if unit.point.distance_to(target.point) <= 1.8 * CELL:
				if unit.delay == 0:
					hit(target, 20)
					unit.delay = 0.5
			else:
				move_actor(unit, target.point, (1.5 if unit.slow > 0 else 3.0) * CELL, delta, game)
		else:
			patrol_unit(unit, delta, game)

func patrol_unit(unit: Unit, delta: float, game) -> void:
	if unit.point.distance_to(unit.patrol) >= 8:
		var speed := (3 if unit.robot else 2) * CELL
		move_actor(unit, unit.patrol, speed * (0.5 if unit.slow > 0 else 1.0), delta, game)
		return
	unit.wait += delta
	if unit.wait >= 1.0:
		unit.wait = 0.0
		var candidate := unit.home + Vector2.from_angle(map.rng.randf() * TAU) * map.rng.randf_range(0, 4) * CELL
		if not game.factory.ground.has(Factory.cell_at(candidate)):
			unit.patrol = candidate

func step_monster(unit: Unit, delta: float, game) -> void:
	var factory: Factory = game.factory
	var target = null
	var goal := unit.home
	var closest := INF
	var reach := CELL * 8
	if unit.wave < 0 and unit.point.distance_to(unit.home) > 12 * CELL:
		move_actor(unit, unit.home, 2 * CELL, delta, game)
		return
	if game.player_hp > 0 and unit.point.distance_to(game.player) <= reach:
		target = game
		goal = game.player
		closest = unit.point.distance_to(goal)
	for friend in units:
		if friend.hp <= 0 or friend.faction != "player":
			continue
		var distance := unit.point.distance_to(friend.point)
		if distance <= reach and distance < closest:
			target = friend
			goal = friend.point
			closest = distance
	for building in factory.buildings:
		var distance := Factory.distance_to(building.area, unit.point)
		if distance <= reach and distance < closest:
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
	elif closest <= CELL * (1.0 if target is Factory.Building else 1.3):
		if unit.delay == 0.0:
			unit.delay = 1.0
			var heading := unit.point.direction_to(goal)
			for friend in units:
				if friend.faction == "player" and melee(unit.point, heading, CELL, PI / 6, friend.point, 0.3 * CELL):
					hit(friend, 10)
			if game.player_hp > 0 and melee(unit.point, heading, CELL, PI / 6, game.player, 0.3 * CELL):
				game.hurt_player(10)
			for building in factory.buildings.duplicate():
				var rect := Factory.world_rect(building.area)
				var contact := unit.point.clamp(rect.position, rect.end)
				if melee(unit.point, heading, CELL, PI / 6, contact, 0.001):
					factory.damage_building(building, 10)
					if building.hp == 0:
						remains.append({"area": rect, "left": 0.8})
	else:
		move_actor(unit, goal, (1.0 if unit.slow > 0 else 2.0) * CELL, delta, game)

func step_defenses(delta: float, factory: Factory) -> void:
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
				factory.erase_building(building)
		elif building.kind == "turret" and building.powered and building.action_delay == 0 and int(building.input.get("bolt", 0)) > 0:
			var enemy := turret_enemy(building, factory)
			if enemy != null:
				Factory.add(building.input, "bolt", -1)
				hit(enemy, roundi(15 * (1.0 + float(buffs.get("defense", 0)))))
				building.action_delay = 1.0

func turret_enemy(building: Factory.Building, factory: Factory) -> Unit:
	var best: Unit
	var origin := building.center_point()
	var distance := 6 * CELL
	for unit in units:
		if unit.faction != "monster" or unit.hp <= 0:
			continue
		var candidate := origin.distance_to(unit.point)
		if candidate <= distance and line_clear(factory, origin, unit.point):
			best = unit
			distance = candidate
	return best

func line_clear(factory: Factory, origin: Vector2, target: Vector2) -> bool:
	var count := maxi(1, ceili(origin.distance_to(target) / (CELL * 0.2)))
	for index in range(1, count):
		if factory.ground.get(Factory.cell_at(origin.lerp(target, float(index) / count))) == "ruin":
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
		var reachable := map.reachable_land()
		for cell in factory.occupied:
			reachable.erase(cell)
		for unit in units:
			if unit.hp > 0:
				reachable.erase(Factory.cell_at(unit.point))
		reachable.erase(Factory.cell_at(game.player))
		var center := map.edge_spawn(reachable)
		if center.x >= 0:
			wave_sites[wave_count] = center
			wave_warning[wave_count] = defense_time + 30
			spawn_group(center, 30, "monster", wave_count, false, reachable)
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
