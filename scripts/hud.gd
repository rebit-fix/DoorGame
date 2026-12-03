class_name Hud
extends CanvasLayer

signal continue_pressed
signal new_game_pressed
signal resume_pressed
signal restart_pressed
signal title_pressed
signal next_level_pressed
signal finish_pressed
signal switch_level_pressed(level_id: String)

var root: Control
var panel_dark: StyleBoxFlat
var top_left: PanelContainer
var top_right: PanelContainer
var bottom_left: PanelContainer
var level_label: Label
var level_sub_label: Label
var cell_label: Label
var explored_label: Label
var objective_label: Label
var state_label: Label
var interact_label: Label

var toast_panel: PanelContainer
var toast_label: Label
var _toast_tween: Tween

var title_overlay: Control
var title_continue_btn: Button
var title_new_btn: Button
var title_sub: Label

var pause_overlay: Control
var win_overlay: Control
var win_title: Label
var win_sub: Label
var win_stats: Label
var win_button: Button

var fade_rect: ColorRect


var _stats_final: bool = false


func _ready() -> void:
	layer = 20
	GameData.setup_fonts()
	_build_root()
	_build_ingame_panels()
	_build_title_overlay()
	_build_pause_overlay()
	_build_win_overlay()
	_build_fx()
	hide_all_overlays()


func _build_root() -> void:
	root = Control.new()
	root.size = Vector2(1600, 900)
	root.position = Vector2.ZERO
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = GameData.body()
	th.default_font_size = 16
	th.set_color("font_color", "Label", Color("#e9e1d0"))
	th.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.45))
	th.set_constant("shadow_offset_x", "Label", 1)
	th.set_constant("shadow_offset_y", "Label", 2)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.055, 0.085, 0.095, 0.92)
	normal.border_color = Color(0.58, 0.62, 0.55, 0.50)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	normal.content_margin_top = 10
	normal.content_margin_bottom = 10
	normal.shadow_color = Color(0, 0, 0, 0.35)
	normal.shadow_size = 5

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.10, 0.15, 0.16, 0.96)
	hover.border_color = Color(0.88, 0.73, 0.46, 0.75)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.80, 0.65, 0.40, 0.98)
	pressed.border_color = Color(0.98, 0.88, 0.64, 0.95)
	pressed.shadow_size = 0

	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0, 0, 0, 0)
	focus.border_color = Color(0.92, 0.77, 0.48, 0.7)
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(9)

	th.set_stylebox("normal", "Button", normal)
	th.set_stylebox("hover", "Button", hover)
	th.set_stylebox("pressed", "Button", pressed)
	th.set_stylebox("disabled", "Button", normal)
	th.set_stylebox("focus", "Button", focus)
	th.set_color("font_color", "Button", Color("#eae2cf"))
	th.set_color("font_hover_color", "Button", Color("#fff3d5"))
	th.set_color("font_pressed_color", "Button", Color("#1a2224"))
	th.set_color("font_disabled_color", "Button", Color(0.8, 0.8, 0.75, 0.4))
	th.set_font_size("font_size", "Button", 16)

	th.set_color("font_color", "Label", Color("#e9e1d0"))
	return th


func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.028, 0.045, 0.050, 0.90)
	sb.border_color = Color(0.78, 0.66, 0.44, 0.30)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0, 0, 0, 0.40)
	sb.shadow_size = 10
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


func _label(text: String, size: int, color: Color = Color("#e9e1d0"), font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font != null:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _accent_bar(w: float = 3.0, h: float = 44.0, color: Color = Color("#d8b46a")) -> ColorRect:
	var c := ColorRect.new()
	c.color = color
	c.custom_minimum_size = Vector2(w, h)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _build_ingame_panels() -> void:
	# top-left: chapter + objective
	top_left = PanelContainer.new()
	top_left.position = Vector2(36, 32)
	top_left.custom_minimum_size = Vector2(430, 0)
	top_left.size = Vector2(430, 106)
	top_left.add_theme_stylebox_override("panel", _panel_style())
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_left)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(hb)
	hb.add_child(_accent_bar(3, 58))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(v)
	level_label = _label("第一幕 · 回声庭院", 24, Color("#efe7d5"), GameData.display())
	v.add_child(level_label)
	level_sub_label = _label("苔庭 · 潮厅 · 烬庭", 11, Color(0.75, 0.68, 0.53, 0.75))
	v.add_child(level_sub_label)
	var obj := HBoxContainer.new()
	obj.add_theme_constant_override("separation", 8)
	obj.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(obj)
	var dot := ColorRect.new()
	dot.color = Color("#d8b46a")
	dot.custom_minimum_size = Vector2(6, 6)
	dot.size = Vector2(6, 6)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	obj.add_child(dot)
	objective_label = _label("从 A 点抵达 B 点", 13, Color(0.85, 0.80, 0.68, 0.9))
	obj.add_child(objective_label)
	state_label = _label("", 12, Color(0.70, 0.83, 0.82, 0.9))
	v.add_child(state_label)
	interact_label = _label("", 12, Color(0.92, 0.78, 0.46, 0.95))
	v.add_child(interact_label)

	# top-right: controls
	top_right = PanelContainer.new()
	top_right.position = Vector2(1200, 32)
	top_right.custom_minimum_size = Vector2(364, 0)
	top_right.size = Vector2(364, 106)
	top_right.add_theme_stylebox_override("panel", _panel_style())
	top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_right)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 4)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_right.add_child(tv)
	tv.add_child(_label("HOW TO WALK", 10, Color(0.82, 0.67, 0.42, 0.75), GameData.mono()))
	var l1 := _label("1 – 6   沿当前格的边走进邻格", 14)
	tv.add_child(l1)
	var l2 := _label("Tab   手绘地图      Esc   菜单", 14)
	tv.add_child(l2)
	tv.add_child(_label("悬停边缘选择 · 点击边缘进入", 11, Color(0.72, 0.72, 0.65, 0.7)))

	# bottom-left: where am I
	bottom_left = PanelContainer.new()
	bottom_left.position = Vector2(36, 786)
	bottom_left.custom_minimum_size = Vector2(430, 0)
	bottom_left.size = Vector2(430, 82)
	bottom_left.add_theme_stylebox_override("panel", _panel_style())
	bottom_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom_left)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 3)
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_left.add_child(bv)
	cell_label = _label("苔庭 · 六边形 · 6 条边", 15, Color(0.93, 0.87, 0.74))
	bv.add_child(cell_label)
	explored_label = _label("已走过 1 / 28 格 · 连接 0 · 待确认 0", 11, Color(0.70, 0.70, 0.62, 0.8))
	bv.add_child(explored_label)

	# toast
	toast_panel = PanelContainer.new()
	toast_panel.position = Vector2(520, 800)
	toast_panel.custom_minimum_size = Vector2(560, 0)
	toast_panel.size = Vector2(560, 54)
	var ts := _panel_style()
	ts.bg_color = Color(0.035, 0.055, 0.060, 0.95)
	ts.border_color = Color(0.85, 0.72, 0.45, 0.45)
	toast_panel.add_theme_stylebox_override("panel", ts)
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.visible = false
	root.add_child(toast_panel)
	toast_label = _label("", 14, Color(0.94, 0.89, 0.77))
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_panel.add_child(toast_label)


func _make_overlay(dim: float = 0.78) -> Control:
	var c := Control.new()
	c.size = Vector2(1600, 900)
	c.position = Vector2.ZERO
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.023, 0.028, dim)
	bg.size = Vector2(1600, 900)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(bg)
	root.add_child(c)
	return c


func _overlay_panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.068, 0.092, 0.096, 0.975)
	sb.border_color = Color(0.86, 0.72, 0.47, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 18
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	return sb


func _centered_panel(parent: Control, size: Vector2) -> PanelContainer:
	var center := CenterContainer.new()
	center.size = Vector2(1600, 900)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	var p := PanelContainer.new()
	p.custom_minimum_size = size
	p.add_theme_stylebox_override("panel", _overlay_panel_style())
	center.add_child(p)
	return p


func _build_title_overlay() -> void:
	title_overlay = _make_overlay(0.80)
	var panel := _centered_panel(title_overlay, Vector2(760, 610))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_top", 38)
	margin.add_theme_constant_override("margin_bottom", 32)
	panel.add_child(margin)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 8)
	margin.add_child(v)
	var eye := _label("A N   E X P L O R A T I O N   I N   T W O   M A P S", 10, Color(0.82, 0.67, 0.42, 0.72), GameData.mono())
	eye.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(eye)
	var big := _label("门", 112, Color("#e5c584"), GameData.display())
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_constant_override("outline_size", 0)
	v.add_child(big)
	var door := _label("D  O  O  R", 24, Color(0.93, 0.88, 0.77), GameData.display())
	door.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(door)
	title_sub = _label("沿着边走进房间，把路画在地图上。", 16, Color(0.82, 0.72, 0.55))
	title_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title_sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	v.add_child(gap)
	var desc := _label("沿着格子的边走进邻格。每一面边界都通向某一格，但不一定是你记得的那一格。\n地图是空白的：格子和连接都由你亲手画。第二幕开始时，地图会清空。找到终点。", 14, Color(0.78, 0.76, 0.69, 0.9))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(600, 0)
	v.add_child(desc)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 12)
	v.add_child(gap2)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 14)
	v.add_child(btns)
	title_continue_btn = _button("开始探索", 200, 48)
	title_continue_btn.pressed.connect(func(): continue_pressed.emit())
	btns.add_child(title_continue_btn)
	title_new_btn = _button("重新开始", 170, 48)
	title_new_btn.pressed.connect(func(): new_game_pressed.emit())
	btns.add_child(title_new_btn)
	var gap3 := Control.new()
	gap3.custom_minimum_size = Vector2(0, 18)
	v.add_child(gap3)
	var rule := ColorRect.new()
	rule.color = Color(0.82, 0.68, 0.43, 0.22)
	rule.custom_minimum_size = Vector2(560, 1)
	rule.size = Vector2(560, 1)
	v.add_child(rule)
	var foot := _label("1–6 沿边进入邻格      Tab 手绘地图      1–4 地图工具      Q 切换六/方", 11, Color(0.68, 0.66, 0.59, 0.72))
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(foot)


func _build_pause_overlay() -> void:
	pause_overlay = _make_overlay(0.74)
	var panel := _centered_panel(pause_overlay, Vector2(640, 590))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 46)
	margin.add_theme_constant_override("margin_right", 46)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_bottom", 30)
	panel.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(v)
	var t := _label("暂停", 38, Color("#efe6d2"), GameData.display())
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var s := _label("庭院还在等你。", 13, Color(0.78, 0.72, 0.58))
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	v.add_child(gap)
	v.add_child(_control_row("1 – 6", "沿当前格的边走进邻格"))
	v.add_child(_control_row("Tab / M", "呼出半透明手绘地图"))
	v.add_child(_control_row("空格 / 1–5", "地图工具：画格 / 连接 / 待确认 / 擦除 / 移动"))
	v.add_child(_control_row("画格", "点边贴邻 / 空白点一下即画；拖动定大小；Q 切换六/方"))
	v.add_child(_control_row("连接", "点两边；跨块自动粘合，同块只画虚线"))
	v.add_child(_control_row("移动地图", "拖空白 / 中键 / 右键平移；滚轮缩放"))
	v.add_child(_control_row("移动素材", "拖格子移动；拖圆点旋转；Shift 拖粘连块"))
	v.add_child(_control_row("连接弧度", "移动工具下拖连接线调弧度；右键恢复自动"))
	v.add_child(_control_row("E", "操作当前房间的开关、水位杆或联锁面板"))
	v.add_child(_control_row("R / 点格内", "标记/取消本格（同一格可多个）"))
	v.add_child(_control_row("擦除 / Esc", "点边删标记 / 点格内删格；Esc 返回"))
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 12)
	v.add_child(gap2)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 12)
	v.add_child(btns)
	var resume := _button("继续探索", 150, 44)
	resume.pressed.connect(func(): resume_pressed.emit())
	btns.add_child(resume)
	var restart := _button("重开本关", 150, 44)
	restart.pressed.connect(func(): restart_pressed.emit())
	btns.add_child(restart)
	var title := _button("回到标题", 140, 44)
	title.pressed.connect(func(): title_pressed.emit())
	btns.add_child(title)
	var gap3 := Control.new()
	gap3.custom_minimum_size = Vector2(0, 6)
	v.add_child(gap3)
	var demo := _label("演示：切换关卡会重置探索记录与手绘地图", 10, Color(0.65, 0.62, 0.55, 0.7))
	demo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(demo)
	var lv := HBoxContainer.new()
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_theme_constant_override("separation", 5)
	v.add_child(lv)
	var ids := GameData.level_ids()
	for i in range(ids.size()):
		var lid: String = str(ids[i])
		var label := "序" if i == 0 else str(i)
		var b := _button(label, 62, 34)
		b.add_theme_font_size_override("font_size", 12)
		var lm := GameData.load_level(lid)
		b.tooltip_text = lm.title if lm != null else lid
		b.pressed.connect(func(id: String = lid): switch_level_pressed.emit(id))
		lv.add_child(b)


func _build_win_overlay() -> void:
	win_overlay = _make_overlay(0.80)
	var panel := _centered_panel(win_overlay, Vector2(640, 500))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 38)
	margin.add_theme_constant_override("margin_bottom", 34)
	panel.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(v)
	var eye := _label("THE DOOR", 10, Color(0.82, 0.67, 0.42, 0.8), GameData.mono())
	eye.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(eye)
	win_title = _label("门找到了", 40, Color("#f0d497"), GameData.display())
	win_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(win_title)
	win_sub = _label("", 15, Color(0.90, 0.86, 0.76))
	win_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	win_sub.custom_minimum_size = Vector2(520, 0)
	v.add_child(win_sub)
	var rule := ColorRect.new()
	rule.color = Color(0.84, 0.70, 0.45, 0.28)
	rule.custom_minimum_size = Vector2(360, 1)
	rule.size = Vector2(360, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(rule)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 12)
	v.add_child(gap)
	win_stats = _label("", 14, Color(0.93, 0.89, 0.80))
	win_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_stats.add_theme_constant_override("line_spacing", 8)
	v.add_child(win_stats)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 18)
	v.add_child(gap2)
	win_button = _button("前往第二幕", 240, 50)
	win_button.pressed.connect(_on_win_button)
	v.add_child(win_button)


func _on_win_button() -> void:
	if _stats_final:
		finish_pressed.emit()
	else:
		next_level_pressed.emit()


func _build_fx() -> void:
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0.01, 0.015, 0.018, 0.0)
	fade_rect.size = Vector2(1600, 900)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_rect)


func _button(text: String, w: float, h: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


func _control_row(key: String, desc: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var k := _label(key, 12, Color(0.86, 0.72, 0.46), GameData.mono())
	k.custom_minimum_size = Vector2(120, 0)
	h.add_child(k)
	var d := _label(desc, 13, Color(0.82, 0.80, 0.72, 0.9))
	h.add_child(d)
	return h


# ---------------------------------------------------------------------------
# Public state
# ---------------------------------------------------------------------------

func hide_all_overlays() -> void:
	title_overlay.visible = false
	pause_overlay.visible = false
	win_overlay.visible = false


func show_title(has_save: bool) -> void:
	hide_all_overlays()
	title_overlay.visible = true
	title_continue_btn.text = "继续探索" if has_save else "开始探索"
	title_new_btn.visible = has_save
	if has_save:
		title_sub.text = "存档还在。地图会记得你画过的线与待确认的边。"
	else:
		title_sub.text = "沿着边走进房间，把路画在地图上。"
	set_ingame_visible(false)
	title_overlay.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(title_overlay, "modulate:a", 1.0, 0.35)


func hide_title() -> void:
	title_overlay.visible = false
	set_ingame_visible(true)


func show_pause() -> void:
	pause_overlay.visible = true
	pause_overlay.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(pause_overlay, "modulate:a", 1.0, 0.18)


func hide_pause() -> void:
	pause_overlay.visible = false


func show_win(stats: Dictionary, final: bool) -> void:
	_stats_final = final
	set_ingame_visible(false)
	win_title.text = "尾声 · 门已打开" if final else "门找到了"
	if final:
		win_sub.text = "你找到了门，也把走过的路留在了地图上。"
		win_button.text = "回到标题"
	else:
		win_sub.text = "这一幕结束了。下一幕会打开新的房间。"
		win_button.text = "前往下一幕"
	win_stats.text = "探索格数    %d / %d\n步行时间    %s\n地图连接    %d 条\n待确认标记  %d 条" % [
		int(stats.get("visited", 0)), int(stats.get("total", 0)),
		str(stats.get("time", "00:00")), int(stats.get("links", 0)), int(stats.get("unsure", 0))
	]
	win_overlay.visible = true
	win_overlay.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(win_overlay, "modulate:a", 1.0, 0.35)


func hide_win() -> void:
	win_overlay.visible = false


func set_ingame_visible(v: bool) -> void:
	top_left.visible = v
	top_right.visible = v
	bottom_left.visible = v
	if not v:
		toast_panel.visible = false


func set_map_open(open: bool) -> void:
	if open:
		top_left.visible = false
		top_right.visible = false
		bottom_left.visible = false
		toast_panel.visible = false
	else:
		if not title_overlay.visible and not pause_overlay.visible and not win_overlay.visible:
			top_left.visible = true
			top_right.visible = true
			bottom_left.visible = true


func set_level(model: LevelModel) -> void:
	level_label.text = model.title
	level_sub_label.text = model.subtitle
	objective_label.text = "从 %s 点前往 %s 点" % [model.start_id, model.b_id]
	explored_label.text = "已走过 1 / %d 格 · 连接 0 · 待确认 0" % model.order.size()


func set_cell(c: CellData, visited_count: int, total: int, link_count: int, unsure_count: int) -> void:
	if c == null:
		return
	var shape := "六边形" if c.sides == 6 else ("正方形" if c.sides == 4 else "多边形")
	var extra := ""
	for lm in c.landmarks:
		var ref := str(lm.get("ref", ""))
		if ref.begins_with("nav_"):
			extra = " · " + str(GameData.nav_def(ref).get("name", "区域之心"))
			break
	cell_label.text = "%s · %s · %d 条边%s" % [GameData.region_name(c.region), shape, c.sides, extra]
	explored_label.text = "已走过 %d / %d 格 · 连接 %d · 待确认 %d" % [visited_count, total, link_count, unsure_count]


func set_world_state(text: String) -> void:
	state_label.text = text


func set_interact_hint(text: String) -> void:
	interact_label.text = text


func toast(text: String, seconds: float = 2.8) -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	toast_label.text = text
	toast_panel.visible = true
	toast_panel.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(toast_panel, "modulate:a", 1.0, 0.18)
	_toast_tween.tween_interval(seconds)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.4)
	_toast_tween.tween_callback(func(): toast_panel.visible = false)


func fade_to(alpha: float, duration: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", alpha, duration)


func is_any_overlay_visible() -> bool:
	return title_overlay.visible or pause_overlay.visible or win_overlay.visible
