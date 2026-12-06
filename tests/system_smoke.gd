extends SceneTree

const Factory = preload("res://factory.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func place(factory: Factory, kind: String, x: int, y: int, rotation := 0, variant := 0) -> Factory.Building:
	var size: Vector2i = Factory.Catalog.BUILDINGS[kind]["size"]
	var area := Rect2i(Vector2i(x, y), size)
	return factory.place(kind, area, rotation, Factory.world_rect(area).get_center(), [], variant)

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	game.beta_enabled = false
	root.add_child(game)
	game.set_physics_process(false)
	check(game.mode == game.Mode.BRIEFING and game.ui.panel.visible, "Opening briefing is visible")
	game.cancel()
	var f: Factory = game.factory
	f.backpack["ore"] = 100
	var mine := place(f, "mine", 11, 8)
	var a := place(f, "belt", 13, 8)
	var furnace := place(f, "furnace", 14, 8)
	var b := place(f, "belt", 16, 8)
	var forge := place(f, "forge", 17, 8)
	var c := place(f, "belt", 19, 8)
	var warehouse := place(f, "warehouse", 20, 8)
	var generator := place(f, "generator", 15, 11)
	var tower := place(f, "tower", 15, 10)
	var battery := place(f, "battery", 18, 11)
	if [mine, a, furnace, b, forge, c, warehouse, generator, tower, battery].has(null):
		check(false, "Layout legal")
		quit(failures)
		return
	check(f.backpack["ingot"] == 170 and f.backpack["ore"] == 42 and generator.state == Factory.Building.State.BUILDING, "Direct build cost and timer")
	f.advance(3.0)
	f.set_recipe(forge, "blade")
	f.advance(65.0)
	check(warehouse.storage.count("blade") >= 3, "Powered mine to warehouse end to end")
	check(battery.charge > 0 and battery.charge <= 300, "Surplus charged battery")
	var starting_charge := battery.charge
	f.toggle_module(generator)
	f.advance(2.0)
	check(battery.charge < starting_charge, "Battery supplies power")
	f.toggle_module(tower)
	var ore_count: int = f.ore[Vector2i(11, 8)]
	f.advance(3.0)
	check(mine.grid_id == 0 and f.ore[Vector2i(11, 8)] == ore_count, "Tower shutdown immediately disconnects")
	var remaining := f.remaining_ore(mine)
	check(remaining == ore_count + int(f.ore.get(Vector2i(12, 8), 0)) +
		int(f.ore.get(Vector2i(11, 9), 0)) + int(f.ore.get(Vector2i(12, 9), 0)), "Mine counts only covered resource cells")
	game.player = mine.center_point() + Vector2(0, 100)
	game.interact(mine.center_point())
	check(game.ui.details.text.contains("可采剩余 %d" % remaining), "Mine management shows remaining deposits")
	game.cancel()
	f.toggle_module(tower)
	f.toggle_module(generator)
	f.advance(3.0)
	check(f.ore[Vector2i(11, 8)] < ore_count, "Restored power resumes production")
	f.transfer(warehouse, "blade", false, 1)
	game.toggle_equipment("blade")
	game.player = game.enemy - Vector2(97, 0)
	game.attack(game.enemy)
	check(game.enemy_hp == 50 and is_equal_approx(game.swing_reach, 96.0), "Target outside displayed swing radius misses")
	game.attack_delay = 0.0
	game.player = game.enemy - Vector2(96, 0)
	game.attack(game.enemy)
	check(game.enemy_hp == 30 and game.swing_origin == game.player, "Target on displayed swing radius is hit")
	game.enemy_hp = 50
	game.attack_delay = 0.0
	game.attack(game.player + Vector2.RIGHT.rotated(game.SWING_HALF_ANGLE + 0.05) * 100)
	check(game.enemy_hp == 50, "Target outside displayed swing angle misses")
	game.attack_delay = 0.0
	game.player = game.enemy - Vector2(80, 0)
	for index in 3:
		game.attack(game.enemy)
		game.attack_delay = 0.0
	check(game.enemy_hp == 0, "Equip and use produced blade")
	furnace.hp = 150
	var stock := Factory.count_items(furnace.input) + Factory.count_items(f.pending_materials(furnace))
	check(f.request_upgrade(furnace, furnace.center_point()), "Begin upgrade")
	check(furnace.state == Factory.Building.State.UPGRADING and Factory.count_items(furnace.input) == stock, "Return work in progress")
	f.transfer(furnace, "ore", false, 1, true)
	check(Factory.count_items(furnace.input) == stock, "Upgrade inventory frozen")
	f.advance(5)
	check(furnace.kind == "advanced_furnace" and furnace.hp == 350 and furnace.data()["armor"] == 5, "Upgrade replaces stats")

	var limit := Factory.new()
	limit.backpack = {"ore": 3, "armor": 1}
	var pending := place(limit, "furnace", 5, 5)
	check(pending.state == Factory.Building.State.BLUEPRINT and limit.backpack["ore"] == 3, "Shortage creates free blueprint")
	limit.supply(pending, 2)
	limit.backpack_capacity = 1
	check(not limit.remove(pending, pending.center_point()) and pending.materials == 2, "Full backpack refuses atomically")
	limit.backpack_capacity = 500
	check(limit.remove(pending, pending.center_point()) and limit.backpack["ore"] == 3, "Blueprint refund")
	limit.backpack = {"ore": 10, "ingot": 2}
	var upgrade_plan := place(limit, "furnace", 5, 5)
	limit.advance(2.0)
	check(limit.request_upgrade(upgrade_plan, upgrade_plan.center_point()) and upgrade_plan.state == Factory.Building.State.UPGRADE_PLAN, "Shortage enters upgrade blueprint")
	limit.supply(upgrade_plan, 2)
	check(limit.cancel_upgrade(upgrade_plan) and limit.backpack["ingot"] == 2 and upgrade_plan.state == Factory.Building.State.ACTIVE, "Cancel returns only upgrade inputs")

	var belts := Factory.new()
	belts.backpack["ore"] = 30
	var split := place(belts, "split", 20, 20)
	var east := place(belts, "belt", 21, 20)
	var south := place(belts, "belt", 20, 21, 1)
	split.cargo = "ore"
	belts.logistics.step(belts.buildings, belts.occupied, belts)
	split.cargo = "blade"
	belts.logistics.step(belts.buildings, belts.occupied, belts)
	check(east.cargo == "ore" and south.cargo == "blade", "Split alternates and falls back")
	var mirrored_split := place(belts, "split", 21, 23, 0, 1)
	var upper_exit := place(belts, "belt", 21, 22, 3)
	var front_exit := place(belts, "belt", 22, 23)
	front_exit.cargo = "blade"
	mirrored_split.cargo = "ore"
	belts.logistics.step(belts.buildings, belts.occupied, belts)
	check(upper_exit.cargo == "ore" and front_exit.cargo == "blade", "Mirrored splitter routes north when forward is blocked")
	split.cargo = "ingot"
	belts.logistics.step(belts.buildings, belts.occupied, belts)
	check(split.cargo == "ingot", "Both branches blocked retain item")
	var merge := place(belts, "merge", 25, 25)
	var west := place(belts, "belt", 24, 25)
	var north := place(belts, "belt", 25, 24, 1)
	var output := place(belts, "belt", 26, 25)
	west.cargo = "ore"
	north.cargo = "blade"
	belts.logistics.step(belts.buildings, belts.occupied, belts)
	check(merge.cargo == "ore" and north.cargo == "blade", "Merge initial priority")
	west.cargo = "ingot"
	belts.logistics.step(belts.buildings, belts.occupied, belts)
	check(merge.cargo == "blade" and output.cargo == "ore", "Merge alternation with synchronous movement")
	var turn := place(belts, "turn", 30, 30, 0, 1)
	var up := place(belts, "belt", 30, 29, 3)
	turn.cargo = "armor"
	belts.logistics.step(belts.buildings, belts.occupied, belts)
	check(up.cargo == "armor", "Mirrored turn")
	var opposite_merge := place(belts, "merge", 33, 33, 0, 2)
	var lower_input := place(belts, "belt", 33, 34, 3)
	var upper_input := place(belts, "belt", 33, 32, 1)
	var merge_exit := place(belts, "belt", 34, 33)
	lower_input.cargo = "ore"
	upper_input.cargo = "blade"
	belts.logistics.step(belts.buildings, belts.occupied, belts)
	belts.logistics.step(belts.buildings, belts.occupied, belts)
	check(opposite_merge.cargo == "ore" and merge_exit.cargo == "blade", "Opposite-side merge transports from both sides")
	game.select_building("merge", 1)
	var cycle_ports := InputEventKey.new()
	cycle_ports.physical_keycode = KEY_F
	cycle_ports.pressed = true
	game._unhandled_input(cycle_ports)
	check(game.port_variant == 2, "F cycles merge inputs")
	game.ui.show_category("电力")
	var power_buttons := PackedStringArray()
	for child in game.ui.content.get_children():
		if child is Button and child.text != "返回分类":
			power_buttons.append(child.text.get_slice(" ", 0))
	check(power_buttons == PackedStringArray(["基础发电机", "基础电塔", "基础蓄电池"]), "Dedicated power menu shows all three devices")
	game.player = Factory.center(Vector2i(40, 40))
	game.choose_slot(4)
	game.dragging = true
	game.drag_point = Factory.center(Vector2i(39, 42))
	game.world_click(game.drag_point)
	game.continue_drag(Factory.center(Vector2i(43, 42)))
	for x in range(39, 44):
		check(f.occupied.has(Vector2i(x, 42)), "Drag fills every cell")
	var nets := Factory.new()
	nets.backpack["ore"] = 100
	var left := place(nets, "tower", 5, 24)
	var right := place(nets, "tower", 23, 24)
	var shared := place(nets, "battery", 13, 24)
	var source := place(nets, "generator", 4, 26)
	nets.advance(5.0)
	check(source.state == Factory.Building.State.ACTIVE, "Grid test generator is active")
	check(left.grid_id != right.grid_id, "Battery does not relay between independent grids")
	var first_binding := shared.tower_id
	nets.power.rebuild(nets.buildings, Factory.CELL)
	check(shared.tower_id == first_binding, "Existing coverage is sticky")
	var bridge := place(nets, "tower", 14, 23)
	nets.advance(2.0)
	check(bridge.grid_id == left.grid_id and left.grid_id == right.grid_id and shared.charge > 0, "Tower bridge joins networks")
	nets.toggle_module(bridge)
	check(left.grid_id != right.grid_id and shared.grid_id != 0, "Tower shutdown splits the grid without double coverage")

	var fifo := Factory.new()
	fifo.backpack["ore"] = 1
	var depot := place(fifo, "warehouse", 35, 35)
	var out := place(fifo, "belt", 37, 35)
	fifo.advance(2.0)
	depot.storage.append_array(["armor", "ingot", "armor", "blade"])
	fifo.transfer(depot, "armor", false, 1)
	fifo.logistics.step(fifo.buildings, fifo.occupied, fifo)
	check(out.cargo == "ingot" and depot.storage == ["armor", "blade"], "Manual extraction and FIFO shipment keep order")
	check(fifo.backpack.get("armor", 0) == 2, "FIFO transfer preserves quantities")
	print("03 system checks, failures: ", failures)
	quit(failures)
