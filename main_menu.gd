extends Control

const Art = preload("res://game_art.gd")
const UiTheme = preload("res://ui_theme.gd")

const GAME_SCENE := "res://main.tscn"
const INK := Color("#101b19")
const PAPER := Color("#f0ebd8")
const MUTED := Color("#afc1b2")
const ACCENT := Color("#e7bf76")
const POSES := [
	preload("res://assets/art/menu/pose-1.jpg"), preload("res://assets/art/menu/pose-2.jpg"),
	preload("res://assets/art/menu/pose-3.jpg"), preload("res://assets/art/menu/pose-4.jpg"),
	preload("res://assets/art/menu/pose-5.jpg"),
]
const POSE_MASKS := [
	preload("res://assets/art/menu/pose-1-mask.png"), preload("res://assets/art/menu/pose-2-mask.png"),
	preload("res://assets/art/menu/pose-3-mask.png"), preload("res://assets/art/menu/pose-4-mask.png"),
	preload("res://assets/art/menu/pose-5-mask.png"),
]
const SLIDE_SECONDS := 5.0
const PORTRAIT_SHADER := preload("res://assets/art/menu/portrait.gdshader")
var slide_time := 0.0
var portrait := TextureRect.new()

var home := VBoxContainer.new()
var controls := VBoxContainer.new()
var start_button: Button
var back_button: Button
var controls_button: Button
var status: Label
var plate: PanelContainer
var backdrop_shade := GradientTexture2D.new()

func _ready() -> void:
	BackgroundMusic.set_siege(false)
	theme = UiTheme.create(25)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0, 0.36, 0.66, 1])
	gradient.colors = PackedColorArray([Color("#0b1515"), Color("#0b1515f2"), Color("#0b15152a"), Color("#0b151557")])
	backdrop_shade.gradient = gradient
	backdrop_shade.width = 512
	backdrop_shade.height = 2
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = PORTRAIT_SHADER
	portrait.material = material
	add_child(portrait)
	portrait.anchor_left = 0.61
	portrait.anchor_right = 0.96
	portrait.anchor_top = 0.08
	portrait.anchor_bottom = 0.93
	update_portraits()

	var body := CenterContainer.new()
	add_child(body)
	body.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	body.anchor_right = 0.48
	body.mouse_filter = MOUSE_FILTER_IGNORE
	plate = PanelContainer.new()
	plate.theme_type_variation = &"HeaderPanel"
	body.add_child(plate)
	var pages := CenterContainer.new()
	plate.add_child(pages)
	pages.add_child(home)
	pages.add_child(controls)
	for column in [home, controls]:
		column.custom_minimum_size.x = 475
		column.add_theme_constant_override("separation", 14)

	caption(home, "守望工厂", 122, PAPER)
	caption(home, "建造工厂，守护人类温室", 27, MUTED)
	home.add_child(HSeparator.new())
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 22
	home.add_child(spacer)
	start_button = action(home, "开始游戏", start_game)
	start_button.theme_type_variation = &"PrimaryButton"
	controls_button = action(home, "操作说明", show_controls.bind(true))
	action(home, "退出游戏", BackgroundMusic.quit_game)
	status = caption(home, "", 19, ACCENT)

	caption(controls, "操作说明", 54, PAPER)
	var bindings := [
		["WASD", "移动"],
		["鼠标左键 / 右键", "使用武器 I / II（常规状态）"],
		["长按 F / E / G", "采集 / 交互 / 补齐材料"],
		["B / R / X / U", "建造 / 旋转 / 拆除 / 升级"],
		["Tab / T", "背包 / 科技树"],
		["滚轮 / Esc", "缩放 / 暂停或返回"]
	]
	for binding in bindings:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 24)
		controls.add_child(row)
		caption(row, binding[0], 22, ACCENT).custom_minimum_size.x = 185
		caption(row, binding[1], 22, PAPER)
	back_button = action(controls, "返回主菜单", show_controls.bind(false))
	resized.connect(queue_redraw)
	show_controls(false)

func caption(parent: Container, value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _process(delta: float) -> void:
	slide_time = fposmod(slide_time + delta, SLIDE_SECONDS * POSES.size())
	update_portraits()

func update_portraits() -> void:
	var index := int(slide_time / SLIDE_SECONDS)
	var blend := smoothstep(SLIDE_SECONDS - 0.65, SLIDE_SECONDS, fposmod(slide_time, SLIDE_SECONDS))
	var material := portrait.material as ShaderMaterial
	if portrait.texture != POSES[index]:
		var next := (index + 1) % POSES.size()
		portrait.texture = POSES[index]
		material.set_shader_parameter("silhouette", POSE_MASKS[index])
		material.set_shader_parameter("next_pose", POSES[next])
		material.set_shader_parameter("next_silhouette", POSE_MASKS[next])
	material.set_shader_parameter("transition", blend)

func action(parent: Container, value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 62
	button.pressed.connect(BackgroundMusic.play_effect.bind("click"))
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func show_controls(visible_controls: bool) -> void:
	home.visible = not visible_controls
	controls.visible = visible_controls
	if visible_controls:
		plate.remove_theme_stylebox_override("panel")
	else:
		plate.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if visible_controls:
		back_button.grab_focus()
	else:
		start_button.grab_focus()

func start_game() -> void:
	var result := get_tree().change_scene_to_file(GAME_SCENE)
	if result != OK:
		status.text = "无法启动游戏（%d）" % result

func _unhandled_key_input(event: InputEvent) -> void:
	if controls.visible and event.is_action_pressed("ui_cancel"):
		show_controls(false)
		controls_button.grab_focus()
		get_viewport().set_input_as_handled()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	var scale_factor := maxf(size.x / 1920.0, size.y / 1080.0)
	draw_set_transform(size * 0.5, 0, Vector2.ONE * scale_factor)
	var tile_size := Vector2(128, 128)
	for y in range(-5, 5):
		for x in range(-8, 8):
			var variation := posmod(x * 7 + y * 11 + x * y, 9)
			var tile := "land_2" if variation < 3 else "land"
			var area := Rect2(Vector2(x, y) * tile_size, tile_size)
			draw_texture_rect(Art.TERRAIN[tile], area, false, Color("#675e50").darkened(variation * 0.025))
			if variation == 0 and (x < 0 or x > 5 or y < -3):
				draw_texture_rect(Art.TERRAIN["ruin"], area.grow(-13), false, Color("#53676b"))

	draw_rect(Rect2(10, -355, 840, 710), Color("#1a2a29"))
	draw_rect(Rect2(23, -342, 814, 684), Color("#57706a"), false, 2)
	for y in [-230, -60, 110, 274]:
		draw_rect(Rect2(30, y, 798, 8), Color("#273c3a"))
	for x in [136, 434, 726]:
		draw_rect(Rect2(x, -339, 8, 678), Color("#273c3a"))
	for x in range(65, 830, 61):
		draw_rect(Rect2(x, -343, 28, 4), Color("#ad8955"))
		draw_rect(Rect2(x, 339, 28, 4), Color("#ad8955"))

	draw_installation("greenhouse", Vector2(458, -118), 350, Color("#bbf3c9"))
	draw_installation("lab", Vector2(180, 105), 172, Color("#adcee4"))
	draw_installation("generator", Vector2(640, 196), 150, Color("#e9bc82"))
	draw_installation("warehouse", Vector2(813, -196), 144, Color("#839d95"))
	draw_installation("tower", Vector2(148, -290), 104, Color("#a7cbc1"))
	draw_installation("tower", Vector2(758, 12), 104, Color("#a7cbc1"))
	draw_installation("turret", Vector2(346, 290), 108, Color("#d5a173"))
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(backdrop_shade, Rect2(Vector2.ZERO, size), false)

func draw_installation(kind: String, at: Vector2, width: float, tint: Color) -> void:
	var extent := Vector2.ONE * width
	var area := Rect2(at - extent * 0.5, extent)
	var shadow := area.grow(width * 0.46)
	shadow.position += Vector2(11, 24)
	draw_texture_rect(Art.EFFECTS["soft_shadow"], shadow,
		false, Color("#070c0dec"))
	draw_texture_rect(Art.EFFECTS["soft_shadow"], area.grow(width * 0.68), false, Color(tint, 0.36))
	draw_texture_rect(Art.BUILDINGS[kind], area, false, tint)
