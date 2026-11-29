extends Control

const Factory = preload("res://factory.gd")
const CONTROL_TEXT := "WASD 移动    滚轮 缩放    F9 重置缩放    E 交互    R 旋转    Esc 返回"
const ITEM_ORDER := ["ore", "ingot", "blade", "armor"]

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
	button(actions, "Tab  背包", game.open_inventory)
	for index in range(9):
		var bound := index < Factory.KINDS.size()
		var name_text: String = Factory.DEFINITIONS[Factory.KINDS[index]]["short"] if bound else ""
		if index == 4:
			name_text = "运"
		var slot := button(actions, ("%d  %s" % [index + 1, name_text]).strip_edges(), game.choose_slot.bind(index))
		slot.custom_minimum_size.x = 58
		slot.disabled = not bound
		if bound:
			slot.tooltip_text = Factory.DEFINITIONS[Factory.KINDS[index]]["name"]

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
	button(row, "关闭", game.cancel)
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
	panel_state = -1

func show_categories() -> void:
	open_panel("建造")
	button(content, "资源与生产", show_category.bind("资源与生产", ["mine", "furnace", "forge"]))
	button(content, "物流与仓储", show_category.bind("物流与仓储", ["belt", "warehouse"]))

func show_category(category: String, kinds: Array) -> void:
	open_panel(category)
	for kind: String in kinds:
		var definition: Dictionary = Factory.DEFINITIONS[kind]
		button(content, "%s    %d 铁锭" % [definition["name"], definition["cost"]], game.select_building.bind(kind))
	button(content, "返回分类", show_categories)

func show_inventory() -> void:
	open_panel("背包与装备")
	details = label(content, "", 22)
	weapon_button = button(content, "装备铁刀", game.toggle_equipment.bind("blade"))
	armor_button = button(content, "装备简易铁甲", game.toggle_equipment.bind("armor"))
	refresh()

func show_building(target: Factory.Building) -> void:
	open_panel(target.name_text())
	panel_state = target.state
	details = label(content, "", 22)
	match target.state:
		Factory.Building.State.BLUEPRINT:
			button(content, "投入 1 铁锭", game.factory.supply.bind(target, 1))
			supply_button = button(content, "补齐材料", game.factory.supply.bind(target, Factory.DEFINITIONS[target.kind]["cost"]))
			start_button = button(content, "开始建造", game.factory.start.bind(target))
		Factory.Building.State.ACTIVE:
			var recipe: Array = Factory.DEFINITIONS[target.kind]["recipe"]
			if target.kind == "warehouse":
				for item: String in ITEM_ORDER:
					add_transfer_row(target, item, true, true)
			elif not recipe.is_empty():
				if not recipe[0].is_empty():
					add_transfer_row(target, recipe[0], false, true)
				add_transfer_row(target, recipe[2], true, false)
	refresh()

func add_transfer_row(target: Factory.Building, item: String, take: bool, put: bool) -> void:
	var row := HBoxContainer.new()
	content.add_child(row)
	var item_label := label(row, Factory.ITEMS[item], 22)
	item_label.size_flags_horizontal = SIZE_EXPAND_FILL
	var take_button: Button
	var put_button: Button
	if take:
		take_button = button(row, "取 1", game.factory.transfer.bind(target, item, false, 1))
	if put:
		var amount := 1 if target.kind != "forge" else 5
		put_button = button(row, "存 %d" % amount, game.factory.transfer.bind(target, item, true, amount))
	transfer_rows.append({"item": item, "label": item_label, "take": take_button, "put": put_button})

func blocks_world(point: Vector2) -> bool:
	return top.get_global_rect().has_point(point) or toolbar.get_global_rect().has_point(point) or (
		panel.visible and panel.get_global_rect().has_point(point)
	)

func refresh() -> void:
	hud.text = "生命 %d / 100    ⛨ %d\n%s    ·    %s" % [
		game.player_hp, 5 if game.armor else 0, "铁刀" if game.weapon else "空手",
		game.MODE_NAMES[game.mode]
	]
	health.value = game.player_hp
	if game.player_hp <= 0:
		hint.text = "主角倒下了 · 按 Enter 重新开始"
	elif game.notice_time > 0.0:
		hint.text = game.notice
	elif not game.selected.is_empty():
		hint.text = "%s  ·  左键放置蓝图    R 旋转    E 投料    Esc 返回" % Factory.DEFINITIONS[game.selected]["name"]
	elif game.mode == game.Mode.REMOVE:
		hint.text = "左键拆除并返还物资    Esc 返回"
	else:
		hint.text = CONTROL_TEXT

	var hovered: Factory.Building = game.hover_target
	inspection.visible = hovered != null and game.hover_time >= 1.0
	if inspection.visible:
		inspection.text = "%s  ·  %s" % [hovered.name_text(), state_text(hovered)]
		inspection.reset_size()

	if details != null:
		refresh_panel()
	layout()

func refresh_panel() -> void:
	var target: Factory.Building = game.managed
	if target == null:
		var inventory := PackedStringArray()
		for item: String in ITEM_ORDER:
			inventory.append("%s  ×%d" % [Factory.ITEMS[item], game.factory.backpack.get(item, 0)])
		details.text = "\n".join(inventory)
		weapon_button.text = "卸下铁刀" if game.weapon else "装备铁刀"
		weapon_button.disabled = not game.weapon and game.factory.backpack.get("blade", 0) == 0
		armor_button.text = "卸下简易铁甲" if game.armor else "装备简易铁甲"
		armor_button.disabled = not game.armor and game.factory.backpack.get("armor", 0) == 0
		return
	if target.state != panel_state:
		return
	match target.state:
		Factory.Building.State.BLUEPRINT:
			var cost: int = Factory.DEFINITIONS[target.kind]["cost"]
			var available: int = game.factory.backpack.get("ingot", 0)
			details.text = "已投入 %d / %d 铁锭    背包 %d" % [target.materials, cost, available]
			supply_button.disabled = target.materials == cost or available == 0
			start_button.disabled = target.materials < cost
		Factory.Building.State.BUILDING:
			details.text = "建造中    剩余 %.1f 秒" % maxf(target.construction_left, 0.0)
		Factory.Building.State.ACTIVE:
			details.text = state_text(target)
			for row: Dictionary in transfer_rows:
				var item: String = row["item"]
				var count: int = target.storage.count(item) if target.kind == "warehouse" else target.output.get(item, target.input.get(item, 0))
				var backpack: int = game.factory.backpack.get(item, 0)
				row["label"].text = "%s  %d  ·  背包 %d" % [Factory.ITEMS[item], count, backpack]
				if row["take"] != null:
					row["take"].disabled = count <= 0
				if row["put"] != null:
					var full := target.storage.size() >= 1000 if target.kind == "warehouse" else count >= 100
					row["put"].disabled = backpack <= 0 or full

func state_text(target: Factory.Building) -> String:
	match target.state:
		Factory.Building.State.BLUEPRINT:
			return "蓝图"
		Factory.Building.State.BUILDING:
			return "建造中"
	if target.kind == "belt":
		var direction: String = ["东", "南", "西", "北"][target.rotation]
		return "%s向 · %s" % [direction, Factory.ITEMS.get(target.cargo, "空")]
	if target.kind == "warehouse":
		return "库存 %d / 1000" % target.storage.size()
	if target.cycle_left > 0.0:
		return "生产中 · %.1f 秒" % target.cycle_left
	var recipe: Array = Factory.DEFINITIONS[target.kind]["recipe"]
	if int(target.output.get(recipe[2], 0)) >= int(recipe[3]):
		return "输出已满"
	return "矿脉耗尽" if target.kind == "mine" else "等待原料"
