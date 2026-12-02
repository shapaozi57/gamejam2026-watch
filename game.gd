extends Node2D

const Factory = preload("res://factory.gd")
const Catalog = preload("res://catalog.gd")
const Interface = preload("res://interface.gd")
const CELL := Factory.CELL
const WORLD := Vector2(Factory.MAP_SIZE) * CELL
const RADIUS := CELL * 0.3
const DEFAULT_ZOOM := 1.0
const MIN_ZOOM := 0.75
const MAX_ZOOM := 2.0
const ZOOM_STEP := 1.10
const SWING_HALF_ANGLE := acos(0.65)
const MODE_NAMES := ["常规", "建造", "拆除", "管理", "升级", "简报"]

enum Mode { NORMAL, BUILD, REMOVE, MANAGE, UPGRADE, BRIEFING }

var factory := Factory.new()
var ui: Interface
var camera := Camera2D.new()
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
	open_briefing()
	ui.refresh()

func _physics_process(delta: float) -> void:
	previous_player = player
	previous_enemy = enemy
	factory.advance(delta)
	if managed != null:
		if not factory.buildings.has(managed) or Factory.distance_to(managed.area, player) > 3 * CELL:
			set_mode(Mode.NORMAL)
		elif managed.state != ui.panel_state:
			if can_manage(managed):
				ui.show_building(managed)
			else:
				set_mode(Mode.NORMAL)
	attack_delay = maxf(0, attack_delay - delta)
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
		player = move_unit(player, movement * 4.0 * CELL * delta, enemy, enemy_hp > 0)
		if enemy_hp > 0:
			update_enemy(delta)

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
				if building != null and not building.is_logistics() and Factory.distance_to(building.area, candidate) < RADIUS:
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
	if event is InputEventKey and event.pressed and not event.echo:
		if player_hp <= 0:
			if event.physical_keycode == KEY_ENTER:
				get_tree().reload_current_scene()
			return
		match event.physical_keycode:
			KEY_B: open_build()
			KEY_X: open_remove()
			KEY_U: open_upgrade()
			KEY_TAB: open_inventory()
			KEY_ESCAPE: cancel()
			KEY_E: interact(get_global_mouse_position())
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
			MOUSE_BUTTON_LEFT:
				var point := get_global_mouse_position()
				if mode in [Mode.BUILD, Mode.UPGRADE] and not ui.blocks_world(event.position):
					dragging = true
					drag_point = point
					visited.clear()
				world_click(point)

func _input(event: InputEvent) -> void:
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
				if Factory.distance_to(target.area, player) <= 5 * CELL:
					if not factory.remove(target, player):
						show_notice("背包容量不足，无法完整返还物资")
				else:
					show_notice("超出拆除范围")

func actors() -> Array[Vector2]:
	var result: Array[Vector2] = [player]
	if enemy_hp > 0:
		result.append(enemy)
	return result

func set_mode(next: int) -> void:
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
		set_mode(Mode.BRIEFING)
		ui.show_briefing()

func abandon_project(target: Factory.Building) -> void:
	if Factory.distance_to(target.area, player) > 3 * CELL:
		return
	var success := factory.cancel_upgrade(target) if target.upgrade_in_progress() else factory.remove(target, player)
	if not success:
		show_notice("背包容量不足，无法完整返还物资")

func upgrade_managed(target: Factory.Building) -> void:
	if not factory.request_upgrade(target, player):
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
	var target := factory.building_at(point)
	if not can_manage(target):
		return
	if Factory.distance_to(target.area, player) > 3 * CELL:
		show_notice("靠近建筑后再按 E")
		return
	if managed != target:
		set_mode(Mode.MANAGE)
		managed = target
		ui.show_building(target)

func cancel() -> void:
	if mode != Mode.NORMAL:
		set_mode(Mode.NORMAL)

func show_notice(message: String) -> void:
	notice = message
	notice_time = 2.0

func toggle_equipment(item: String) -> void:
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

func attack(point: Vector2) -> void:
	if attack_delay > 0.0:
		return
	if not weapon:
		show_notice("先从背包装备废料刀")
		return
	var direction := player.direction_to(point)
	swing_direction = aim if direction.is_zero_approx() else direction
	var blade: Dictionary = Catalog.ITEMS["blade"]
	attack_delay = blade["interval"]
	swing_origin = player
	swing_reach = CELL * float(blade["range"])
	swing = 0.17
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
	var visible := get_viewport_rect().size / camera.zoom
	var start := Factory.cell_at(camera.position - visible * 0.5).max(Vector2i.ZERO)
	var end := (Factory.cell_at(camera.position + visible * 0.5) + Vector2i.ONE).min(Factory.MAP_SIZE)
	for x in range(start.x, end.x + 1):
		draw_line(Vector2(x, start.y) * CELL, Vector2(x, end.y) * CELL, Color("#34443a"))
	for y in range(start.y, end.y + 1):
		draw_line(Vector2(start.x, y) * CELL, Vector2(end.x, y) * CELL, Color("#34443a"))
	for cell: Vector2i in factory.ore:
		var tone := Color("#725a49") if factory.ore[cell] > 0 else Color("#463e36")
		var box := Factory.world_rect(Rect2i(cell, Vector2i.ONE)).grow(-3)
		draw_rect(box, tone)
		draw_circle(box.get_center(), 11, tone.lightened(0.25))
	draw_power_grid()
	for building in factory.buildings:
		draw_building(building)
	if mode in [Mode.BUILD, Mode.REMOVE, Mode.UPGRADE]:
		draw_arc(visible_player, CELL * 5, 0.0, TAU, 100, Color("#8db1a9a0"), 2.0, true)
		if not ui.blocks_world(get_viewport().get_mouse_position()):
			draw_target(get_global_mouse_position())
	draw_unit(visible_player, Color("#eac881"), player_hp, 100, player_flash, aim)
	draw_unit(visible_enemy, Color("#d97664"), enemy_hp, 50, enemy_flash, visible_enemy.direction_to(visible_player))
	if swing > 0.0:
		var angle := swing_direction.angle()
		var edge := Color("#fff1c6")
		for side: float in [-SWING_HALF_ANGLE, SWING_HALF_ANGLE]:
			draw_line(swing_origin, swing_origin + swing_direction.rotated(side) * swing_reach, edge, 2, true)
		draw_arc(swing_origin, swing_reach, angle - SWING_HALF_ANGLE, angle + SWING_HALF_ANGLE, 32, edge, 3.0, true)

func draw_building(building: Factory.Building) -> void:
	var box := Factory.world_rect(building.area).grow(-2)
	var definition := building.data()
	var tint: Color = definition["color"]
	if building.state == Factory.Building.State.BLUEPRINT or not building.enabled:
		tint = tint.darkened(0.35)
	draw_rect(box, tint)
	draw_rect(box, tint.lightened(0.25), false, 2.0)
	var name_tag: String = definition["short"]
	var font_size := 18 if building.is_logistics() else 28
	draw_string(ui.font, box.get_center() + Vector2(-font_size * 0.5, font_size * 0.25), name_tag,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#fff4d9"))
	draw_ports(building)
	if not building.cargo.is_empty():
		draw_circle(box.position + Vector2(9, 9), 5, Catalog.ITEMS[building.cargo]["color"])
	match building.state:
		Factory.Building.State.BLUEPRINT:
			draw_rect(box, Color("#92c4f8"), false, 3)
		Factory.Building.State.UPGRADE_PLAN:
			draw_rect(box, Color("#c8a0ff"), false, 3)
		Factory.Building.State.BUILDING, Factory.Building.State.UPGRADING:
			draw_rect(box, Color("#f1ba69"), false, 3)
			draw_line(box.position, box.end, Color("#f1ba69"), 3)
		Factory.Building.State.ACTIVE:
			if definition.has("power"):
				draw_circle(box.position + Vector2(10, 10), 5, Color("#8de0c6") if building.powered else Color("#e88774"))

func draw_ports(building: Factory.Building) -> void:
	for incoming: bool in [true, false]:
		for port in building.ports(incoming):
			var outward := Vector2(port.z, port.w)
			var at := Factory.center(Vector2i(port.x, port.y)) + outward * 23.0
			draw_arrow(at, -outward if incoming else outward, Color("#8de0c6") if incoming else Color("#efc76b"), 8)

func draw_power_grid() -> void:
	var towers := factory.power.towers
	for link in factory.power.links:
		draw_line(towers[link.x].center_point(), towers[link.y].center_point(), Color("#8de0c685"), 2, true)
	var cursor := get_global_mouse_position()
	var tower := factory.building_at(cursor)
	if tower != null and tower.kind == "tower" and tower.is_running():
		draw_arc(tower.center_point(), float(tower.data()["radius"]) * CELL, 0, TAU, 96, Color("#8de0c699"), 2, true)
	if mode == Mode.BUILD and selected == "tower" and not ui.blocks_world(get_viewport().get_mouse_position()):
		var preview := Factory.Building.new(selected, Factory.footprint(selected, cursor, build_rotation), build_rotation)
		draw_arc(preview.center_point(), float(preview.data()["radius"]) * CELL, 0, TAU, 96, Color("#8de0c699"), 2, true)

func draw_arrow(at: Vector2, direction: Vector2, color: Color, size: float) -> void:
	var tip := at + direction * size
	draw_line(at - direction * size, tip, color, 3, true)
	draw_line(tip, at + direction.orthogonal() * size * 0.6, color, 3, true)
	draw_line(tip, at - direction.orthogonal() * size * 0.6, color, 3, true)

func draw_unit(at: Vector2, color: Color, health: int, maximum: int, flash: float, heading: Vector2) -> void:
	if health <= 0:
		draw_circle(at, RADIUS * 0.65, color.darkened(0.6))
		return
	draw_circle(at + Vector2(1, 5), RADIUS + 3, Color("#151c19"))
	draw_circle(at, RADIUS, Color("#ff5344") if flash > 0 else color)
	draw_line(at, at + heading * RADIUS, Color("#292a22"), 4, true)
	var bar := at + Vector2(-22, -32)
	draw_rect(Rect2(bar, Vector2(44, 5)), Color("#171e1a"))
	draw_rect(Rect2(bar, Vector2(44.0 * health / maximum, 5)), color)

func draw_target(point: Vector2) -> void:
	if mode == Mode.BUILD and not selected.is_empty():
		var area := Factory.footprint(selected, point, build_rotation)
		var valid := factory.invalid_reason(selected, area, player, actors()).is_empty()
		var tint := Color("#8ed3a4") if valid else Color("#f08476")
		var box := Factory.world_rect(area).grow(-1)
		draw_rect(box, Color(tint, 0.28))
		draw_rect(box, tint, false, 3)
		var preview := Factory.Building.new(selected, area, build_rotation, port_variant)
		draw_ports(preview)
	elif mode in [Mode.REMOVE, Mode.UPGRADE]:
		var target := factory.building_at(point)
		if target != null:
			var tint := Color("#f47b6c")
			if mode == Mode.UPGRADE and Catalog.UPGRADES.has(target.kind) and target.state == Factory.Building.State.ACTIVE:
				tint = Color("#c8a0ff") if Factory.distance_to(target.area, player) <= CELL * 5 else tint
			draw_rect(Factory.world_rect(target.area), tint, false, 4)
