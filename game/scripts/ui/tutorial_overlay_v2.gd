class_name TutorialOverlayV2
extends Control

signal tutorial_finished()

const STEPS: Array[Dictionary] = [
	{
		"title": "新手引导 1/4 · 买菜与星标联动",
		"body": "点击商店料理购入，再点备菜区自动上盘或直接拖进便当盘！点击盘上料理可点亮外缘星标，给邻格加速增伤。",
		"anchor": "top",
	},
	{
		"title": "新手引导 2/4 · 拉出金色融合线",
		"body": "留意商店标有【可融合!】的料理！把两件配方食材摆在上下左右相邻格，会自动拉出金色融合线，打完本关免费进化传说大菜！",
		"anchor": "top",
	},
	{
		"title": "新手引导 3/4 · 开餐与主厨必杀技",
		"body": "准备好就点「开餐！」进入实时美食弹幕对抗！战斗中主厨能量攒满后可点一次【主厨必杀】（旁边可一键切自动释放）。",
		"anchor": "bottom",
	},
	{
		"title": "新手引导 4/4 · 拼袋扩容与详情百科",
		"body": "商店最右侧是功能【格子袋】，买下拼接即可扩展 6×5 便当盘！点击任意料理或顶部状态图标随时查看实时面板与规则。",
		"anchor": "top",
	},
]

var active: bool = false
var step_index: int = 0
var audio: AudioManagerV2 = null

var _card_rect: Rect2 = Rect2()
var _btn_next: Button = null
var _btn_skip: Button = null


func set_audio_manager(p_audio: AudioManagerV2) -> void:
	audio = p_audio


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiThemeV2.get_theme()

	_btn_skip = Button.new()
	_btn_skip.text = "跳过教学"
	_btn_skip.focus_mode = Control.FOCUS_NONE
	_btn_skip.add_theme_font_size_override("font_size", 13)
	_btn_skip.pressed.connect(_on_skip_pressed)
	UiThemeV2.style_action_button(_btn_skip, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_MID)
	add_child(_btn_skip)

	_btn_next = Button.new()
	_btn_next.text = "下一步 >"
	_btn_next.focus_mode = Control.FOCUS_NONE
	_btn_next.add_theme_font_size_override("font_size", 14)
	_btn_next.pressed.connect(_on_next_pressed)
	UiThemeV2.style_action_button(_btn_next, UiThemeV2.COL_SUCCESS, UiThemeV2.COL_SUCCESS.lightened(0.08), UiThemeV2.CREAM_BG)
	add_child(_btn_next)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_card()


func start_tutorial() -> void:
	active = true
	step_index = 0
	visible = true
	_layout_card()
	_refresh_buttons()
	queue_redraw()


func advance_if_step(expected_step: int) -> void:
	if not active or step_index != expected_step:
		return
	_on_next_pressed()


func close_tutorial() -> void:
	active = false
	visible = false


func _on_next_pressed() -> void:
	if audio != null:
		audio.play_ui_click()
	step_index += 1
	if step_index >= STEPS.size():
		close_tutorial()
		tutorial_finished.emit()
		return
	_layout_card()
	_refresh_buttons()
	queue_redraw()


func _on_skip_pressed() -> void:
	if audio != null:
		audio.play_ui_click()
	close_tutorial()
	tutorial_finished.emit()


func _layout_card() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	var cw: float = minf(668.0, w - 28.0)
	var ch: float = 112.0
	var anchor: String = str(STEPS[clampi(step_index, 0, STEPS.size() - 1)].get("anchor", "top"))
	var cy: float = 56.0 if anchor == "top" else (h - ch - 14.0)
	_card_rect = Rect2(Vector2((w - cw) * 0.5, cy), Vector2(cw, ch))

	if _btn_skip != null:
		_btn_skip.position = Vector2(_card_rect.end.x - 196.0, _card_rect.end.y - 40.0)
		_btn_skip.size = Vector2(84.0, 30.0)
	if _btn_next != null:
		_btn_next.position = Vector2(_card_rect.end.x - 104.0, _card_rect.end.y - 40.0)
		_btn_next.size = Vector2(90.0, 30.0)


func _refresh_buttons() -> void:
	if _btn_next != null:
		_btn_next.text = "开始冒险!" if step_index >= STEPS.size() - 1 else "下一步 >"


func _draw() -> void:
	if not visible or not active:
		return
	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_reg: Font = UiThemeV2.get_font_regular()
	var st: Dictionary = STEPS[clampi(step_index, 0, STEPS.size() - 1)]

	UiThemeV2.draw_rounded_box(self, Rect2(_card_rect.position + Vector2(0.0, 4.0), _card_rect.size), UiThemeV2.SHADOW_DEEP, Color(0, 0, 0, 0), 18.0, 0.0)
	UiThemeV2.draw_rounded_box(self, _card_rect, Color(1.0, 0.968, 0.878, 0.98), UiThemeV2.RARITY_LEGEND_BORDER, 18.0, 3.0)

	var x0: float = _card_rect.position.x + 16.0
	var tw: float = _card_rect.size.x - 32.0
	UiThemeV2.draw_sparkle(self, Vector2(x0 + 8.0, _card_rect.position.y + 21.0), 7.0, UiThemeV2.COL_BAKERY)
	draw_string(f_bold, Vector2(x0 + 20.0, _card_rect.position.y + 27.0), str(st.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, tw - 20.0, 16, UiThemeV2.COCOA_DARK)
	UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(x0, _card_rect.position.y + 52.0), str(st.get("body", "")), HORIZONTAL_ALIGNMENT_LEFT, tw - 210.0, 13, 3, UiThemeV2.COCOA_MID)
