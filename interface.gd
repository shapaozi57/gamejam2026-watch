extends Control

const Factory = preload("res://factory.gd")
const CONTROL_TEXT := "WASD 移动    滚轮 缩放    F9 重置缩放    E 交互    R 旋转    Esc 返回"
const Catalog = preload("res://catalog.gd")

var game
var font := SystemFont.new()
var hud: Label
var hint: Label
var inspection: Label
var health: ProgressBar
var top: PanelContainer
var toolbar: PanelContainer
var panel: PanelContainer
var content: VBoxContainer
var details: Label
var panel_state := -1
var supply_button: Button
var start_button: Button
var weapon_button: Button
var armor_button: Button
var transfer_rows: Array[Dictionary] = []
var pack_grid: GridContainer
var pack_signature := ""
var selected_item := ""
var tech_labels: Dictionary = {}
var quantity: SpinBox

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Segoe UI"])
	var skin := Theme.new()
	skin.default_font = font
	skin.default_font_size = 24
	skin.set_stylebox("panel", "PanelContainer", style(Color("#17241ff5"), Color("#526758"), 14))
	skin.set_stylebox("normal", "Button", style(Color("#303e34"), Color("#536458"), 8))
	skin.set_stylebox("hover", "Button", style(Color("#45594b"), Color("#9ba878"), 8))
	skin.set_stylebox("pressed", "Button", style(Color("#586849"), Color("#d4bd7f"), 8))
	skin.set_stylebox("disabled", "Button", style(Color("#26322c"), Color("#34433a"), 8))
	skin.set_color("font_color", "Label", Color("#eee6cb"))
	skin.set_color("font_color", "Button", Color("#eee6cb"))
	skin.set_color("font_disabled_color", "Button", Color("#82907f"))
	skin.set_stylebox("background", "ProgressBar", style(Color("#303e34"), Color("#4f6055"), 0))
	skin.set_stylebox("fill", "ProgressBar", style(Color("#b15d50"), Color("#d47e66"), 0))
	theme = skin

	top = PanelContainer.new()
	add_child(top)
	top.position = Vector2(20, 20)
	var status := VBoxContainer.new()
	top.add_child(status)
	hud = label(status, "", 23)
	health = ProgressBar.new()
	health.show_percentage = false
	health.custom_minimum_size = Vector2(330, 10)
	health.mouse_filter = MOUSE_FILTER_IGNORE
	status.add_child(health)

	toolbar = PanelContainer.new()
	add_child(toolbar)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 9)
	toolbar.add_child(stack)
	hint = label(stack, CONTROL_TEXT, 21)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 7)
	stack.add_child(actions)
	button(actions, "B  建造", game.open_build)
	button(actions, "X  拆除", game.open_remove)
	button(actions, "U  升级", game.open_upgrade)
	button(actions, "Tab  背包", game.open_inventory)
	button(actions, "简报", game.open_briefing)
	button(actions, "T  科技", game.open_technology)
	for index in range(9):
		var definition: Dictionary = Catalog.BUILDINGS[Catalog.KINDS[index]]
		var slot := button(actions, "%d  %s" % [index + 1, definition["short"]], game.choose_slot.bind(index))
		slot.custom_minimum_size.x = 58
		slot.tooltip_text = definition["name"]

	panel = PanelContainer.new()
	add_child(panel)
	panel.position = Vector2(20, 120)
	panel.custom_minimum_size.x = 480
	panel.hide()

	inspection = Label.new()
	inspection.add_theme_stylebox_override("normal", style(Color("#17241ff5"), Color("#526758"), 10))
	inspection.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(inspection)
	inspection.hide()
	resized.connect(layout)
	layout()

func style(fill: Color, border: Color, padding: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(7)
	box.content_margin_left = padding
	box.content_margin_top = padding
	box.content_margin_right = padding
	box.content_margin_bottom = padding
	return box

func layout() -> void:
	toolbar.position = Vector2((size.x - toolbar.size.x) * 0.5, size.y - toolbar.size.y - 20)
	inspection.position = Vector2(size.x - inspection.size.x - 20, 20)

func label(parent: Container, value: String, font_size: int) -> Label:
	var result := Label.new()
	result.text = value
	result.add_theme_font_size_override("font_size", font_size)
	parent.add_child(result)
	return result

func button(parent: Container, caption: String, action: Callable) -> Button:
	var result := Button.new()
	result.text = caption
	result.focus_mode = FOCUS_NONE
	result.pressed.connect(action)
	parent.add_child(result)
	return result

func open_panel(title: String) -> void:
	close_panel()
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	panel.add_child(content)
	var row := HBoxContainer.new()
	content.add_child(row)
	var heading := label(row, title, 30)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	if game.modal.is_empty():
		button(row, "关闭", game.cancel)
	panel.position = Vector2(20, 180)
	panel.show()

func close_panel() -> void:
	panel.hide()
	if content != null:
		panel.remove_child(content)
		content.queue_free()
		content = null
	panel.size = Vector2.ZERO
	details = null
	supply_button = null
	start_button = null
	weapon_button = null
	armor_button = null
	transfer_rows.clear()
	pack_grid = null
	tech_labels.clear()
	quantity = null
	panel_state = -1

func show_categories() -> void:
	open_panel("建造")
	for category in Catalog.BUILD_CATEGORIES:
		button(content, category, show_category.bind(category))

func show_category(category: String) -> void:
	open_panel(category)
	for kind: String in Catalog.KINDS:
		var definition: Dictionary = Catalog.BUILDINGS[kind]
		if definition["category"] == category:
			var variants: Array = Catalog.PORT_VARIANT_NAMES.get(kind, [""])
			for index in variants.size():
				var title: String = definition["name"]
				if not variants[index].is_empty():
					title += " · " + variants[index]
				var material := "ore" if kind in Catalog.RAW_BUILDINGS else "ingot"
				var required: String = definition.get("tech", "")
				var locked: bool = not required.is_empty() and not game.factory.tech_completed.has(required)
				var prefab: bool = game.factory.owns_prefab(kind)
				var price := "%d %s" % [definition["cost"], Catalog.item_name(material)]
				if Catalog.PREFABS.has(kind) and (prefab or kind == "greenhouse"):
					price = "优先使用 " + Catalog.item_name(Catalog.PREFABS[kind])
				if locked:
					price += " · 需 " + Catalog.TECH[required][0]
				var choice := button(content, "%s    %s" % [title, price], game.select_building.bind(kind, index))
				choice.disabled = (locked or kind == "greenhouse") and not prefab
	button(content, "返回分类", show_categories)

func show_briefing() -> void:
	open_panel("守望 · 启动简报")
	label(content, "生化灾变后，人类大多已变异或接受改造。", 24)
	label(content, "你是以少女形象行动的最强 AI，使命是保护最后的纯净人类。", 24)
	label(content, "回收废金属，架起电网，让工厂为防御提供装备。", 24)
	label(content, "试运行：发电机 → 电塔覆盖 → 采矿、冶炼、锻造 → 装备废料刀。", 22)
	button(content, "进入废土", game.cancel)

func show_inventory() -> void:
	if int(game.factory.backpack.get(selected_item, 0)) <= 0:
		selected_item = ""
	open_panel("背包与装备")
	details = label(content, "", 22)
	if game.beta_enabled:
		pack_grid = GridContainer.new()
		pack_grid.columns = 6
		var pack_scroll := ScrollContainer.new()
		pack_scroll.custom_minimum_size = Vector2(490, 235)
		content.add_child(pack_scroll)
		pack_scroll.add_child(pack_grid)
		pack_signature = ""
		var slots := GridContainer.new()
		slots.columns = 4
		content.add_child(slots)
		var names := ["武器 I · 左键", "武器 II · 右键", "护甲", "模块一", "模块二", "模块三", "模块四", "模块五"]
		for index in 8:
			var item: String = game.equipment(index)
			var title := "%s · %s" % [names[index], "空" if item.is_empty() else Catalog.item_name(item)]
			button(slots, title, game.equip.bind(index, "" if selected_item == item else selected_item))
		var actions := HBoxContainer.new()
		content.add_child(actions)
		if selected_item == "repair":
			button(actions, "使用修复包", game.use_repair)
		for kind in Catalog.PREFABS:
			if Catalog.PREFABS[kind] == selected_item:
				button(actions, "建造 " + Catalog.BUILDINGS[kind]["name"], game.select_building.bind(kind))
		if not selected_item.is_empty() and selected_item != "greenhouse_kit":
			var amount := SpinBox.new()
			amount.min_value = 1
			amount.max_value = maxi(1, int(game.factory.backpack.get(selected_item, 0)))
			actions.add_child(amount)
			button(actions, "销毁", confirm_discard.bind(selected_item, amount))
		refresh()
		return
	weapon_button = button(content, "装备废料刀", game.toggle_equipment.bind("blade"))
	armor_button = button(content, "装备简易铁甲", game.toggle_equipment.bind("armor"))
	refresh()

func confirm_discard(item: String, amount: SpinBox) -> void:
	var count := int(amount.value)
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = "永久销毁 %s ×%d？" % [Catalog.item_name(item), count]
	dialog.confirmed.connect(game.discard_item.bind(item, count))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()

func select_pack_item(item: String) -> void:
	selected_item = item
	show_inventory()

func refresh_pack_grid() -> void:
	var inventory: Dictionary = game.factory.backpack
	var key := "%s/%d" % [inventory, game.factory.backpack_capacity]
	if key == pack_signature:
		return
	pack_signature = key
	for child in pack_grid.get_children():
		pack_grid.remove_child(child)
		child.queue_free()
	var used := 0
	for item: String in Catalog.ITEMS:
		var count: int = inventory.get(item, 0)
		var stack: int = Catalog.STACKS.get(item, 1)
		while count > 0:
			var current := mini(stack, count)
			var square := Button.new()
			square.text = "%s ×%d" % [Catalog.ITEMS[item]["icon"], current]
			square.custom_minimum_size = Vector2(72, 39)
			square.tooltip_text = Catalog.item_name(item)
			pack_grid.add_child(square)
			square.pressed.connect(select_pack_item.bind(item))
			used += 1
			count -= current
	for index in maxi(0, game.factory.backpack_capacity - used):
		var empty := Button.new()
		empty.custom_minimum_size = Vector2(72, 39)
		empty.disabled = true
		pack_grid.add_child(empty)

func show_dialogue(line: String) -> void:
	open_panel(line.get_slice("｜", 0))
	label(content, line.get_slice("｜", 1), 24)
	button(content, "继续  Enter", game.next_dialogue)
	panel.position = Vector2(60, size.y - 270)

func show_technology() -> void:
	open_panel("科技树")
	for id: String in Catalog.TECH:
		var data: Array = Catalog.TECH[id]
		tech_labels[id] = label(content, "", 22)
		var description: String = {"military": "解锁复合弩及弩矢", "defense": "解锁弩车塔", "core": "生命上限 +20%"}[id]
		button(content, description + " · 研究", game.factory.select_research.bind(id))
	refresh()

func show_rewards() -> void:
	open_panel("阶段奖励 · 三选一")
	var row := HBoxContainer.new()
	content.add_child(row)
	for id: String in game.run.offers:
		button(row, game.run.REWARDS[id], game.choose_reward.bind(id))
	center_panel()

func show_result(result: String) -> void:
	open_panel(result)
	var run = game.run
	var core: Factory.Building = game.factory.greenhouse
	label(content, "本局 %.0f 秒 · 防守 %.0f 秒\n波次 %d / 2 · 温室 %s\n击杀 %d · 死亡 %d · 完工 %d · 科技 %d" % [
		run.time_total, run.defense_time, run.cleared.size(),
		("已摧毁" if game.factory.greenhouse_lost else "未建造") if core == null else "%d / %d" % [core.hp, core.stage_max_hp],
		run.kills, run.deaths, game.factory.constructions, game.factory.tech_completed.size()], 24)
	button(content, "重新开始", func(): get_tree().reload_current_scene())
	button(content, "返回主菜单", show_main_menu)
	center_panel()

func show_main_menu() -> void:
	open_panel("守望")
	button(content, "新游戏", func(): get_tree().reload_current_scene())
	button(content, "退出", func(): get_tree().quit())
	center_panel()

func center_panel() -> void:
	panel.position = (size - panel.get_combined_minimum_size()) * 0.5

func show_building(target: Factory.Building) -> void:
	open_panel(target.name_text())
	panel_state = target.state
	details = label(content, "", 22)
	match target.state:
		Factory.Building.State.BLUEPRINT, Factory.Building.State.UPGRADE_PLAN:
			var upgrading := target.upgrade_in_progress()
			var name_text := Catalog.item_name(game.factory.project_item(target))
			button(content, "投入 1 " + name_text, game.factory.supply.bind(target, 1))
			supply_button = button(content, "补齐材料", game.factory.supply.bind(target, game.factory.project_cost(target)))
			button(content, "取回 1 " + name_text, game.factory.supply.bind(target, -1))
			start_button = button(content, "开始升级" if upgrading else "开始建造", game.factory.start.bind(target))
			button(content, "取消升级" if upgrading else "取消建造", game.abandon_project.bind(target))
		Factory.Building.State.BUILDING, Factory.Building.State.UPGRADING:
			button(content, "取消升级" if target.upgrade_in_progress() else "取消建造", game.abandon_project.bind(target))
		Factory.Building.State.ACTIVE:
			var recipe := target.recipe()
			if target.kind == "forge":
				var choices := OptionButton.new()
				content.add_child(choices)
				var recipes := Catalog.FORGE_RECIPES.keys()
				choices.add_item("选择配方")
				choices.set_item_disabled(0, true)
				for id: String in recipes:
					var required: String = Catalog.FORGE_RECIPES[id][5]
					var locked: bool = not required.is_empty() and not game.factory.tech_completed.has(required)
					choices.add_item(Catalog.item_name(id) + (" · 科技锁定" if locked else ""))
					choices.set_item_disabled(choices.item_count - 1, locked)
				choices.select(recipes.find(target.recipe_id) + 1)
				choices.item_selected.connect(change_recipe.bind(target, recipes))
			if target.data().has("input") or target.data().has("output") or target.data().has("storage"):
				var row := HBoxContainer.new()
				content.add_child(row)
				label(row, "存取数量", 20)
				quantity = SpinBox.new()
				quantity.min_value = 1
				quantity.max_value = 100000
				row.add_child(quantity)
			if target.kind == "warehouse":
				var scroll := ScrollContainer.new()
				scroll.custom_minimum_size = Vector2(620, 380)
				content.add_child(scroll)
				var rows := VBoxContainer.new()
				rows.size_flags_horizontal = SIZE_EXPAND_FILL
				scroll.add_child(rows)
				for item: String in Catalog.ITEMS:
					add_transfer_row(target, item, true, false, rows)
			else:
				if not target.accepts_item().is_empty():
					add_transfer_row(target, target.accepts_item(), true, true)
				for id: String in target.input:
					if id != target.accepts_item():
						add_transfer_row(target, id, false, true)
				var outputs: Array = target.output.keys()
				if not recipe.is_empty() and recipe[2] not in outputs:
					outputs.append(recipe[2])
				for id: String in outputs:
					add_transfer_row(target, id, false, false)
			if target.kind not in ["warehouse", "wall", "greenhouse"]:
				button(content, "关闭模块" if target.enabled else "开启模块", toggle_module.bind(target))
			if Catalog.UPGRADES.has(target.kind):
				var upgrade: Dictionary = Catalog.UPGRADES[target.kind]
				button(content, "%s · %d 废金属锭 · %d 秒" % [
					Catalog.BUILDINGS[upgrade["target"]]["name"], upgrade["cost"], upgrade["time"]
				], game.upgrade_managed.bind(target))
	refresh()

func change_recipe(index: int, target: Factory.Building, recipes: Array) -> void:
	game.factory.set_recipe(target, recipes[index - 1])
	show_building(target)

func toggle_module(target: Factory.Building) -> void:
	game.factory.toggle_module(target)
	show_building(target)

func add_transfer_row(target: Factory.Building, item: String, put: bool, from_input: bool, parent: Container = null) -> void:
	var row := HBoxContainer.new()
	(content if parent == null else parent).add_child(row)
	var item_label := label(row, Catalog.item_name(item), 22)
	item_label.size_flags_horizontal = SIZE_EXPAND_FILL
	var take_button := button(row, "取", transfer_quantity.bind(target, item, false, from_input))
	take_button.gui_input.connect(single_transfer.bind(target, item, false, from_input))
	var put_button: Button
	if put:
		put_button = button(row, "存", transfer_quantity.bind(target, item, true, from_input))
		put_button.gui_input.connect(single_transfer.bind(target, item, true, from_input))
	transfer_rows.append({"item": item, "label": item_label, "take": take_button, "put": put_button, "input": from_input})

func single_transfer(event: InputEvent, target: Factory.Building, item: String, put: bool, from_input: bool) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		game.factory.transfer(target, item, put, 1, from_input)
		get_viewport().set_input_as_handled()

func transfer_quantity(target: Factory.Building, item: String, put: bool, from_input: bool) -> void:
	var amount := 1
	if Input.is_physical_key_pressed(KEY_CTRL):
		amount = 1000000
	elif Input.is_physical_key_pressed(KEY_SHIFT):
		amount = Catalog.STACKS.get(item, 1)
	elif quantity != null:
		amount = int(quantity.value)
	game.factory.transfer(target, item, put, amount, from_input)

func blocks_world(point: Vector2) -> bool:
	return top.get_global_rect().has_point(point) or toolbar.get_global_rect().has_point(point) or (
		panel.visible and panel.get_global_rect().has_point(point)
	) or (game.beta_enabled and Rect2(size.x - 212, 20, 192, 192).has_point(point))

func refresh() -> void:
	toolbar.visible = game.modal.is_empty()
	health.max_value = game.max_health()
	hud.text = "守望 AI    生命 %d / %d    ⛨ %d\n%s" % [
		game.player_hp, game.max_health(), game.player_armor(), game.MODE_NAMES[game.mode]
	]
	if game.beta_enabled:
		var run = game.run
		hud.text += "\n" + ("防守 %.0f 秒 · 已来袭 %d / 2 波" % [run.defense_time, run.wave_count] if run.defending else "自由准备 · 建成温室后开始防守")
		for index in run.wave_sites:
			var seconds: float = float(run.wave_warning.get(index, 0)) - run.defense_time
			if seconds > 0:
				hud.text += "\n第 %d 波来袭 · %.0f 秒" % [index + 1, seconds]
			elif not run.cleared.has(index):
				var active: int = run.units.filter(func(unit): return unit.wave == index and unit.hp > 0).size()
				hud.text += "\n第 %d 波进攻 · 剩余 %d" % [index + 1, active]
		if run.defending and run.wave_count < run.WAVES.size():
			hud.text += "\n下一波 %.0f 秒" % maxf(0.0, run.WAVES[run.wave_count] - run.defense_time)
		if run.quest == 1:
			hud.text += "\n重启战斗小队 · 废金属锭 %d / 20" % mini(20, int(game.factory.backpack.get("ingot", 0)))
	health.value = game.player_hp
	if game.player_hp <= 0:
		hint.text = "守望 AI 已停机 · %.1f 秒后重启" % maxf(0, game.run.respawn_left) if game.beta_enabled else "守望 AI 已停机 · 按 Enter 重新开始"
	elif game.gathering > 0:
		hint.text = "采集废金属 · %d%%" % roundi(game.gathering * 100)
	elif game.can_talk_to_robot():
		hint.text = "E 与废土战斗机器人交互"
	elif game.notice_time > 0.0:
		hint.text = game.notice
	elif not game.selected.is_empty():
		hint.text = "%s · 左键放置或拖建    R 旋转" % Catalog.BUILDINGS[game.selected]["name"]
		if Catalog.PORT_VARIANT_NAMES.has(game.selected):
			hint.text += "    %s    F 切换接口" % Catalog.PORT_VARIANT_NAMES[game.selected][game.port_variant]
	elif game.mode == game.Mode.REMOVE:
		hint.text = "左键拆除并返还物资    Esc 返回"
	elif game.mode == game.Mode.UPGRADE:
		hint.text = "左键单击或拖动升级冶铁炉    Esc 返回"
	else:
		hint.text = CONTROL_TEXT

	var hovered: Factory.Building = game.hover_target
	var resource: Vector2i = game.hover_resource
	inspection.visible = (hovered != null or resource.x >= 0) and game.hover_time >= 1.0
	if inspection.visible and hovered != null:
		inspection.text = "%s  ·  %s" % [hovered.name_text(), state_text(hovered)]
		if hovered.kind == "mine":
			inspection.text += "  ·  可采剩余 %d" % game.factory.remaining_ore(hovered)
		if game.mode == game.Mode.UPGRADE and Catalog.UPGRADES.has(hovered.kind):
			inspection.text += "  ·  %d 废金属锭" % Catalog.UPGRADES[hovered.kind]["cost"]
		inspection.reset_size()
	elif inspection.visible:
		inspection.text = "%s  ·  储量 %d" % [Catalog.RESOURCE["name"], game.factory.ore.get(resource, 0)]
		inspection.reset_size()

	if details != null:
		refresh_panel()
	for id: String in tech_labels:
		var data: Array = Catalog.TECH[id]
		var status := "已完成" if game.factory.tech_completed.has(id) else ("研究中" if game.factory.research == id else "待研究")
		if not data[2].is_empty() and not game.factory.tech_completed.has(data[2]):
			status = "前置 " + Catalog.TECH[data[2]][0]
		tech_labels[id].text = "%s · %d / %d · %s" % [data[0], game.factory.tech_progress.get(id, 0), data[1], status]
	layout()

func refresh_panel() -> void:
	var target: Factory.Building = game.managed
	if target == null:
		if pack_grid != null:
			refresh_pack_grid()
			var selected_text := "" if selected_item.is_empty() else "\n已选择 " + Catalog.item_name(selected_item)
			details.text = "背包 %d / %d 格\n移速 %.1f 格/秒 · 建造 %.0f 格 · 管理 %.0f 格%s" % [
				Factory.slots(game.factory.backpack_reserved()), game.factory.backpack_capacity,
				(4.0 + game.modules.count("speed_mod") * 0.5) * (1.0 + float(game.run.buffs.get("speed", 0))),
				game.factory.reach, game.management_range() / Factory.CELL, selected_text]
			for index in 2:
				var item: String = game.equipment(index)
				if not item.is_empty():
					var stats: Dictionary = Catalog.ITEMS[item]
					details.text += "\n武器 %d · %s · 攻击 %d · %.1f 格 · %.1f 秒" % [
						index + 1, Catalog.item_name(item), roundi(float(stats["damage"]) * (1.0 + float(game.run.buffs.get("attack", 0)))),
						stats["range"], stats["interval"]]
					if item == "crossbow":
						details.text += " · 弩矢 %d" % int(game.factory.backpack.get("bolt", 0))
			if game.repair_delay > 0:
				details.text += "\n修复包冷却 %.1f 秒" % game.repair_delay
			return
		var inventory := PackedStringArray(["容量  %d / %d" % [
			Factory.count_items(game.factory.backpack), game.factory.backpack_capacity
		]])
		for item: String in Catalog.ITEMS:
			var config: Dictionary = Catalog.ITEMS[item]
			inventory.append("%s  %s  ×%d" % [config["icon"], config["name"], game.factory.backpack.get(item, 0)])
		details.text = "\n".join(inventory)
		weapon_button.text = "卸下废料刀" if game.weapon else "装备废料刀"
		weapon_button.disabled = not game.weapon and game.factory.backpack.get("blade", 0) == 0
		armor_button.text = "卸下简易铁甲" if game.armor else "装备简易铁甲"
		armor_button.disabled = not game.armor and game.factory.backpack.get("armor", 0) == 0
		return
	if target.state != panel_state:
		return
	match target.state:
		Factory.Building.State.BLUEPRINT, Factory.Building.State.UPGRADE_PLAN:
			var cost: int = game.factory.project_cost(target)
			var material: String = game.factory.project_item(target)
			var available: int = game.factory.backpack.get(material, 0)
			details.text = "%s    背包 %d %s" % [state_text(target), available, Catalog.item_name(material)]
			supply_button.disabled = target.materials == cost or available == 0
			start_button.disabled = target.materials < cost
		Factory.Building.State.BUILDING, Factory.Building.State.UPGRADING:
			details.text = state_text(target)
		Factory.Building.State.ACTIVE:
			var config := target.data()
			details.text = "%s\n等级 %d    耐久 %d / %d    护甲 %d" % [
				state_text(target), config.get("level", 1), target.hp, config.get("hp", 200), config.get("armor", 0)]
			if config.has("input"):
				details.text += "\n输入 %d / %d（预留 %d）" % [
					Factory.slots(target.input), target.capacity("input"), Factory.count_items(game.factory.pending_materials(target))]
			if config.has("output"):
				details.text += "\n输出 %d / %d（预留 %d）" % [
					Factory.slots(target.output), target.capacity("output"), int(target.cycle_left > 0.0)]
			for row: Dictionary in transfer_rows:
				var item: String = row["item"]
				var inventory := target.input if row["input"] else target.output
				var count: int = target.storage.count(item) if config.has("storage") else inventory.get(item, 0)
				var backpack: int = game.factory.backpack.get(item, 0)
				row["label"].text = "%s %s  %d  ·  背包 %d" % [Catalog.ITEMS[item]["icon"], Catalog.item_name(item), count, backpack]
				row["take"].disabled = count <= 0 or game.factory.backpack_free(item) == 0
				if row["put"] != null:
					var full: bool = Factory.room(game.factory.stock_counts(target), target.capacity("storage"), item) <= 0 if config.has("storage") else game.factory.input_free(target) <= 0
					row["put"].disabled = backpack <= 0 or full
	if target.kind == "mine":
		details.text += "\n覆盖范围内可采剩余 %d" % game.factory.remaining_ore(target)

func state_text(target: Factory.Building) -> String:
	match target.state:
		Factory.Building.State.BLUEPRINT, Factory.Building.State.UPGRADE_PLAN:
			var title := "待建造" if target.upgrade_target.is_empty() else "待升级 " + String(Catalog.BUILDINGS[target.upgrade_target]["name"])
			return "%s · 已投入 %d / %d" % [title, target.materials, game.factory.project_cost(target)]
		Factory.Building.State.BUILDING:
			return "建造中 · 剩余 %.1f 秒" % target.construction_left
		Factory.Building.State.UPGRADING:
			return "升级中 · 剩余 %.1f 秒" % target.construction_left
	var config := target.data()
	if not target.enabled:
		return "模块已关闭"
	if target.is_logistics():
		if target.cargo.is_empty():
			return "运输 0 / %d 格" % Catalog.TRANSPORT_CAPACITY
		return "运输 1 / %d 格 · %s ×%d" % [Catalog.TRANSPORT_CAPACITY, Catalog.item_name(target.cargo), target.cargo_count]
	if config.has("storage"):
		return "库存 %d / %d 格" % [Factory.slots(game.factory.stock_counts(target)), target.capacity("storage")]
	if target.kind == "tower":
		return "已启用 · 供电半径 %d 格" % config["radius"]
	if config.has("charge"):
		return "储电 %d / %d E · %s" % [target.charge, config["charge"], "已接入" if target.grid_id else "未接入"]
	if config.has("generation"):
		return "发电能力 %d E/s · %s" % [config["generation"], "已接入" if target.grid_id else "未接入"]
	if target.kind == "greenhouse":
		return "保护目标 · 自动修复附近主角"
	if target.kind in ["lab", "turret"]:
		return "运行中" if target.powered else "待命 · 检查电力、输入及运行目标"
	if target.recipe().is_empty():
		return "请选择生产配方" if target.kind == "forge" else "待命"
	if game.factory.ready_to_produce(target):
		if not target.powered:
			return "缺电 · 需要 %d E/s" % config["power"]
		return "生产中 · %.1f 秒" % target.cycle_left
	if Factory.room(target.output, target.capacity("output"), target.recipe()[2]) <= 0:
		return "输出已满"
	return "废金属堆已耗尽" if target.kind == "mine" else "等待原料"
