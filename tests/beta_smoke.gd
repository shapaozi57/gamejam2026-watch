extends SceneTree

const Factory = preload("res://factory.gd")
const Beta = preload("res://beta_run.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error(description)

func place(factory: Factory, kind: String, cell: Vector2i) -> Factory.Building:
	var size: Vector2i = Factory.Catalog.BUILDINGS[kind]["size"]
	var area := Rect2i(cell, size)
	return factory.place(kind, area, 0, Factory.world_rect(area).get_center(), [])

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	var factory: Factory = game.factory
	var beta: Beta = game.run
	check(beta.map.valid and beta.units.size() == 43, "Seed generates 40 monsters and 3 robots")
	check(factory.backpack == {"ingot": 10, "armor": 1, "greenhouse_kit": 1}, "Beta startup supplies")
	var copy := Beta.Map.new()
	check(copy.generate(game.seeded) and copy.spawn == beta.map.spawn and copy.terrain == beta.map.terrain and copy.deposits == beta.map.deposits, "Seed reproduces layout")
	check(game.dialogue.size() == 6 and game.modal == "dialogue", "Six-line introduction opens")
	for index in 6:
		game.next_dialogue()
	check(game.modal == "" and game.mode == game.Mode.NORMAL, "Dialogue returns to gameplay")
	var cell: Vector2i = factory.ore.keys()[0]
	game.relocate(Factory.center(cell))
	var stock: int = factory.ore[cell]
	game.step_gather(0.5, true)
	game.step_gather(0.1, false)
	check(factory.ore[cell] == stock and factory.player_reserved_amount == 0, "Interrupt releases mining reservation")
	for index in 36:
		game.step_gather(1.0, true)
	check(factory.backpack["ore"] == 36 and factory.ore[cell] == stock - 36, "Manual gathering funds startup")
	var spawn := beta.map.spawn
	game.relocate(Factory.center(spawn))
	beta.vision(factory, game.player, true)
	var furnace := place(factory, "furnace", spawn + Vector2i(2, -1))
	var generator := place(factory, "generator", spawn + Vector2i(0, -4))
	var tower := place(factory, "tower", spawn + Vector2i(1, -2))
	if furnace == null or generator == null or tower == null:
		check(false, "Visible starter placement")
		quit(failures)
		return
	factory.advance(2.0)
	factory.transfer(furnace, "ore", true, 1)
	factory.advance(8)
	check(furnace.output.get("ingot", 0) == 1, "Manual mining to powered smelting")
	var original_output: Dictionary = furnace.output.duplicate()
	game.interact(furnace.center_point())
	check(game.ui.stock_sections.has("input") and game.ui.stock_sections.has("output"), "Building inventory separates input and output slots")
	furnace.output["ingot"] = 12
	game.ui.stock_clicked(furnace, "output", "ingot", 0)
	game.ui.quantity.text = "7"
	var before_take: int = factory.backpack["ingot"]
	game.ui.take_button.pressed.emit()
	check(furnace.output.get("ingot", 0) == 5 and factory.backpack["ingot"] == before_take + 7, "Typed quantity transfers seven items")
	game.ui.quantity.text = ""
	game.ui.take_button.pressed.emit()
	check(furnace.output.get("ingot", 0) == 5, "Empty quantity transfers nothing")
	factory.backpack["ingot"] = before_take
	furnace.output.assign(original_output)
	game.cancel()
	check(Factory.room({"ingot": 80}, 1, "ingot") == 20 and Factory.room({"ingot": 80}, 1, "ore") == 0, "Partial stack capacity")
	Factory.add(factory.backpack, "ingot", 15)
	var lab := place(factory, "lab", spawn + Vector2i(-4, -3))
	check(lab != null, "Research station built")
	if lab != null:
		lab.input["science"] = 50
		factory.select_research("defense")
		check(factory.research.is_empty(), "Prerequisite gates defense research")
		factory.select_research("military")
		factory.advance(24)
		check(factory.tech_completed.has("military") and lab.input.get("science") == 30, "Powered research consumes actual components")
		factory.select_research("defense")
		factory.advance(31)
		check(factory.tech_completed.has("defense"), "Second technology unlocks")
	game.open_inventory()
	game.ui.select_pack_item("armor")
	game.equip(2, "armor")
	check(game.armor and not factory.backpack.has("armor"), "Real armor moves to equipped slot")
	Factory.add(factory.backpack, "crossbow", 1)
	Factory.add(factory.backpack, "bolt", 1)
	game.equip(1, "crossbow")
	game.cancel()
	game.attack(game.player + Vector2.RIGHT * 80, 1)
	check(beta.bolts.size() == 1 and not factory.backpack.has("bolt") and game.second_delay > 0, "Right-hand ranged attack consumes shared ammo")
	beta.step_bolts(1.0, factory)
	check(beta.bolts.is_empty(), "Projectile expires after the configured range")
	Factory.add(factory.backpack, "repair", 1)
	game.hurt_player(15)
	game.use_repair()
	check(game.player_hp == 100 and game.repair_delay == 5 and not factory.backpack.has("repair"), "Repair restores and starts cooldown")
	var robot := beta.units[beta.units.size() - 1]
	game.relocate(robot.point)
	game.interact(robot.point)
	check(beta.quest == 1 and game.modal == "dialogue", "Robot starts recruitment once")
	for index in 3:
		game.next_dialogue()
	Factory.add(factory.backpack, "ingot", 20)
	game.step_beta(0.0)
	check(beta.quest == 2 and beta.units.filter(func(unit): return unit.robot and unit.faction == "player").size() == 3, "Recruitment converts the group")
	for index in 3:
		game.next_dialogue()
	game.relocate(Factory.center(spawn))
	beta.vision(factory, game.player, true)
	var core := place(factory, "greenhouse", spawn + Vector2i(-4, 1))
	if core == null:
		check(false, "Greenhouse kit places within the safety area")
		quit(failures)
		return
	factory.advance(3)
	beta.step_flow(0, game)
	check(core.hp == 1000 and beta.defending and not factory.remove(core, core.center_point()), "Completed greenhouse starts defense and is protected from demolition")
	var inventory_before_death := factory.backpack.duplicate()
	game.hurt_player(1000)
	check(game.player_hp == 0 and beta.respawn_left == 5, "Death starts a five-second respawn")
	game.step_beta(5)
	check(game.player_hp == game.max_health() and game.player.distance_to(core.center_point()) <= Factory.CELL * 4
		and factory.backpack == inventory_before_death and game.second_weapon == "crossbow", "Respawn near greenhouse preserves equipment and inventory")
	var approach := core.center_point() + Vector2(0, 7 * Factory.CELL)
	var raider := Beta.Unit.new(approach, "monster", 0, false)
	beta.units.append(raider)
	beta.wave_warning[0] = 0
	for tick in 360:
		beta.step_units(1.0 / 60.0, game)
	check(core.hp < 1000, "Raiders reach and damage the greenhouse through the live simulation")
	beta.release_agent(raider)
	beta.units.erase(raider)
	beta.wave_warning.erase(0)
	core.hp = 1000
	beta.step_flow(120, game)
	check(beta.offers.size() == 3, "Timed reward offers three distinct choices")
	if beta.offers.size() == 3:
		var offer: String = beta.offers[0]
		beta.claim(offer, factory)
		check(beta.reward_queue == 0 and beta.offers.is_empty(), "Reward consumes exactly one choice")
	beta.defense_time = 299
	beta.step_flow(1, game)
	check(beta.wave_count == 1 and beta.wave_warning.get(0, 0) == 330 and beta.units.filter(func(unit): return unit.wave == 0).size() == 30, "Wave appears at 300 with thirty seconds of warning")
	beta.defense_time = 599
	beta.step_flow(1, game)
	check(beta.wave_count == 2 and beta.units.filter(func(unit): return unit.wave == 1).size() == 30, "Second wave spawns independently")
	for unit in beta.units:
		if unit.wave >= 0:
			beta.hit(unit, 2000)
	beta.step_flow(0, game)
	check(beta.outcome.begins_with("防守胜利"), "Both waves cleared with surviving greenhouse")
	factory.damage_building(core, 2000)
	check(factory.greenhouse_lost and factory.greenhouse == null, "Enemy damage destroys core without refund")
	beta.outcome = ""
	beta.step_flow(0, game)
	check(beta.outcome.begins_with("防守失败"), "Core failure takes precedence over waves cleared")
	await check_navigation(game)
	print("V0.65 beta checks, failures: ", failures)
	quit(failures)

func check_navigation(game) -> void:
	var beta := Beta.new()
	var factory := Factory.new()
	game.factory = factory
	game.relocate(Factory.center(Vector2i(3, 3)))
	var left := Vector2i(60, 60)
	var right := Vector2i(64, 60)
	var unit := Beta.Unit.new(Factory.center(left), "monster", -1, false)
	beta.units.append(unit)
	beta.rebuild_paths(factory)
	var goal := Factory.center(right)
	check(beta.move_actor(unit, goal, Factory.CELL, 0, game, "test") == Beta.Route.FOLLOWING
		and unit.path.has(Vector2i(62, 60)), "A* caches an open route")
	for y in Factory.MAP_SIZE.y:
		factory.ground[Vector2i(62, y)] = "water"
	factory.ground.erase(Vector2i(62, 60))
	var wall := place(factory, "wall", Vector2i(62, 60))
	var core := Factory.Building.new("greenhouse", Rect2i(65, 62, 3, 3), 0)
	factory.greenhouse = core
	var field := beta.greenhouse_flow(factory)
	check(wall != null and field.has(right) and not field.has(left), "Blocking building splits the wave spawn region")
	beta.defending = true
	beta.defense_time = 299
	beta.step_flow(1, game)
	var wave := beta.units.filter(func(actor: Beta.Unit): return actor.wave == 0)
	check(wave.size() == 30 and wave.all(func(actor: Beta.Unit): return Factory.cell_at(actor.point).x > 62),
		"Wave spawns only on the greenhouse side of the wall")
	check(unit.path.is_empty(), "Rebuilding navigation discards the old A* route")
	check(beta.move_actor(unit, goal, Factory.CELL, 0, game, "test") == Beta.Route.UNREACHABLE, "AI receives an unreachable result")
	var budget := beta.paths_left
	beta.move_actor(unit, goal, Factory.CELL, 0, game, "test")
	check(beta.paths_left == budget, "Unchanged unreachable target does not consume another A* query")
	factory.erase_building(wall)
	check(beta.greenhouse_flow(factory).has(left), "Removing the wall restores wave connectivity")
	check(beta.move_actor(unit, goal, Factory.CELL, 0, game, "test") == Beta.Route.FOLLOWING, "Layout change permits a fresh route")

	var robot := Beta.Unit.new(unit.point + Vector2(Factory.CELL * 0.9, 0), "player", -1, true)
	beta.units.append(robot)
	beta.step_units(0, game)
	check(unit.rvo_agent.is_valid() and robot.rvo_agent.is_valid(), "Monster and allied robot register native avoidance agents")
	NavigationServer2D.agent_set_velocity(unit.rvo_agent, Vector2.RIGHT * Factory.CELL * 2)
	for frame in 5:
		await physics_frame
	check(unit.rvo_ready and is_equal_approx(unit.rvo_velocity.x, Factory.CELL * 2), "Opposing factions do not avoid each other in RVO")
	var before := unit.point
	beta.steer(unit, goal, Factory.CELL * 2, 0.01, game)
	check(unit.point.is_equal_approx(before + unit.rvo_velocity * 0.01), "Movement applies the computed safe velocity")
	beta.hit(unit, 100)
	check(not unit.rvo_agent.is_valid(), "Death releases the avoidance agent immediately")
	beta.close()

	beta.units.clear()
	factory.greenhouse = null
	factory.backpack["greenhouse_kit"] = 1
	core = place(factory, "greenhouse", Vector2i(65, 62))
	if core == null:
		check(false, "Greenhouse placement for crowd test")
		return
	factory.advance(3)
	beta.wave_warning[0] = 0
	for row in 5:
		for column in 6:
			var cell := Vector2i(63 + column, 70 + row)
			beta.units.append(Beta.Unit.new(Factory.center(cell), "monster", 0, false))
	var overlap := false
	for frame in 300:
		await physics_frame
		beta.step_units(1.0 / 60.0, game)
		for index in beta.units.size():
			var actor := beta.units[index]
			for neighbor in beta.nearby(actor.point, Beta.UNIT_DIAMETER):
				if actor != neighbor and actor.point.distance_to(neighbor.point) < Beta.UNIT_DIAMETER - 0.01:
					overlap = true
	check(core.hp < 1000, "Thirty raiders reach the greenhouse over physical RVO frames")
	check(not overlap, "The RVO crowd retains hard collision")
	check(beta.paths_left == Beta.PATHS_PER_TICK, "Shared wave movement avoids per-unit A* planning")
	beta.close()
