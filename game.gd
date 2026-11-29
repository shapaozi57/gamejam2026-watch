extends Node2D

const Factory = preload("res://factory.gd")
const Interface = preload("res://interface.gd")
const CELL := Factory.CELL
const WORLD := Vector2(Factory.MAP_SIZE) * CELL
const RADIUS := CELL * 0.3
const DEFAULT_ZOOM := 1.0
const MIN_ZOOM := 0.75
const MAX_ZOOM := 2.0
const ZOOM_STEP := 1.10
const MODE_NAMES := ["常规", "建造", "拆除", "管理"]

enum Mode { NORMAL, BUILD, REMOVE, MANAGE }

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
var aim := Vector2.RIGHT
var mode := Mode.NORMAL
var selected := ""
var build_rotation := 0
var managed: Factory.Building
var hover_target: Factory.Building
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
	var cursor := mouse_world - visible_player
	if cursor.length_squared() > 1.0:
		aim = cursor.normalized()
	var target := factory.building_at(mouse_world)
	if ui.blocks_world(get_viewport().get_mouse_position()):
		target = null
	if target != hover_target:
		hover_target = target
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
				if building != null and building.kind != "belt" and Factory.distance_to(building.area, candidate) < RADIUS:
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
			KEY_TAB: open_inventory()
			KEY_ESCAPE: cancel()
			KEY_E: interact(get_global_mouse_position())
			KEY_F9:
				camera_zoom = DEFAULT_ZOOM
				update_camera()
			KEY_R:
				if mode == Mode.BUILD and not selected.is_empty():
					build_rotation = (build_rotation + 1) % 4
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
				if mode == Mode.BUILD or mode == Mode.REMOVE:
					cancel()
			MOUSE_BUTTON_LEFT: world_click(get_global_mouse_position())

func world_click(point: Vector2) -> void:
	match mode:
		Mode.NORMAL:
			attack(point)
		Mode.BUILD:
			if selected.is_empty():
				return
			var area := Factory.footprint(selected, point, build_rotation)
			var reason := factory.invalid_reason(selected, area, player, actors())
			if reason.is_empty():
				factory.place(selected, area, build_rotation, player, actors())
			else:
				show_notice(reason)
		Mode.REMOVE:
			var target := factory.building_at(point)
			if target != null:
				if Factory.distance_to(target.area, player) <= 5 * CELL:
					factory.remove(target, player)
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
	ui.close_panel()

func open_build() -> void:
	if player_hp > 0 and mode != Mode.BUILD:
		set_mode(Mode.BUILD)
		ui.show_categories()

func open_remove() -> void:
	if player_hp > 0 and mode != Mode.REMOVE:
		set_mode(Mode.REMOVE)

func open_inventory() -> void:
	if player_hp <= 0 or (mode == Mode.MANAGE and managed == null):
		return
	set_mode(Mode.MANAGE)
	ui.show_inventory()

func choose_slot(index: int) -> void:
	if index < Factory.KINDS.size():
		select_building(Factory.KINDS[index])

func select_building(kind: String) -> void:
	if player_hp > 0:
		set_mode(Mode.BUILD)
		selected = kind

func can_manage(target: Factory.Building) -> bool:
	return target != null and (target.kind != "belt" or target.state != Factory.Building.State.ACTIVE)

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
		show_notice("先从背包装备铁刀")
		return
	var direction := player.direction_to(point)
	swing_direction = aim if direction.is_zero_approx() else direction
	attack_delay = 0.5
	swing = 0.17
	if enemy_hp > 0 and player.distance_to(enemy) <= CELL * 1.5:
		if swing_direction.dot(player.direction_to(enemy)) >= 0.65:
			enemy_hp = maxi(0, enemy_hp - 20)
			enemy_flash = 0.16
			enemy_alert = true
			if enemy_hp == 0:
				show_notice("试战完成 · 近战敌兵已击败")

func update_enemy(delta: float) -> void:
	var distance := enemy.distance_to(player)
	enemy_alert = enemy_alert or distance <= 8 * CELL
	if not enemy_alert:
		return
	if distance > CELL * 0.9:
		enemy = move_unit(enemy, enemy.direction_to(player) * 2.0 * CELL * delta, player, true)
	if distance <= CELL and enemy_delay <= 0.0:
		enemy_delay = 1.0
		player_hp = maxi(0, player_hp - (5 if armor else 10))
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
	for building in factory.buildings:
		draw_building(building)
	if mode == Mode.BUILD or mode == Mode.REMOVE:
		draw_arc(visible_player, CELL * 5, 0.0, TAU, 100, Color("#8db1a9a0"), 2.0, true)
		if not ui.blocks_world(get_viewport().get_mouse_position()):
			draw_target(get_global_mouse_position())
	draw_unit(visible_player, Color("#eac881"), player_hp, 100, player_flash, aim)
	draw_unit(visible_enemy, Color("#d97664"), enemy_hp, 50, enemy_flash, visible_enemy.direction_to(visible_player))
	if swing > 0.0:
		var angle := swing_direction.angle()
		draw_arc(visible_player, CELL * 1.4, angle - 0.62, angle + 0.62, 24, Color("#fff1c6"), 5.0, true)

func draw_building(building: Factory.Building) -> void:
	var box := Factory.world_rect(building.area).grow(-2)
	var definition: Dictionary = Factory.DEFINITIONS[building.kind]
	var tint: Color = definition["color"]
	if building.state != Factory.Building.State.ACTIVE:
		tint = tint.darkened(0.35)
	draw_rect(box, tint)
	draw_rect(box, tint.lightened(0.25), false, 2.0)
	if building.kind == "belt":
		draw_arrow(box.get_center(), Vector2(building.direction()), Color("#f5e5b6"), 16.0)
		if not building.cargo.is_empty():
			var cargo_color: Color = {"ore": Color("#e79e67"), "ingot": Color("#d6ebee"), "blade": Color("#fff09e"), "armor": Color("#c5a1d5")}[building.cargo]
			draw_circle(box.get_center() + Vector2(0, -14), 8.0, cargo_color)
	else:
		var label: String = definition["short"]
		draw_string(ui.font, box.get_center() + Vector2(-15, 10), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("#fff4d9"))
		draw_ports(building)
	if building.state != Factory.Building.State.ACTIVE:
		draw_rect(box, Color("#92c4f8"), false, 3)
		draw_circle(box.position + Vector2(10, 10), 4, Color("#b9e2ff"))

func draw_ports(building: Factory.Building) -> void:
	if building.kind == "belt":
		return
	var direction := Vector2(building.direction())
	draw_arrow(Factory.center(building.port(false)) + direction * 26, direction, Color("#efc76b"), 11)
	if building.kind != "mine":
		draw_arrow(Factory.center(building.port(true)) - direction * 26, direction, Color("#8de0c6"), 11)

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
		var preview := Factory.Building.new(selected, area, build_rotation)
		if selected == "belt":
			draw_arrow(box.get_center(), Vector2(preview.direction()), tint, 16.0)
		else:
			draw_ports(preview)
	elif mode == Mode.REMOVE:
		var target := factory.building_at(point)
		if target != null:
			draw_rect(Factory.world_rect(target.area), Color("#f47b6c"), false, 4)
