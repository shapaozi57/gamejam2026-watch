extends Node2D

const Art = preload("res://game_art.gd")
const UiTheme = preload("res://ui_theme.gd")

const Factory = preload("res://factory.gd")
const Catalog = preload("res://catalog.gd")
const Interface = preload("res://interface.gd")
const BetaRun = preload("res://beta_run.gd")
const CELL := Factory.CELL
const WORLD := Vector2(Factory.MAP_SIZE) * CELL
const RADIUS := CELL * 0.3
const DEFAULT_ZOOM := 1.0
const MIN_ZOOM := 0.75
const MAX_ZOOM := 2.0
const ZOOM_STEP := 1.10
const SWING_HALF_ANGLE := PI / 4.0
const MINIMAP_SIZE := 192.0
const MINIMAP_PADDING := 10.0
const MODE_NAMES := ["常规", "建造", "拆除", "管理", "升级", "简报"]

enum Mode { NORMAL, BUILD, REMOVE, MANAGE, UPGRADE, BRIEFING }

var factory := Factory.new()
var run := BetaRun.new()
var seeded := 0
var beta_enabled := true
var dialogue: Array = []
var modal := ""
var gathering := 0.0
var second_weapon := ""
var primary_weapon := ""
var second_delay := 0.0
var repair_delay := 0.0
var player_slow := 0.0
var modules: Array[String] = ["", "", "", "", ""]
var player_hp_fraction := 0.0
var last_max_health := 100
var held_attacks := [false, false]
var ui: Interface
var camera := Camera2D.new()
var minimap_frame := UiTheme.frame(0)
var player := Factory.center(Vector2i(16, 16))
var enemy := Factory.center(Vector2i(52, 52))
var previous_player := player
var previous_enemy := enemy
var visible_player := player
var visible_enemy := enemy
var player_hp := 100
var enemy_hp := 50
var enemy_alert := false
var weapon := false
var armor := false
var attack_delay := 0.0
var enemy_delay := 0.0
var player_flash := 0.0
var enemy_flash := 0.0
var swing := 0.0
var swing_direction := Vector2.RIGHT
var swing_origin := Vector2.ZERO
var swing_reach := 0.0
var aim := Vector2.RIGHT
var mode := Mode.NORMAL
var selected := ""
var build_rotation := 0
var port_variant := 0
var dragging := false
var drag_point := Vector2.ZERO
var visited: Dictionary = {}
var managed: Factory.Building
var hover_target: Factory.Building
var hover_resource := Vector2i(-1, -1)
var hover_time := 0.0
var notice := ""
var notice_time := 0.0
var camera_zoom := DEFAULT_ZOOM

func _ready() -> void:
	add_child(camera)
	camera.make_current()
	var overlay := CanvasLayer.new()
	add_child(overlay)
	ui = Interface.new()
	ui.game = self
	overlay.add_child(ui)
	update_camera()
	if beta_enabled:
		seeded = randi()
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--seed="):
				seeded = int(argument.trim_prefix("--seed="))
		if run.initialize(factory, seeded):
			relocate(Factory.center(run.map.spawn))
			factory.turret_target = func(building: Factory.Building): return run.turret_enemy(building, factory)
			run.vision(factory, player, true)
			start_dialogue(BetaRun.OPENING)
		else:
			show_result("地图初始化失败 · 种子 %d" % seeded)
	else:
		open_briefing()
	ui.refresh()

func _physics_process(delta: float) -> void:
	if beta_enabled and not modal.is_empty():
		return
	previous_player = player
	previous_enemy = enemy
	factory.advance(delta)
	if managed != null:
		if not factory.buildings.has(managed) or Factory.distance_to(managed.area, player) > management_range():
			set_mode(Mode.NORMAL)
		elif managed.state != ui.panel_state:
			if can_manage(managed):
				ui.show_building(managed)
			else:
				set_mode(Mode.NORMAL)
	attack_delay = maxf(0, attack_delay - delta)
	second_delay = maxf(0, second_delay - delta)
	repair_delay = maxf(0, repair_delay - delta)
	player_slow = maxf(0, player_slow - delta)
	enemy_delay = maxf(0, enemy_delay - delta)
	player_flash = maxf(0, player_flash - delta)
	enemy_flash = maxf(0, enemy_flash - delta)
	swing = maxf(0, swing - delta)
	notice_time = maxf(0, notice_time - delta)
	if player_hp > 0:
		var movement := Vector2(
			int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
			int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
		).normalized()
		var speed := (4.0 + modules.count("speed_mod") * 0.5) * (1.0 + float(run.buffs.get("speed", 0)))
		player = move_unit(player, movement * speed * CELL * delta * (0.5 if player_slow > 0 else 1.0), enemy, not beta_enabled and enemy_hp > 0)
		if beta_enabled:
			for unit in run.units:
				if unit.hp > 0 and player.distance_to(unit.point) < RADIUS * 2 and player.distance_to(unit.point) < previous_player.distance_to(unit.point):
					player = previous_player
					break
			step_gather(delta, Input.is_physical_key_pressed(KEY_F))
			if mode == Mode.NORMAL and not ui.blocks_world(get_viewport().get_mouse_position()):
				if held_attacks[0]:
					attack(get_global_mouse_position(), 0, false)
				if held_attacks[1]:
					attack(get_global_mouse_position(), 1, false)
		elif enemy_hp > 0:
			update_enemy(delta)
	if beta_enabled:
		step_beta(delta)

func _exit_tree() -> void:
	run.close()

func step_beta(delta: float) -> void:
	sync_player_max()
	run.step_bolts(delta, factory)
	run.step_defenses(delta, factory)
	run.step_units(delta, self)
	run.vision(factory, player, player_hp > 0)
	run.step_flow(delta, self)
	if not run.flow_error.is_empty():
		show_result(run.flow_error)
		return
	if not run.outcome.is_empty():
		show_result(run.outcome)
		return
	if not run.offers.is_empty():
		show_rewards()
		return
	if run.quest == 1 and int(factory.backpack.get("ingot", 0)) >= 20:
		Factory.add(factory.backpack, "ingot", -20)
		for unit in run.units:
			if unit.robot and unit.hp > 0:
				unit.faction = "player"
		run.quest = 2
		start_dialogue(BetaRun.RECRUIT_END)
	var core: Factory.Building = factory.greenhouse
	if player_hp == 0:
		run.respawn_left -= delta
		if run.respawn_left <= 0:
			try_respawn(core)
	elif core != null and core.state == Factory.Building.State.ACTIVE and player.distance_to(core.center_point()) <= 5 * CELL:
		player_hp_fraction += 20 * delta
		var points := floori(player_hp_fraction)
		player_hp_fraction -= points
		player_hp = mini(max_health(), player_hp + points)
	else:
		player_hp_fraction = 0

func relocate(point: Vector2) -> void:
	player = point
	previous_player = point
	visible_player = point
	update_camera()

func try_respawn(core: Factory.Building) -> void:
	var origin := factory.spawn_cell if core == null or core.state != Factory.Building.State.ACTIVE else Factory.cell_at(core.center_point())
	for radius in range(5):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var cell := origin + Vector2i(x, y)
				if not BetaRun.Map.BOUNDS.has_point(cell) or factory.ground.has(cell) or factory.occupied.has(cell):
					continue
				var point := Factory.center(cell)
				if run.units.any(func(unit: BetaRun.Unit): return unit.hp > 0 and unit.point.distance_to(point) < RADIUS * 2):
					continue
				relocate(point)
				player_hp = max_health()
				return

func step_gather(delta: float, pressed: bool) -> void:
	var cell := Factory.cell_at(player)
	if mode != Mode.NORMAL or not pressed or cell != factory.player_reservation:
		release_gather()
	if mode != Mode.NORMAL or not pressed:
		return
	if factory.player_reserved_amount == 0:
		var stock: int = factory.ore.get(cell, 0)
		var mine: Factory.Building = factory.occupied.get(cell)
		if mine != null and mine.cycle_left > 0 and mine.reserved_mine == cell:
			stock -= 1
		factory.player_reserved_amount = mini(1 + modules.count("gather_mod"), mini(stock, factory.backpack_free("ore")))
		if factory.player_reserved_amount <= 0:
			return
		factory.player_reservation = cell
	gathering += delta
	if gathering + 0.000001 >= 1:
		var amount := factory.player_reserved_amount
		factory.ore[cell] -= amount
		if factory.ore[cell] <= 0:
			factory.ore.erase(cell)
		Factory.add(factory.backpack, "ore", amount)
		release_gather()

func release_gather() -> void:
	gathering = 0.0
	factory.player_reserved_amount = 0
	factory.player_reservation = Vector2i(-1, -1)

func _process(delta: float) -> void:
	# The character and camera use the same render position between physics ticks.
	var fraction := Engine.get_physics_interpolation_fraction()
	visible_player = previous_player.lerp(player, fraction)
	visible_enemy = previous_enemy.lerp(enemy, fraction)
	update_camera()
	var mouse_world := get_global_mouse_position()
	if dragging and not ui.blocks_world(get_viewport().get_mouse_position()):
		continue_drag(mouse_world)
	var cursor := mouse_world - visible_player
	if cursor.length_squared() > 1.0:
		aim = cursor.normalized()
	var target := factory.building_at(mouse_world)
	var resource := Factory.cell_at(mouse_world)
	if beta_enabled and not factory.visible.has(resource):
		resource = Vector2i(-1, -1)
	if ui.blocks_world(get_viewport().get_mouse_position()):
		target = null
		resource = Vector2i(-1, -1)
	if target != null or not factory.ore.has(resource):
		resource = Vector2i(-1, -1)
	if target != hover_target or resource != hover_resource:
		hover_target = target
		hover_resource = resource
		hover_time = 0.0
	else:
		hover_time += delta
	ui.refresh()
	queue_redraw()

func move_unit(at: Vector2, offset: Vector2, other: Vector2, check_other: bool) -> Vector2:
	var next := at
	for axis in [Vector2(offset.x, 0), Vector2(0, offset.y)]:
		var candidate: Vector2 = (next + axis).clamp(Vector2.ONE * RADIUS, WORLD - Vector2.ONE * RADIUS)
		if check_other and candidate.distance_to(other) < RADIUS * 2.0:
			if candidate.distance_squared_to(other) <= next.distance_squared_to(other):
				continue
		var blocked := false
		var first := Factory.cell_at(candidate - Vector2.ONE * RADIUS)
		var last := Factory.cell_at(candidate + Vector2.ONE * RADIUS)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var building: Factory.Building = factory.occupied.get(Vector2i(x, y))
				var area := Rect2i(x, y, 1, 1)
				if (factory.ground.has(Vector2i(x, y)) and Factory.distance_to(area, candidate) < RADIUS) or (
					building != null and building.blocks_movement() and Factory.distance_to(building.area, candidate) < RADIUS):
					blocked = true
		if not blocked:
			next = candidate
	return next

func update_camera() -> void:
	var viewport_size := get_viewport_rect().size
	var minimum := maxf(MIN_ZOOM, maxf(viewport_size.x / (WORLD.x - 1), viewport_size.y / (WORLD.y - 1)))
	var scale_factor := clampf(camera_zoom, minimum, maxf(MAX_ZOOM, minimum))
	camera.zoom = Vector2.ONE * scale_factor
	var half := viewport_size / (2.0 * scale_factor)
	camera.position = visible_player.clamp(half, WORLD - half)
	camera.force_update_scroll()

func scroll_zoom(steps: float) -> void:
	camera_zoom = clampf(camera_zoom * pow(ZOOM_STEP, steps), MIN_ZOOM, MAX_ZOOM)
	update_camera()

func _unhandled_input(event: InputEvent) -> void:
	if beta_enabled and not modal.is_empty():
		if modal == "dialogue" and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ENTER, KEY_SPACE]:
			next_dialogue()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if player_hp <= 0:
			if not beta_enabled and event.physical_keycode == KEY_ENTER:
				get_tree().reload_current_scene()
			return
		match event.physical_keycode:
			KEY_B: open_build()
			KEY_X: open_remove()
			KEY_U: open_upgrade()
			KEY_TAB: open_inventory()
			KEY_ESCAPE: cancel()
			KEY_E: interact(get_global_mouse_position())
			KEY_T: open_technology()
			KEY_F9:
				camera_zoom = DEFAULT_ZOOM
				update_camera()
			KEY_R:
				if mode == Mode.BUILD and not selected.is_empty():
					build_rotation = (build_rotation + 1) % 4
			KEY_F:
				if mode == Mode.BUILD and Catalog.PORT_VARIANT_NAMES.has(selected):
					port_variant = (port_variant + 1) % Catalog.PORT_VARIANT_NAMES[selected].size()
			_:
				if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
					choose_slot(event.physical_keycode - KEY_1)
	elif event is InputEventMouseButton and event.pressed and player_hp > 0:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if not ui.blocks_world(get_viewport().get_mouse_position()):
					var steps: float = event.factor if event.factor > 0.0 else 1.0
					scroll_zoom(steps if event.button_index == MOUSE_BUTTON_WHEEL_UP else -steps)
			MOUSE_BUTTON_RIGHT:
				if mode in [Mode.BUILD, Mode.REMOVE, Mode.UPGRADE]:
					cancel()
				elif beta_enabled and mode == Mode.NORMAL:
					held_attacks[1] = true
					attack(get_global_mouse_position(), 1)
			MOUSE_BUTTON_LEFT:
				if ui.blocks_world(event.position):
					return
				var point := get_global_mouse_position()
				if beta_enabled and mode == Mode.NORMAL:
					held_attacks[0] = true
				if mode in [Mode.BUILD, Mode.UPGRADE] and not ui.blocks_world(event.position):
					dragging = true
					drag_point = point
					visited.clear()
				world_click(point)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			held_attacks[0] = false
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			held_attacks[1] = false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		dragging = false
		visited.clear()
	elif dragging and event is InputEventMouseMotion and ui.blocks_world(event.position):
		drag_point = get_global_mouse_position()

func continue_drag(point: Vector2) -> void:
	var shift := Vector2.ZERO
	if mode == Mode.BUILD and not selected.is_empty():
		var footprint_size := Factory.footprint(selected, point, build_rotation).size
		shift = (Vector2(footprint_size) - Vector2.ONE) * 0.5
	var start := drag_point / CELL - shift
	var finish := point / CELL - shift
	var cell := Vector2i(start.floor())
	var end := Vector2i(finish.floor())
	var travel := finish - start
	var step := Vector2i(travel.sign())
	var tx := (float(cell.x + int(step.x > 0)) - start.x) / travel.x if step.x != 0 else INF
	var ty := (float(cell.y + int(step.y > 0)) - start.y) / travel.y if step.y != 0 else INF
	while cell != end:
		if cell.x != end.x and (cell.y == end.y or tx < ty):
			cell.x += step.x
			tx += 1.0 / absf(travel.x)
		else:
			cell.y += step.y
			ty += 1.0 / absf(travel.y)
		world_click((Vector2(cell) + shift + Vector2(0.5, 0.5)) * CELL, true)
	drag_point = point

func world_click(point: Vector2, continuous := false) -> void:
	match mode:
		Mode.NORMAL:
			attack(point)
		Mode.BUILD:
			if selected.is_empty():
				return
			var area := Factory.footprint(selected, point, build_rotation)
			if dragging:
				if visited.has(area.position):
					return
				visited[area.position] = true
			var reason := factory.invalid_reason(selected, area, player, actors())
			if reason.is_empty():
				factory.place(selected, area, build_rotation, player, actors(), port_variant)
			elif not continuous:
				show_notice(reason)
		Mode.UPGRADE:
			var target := factory.building_at(point)
			if target == null or (dragging and visited.has(target)):
				return
			if dragging:
				visited[target] = true
			if not factory.request_upgrade(target, player) and not continuous:
				show_notice("此建筑当前不可升级，或已超出范围")
		Mode.REMOVE:
			var target := factory.building_at(point)
			if target != null:
				if target == factory.greenhouse and target.state == Factory.Building.State.ACTIVE:
					show_notice("建成的人类温室受到拆除保护")
					return
				if Factory.distance_to(target.area, player) <= factory.reach * CELL:
					if not factory.remove(target, player):
						show_notice("背包容量不足，无法完整返还物资")
				else:
					show_notice("超出拆除范围")

func actors() -> Array[Vector2]:
	var result: Array[Vector2] = [player]
	if beta_enabled:
		for unit in run.units:
			if unit.hp > 0:
				result.append(unit.point)
	elif enemy_hp > 0:
		result.append(enemy)
	return result

func set_mode(next: int) -> void:
	held_attacks.fill(false)
	if next != Mode.NORMAL:
		release_gather()
	mode = next
	selected = ""
	managed = null
	build_rotation = 0
	port_variant = 0
	dragging = false
	visited.clear()
	ui.close_panel()

func open_build() -> void:
	if player_hp > 0 and mode != Mode.BUILD:
		set_mode(Mode.BUILD)
		ui.show_categories()

func open_remove() -> void:
	if player_hp > 0 and mode != Mode.REMOVE:
		set_mode(Mode.REMOVE)

func open_upgrade() -> void:
	if player_hp > 0 and mode != Mode.UPGRADE:
		set_mode(Mode.UPGRADE)

func open_briefing() -> void:
	if player_hp > 0:
		if beta_enabled:
			start_dialogue(BetaRun.OPENING)
			return
		set_mode(Mode.BRIEFING)
		ui.show_briefing()

func abandon_project(target: Factory.Building) -> void:
	if Factory.distance_to(target.area, player) > management_range():
		return
	var success := factory.cancel_upgrade(target) if target.upgrade_in_progress() else factory.remove(target, player)
	if not success:
		show_notice("背包容量不足，无法完整返还物资")

func upgrade_managed(target: Factory.Building) -> void:
	if Factory.distance_to(target.area, player) > management_range() or not factory.request_upgrade(target, player):
		show_notice("此建筑当前不可升级，或已超出范围")

func open_inventory() -> void:
	if player_hp <= 0 or (mode == Mode.MANAGE and managed == null):
		return
	set_mode(Mode.MANAGE)
	ui.show_inventory()

func choose_slot(index: int) -> void:
	if index >= 0 and index < mini(9, Catalog.KINDS.size()):
		select_building(Catalog.KINDS[index])

func select_building(kind: String, variant := 0) -> void:
	if player_hp > 0:
		set_mode(Mode.BUILD)
		selected = kind
		port_variant = variant

func can_manage(target: Factory.Building) -> bool:
	return target != null

func interact(point: Vector2) -> void:
	if beta_enabled and run.quest == 0:
		for unit in run.units:
			if unit.robot and unit.hp > 0 and player.distance_to(unit.point) <= management_range() and point.distance_to(unit.point) <= CELL:
				run.quest = 1
				start_dialogue(BetaRun.RECRUIT_START)
				return
	var target := factory.building_at(point)
	if not can_manage(target):
		return
	if Factory.distance_to(target.area, player) > management_range():
		show_notice("靠近建筑后再按 E")
		return
	if managed != target:
		set_mode(Mode.MANAGE)
		managed = target
		ui.show_building(target)

func cancel() -> void:
	if not modal.is_empty():
		return
	if mode != Mode.NORMAL:
		set_mode(Mode.NORMAL)

func can_talk_to_robot() -> bool:
	if not beta_enabled or run.quest != 0 or mode != Mode.NORMAL or player_hp <= 0:
		return false
	var point := get_global_mouse_position()
	for unit in run.units:
		if unit.robot and unit.hp > 0 and player.distance_to(unit.point) <= management_range() and point.distance_to(unit.point) <= CELL:
			return true
	return false

func start_dialogue(lines: Array) -> void:
	set_mode(Mode.BRIEFING)
	dialogue = lines.duplicate()
	modal = "dialogue"
	ui.show_dialogue(dialogue[0])

func management_range() -> float:
	return (3 + modules.count("engineer_mod")) * CELL

func max_health() -> int:
	var bonus := float(run.buffs.get("health", 0)) + (0.2 if factory.tech_completed.has("core") else 0.0)
	return roundi((100 + modules.count("health_mod") * 20) * (1.0 + bonus))

func sync_player_max() -> void:
	var maximum := max_health()
	if player_hp > 0:
		player_hp = mini(maximum, player_hp + maxi(0, maximum - last_max_health))
	last_max_health = maximum

func player_armor() -> int:
	return (5 if armor else 0) + modules.count("health_mod")

func hurt_player(damage: int) -> void:
	if player_hp <= 0:
		return
	player_hp = maxi(0, player_hp - Factory.damage_after_armor(damage, player_armor()))
	player_flash = 0.18
	player_slow = 0.5
	if player_hp == 0:
		run.deaths += 1
		run.respawn_left = 5
		cancel()
		release_gather()

func equipment(slot: int) -> String:
	match slot:
		0: return primary_weapon
		1: return second_weapon
		2: return "armor" if armor else ""
		_: return modules[slot - 3]

func equip(slot: int, item: String) -> void:
	var old := equipment(slot)
	if item == old or (not item.is_empty() and int(factory.backpack.get(item, 0)) <= 0):
		return
	if not item.is_empty():
		var category: String = Catalog.ITEMS[item]["category"]
		if category != ("武器" if slot < 2 else ("护甲" if slot == 2 else "功能模块")):
			return
	var contents := factory.backpack_reserved()
	var before := contents.duplicate()
	if not item.is_empty():
		Factory.add(contents, item, -1)
		Factory.add(before, item, -1)
	if not old.is_empty():
		Factory.add(contents, old, 1)
	var capacity := factory.backpack_capacity + (int(item == "storage_mod") - int(old == "storage_mod")) * 6
	var old_room := Factory.room(before, factory.backpack_capacity, old)
	if not old.is_empty() and Factory.slots(contents) > capacity and old_room == 0:
		show_notice("背包没有可用格位")
		return
	if not item.is_empty():
		Factory.add(factory.backpack, item, -1)
	if not old.is_empty():
		Factory.add(factory.backpack, old, 1)
	match slot:
		0: primary_weapon = item
		1: second_weapon = item
		2: armor = not item.is_empty()
		_: modules[slot - 3] = item
	factory.backpack_capacity = capacity
	factory.reach = 5.0 + modules.count("engineer_mod")
	sync_player_max()
	ui.show_inventory()

func use_repair() -> void:
	if player_hp <= 0 or player_hp >= max_health() or repair_delay > 0 or int(factory.backpack.get("repair", 0)) <= 0:
		return
	Factory.add(factory.backpack, "repair", -1)
	player_hp = mini(max_health(), player_hp + 30)
	repair_delay = 5.0

func discard_item(item: String, amount: int) -> void:
	if item != "greenhouse_kit" and amount > 0 and int(factory.backpack.get(item, 0)) >= amount:
		Factory.add(factory.backpack, item, -amount)

func next_dialogue() -> void:
	dialogue.pop_front()
	if dialogue.is_empty():
		modal = ""
		cancel()
	else:
		ui.show_dialogue(dialogue[0])

func open_technology() -> void:
	set_mode(Mode.MANAGE)
	ui.show_technology()

func show_rewards() -> void:
	set_mode(Mode.BRIEFING)
	modal = "reward"
	ui.show_rewards()

func choose_reward(id: String) -> void:
	if not id in run.offers:
		return
	run.claim(id, factory)
	sync_player_max()
	modal = ""
	cancel()
	if run.reward_queue > 0:
		run.step_flow(0, self)
		if not run.offers.is_empty():
			show_rewards()

func show_result(result: String) -> void:
	set_mode(Mode.BRIEFING)
	modal = "result"
	ui.show_result(result)

func show_notice(message: String) -> void:
	notice = message
	notice_time = 2.0

func toggle_equipment(item: String) -> void:
	if beta_enabled:
		var slot := 2 if item == "armor" else 0
		equip(slot, "" if equipment(slot) == item else item)
		return
	var equipped := weapon if item == "blade" else armor
	if not equipped and int(factory.backpack.get(item, 0)) == 0:
		return
	if equipped and factory.backpack_free() == 0:
		show_notice("背包已满")
		return
	Factory.add(factory.backpack, item, 1 if equipped else -1)
	if item == "blade":
		weapon = not equipped
	else:
		armor = not equipped
	ui.refresh()

func attack(point: Vector2, slot := 0, feedback := true) -> void:
	if (attack_delay if slot == 0 else second_delay) > 0.0:
		return
	var id := (primary_weapon if slot == 0 else second_weapon) if beta_enabled else ("blade" if weapon else "")
	if id.is_empty():
		if feedback:
			show_notice("武器槽为空")
		return
	var blade: Dictionary = Catalog.ITEMS[id]
	if id == "crossbow":
		if int(factory.backpack.get("bolt", 0)) == 0:
			if feedback:
				show_notice("弩矢不足")
			return
		Factory.add(factory.backpack, "bolt", -1)
	var direction := player.direction_to(point)
	swing_direction = aim if direction.is_zero_approx() else direction
	if slot == 0:
		attack_delay = blade["interval"]
	else:
		second_delay = blade["interval"]
	if id == "crossbow":
		run.shoot(player, swing_direction, roundi(float(blade["damage"]) * (1.0 + float(run.buffs.get("attack", 0)))))
		return
	swing_origin = player
	swing_reach = CELL * float(blade["range"])
	swing = 0.17
	if beta_enabled:
		for target in run.units:
			if target.faction == "monster" and run.melee(swing_origin, swing_direction, swing_reach, SWING_HALF_ANGLE, target.point, RADIUS):
				run.hit(target, roundi(float(blade["damage"]) * (1.0 + float(run.buffs.get("attack", 0)))))
		return
	if enemy_hp > 0 and swing_origin.distance_to(enemy) <= swing_reach:
		if absf(swing_direction.angle_to(swing_origin.direction_to(enemy))) <= SWING_HALF_ANGLE:
			enemy_hp = maxi(0, enemy_hp - int(blade["damage"]))
			enemy_flash = 0.16
			enemy_alert = true
			if enemy_hp == 0:
				show_notice("试战完成 · 测试变异体已击败")

func update_enemy(delta: float) -> void:
	var distance := enemy.distance_to(player)
	enemy_alert = enemy_alert or distance <= 8 * CELL
	if not enemy_alert:
		return
	if distance > CELL * 0.9:
		enemy = move_unit(enemy, enemy.direction_to(player) * 2.0 * CELL * delta, player, true)
	if distance <= CELL and enemy_delay <= 0.0:
		enemy_delay = 1.0
		player_hp = maxi(0, player_hp - Factory.damage_after_armor(10, Catalog.ITEMS["armor"]["armor"] if armor else 0))
		player_flash = 0.18
		if player_hp == 0:
			set_mode(Mode.NORMAL)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, WORLD), Color("#26342e"))
	var visible_size := get_viewport_rect().size / camera.zoom
	var start := Factory.cell_at(camera.position - visible_size * 0.5).max(Vector2i.ZERO)
	var end := (Factory.cell_at(camera.position + visible_size * 0.5) + Vector2i.ONE).min(Factory.MAP_SIZE)
	var view_area := Rect2i(start, end - start)
	for y in range(start.y, end.y):
		for x in range(start.x, end.x):
			var cell := Vector2i(x, y)
			var box := Factory.world_rect(Rect2i(cell, Vector2i.ONE))
			var alternate := posmod(x * 17 + y * 31 + x * y, 5) < 2
			var ground: String = factory.ground.get(cell, "")
			if ground == "water":
				draw_texture_rect(Art.TERRAIN["water_2" if alternate else "water"], box, false, Color("#548995"))
			else:
				draw_texture_rect(Art.TERRAIN["land_2" if alternate else "land"], box, false, Color("#918c77"))
				if ground == "ruin":
					draw_texture_rect(Art.TERRAIN["ruin_2" if alternate else "ruin"], box.grow(-3), false, Color("#bcb2a1"))
			var ore_map := run.observed_ore if beta_enabled else factory.ore
			if ore_map.has(cell):
				draw_texture_rect(Art.TERRAIN["scorch"], box, false)
				draw_texture_rect(Art.TERRAIN["scrap_2" if alternate else "scrap"], box.grow(-4), false)
	draw_power_grid()
	for building in factory.buildings:
		if view_area.intersects(building.area):
			draw_building(building)
	if beta_enabled:
		for y in range(start.y, end.y):
			for x in range(start.x, end.x):
				var cell := Vector2i(x, y)
				if not factory.visible.has(cell):
					var fog := Color("#030707bc") if run.explored.has(cell) else Color("#030707")
					draw_rect(Factory.world_rect(Rect2i(cell, Vector2i.ONE)), fog)
		for unit in run.units:
			if not view_area.has_point(Factory.cell_at(unit.point)) or not run.can_see(unit.point):
				continue
			var color: Color = {"monster": Color("#d97664"), "neutral": Color("#9aa7b1"), "player": Color("#79cabc")}[unit.faction]
			var kind := "robot" if unit.robot else "monster"
			var pose := kind + "_action" if unit.delay > 0.8 or unit.point.distance_squared_to(unit.patrol) > 64 and sin(run.time_total * 15.0 + unit.home.x) > 0 else kind
			draw_unit(unit.point, color, unit.hp, 100 if unit.robot else 50, unit.slow > 0.35, unit.point.direction_to(unit.patrol), pose)
		for bolt in run.bolts:
			if run.can_see(bolt.point):
				draw_oriented(Art.EFFECTS["bolt"], bolt.point, Vector2(26, 26), bolt.heading.angle() + PI / 4)
		for wreck in run.remains:
			if run.can_see(wreck.area.get_center()):
				draw_texture_rect(Art.TERRAIN["ruin"], wreck.area.grow(-5), false, Color(1, 1, 1, wreck.left / 0.8))
				var smoke: Rect2 = wreck.area.grow(12 + 45 * (1.0 - wreck.left / 0.8))
				draw_texture_rect(Art.EFFECTS["smoke"], smoke, false, Color(0.76, 0.72, 0.61, wreck.left))
		draw_minimap()
	if mode in [Mode.BUILD, Mode.REMOVE, Mode.UPGRADE]:
		for x in range(start.x, end.x + 1):
			draw_line(Vector2(x, start.y) * CELL, Vector2(x, end.y) * CELL, Color("#e8ddbb25"))
		for y in range(start.y, end.y + 1):
			draw_line(Vector2(start.x, y) * CELL, Vector2(end.x, y) * CELL, Color("#e8ddbb25"))
		draw_arc(visible_player, CELL * factory.reach, 0.0, TAU, 100, Color("#8db1a9a0"), 2.0, true)
		if not ui.blocks_world(get_viewport().get_mouse_position()):
			draw_target(get_global_mouse_position())
	elif mode == Mode.NORMAL and player_hp > 0 and not ui.blocks_world(get_viewport().get_mouse_position()):
		if not primary_weapon.is_empty() or not second_weapon.is_empty() or weapon:
			var cursor := get_global_mouse_position()
			draw_texture_rect(Art.UI["target"], Rect2(cursor - Vector2(11, 11), Vector2(22, 22)), false, Color("#f4d699a8"))
	var player_pose := "player_action" if swing > 0.0 or player != previous_player and sin(run.time_total * 19.0) > 0 else "player"
	draw_unit(visible_player, Color("#eac881"), player_hp, max_health(), player_flash > 0, aim, player_pose)
	if not beta_enabled:
		draw_unit(visible_enemy, Color("#d97664"), enemy_hp, 50, enemy_flash > 0, visible_enemy.direction_to(visible_player), "monster")
	if gathering > 0 and player_hp > 0:
		var flicker := 0.6 + 0.4 * sin(gathering * 32)
		draw_oriented(Art.EFFECTS["work_sparks"], visible_player + Vector2(16, 13), Vector2.ONE * 43,
			gathering * TAU, Color(1.0, 0.77, 0.38, flicker))
	if swing > 0.0:
		var angle := swing_direction.angle()
		draw_oriented(Art.EFFECTS["slash"], swing_origin + swing_direction * swing_reach * 0.45,
			Vector2(swing_reach, swing_reach * 1.55), angle, Color(1.0, 0.89, 0.63, swing / 0.17))

func minimap_rect() -> Rect2:
	var extent := MINIMAP_SIZE + 2.0 * MINIMAP_PADDING
	return Rect2(get_viewport_rect().size.x - extent - 16, 16, extent, extent)

func draw_minimap() -> void:
	# Draw in viewport coordinates so the map stays fixed while the world camera moves.
	var transform_in_world := get_viewport().get_canvas_transform().affine_inverse()
	var screen_size := get_viewport_rect().size
	var frame := minimap_rect()
	var size := MINIMAP_SIZE
	var scale_factor := size / WORLD.x
	draw_set_transform_matrix(transform_in_world)
	draw_style_box(minimap_frame, frame)
	var at := frame.position + Vector2.ONE * MINIMAP_PADDING
	draw_set_transform_matrix(transform_in_world * Transform2D(0, at))
	draw_rect(Rect2(0, 0, size, size), Color("#07100e"))
	var pixel := size / Factory.MAP_SIZE.x
	for cell: Vector2i in run.explored:
		var color := Color("#526548")
		if factory.ground.has(cell):
			color = Color("#446f82") if factory.ground[cell] == "water" else Color("#7d7566")
		elif run.observed_ore.has(cell):
			color = Color("#db965f")
		if not factory.visible.has(cell):
			color = color.darkened(0.45)
		draw_rect(Rect2(Vector2(cell) * pixel, Vector2.ONE * pixel), color)
	for building in factory.buildings:
		draw_rect(Rect2(Vector2(building.area.position) * pixel, Vector2(building.area.size) * pixel), Color("#9bd5ac"))
	for unit in run.units:
		if unit.hp > 0 and (unit.faction == "player" or (unit.faction == "monster" and run.can_see(unit.point))):
			var tint := Color("#ef8c7d") if unit.faction == "monster" else Color("#79dfca")
			draw_texture_rect(Art.UI["port"], Rect2(unit.point * scale_factor - Vector2(3, 3), Vector2(6, 6)), false, tint)
	for index in run.wave_sites:
		if not run.cleared.has(index) and run.wave_sites[index].x >= 0:
			var marker := Factory.center(run.wave_sites[index]) * scale_factor
			draw_texture_rect(Art.UI["port"], Rect2(marker - Vector2(7, 7), Vector2(14, 14)), false, Color("#f09865"))
	var view := screen_size / camera.zoom
	draw_rect(Rect2((camera.position - view * 0.5) * scale_factor, view * scale_factor), Color("#a6ac95"), false, 1)
	draw_texture_rect(Art.UI["target"], Rect2(player * scale_factor - Vector2(5, 5), Vector2(10, 10)), false, Color("#f2e2aa"))
	draw_set_transform_matrix(Transform2D.IDENTITY)

func draw_building(building: Factory.Building) -> void:
	var box := Factory.world_rect(building.area).grow(-2)
	var definition := building.data()
	var tint := Color.WHITE if building.enabled else Color("#78837e")
	if building.state == Factory.Building.State.BLUEPRINT:
		tint = Color("#8abce580")
	elif building.state != Factory.Building.State.ACTIVE:
		tint = Color("#e8cd95bb")
	draw_building_art(building, box, tint)
	draw_ports(building)
	if not building.cargo.is_empty():
		var cargo_texture: Texture2D = Art.ITEMS.get(building.cargo)
		if cargo_texture != null:
			draw_texture_rect(cargo_texture, Rect2(box.get_center() - Vector2(14, 14), Vector2(28, 28)), false)
	match building.state:
		Factory.Building.State.BLUEPRINT:
			draw_rect(box, Color("#92c4f8"), false, 3)
		Factory.Building.State.UPGRADE_PLAN:
			draw_rect(box, Color("#c8a0ff"), false, 3)
		Factory.Building.State.BUILDING, Factory.Building.State.UPGRADING:
			draw_rect(box, Color("#f1ba69"), false, 3)
			var work_point := box.get_center() + box.size * 0.2 * Vector2.from_angle(building.construction_left * 5)
			draw_oriented(Art.EFFECTS["work_sparks"], work_point, Vector2.ONE * 43,
				building.construction_left * 2, Color("#ffd78ce6"))
		Factory.Building.State.ACTIVE:
			if definition.has("power"):
				var power_tint := Color("#82e3b0") if building.powered else Color("#f08880")
				draw_texture_rect(Art.EFFECTS["power"], Rect2(box.position + Vector2(7, 7), Vector2(17, 17)), false, power_tint)

func draw_building_art(building: Factory.Building, box: Rect2, tint: Color) -> void:
	var texture: Texture2D = Art.BUILDINGS[building.kind]
	draw_rect(box.grow(-2), Color(0.08, 0.12, 0.11, tint.a * 0.5))
	draw_oriented(texture, box.get_center(), box.size, building.rotation * PI / 2, tint)
	if building.is_logistics():
		for incoming: bool in [true, false]:
			for port in building.ports(incoming):
				var outward := Vector2(port.z, port.w)
				var edge := box.get_center() + outward * 30
				draw_line(box.get_center(), edge, Color("#1c2627") * tint, 13)
				draw_line(box.get_center(), edge, Color("#8a9b92") * tint, 5)

func draw_oriented(texture: Texture2D, at: Vector2, dimensions: Vector2, angle: float, tint := Color.WHITE) -> void:
	draw_set_transform(at, angle)
	draw_texture_rect(texture, Rect2(-dimensions * 0.5, dimensions), false, tint)
	draw_set_transform(Vector2.ZERO)

func draw_ports(building: Factory.Building) -> void:
	for incoming: bool in [true, false]:
		for port in building.ports(incoming):
			var outward := Vector2(port.z, port.w)
			var at := Factory.center(Vector2i(port.x, port.y)) + outward * 23.0
			draw_arrow(at, -outward if incoming else outward, Color("#8de0c6") if incoming else Color("#efc76b"), 8)

func draw_power_grid() -> void:
	var towers := factory.power.towers
	for link in factory.power.links:
		var start: Vector2 = towers[link.x].center_point()
		var end: Vector2 = towers[link.y].center_point()
		draw_oriented(Art.EFFECTS["power_link"], start.lerp(end, 0.5), Vector2(start.distance_to(end), 24),
			start.angle_to_point(end), Color("#8de0c6df"))
	var cursor := get_global_mouse_position()
	var tower := factory.building_at(cursor)
	if tower != null and tower.kind == "tower" and tower.is_running():
		draw_arc(tower.center_point(), float(tower.data()["radius"]) * CELL, 0, TAU, 96, Color("#8de0c699"), 2, true)
	if mode == Mode.BUILD and selected == "tower" and not ui.blocks_world(get_viewport().get_mouse_position()):
		var preview := Factory.Building.new(selected, Factory.footprint(selected, cursor, build_rotation), build_rotation)
		draw_arc(preview.center_point(), float(preview.data()["radius"]) * CELL, 0, TAU, 96, Color("#8de0c699"), 2, true)

func draw_arrow(at: Vector2, direction: Vector2, color: Color, size: float) -> void:
	draw_oriented(Art.EFFECTS["chevron"], at, Vector2.ONE * size * 5, direction.angle() + PI / 2, color)

func draw_unit(at: Vector2, color: Color, health: int, maximum: int, flash: bool, heading: Vector2, pose: String) -> void:
	var art: Texture2D = Art.UNITS[pose]
	var dimensions := art.get_size() * (51.0 / art.get_height())
	var angle := heading.angle() + PI
	if health <= 0:
		draw_oriented(art, at, dimensions, angle + PI / 3, Color("#687470a0"))
		return
	draw_texture_rect(Art.EFFECTS["soft_shadow"], Rect2(at - Vector2(33, 20), Vector2(66, 50)), false, Color("#101814d9"))
	draw_oriented(art, at, dimensions, angle, Color("#ff8f83") if flash else Color.WHITE)
	if flash:
		draw_oriented(Art.EFFECTS["hit"], at + heading * 14, Vector2(8, 20), angle, Color("#ffe6a3"))
	var bar := at + Vector2(-22, -32)
	draw_texture_rect(UiTheme.TRACK, Rect2(bar, Vector2(44, 6)), false)
	draw_texture_rect(UiTheme.ACCENT, Rect2(bar, Vector2(44.0 * health / maximum, 6)), false, color)

func draw_target(point: Vector2) -> void:
	if mode == Mode.BUILD and not selected.is_empty():
		var area := Factory.footprint(selected, point, build_rotation)
		var valid := factory.invalid_reason(selected, area, player, actors()).is_empty()
		var tint := Color("#8ed3a4") if valid else Color("#f08476")
		var box := Factory.world_rect(area).grow(-1)
		draw_rect(box, Color(tint, 0.28))
		draw_rect(box, tint, false, 3)
		var preview := Factory.Building.new(selected, area, build_rotation, port_variant)
		draw_building_art(preview, box, Color(tint, 0.65))
		draw_ports(preview)
	elif mode in [Mode.REMOVE, Mode.UPGRADE]:
		var target := factory.building_at(point)
		if target != null:
			var tint := Color("#f47b6c")
			if mode == Mode.UPGRADE and Catalog.UPGRADES.has(target.kind) and target.state == Factory.Building.State.ACTIVE:
				tint = Color("#c8a0ff") if Factory.distance_to(target.area, player) <= CELL * factory.reach else tint
			draw_rect(Factory.world_rect(target.area), tint, false, 4)
