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
const FOG_COLOR := Color("#030707")
const FOG_FEATHER := 17.0
const MODE_NAMES := ["常规", "建造", "拆除", "管理", "升级", "简报"]
const BUILDING_CATEGORY_COLORS := {
	"采集": Color("#d09a67"), "生产": Color("#dc8061"), "仓储": Color("#d1ba72"),
	"物流": Color("#88a1c0"), "电力": Color("#6fc4c1"), "防御": Color("#db9561"),
	"陷阱": Color("#c9bd72"), "科研": Color("#9b8bd2"), "特殊": Color("#8ed39d"),
}

enum Mode { NORMAL, BUILD, REMOVE, MANAGE, UPGRADE, BRIEFING }

var factory := Factory.new()
var run := BetaRun.new()
var seeded := 0
var beta_enabled := true
var dialogue: Array = []
var dialogue_total := 0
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
var fog_edge := GradientTexture2D.new()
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
var player_attack_pose := 0.0
var player_stride := 0.0
var swing_direction := Vector2.RIGHT
var swing_origin := Vector2.ZERO
var swing_reach := 0.0
var aim := Vector2.RIGHT
var player_facing := Vector2.RIGHT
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
	BackgroundMusic.set_siege(false)
	var gradient := Gradient.new()
	gradient.set_color(0, Color(FOG_COLOR, 0.42))
	gradient.set_color(1, Color(FOG_COLOR, 0.0))
	fog_edge.gradient = gradient
	fog_edge.width = 32
	fog_edge.height = 1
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
	if not modal.is_empty():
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
	player_attack_pose = maxf(0, player_attack_pose - delta)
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
				if unit.hp > 0 and player.distance_to(unit.point) < RADIUS + unit.body_radius * CELL and player.distance_to(unit.point) < previous_player.distance_to(unit.point):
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
	player_stride = fposmod(player_stride + player.distance_to(previous_player) * TAU / (CELL * 0.65), TAU)
	if not player.is_equal_approx(previous_player):
		player_facing = previous_player.direction_to(player)
	if beta_enabled:
		step_beta(delta)

func _exit_tree() -> void:
	run.close()

func step_beta(delta: float) -> void:
	sync_player_max()
	run.step_bolts(delta, factory, self)
	run.step_defenses(delta, factory, self)
	run.step_units(delta, self)
	run.vision(factory, player, player_hp > 0)
	run.step_flow(delta, self)
	if not run.flow_error.is_empty():
		show_result(run.flow_error)
		return
	if not run.outcome.is_empty():
		show_result(run.outcome)
		return
	var siege_active := false
	for wave in range(run.wave_count):
		if not run.cleared.has(wave) and run.defense_time >= float(run.wave_warning.get(wave, INF)):
			siege_active = true
			break
	BackgroundMusic.set_siege(siege_active)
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
	var item := "resin" if factory.resin.has(cell) else "ore"
	var stocks := factory.resin if item == "resin" else factory.ore
	if mode != Mode.NORMAL or not pressed or cell != factory.player_reservation:
		release_gather()
	if mode != Mode.NORMAL or not pressed:
		return
	if factory.player_reserved_amount == 0:
		var stock: int = stocks.get(cell, 0)
		var mine: Factory.Building = factory.occupied.get(cell)
		if mine != null and mine.cycle_left > 0 and mine.reserved_mine == cell:
			stock -= 1
		factory.player_reserved_amount = mini(1 + modules.count("gather_mod"), mini(stock, factory.backpack_free(item)))
		if factory.player_reserved_amount <= 0:
			return
		factory.player_reservation = cell
		factory.player_reserved_item = item
	gathering += delta
	if gathering + 0.000001 >= 1:
		var amount := factory.player_reserved_amount
		stocks[cell] -= amount
		if stocks[cell] <= 0:
			stocks.erase(cell)
		Factory.add(factory.backpack, item, amount)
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

func move_unit(at: Vector2, offset: Vector2, other: Vector2, check_other: bool, radius := RADIUS) -> Vector2:
	var next := at
	for axis in [Vector2(offset.x, 0), Vector2(0, offset.y)]:
		var candidate: Vector2 = (next + axis).clamp(Vector2.ONE * radius, WORLD - Vector2.ONE * radius)
		if check_other and candidate.distance_to(other) < radius + RADIUS:
			if candidate.distance_squared_to(other) <= next.distance_squared_to(other):
				continue
		var blocked := false
		var first := Factory.cell_at(candidate - Vector2.ONE * radius)
		var last := Factory.cell_at(candidate + Vector2.ONE * radius)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var building: Factory.Building = factory.occupied.get(Vector2i(x, y))
				var area := Rect2i(x, y, 1, 1)
				if (factory.ground.has(Vector2i(x, y)) and Factory.distance_to(area, candidate) < radius) or (
					building != null and building.blocks_movement() and Factory.distance_to(building.area, candidate) < radius):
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
	if not modal.is_empty():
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
			KEY_E: interact(get_global_mouse_position())
			KEY_G: quick_supply(get_global_mouse_position())
			KEY_T: open_technology()
			KEY_H: open_briefing()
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
				if mode == Mode.NORMAL and can_open_blueprint(point):
					interact(point)
					return
				if beta_enabled and mode == Mode.NORMAL:
					held_attacks[0] = true
				if mode in [Mode.BUILD, Mode.UPGRADE] and not ui.blocks_world(event.position):
					dragging = true
					drag_point = point
					visited.clear()
				world_click(point)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			if modal == "pause":
				resume_game()
			elif modal.is_empty():
				if mode == Mode.NORMAL:
					open_pause()
				else:
					cancel()
			if modal != "dialogue":
				get_viewport().set_input_as_handled()
			return
		if modal == "dialogue" and event.physical_keycode == KEY_H:
			dialogue.clear()
			modal = ""
			cancel()
			get_viewport().set_input_as_handled()
			return
		if modal.is_empty() and event.physical_keycode == KEY_TAB and mode == Mode.MANAGE and managed == null and ui.pack_grid != null:
			cancel()
			get_viewport().set_input_as_handled()
			return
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
				if factory.place(selected, area, build_rotation, player, actors(), port_variant) != null:
					BackgroundMusic.play_effect("build")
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
	if mode == Mode.BUILD:
		cancel()
	elif player_hp > 0:
		set_mode(Mode.BUILD)
		ui.show_categories()

func open_remove() -> void:
	if mode == Mode.REMOVE:
		cancel()
	elif player_hp > 0:
		set_mode(Mode.REMOVE)

func open_upgrade() -> void:
	if mode == Mode.UPGRADE:
		cancel()
	elif player_hp > 0:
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
	if mode == Mode.MANAGE and managed == null and ui.pack_grid != null:
		cancel()
		return
	if player_hp <= 0:
		return
	set_mode(Mode.MANAGE)
	ui.show_inventory()

func choose_slot(index: int) -> void:
	if index >= 0 and index < mini(9, Catalog.KINDS.size()):
		var kind: String = Catalog.KINDS[index]
		if mode == Mode.BUILD and selected == kind:
			cancel()
		else:
			select_building(kind)

func select_building(kind: String, variant := 0) -> void:
	if player_hp > 0:
		set_mode(Mode.BUILD)
		selected = kind
		port_variant = variant

func can_manage(target: Factory.Building) -> bool:
	return target != null and (not target.is_logistics() or target.kind == "split" or target.state != Factory.Building.State.ACTIVE)

func interact(point: Vector2) -> void:
	var existing := factory.building_at(point)
	if managed != null and managed == existing:
		cancel()
		return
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

func open_pause() -> void:
	set_mode(Mode.NORMAL)
	modal = "pause"
	ui.show_pause()

func resume_game() -> void:
	modal = ""
	ui.close_panel()

func can_open_blueprint(point: Vector2) -> bool:
	var target := factory.building_at(point)
	return target != null and target.state in [Factory.Building.State.BLUEPRINT, Factory.Building.State.UPGRADE_PLAN] \
		and Factory.distance_to(target.area, player) <= management_range()

func quick_supply(point: Vector2) -> void:
	if not can_open_blueprint(point):
		return
	var target := factory.building_at(point)
	factory.supply(target, factory.project_cost(target))
	if target.materials == factory.project_cost(target) and factory.has_project_extras(target, target.extra_materials):
		show_notice("已补齐施工材料")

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
	dialogue_total = dialogue.size()
	modal = "dialogue"
	ui.show_dialogue(dialogue[0], 1, dialogue_total)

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
		ui.show_dialogue(dialogue[0], dialogue_total - dialogue.size() + 1, dialogue_total)

func open_technology() -> void:
	if mode == Mode.MANAGE and not ui.tech_labels.is_empty():
		cancel()
		return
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
	BackgroundMusic.set_siege(false)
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
	var ranged := Catalog.ATTACKS.has(id)
	if ranged:
		var ammo: String = Catalog.ATTACKS[id][1]
		if int(factory.backpack.get(ammo, 0)) == 0:
			if feedback:
				show_notice(Catalog.item_name(ammo) + "不足")
			return
		Factory.add(factory.backpack, ammo, -1)
	BackgroundMusic.play_effect("weapon")
	var direction := player.direction_to(point)
	player_attack_pose = 0.17
	swing_direction = aim if direction.is_zero_approx() else direction
	if slot == 0:
		attack_delay = blade["interval"]
	else:
		second_delay = blade["interval"]
	if ranged:
		run.shoot(player, swing_direction, roundi(float(blade["damage"]) * (1.0 + float(run.buffs.get("attack", 0)))), id, null, self)
		return
	swing_origin = player
	swing_reach = CELL * float(blade["range"])
	swing = 0.17
	if beta_enabled:
		for target in run.units:
			if target.faction == "monster" and run.melee(swing_origin, swing_direction, swing_reach, SWING_HALF_ANGLE, target.point, target.body_radius * CELL):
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
	var ore_map := run.observed_ore if beta_enabled else factory.ore
	var resin_map := run.observed_resin if beta_enabled else factory.resin
	for y in range(start.y, end.y):
		for x in range(start.x, end.x):
			var cell := Vector2i(x, y)
			var box := Factory.world_rect(Rect2i(cell, Vector2i.ONE))
			var variation := posmod(x * 17 + y * 31 + x * y, 11)
			var alternate := variation < 4
			var ground: String = factory.ground.get(cell, "")
			if ground == "water":
				draw_texture_rect(Art.TERRAIN["water_2" if alternate else "water"], box, false, Color("#548995"))
				for direction: Vector2i in Factory.DIRECTIONS:
					if factory.ground.get(cell + direction) != "water":
						var outward := Vector2(direction)
						var edge := box.get_center() + outward * (CELL * 0.5 - 3)
						draw_oriented(Art.EFFECTS["soft_shadow"], edge, Vector2(104, 25),
							outward.angle() + PI / 2, Color("#a7c2af99"))
			else:
				var earth := Color("#9d9d94").lerp(Color("#8badae"), 0.5 + 0.5 * sin(x * 0.18 + y * 0.23))
				draw_texture_rect(Art.TERRAIN["land_2" if alternate else "land"], box, false, earth.darkened(variation * 0.009))
				if ground == "ruin":
					draw_texture_rect(Art.TERRAIN["ruin_2" if alternate else "ruin"], box.grow(-3), false, Color("#bcb2a1"))
				elif not ore_map.has(cell):
					draw_ground_detail(cell, box)
			if ore_map.has(cell):
				draw_texture_rect(Art.TERRAIN["scorch"], box, false)
				draw_texture_rect(Art.TERRAIN["scrap_2" if alternate else "scrap"], box.grow(-4), false)
			elif resin_map.has(cell):
				draw_texture_rect(Art.TERRAIN["scrap_2"], box.grow(-4), false, Color("#be82ed"))
	draw_power_grid()
	for building in factory.buildings:
		if view_area.intersects(building.area):
			draw_building(building)
	draw_cargo_transfers(view_area)
	if beta_enabled:
		draw_visibility_fog(view_area)
		var fraction := Engine.get_physics_interpolation_fraction()
		for unit in run.units:
			var position := unit.previous_point.lerp(unit.point, fraction)
			if not view_area.has_point(Factory.cell_at(position)) or not run.can_see(position):
				continue
			var color: Color = {"monster": Color("#d97664"), "neutral": Color("#9aa7b1"), "player": Color("#79cabc")}[unit.faction]
			var kind := "robot" if unit.robot else "monster"
			var step := sin(unit.stride) if unit.point != unit.previous_point else 0.0
			var attack_motion := sin(PI * clampf(unit.attack_pose / 0.22, 0.0, 1.0))
			draw_unit(position, color, unit.hp, unit.max_hp, unit.slow > 0.35,
				unit.facing, kind, step, attack_motion, unit.body_radius / 0.3)
			if unit.fire_left > 0.0 and unit.hp > 0:
				draw_oriented(Art.EFFECTS["work_sparks"], position, Vector2.ONE * 66, unit.fire_tick * TAU, Color("#ff8246be"))
		for bolt in run.bolts:
			if run.can_see(bolt.point):
				var tint := Color("#abd973") if bolt.kind == "spitter" else Color.WHITE
				draw_oriented(Art.EFFECTS["bolt"], bolt.point, Vector2(26, 26), bolt.heading.angle() + PI / 4, tint)
		for wreck in run.remains:
			if run.can_see(wreck.area.get_center()):
				draw_texture_rect(Art.TERRAIN["ruin"], wreck.area.grow(-5), false, Color(1, 1, 1, wreck.left / 0.8))
				var smoke: Rect2 = wreck.area.grow(12 + 45 * (1.0 - wreck.left / 0.8))
				draw_texture_rect(Art.EFFECTS["smoke"], smoke, false, Color(0.76, 0.72, 0.61, wreck.left))
		draw_defense_flashes()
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
	var step := sin(player_stride) if player != previous_player else 0.0
	var attack_motion := sin(PI * clampf(player_attack_pose / 0.17, 0.0, 1.0))
	draw_unit(visible_player, Color("#eac881"), player_hp, max_health(), player_flash > 0, player_facing, "player", step, attack_motion)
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

func draw_visibility_fog(view_area: Rect2i) -> void:
	for y in range(view_area.position.y, view_area.end.y):
		for x in range(view_area.position.x, view_area.end.x):
			var cell := Vector2i(x, y)
			if not factory.visible.has(cell):
				var opacity := 0.74 if run.explored.has(cell) else 1.0
				draw_rect(Factory.world_rect(Rect2i(cell, Vector2i.ONE)), Color(FOG_COLOR, opacity))
				continue
			for direction: Vector2i in Factory.DIRECTIONS:
				var neighbor := cell + direction
				if not BetaRun.Map.BOUNDS.has_point(neighbor) or factory.visible.has(neighbor):
					continue
				var outward := Vector2(direction)
				var midpoint := Factory.center(cell) + outward * ((CELL - FOG_FEATHER) * 0.5)
				draw_oriented(fog_edge, midpoint, Vector2(FOG_FEATHER, CELL), (-outward).angle())

func draw_defense_flashes() -> void:
	for flash in run.defense_flashes:
		var point: Vector2 = flash.point
		var opacity := clampf(float(flash.left) / BetaRun.DEFENSE_FLASH_TIME, 0.0, 1.0)
		var is_core: bool = flash.get("core", false)
		if flash.get("beam", false):
			var origin: Vector2 = flash.origin
			if run.can_see(origin) and run.can_see(point):
				var tint := Color("#8aeaff") if flash.get("friendly", false) else Color("#f293ff")
				draw_line(origin, point, Color(tint, opacity * 0.4), 17, true)
				draw_line(origin, point, Color(tint, opacity), 5, true)
			continue
		if flash.has("origin"):
			var origin: Vector2 = flash.origin
			if run.can_see(origin):
				var heading := origin.angle_to_point(point)
				draw_oriented(Art.EFFECTS["work_sparks"], origin, Vector2.ONE * 40, heading, Color(1.0, 0.78, 0.44, opacity))
				if run.can_see(point):
					draw_oriented(Art.EFFECTS["bolt"], origin.lerp(point, minf(1.0, (1.0 - opacity) * 2.5)),
						Vector2.ONE * 26, heading + PI / 4, Color(1.0, 0.89, 0.66, opacity))
		if run.can_see(point):
			var tint := Color("#ff8e73") if is_core else Color("#ffc57c")
			var extent := lerpf(210.0, 52.0, opacity) if flash.get("blast", false) else lerpf(74.0, 40.0, opacity)
			draw_oriented(Art.EFFECTS["work_sparks"], point, Vector2.ONE * extent, opacity * PI, Color(tint, opacity))

func draw_ground_detail(cell: Vector2i, box: Rect2) -> void:
	# Decorative marks use only the cell coordinates, so they stay fixed as the camera pans.
	var variation := (cell.x * 73 + cell.y * 151 + cell.x * cell.y * 19) % 47
	if variation > 11:
		return
	var center := box.get_center() + Vector2(variation % 5 - 2, variation % 7 - 3) * 5.0
	if variation < 8:
		draw_oriented(Art.TERRAIN["gravel"], center, Vector2.ONE * (49.0 + variation * 5),
			variation * 1.1, Color("#b99a714e"))
	else:
		draw_oriented(Art.TERRAIN["ground_scuffs"], center, Vector2(83, 57),
			variation * 0.74, Color("#483e33a0"))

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
		elif run.observed_resin.has(cell):
			color = Color("#c082e5")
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
			if run.defense_time < float(run.wave_warning.get(index, 0.0)):
				var pulse := fposmod(run.defense_time * 1.25, 1.0)
				var extent := Vector2.ONE * lerpf(18.0, 34.0, pulse)
				draw_texture_rect(Art.EFFECTS["unit_ring"], Rect2(marker - extent * 0.5, extent),
					false, Color(1.0, 0.54, 0.31, 1.0 - pulse))
			draw_texture_rect(Art.UI["port"], Rect2(marker - Vector2(7, 7), Vector2(14, 14)), false, Color("#f09865"))
	var view := screen_size / camera.zoom
	var camera_box := Rect2((camera.position - view * 0.5) * scale_factor, view * scale_factor)
	var map_bounds := Rect2(Vector2.ONE, Vector2.ONE * (size - 2.0))
	draw_rect(camera_box.intersection(map_bounds), Color("#a6ac95"), false, 1)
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
	if building.state == Factory.Building.State.ACTIVE and (building.kind == "greenhouse" or building.hp < building.stage_max_hp):
		draw_building_durability(building, box)
	if not building.cargo.is_empty():
		var arrival: Dictionary = factory.logistics.latest_transfers.get(building, {})
		var in_transit: bool = not arrival.is_empty() and factory.occupied.get(arrival.from) == arrival.source
		if not in_transit or cargo_motion() >= 1.0 or building.cargo_count > 1:
			draw_cargo(building.cargo, box.get_center())
		if building.is_running() and factory.logistics.stalled_belts.has(building):
			draw_texture_rect(Art.EFFECTS["power"], Rect2(box.position + Vector2(4, 4), Vector2(17, 17)),
				false, Color("#ffc26f"))
	match building.state:
		Factory.Building.State.BLUEPRINT:
			draw_rect(box, Color("#92c4f8"), false, 3)
			draw_project_progress(building, box, Color("#92c4f8"))
		Factory.Building.State.UPGRADE_PLAN:
			draw_rect(box, Color("#c8a0ff"), false, 3)
			draw_project_progress(building, box, Color("#c8a0ff"))
		Factory.Building.State.BUILDING, Factory.Building.State.UPGRADING:
			draw_rect(box, Color("#f1ba69"), false, 3)
			draw_project_progress(building, box, Color("#f1ba69"))
			var work_point := box.get_center() + box.size * 0.2 * Vector2.from_angle(building.construction_left * 5)
			draw_oriented(Art.EFFECTS["work_sparks"], work_point, Vector2.ONE * 43,
				building.construction_left * 2, Color("#ffd78ce6"))
		Factory.Building.State.ACTIVE:
			if definition.has("power"):
				var power_tint := Color("#82e3b0") if building.powered and building.enabled else Color("#f08880")
				if not building.enabled:
					power_tint = Color("#a7ada8")
				draw_texture_rect(Art.EFFECTS["soft_shadow"], Rect2(box.position + Vector2(1, 1), Vector2(29, 29)),
					false, Color("#081413"))
				draw_texture_rect(Art.EFFECTS["power"], Rect2(box.position + Vector2(7, 7), Vector2(17, 17)), false, power_tint)
			if building.enabled and building.powered and building.cycle_left > 0.0:
				var phase := building.cycle_left * 18.0
				var work_point := box.get_center() + Vector2.from_angle(phase * 0.4) * 8
				var flicker := 0.45 + 0.35 * sin(phase)
				draw_oriented(Art.EFFECTS["work_sparks"], work_point, Vector2.ONE * 32,
					phase, Color(1.0, 0.77, 0.45, flicker))

func cargo_motion() -> float:
	var elapsed := Catalog.TRANSPORT_PERIOD - factory.until_transport
	return smoothstep(0.0, Catalog.TRANSPORT_PERIOD * 0.82, elapsed)

func draw_cargo_transfers(view_area: Rect2i) -> void:
	var progress := cargo_motion()
	if progress >= 1.0:
		return
	for target: Factory.Building in factory.logistics.latest_transfers:
		var transfer: Dictionary = factory.logistics.latest_transfers[target]
		var origin: Vector2i = transfer.from
		var destination: Vector2i = transfer.to
		if not view_area.has_point(origin) and not view_area.has_point(destination):
			continue
		if factory.occupied.get(origin) != transfer.source or factory.occupied.get(destination) != target:
			continue
		var point := Factory.center(origin).lerp(Factory.center(destination), progress)
		draw_cargo(transfer.item, point, 1.0 if target.is_logistics() else 1.0 - progress)

func draw_cargo(item: String, point: Vector2, opacity := 1.0) -> void:
	var texture: Texture2D = Art.ITEMS.get(item)
	if texture != null:
		draw_texture_rect(Art.EFFECTS["soft_shadow"], Rect2(point - Vector2(31, 31), Vector2(62, 62)),
			false, Color(0.025, 0.055, 0.05, opacity))
		draw_texture_rect(texture, Rect2(point - Vector2(17, 17), Vector2(34, 34)), false, Color(1, 1, 1, opacity))

func draw_project_progress(building: Factory.Building, box: Rect2, tint: Color) -> void:
	var progress: float
	if building.state in [Factory.Building.State.BLUEPRINT, Factory.Building.State.UPGRADE_PLAN]:
		progress = float(building.materials) / maxf(1.0, factory.project_cost(building))
	else:
		var duration: float = Catalog.UPGRADES[building.kind]["time"] if building.upgrade_in_progress() else building.data().get("time", 0.0)
		progress = 1.0 - building.construction_left / maxf(0.001, duration)
	var track := Rect2(box.position.x + 6, box.end.y - 12, box.size.x - 12, 6)
	draw_status_bar(track, progress, tint)

func draw_building_durability(building: Factory.Building, box: Rect2) -> void:
	var fraction := clampf(float(building.hp) / maxi(1, building.stage_max_hp), 0.0, 1.0)
	var tint := UiTheme.durability_color(fraction)
	var bar_width := minf(102.0, box.size.x - 12.0)
	var bar := Rect2(box.get_center().x - bar_width * 0.5, box.end.y - 11, bar_width, 7)
	if fraction <= 0.3:
		var phase := fposmod(run.time_total * 0.7 + box.position.x / CELL, 1.0)
		var smoke_point := box.get_center() + Vector2(10, -12 - phase * 22)
		var extent := Vector2.ONE * lerpf(60.0, 102.0, phase)
		draw_texture_rect(Art.EFFECTS["smoke"], Rect2(smoke_point - extent * 0.5, extent), false,
			Color(0.76, 0.66, 0.57, sin(phase * PI) * 0.6))
	draw_status_bar(bar, fraction, tint)

func draw_status_bar(track: Rect2, progress: float, tint: Color) -> void:
	draw_texture_rect(UiTheme.TRACK, track, false, Color("#485654"))
	var fraction := clampf(progress, 0.0, 1.0)
	if fraction > 0.0:
		track.size.x *= fraction
		draw_texture_rect(UiTheme.TRACK, track, false, tint)

func draw_building_art(building: Factory.Building, box: Rect2, tint: Color) -> void:
	var texture: Texture2D = Art.BUILDINGS[building.kind]
	var category: String = building.data().get("category", "")
	var category_color: Color = BUILDING_CATEGORY_COLORS.get(category, Color("#abb9ad"))
	var inner := box.grow(-2)
	draw_texture_rect(Art.EFFECTS["soft_shadow"], inner.grow(9), false, Color("#07100dc4"))
	draw_rect(inner, Color(0.08, 0.12, 0.11, tint.a * 0.5))
	draw_oriented(texture, box.get_center(), box.size, building.rotation * PI / 2, tint)
	draw_rect(Rect2(inner.position, Vector2(inner.size.x, 5)), Color(category_color, tint.a * 0.92))
	var corner := 10.0
	for side: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		var edge_start := inner.get_center() + side * (inner.size * 0.5 - Vector2.ONE * 8)
		var perpendicular := side.orthogonal()
		draw_line(edge_start - perpendicular * corner, edge_start + perpendicular * corner, Color(category_color, tint.a * 0.75), 2, true)
	if building.state in [Factory.Building.State.BLUEPRINT, Factory.Building.State.UPGRADE_PLAN]:
		draw_texture_rect(Art.EFFECTS["chevron"], Rect2(inner.position + Vector2(8, 8), Vector2(18, 18)),
			false, Color(category_color, tint.a * 0.8))
	if building.is_logistics():
		for incoming: bool in [true, false]:
			for port in building.ports(incoming):
				var outward := Vector2(port.z, port.w)
				var edge := box.get_center() + outward * 30
				draw_line(box.get_center(), edge, Color("#141e20") * tint, 13)
				draw_line(box.get_center(), edge, Color(category_color, tint.a * 0.95), 5)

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
	if tower != null and tower.kind == "tower" and (not beta_enabled or factory.visible.has(Factory.cell_at(cursor))):
		draw_tower_range(tower)
	if mode == Mode.BUILD and selected == "tower" and not ui.blocks_world(get_viewport().get_mouse_position()):
		var preview := Factory.Building.new(selected, Factory.footprint(selected, cursor, build_rotation), build_rotation)
		draw_tower_range(preview)

func draw_tower_range(tower: Factory.Building) -> void:
	var radius := float(tower.data()["radius"]) * CELL
	draw_circle(tower.center_point(), radius, Color("#8de0c615"), true, -1.0, true)
	draw_arc(tower.center_point(), radius, 0, TAU, 96, Color("#8de0c6dd"), 3, true)

func draw_arrow(at: Vector2, direction: Vector2, color: Color, size: float) -> void:
	draw_oriented(Art.EFFECTS["chevron"], at, Vector2.ONE * size * 5, direction.angle() + PI / 2, color)

func draw_unit(at: Vector2, color: Color, health: int, maximum: int, flash: bool, heading: Vector2,
		kind: String, step := 0.0, attack_motion := 0.0, body_scale := 1.0) -> void:
	var pose := kind + "_action" if health > 0 and (attack_motion > 0.05 or step > 0.2) else kind
	var art: Texture2D = Art.UNITS[pose]
	var dimensions := art.get_size() * (51.0 / art.get_height()) * body_scale
	var angle := heading.angle() + PI
	if kind == "player":
		angle = heading.angle()
	if health <= 0:
		draw_oriented(art, at, dimensions, angle + PI / 3, Color("#687470a0"))
		return
	draw_texture_rect(Art.EFFECTS["soft_shadow"], Rect2(at - Vector2(33, 20), Vector2(66, 50)), false, Color("#101814d9"))
	draw_texture_rect(Art.EFFECTS["unit_ring"], Rect2(at - Vector2(25, 23), Vector2(50, 50)), false, Color(color, 0.67))
	var body := at + heading.orthogonal() * step * 1.8 + heading * attack_motion * 6
	draw_oriented(art, body, dimensions, angle + step * 0.045, Color("#ff8f83") if flash else Color.WHITE)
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
		if valid:
			draw_port_preview(preview)
		else:
			draw_ports(preview)
	elif mode in [Mode.REMOVE, Mode.UPGRADE]:
		var target := factory.building_at(point)
		if target != null:
			var tint := Color("#f47b6c")
			if mode == Mode.UPGRADE and Catalog.UPGRADES.has(target.kind) and target.state == Factory.Building.State.ACTIVE:
				tint = Color("#c8a0ff") if Factory.distance_to(target.area, player) <= CELL * factory.reach else tint
			draw_rect(Factory.world_rect(target.area), tint, false, 4)

func draw_port_preview(preview: Factory.Building) -> void:
	for incoming: bool in [true, false]:
		for port in preview.ports(incoming):
			var cell := Vector2i(port.x, port.y)
			var edge := Vector2i(port.z, port.w)
			var next := cell + edge
			var outward := Vector2(edge)
			var origin := Factory.center(cell)
			var tint := Color("#8de0c6") if incoming else Color("#efc76b")
			var neighbor: Factory.Building = factory.occupied.get(next)
			if neighbor != null and (not beta_enabled or factory.visible.has(next)):
				var opposite := Vector4i(next.x, next.y, -edge.x, -edge.y)
				var aligns := (preview.is_logistics() or neighbor.is_logistics()) and neighbor.ports(not incoming).has(opposite)
				tint = Color("#a6f2c2") if aligns else Color("#f08d7c")
				if aligns and not neighbor.is_running():
					tint = Color("#efc76b")
				var seam := origin + outward * (CELL * 0.5)
				draw_line(seam - outward * 10, seam + outward * 10, Color("#15211f"), 9, true)
				draw_line(seam - outward * 10, seam + outward * 10, tint, 4, true)
				if not aligns:
					var across := outward.orthogonal()
					draw_line(seam - across * 8, seam + across * 8, tint, 4, true)
			draw_arrow(origin + outward * 20, -outward if incoming else outward, tint, 10)
