class_name LobbyViewV2
extends Control

signal start_new_run_requested(chef_id: String)
signal continue_run_requested()
signal chef_select_requested()
signal codex_requested()
signal talent_tree_requested()
signal clear_active_run_requested()
signal reset_profile_requested()
signal ascension_changed(level: int)
signal exit_confirmed()

var catalog: ItemCatalog = null
var profile: MetaProfile = null
var audio: AudioManagerV2 = null

var _anim_time: float = 0.0
var _idle_redraw_accum: float = 0.0
var _bg_tex: Texture2D = null
var _hero_dish_tex: Array[Texture2D] = []

var _hero_banner_rect: Rect2 = Rect2()
var _chef_card_rect: Rect2 = Rect2()
var _asc_bar_rect: Rect2 = Rect2()
var _asc_prev_rect: Rect2 = Rect2()
var _asc_next_rect: Rect2 = Rect2()
var _nav_rects: Dictionary = {} # key -> Rect2
var _hovered_nav: String = ""

var _btn_continue: Button = null
var _btn_start: Button = null

# Embedded modal state: "" | "settings" | "confirm_new_run" | "update_notes" | "privacy" | "confirm_exit"
var _modal_mode: String = ""
var _modal_card_rect: Rect2 = Rect2()
var _reset_armed: bool = false

var _btn_bgm_toggle: Button = null
var _btn_sfx_toggle: Button = null
var _slider_bgm: HSlider = null
var _slider_sfx: HSlider = null
var _btn_clear_run: Button = null
var _btn_reset_all: Button = null
var _btn_changelog: Button = null
var _btn_privacy: Button = null
var _btn_modal_close: Button = null
var _btn_confirm_yes: Button = null
var _btn_confirm_no: Button = null
var _syncing_sliders: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiThemeV2.get_theme()
	_bg_tex = UiThemeV2.load_texture_cached("res://assets/sprites/bg_kitchen.png")
	for did: String in ["croissant_bridge", "strawberry_mochi", "lucky_taiyaki", "macaron_tower"]:
		var tex: Texture2D = UiThemeV2.load_texture_cached("res://assets/sprites/dishes/%s.png" % did)
		if tex != null:
			_hero_dish_tex.append(tex)
	_build_controls()
	_layout_controls()


func bind(p_catalog: ItemCatalog, p_profile: MetaProfile, p_audio: AudioManagerV2) -> void:
	catalog = p_catalog
	profile = p_profile
	audio = p_audio
	refresh_view()


func refresh_view() -> void:
	_layout_controls()
	_refresh_button_states()
	queue_redraw()


func open_settings_modal() -> void:
	_modal_mode = "settings"
	_reset_armed = false
	_layout_controls()
	_refresh_button_states()
	queue_redraw()


func open_update_notes_modal() -> void:
	_modal_mode = "update_notes"
	_layout_controls()
	_refresh_button_states()
	queue_redraw()


func open_privacy_modal() -> void:
	_modal_mode = "privacy"
	_layout_controls()
	_refresh_button_states()
	queue_redraw()


func open_exit_confirm_modal() -> void:
	_modal_mode = "confirm_exit"
	_layout_controls()
	_refresh_button_states()
	queue_redraw()


func open_confirm_new_run_modal() -> void:
	_modal_mode = "confirm_new_run"
	_layout_controls()
	_refresh_button_states()
	queue_redraw()


func has_open_modal() -> bool:
	return not _modal_mode.is_empty()


func close_modals() -> void:
	_modal_mode = ""
	_reset_armed = false
	_refresh_button_states()
	queue_redraw()


func _build_controls() -> void:
	_btn_continue = Button.new()
	_btn_continue.focus_mode = Control.FOCUS_NONE
	_btn_continue.add_theme_font_size_override("font_size", 24)
	_btn_continue.pressed.connect(_on_continue_pressed)
	add_child(_btn_continue)

	_btn_start = Button.new()
	_btn_start.focus_mode = Control.FOCUS_NONE
	_btn_start.add_theme_font_size_override("font_size", 24)
	_btn_start.pressed.connect(_on_start_pressed)
	add_child(_btn_start)

	# Settings modal widgets
	_btn_bgm_toggle = Button.new()
	_btn_bgm_toggle.focus_mode = Control.FOCUS_NONE
	_btn_bgm_toggle.add_theme_font_size_override("font_size", 16)
	_btn_bgm_toggle.pressed.connect(_on_bgm_toggle_pressed)
	add_child(_btn_bgm_toggle)

	_btn_sfx_toggle = Button.new()
	_btn_sfx_toggle.focus_mode = Control.FOCUS_NONE
	_btn_sfx_toggle.add_theme_font_size_override("font_size", 16)
	_btn_sfx_toggle.pressed.connect(_on_sfx_toggle_pressed)
	add_child(_btn_sfx_toggle)

	_slider_bgm = HSlider.new()
	_slider_bgm.min_value = 0.0
	_slider_bgm.max_value = 100.0
	_slider_bgm.step = 2.0
	_slider_bgm.focus_mode = Control.FOCUS_NONE
	_slider_bgm.value_changed.connect(_on_bgm_slider_changed)
	add_child(_slider_bgm)

	_slider_sfx = HSlider.new()
	_slider_sfx.min_value = 0.0
	_slider_sfx.max_value = 100.0
	_slider_sfx.step = 2.0
	_slider_sfx.focus_mode = Control.FOCUS_NONE
	_slider_sfx.value_changed.connect(_on_sfx_slider_changed)
	add_child(_slider_sfx)

	_btn_clear_run = Button.new()
	_btn_clear_run.focus_mode = Control.FOCUS_NONE
	_btn_clear_run.add_theme_font_size_override("font_size", 16)
	_btn_clear_run.pressed.connect(_on_clear_run_pressed)
	add_child(_btn_clear_run)

	_btn_reset_all = Button.new()
	_btn_reset_all.focus_mode = Control.FOCUS_NONE
	_btn_reset_all.add_theme_font_size_override("font_size", 15)
	_btn_reset_all.pressed.connect(_on_reset_all_pressed)
	add_child(_btn_reset_all)

	_btn_changelog = Button.new()
	_btn_changelog.text = "更新公告 (v2.0.0)"
	_btn_changelog.focus_mode = Control.FOCUS_NONE
	_btn_changelog.add_theme_font_size_override("font_size", 15)
	_btn_changelog.pressed.connect(func() -> void:
		if audio != null:
			audio.play_ui_click()
		open_update_notes_modal()
	)
	add_child(_btn_changelog)

	_btn_privacy = Button.new()
	_btn_privacy.text = "隐私政策"
	_btn_privacy.focus_mode = Control.FOCUS_NONE
	_btn_privacy.add_theme_font_size_override("font_size", 15)
	_btn_privacy.pressed.connect(func() -> void:
		if audio != null:
			audio.play_ui_click()
		open_privacy_modal()
	)
	add_child(_btn_privacy)

	_btn_modal_close = Button.new()
	_btn_modal_close.text = "返回大厅"
	_btn_modal_close.focus_mode = Control.FOCUS_NONE
	_btn_modal_close.add_theme_font_size_override("font_size", 18)
	_btn_modal_close.pressed.connect(_on_modal_close_pressed)
	add_child(_btn_modal_close)

	# Confirm overwrite active run widgets
	_btn_confirm_yes = Button.new()
	_btn_confirm_yes.text = "覆盖断点并开新局"
	_btn_confirm_yes.focus_mode = Control.FOCUS_NONE
	_btn_confirm_yes.add_theme_font_size_override("font_size", 18)
	_btn_confirm_yes.pressed.connect(_on_confirm_new_run_yes)
	add_child(_btn_confirm_yes)

	_btn_confirm_no = Button.new()
	_btn_confirm_no.text = "保留断点"
	_btn_confirm_no.focus_mode = Control.FOCUS_NONE
	_btn_confirm_no.add_theme_font_size_override("font_size", 18)
	_btn_confirm_no.pressed.connect(_on_modal_close_pressed)
	add_child(_btn_confirm_no)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_controls()


func _layout_controls() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	var pad_x: float = 28.0
	var inner_w: float = w - pad_x * 2.0

	# Responsive vertical rhythm for both 16:9 (1280px) and tall 20:9 (1560-1640px) phones
	var extra_h: float = clampf(h - 1220.0, 0.0, 380.0)
	var sec_gap: float = 14.0 + floorf(extra_h * 0.05)
	var banner_h: float = 186.0 + floorf(extra_h * 0.08)
	var chef_h: float = 180.0 + floorf(extra_h * 0.04)
	var asc_h: float = 56.0
	var nav_h: float = 158.0 + floorf(extra_h * 0.08)
	var nav_gap: float = 14.0 + floorf(extra_h * 0.025)

	var has_resume: bool = (profile != null and profile.has_active_run())
	var cta_total_h: float = (84.0 + 12.0 + 56.0) if has_resume else 84.0
	var stack_h: float = banner_h + sec_gap + chef_h + sec_gap + asc_h + sec_gap + cta_total_h + sec_gap + nav_h * 2.0 + nav_gap
	var avail_top: float = 74.0
	var avail_bot: float = h - 42.0
	var start_y: float = avail_top + maxf(0.0, floorf(((avail_bot - avail_top) - stack_h) * 0.42))

	_hero_banner_rect = Rect2(Vector2(pad_x, start_y), Vector2(inner_w, banner_h))
	var chef_y: float = _hero_banner_rect.end.y + sec_gap
	_chef_card_rect = Rect2(Vector2(pad_x, chef_y), Vector2(inner_w, chef_h))

	var asc_y: float = _chef_card_rect.end.y + sec_gap
	_asc_bar_rect = Rect2(Vector2(pad_x, asc_y), Vector2(inner_w, asc_h))
	_asc_prev_rect = Rect2(Vector2(pad_x + 8.0, asc_y + 8.0), Vector2(46.0, asc_h - 16.0))
	_asc_next_rect = Rect2(Vector2(_asc_bar_rect.end.x - 54.0, asc_y + 8.0), Vector2(46.0, asc_h - 16.0))

	var cta_y: float = _asc_bar_rect.end.y + sec_gap
	if has_resume:
		if _btn_continue != null:
			_btn_continue.position = Vector2(pad_x, cta_y)
			_btn_continue.size = Vector2(inner_w, 84.0)
		if _btn_start != null:
			_btn_start.position = Vector2(pad_x, cta_y + 96.0)
			_btn_start.size = Vector2(inner_w, 56.0)
	else:
		if _btn_continue != null:
			_btn_continue.position = Vector2(pad_x, cta_y)
			_btn_continue.size = Vector2(inner_w, 0.0)
		if _btn_start != null:
			_btn_start.position = Vector2(pad_x, cta_y)
			_btn_start.size = Vector2(inner_w, 84.0)

	# 2x2 Feature Navigation Grid
	_nav_rects.clear()
	var grid_top: float = cta_y + cta_total_h + sec_gap
	var card_w: float = floorf((inner_w - nav_gap) * 0.5)
	_nav_rects["chef"] = Rect2(Vector2(pad_x, grid_top), Vector2(card_w, nav_h))
	_nav_rects["codex"] = Rect2(Vector2(pad_x + card_w + nav_gap, grid_top), Vector2(card_w, nav_h))
	_nav_rects["talents"] = Rect2(Vector2(pad_x, grid_top + nav_h + nav_gap), Vector2(card_w, nav_h))
	_nav_rects["settings"] = Rect2(Vector2(pad_x + card_w + nav_gap, grid_top + nav_h + nav_gap), Vector2(card_w, nav_h))

	# Modal layout
	var mw: float = minf(604.0, w - 44.0)
	var mh: float = 590.0 if _modal_mode == "settings" else (580.0 if (_modal_mode == "update_notes" or _modal_mode == "privacy") else 310.0)
	_modal_card_rect = Rect2(Vector2((w - mw) * 0.5, (h - mh) * 0.5), Vector2(mw, mh))

	if _btn_bgm_toggle != null:
		_btn_bgm_toggle.position = Vector2(_modal_card_rect.position.x + 28.0, _modal_card_rect.position.y + 102.0)
		_btn_bgm_toggle.size = Vector2(142.0, 44.0)
	if _slider_bgm != null:
		_slider_bgm.position = Vector2(_modal_card_rect.position.x + 186.0, _modal_card_rect.position.y + 110.0)
		_slider_bgm.size = Vector2(mw - 216.0, 28.0)
	if _btn_sfx_toggle != null:
		_btn_sfx_toggle.position = Vector2(_modal_card_rect.position.x + 28.0, _modal_card_rect.position.y + 174.0)
		_btn_sfx_toggle.size = Vector2(142.0, 44.0)
	if _slider_sfx != null:
		_slider_sfx.position = Vector2(_modal_card_rect.position.x + 186.0, _modal_card_rect.position.y + 182.0)
		_slider_sfx.size = Vector2(mw - 216.0, 28.0)

	if _btn_clear_run != null:
		_btn_clear_run.position = Vector2(_modal_card_rect.position.x + 28.0, _modal_card_rect.position.y + 266.0)
		_btn_clear_run.size = Vector2(mw - 56.0, 44.0)
	if _btn_reset_all != null:
		_btn_reset_all.position = Vector2(_modal_card_rect.position.x + 28.0, _modal_card_rect.position.y + 322.0)
		_btn_reset_all.size = Vector2(mw - 56.0, 44.0)

	var sub_half: float = (mw - 68.0) * 0.5
	if _btn_changelog != null:
		_btn_changelog.position = Vector2(_modal_card_rect.position.x + 28.0, _modal_card_rect.position.y + 382.0)
		_btn_changelog.size = Vector2(sub_half, 44.0)
	if _btn_privacy != null:
		_btn_privacy.position = Vector2(_modal_card_rect.position.x + 40.0 + sub_half, _modal_card_rect.position.y + 382.0)
		_btn_privacy.size = Vector2(sub_half, 44.0)

	if _btn_modal_close != null:
		_btn_modal_close.position = Vector2(_modal_card_rect.position.x + 28.0, _modal_card_rect.end.y - 72.0)
		_btn_modal_close.size = Vector2(mw - 56.0, 50.0)

	var c_half: float = (mw - 68.0) * 0.5
	if _btn_confirm_no != null:
		_btn_confirm_no.position = Vector2(_modal_card_rect.position.x + 28.0, _modal_card_rect.end.y - 78.0)
		_btn_confirm_no.size = Vector2(c_half, 52.0)
	if _btn_confirm_yes != null:
		_btn_confirm_yes.position = Vector2(_modal_card_rect.position.x + 40.0 + c_half, _modal_card_rect.end.y - 78.0)
		_btn_confirm_yes.size = Vector2(c_half, 52.0)


func _refresh_button_states() -> void:
	var has_resume: bool = (profile != null and profile.has_active_run())
	var modal_open: bool = not _modal_mode.is_empty()

	if _btn_continue != null:
		_btn_continue.visible = has_resume and not modal_open
		if has_resume:
			var sm: Dictionary = profile.get_active_run_summary()
			var cid: String = str(sm.get("chef_id", "bobo"))
			var cname: String = catalog.get_chef(cid).display_name if catalog != null else cid
			var st: int = int(sm.get("stage", 1))
			var hts: int = int(sm.get("hearts", 5))
			var mh: int = int(sm.get("max_hearts", 5))
			var g: int = int(sm.get("gold", 0))
			var mode_lbl: String = "无尽" if bool(sm.get("endless_mode", false)) else "第%d关" % st
			if bool(sm.get("endless_mode", false)):
				mode_lbl = "无尽第%d关" % st
			_btn_continue.text = "继续营业（%s · %s · %d/%d心 · %d金）" % [cname, mode_lbl, hts, mh, g]
			_btn_continue.add_theme_font_size_override("font_size", 19)
			UiThemeV2.style_action_button(_btn_continue, UiThemeV2.COL_SUCCESS, UiThemeV2.COL_SUCCESS.lightened(0.08), UiThemeV2.CREAM_BG)

	if _btn_start != null:
		_btn_start.visible = not modal_open
		var sel_id: String = profile.selected_chef_id if profile != null else "bobo"
		var sel_name: String = catalog.get_chef(sel_id).display_name if catalog != null else "波波"
		if has_resume:
			_btn_start.text = "开启新营业（以主厨 %s 重开）" % sel_name
			_btn_start.add_theme_font_size_override("font_size", 18)
			UiThemeV2.style_action_button(_btn_start, UiThemeV2.COL_BAKERY, UiThemeV2.COL_BAKERY.lightened(0.08), UiThemeV2.CREAM_BG)
		else:
			_btn_start.text = "开始营业！（主厨 %s 出战）" % sel_name
			_btn_start.add_theme_font_size_override("font_size", 24)
			UiThemeV2.style_action_button(_btn_start, UiThemeV2.COL_BAKERY, UiThemeV2.COL_BAKERY.lightened(0.10), UiThemeV2.CREAM_BG)

	var show_settings: bool = (_modal_mode == "settings")
	var show_confirm: bool = (_modal_mode == "confirm_new_run" or _modal_mode == "confirm_exit")
	var show_info_modal: bool = (_modal_mode == "update_notes" or _modal_mode == "privacy")

	if _btn_bgm_toggle != null:
		_btn_bgm_toggle.visible = show_settings
		var bm: bool = audio.bgm_muted if audio != null else false
		_btn_bgm_toggle.text = "音乐：已静音" if bm else "音乐：开启"
		UiThemeV2.style_action_button(
			_btn_bgm_toggle,
			UiThemeV2.CREAM_WARM if bm else UiThemeV2.COL_SUCCESS,
			UiThemeV2.CREAM_CARD if bm else UiThemeV2.COL_SUCCESS.lightened(0.08),
			UiThemeV2.COCOA_MID if bm else UiThemeV2.CREAM_BG
		)
	if _btn_sfx_toggle != null:
		_btn_sfx_toggle.visible = show_settings
		var sm_m: bool = audio.sfx_muted if audio != null else false
		_btn_sfx_toggle.text = "音效：已静音" if sm_m else "音效：开启"
		UiThemeV2.style_action_button(
			_btn_sfx_toggle,
			UiThemeV2.CREAM_WARM if sm_m else UiThemeV2.COL_SUCCESS,
			UiThemeV2.CREAM_CARD if sm_m else UiThemeV2.COL_SUCCESS.lightened(0.08),
			UiThemeV2.COCOA_MID if sm_m else UiThemeV2.CREAM_BG
		)

	_syncing_sliders = true
	if _slider_bgm != null:
		_slider_bgm.visible = show_settings
		if audio != null:
			_slider_bgm.value = roundf(audio.bgm_volume * 100.0)
	if _slider_sfx != null:
		_slider_sfx.visible = show_settings
		if audio != null:
			_slider_sfx.value = roundf(audio.sfx_volume * 100.0)
	_syncing_sliders = false

	if _btn_clear_run != null:
		_btn_clear_run.visible = show_settings
		_btn_clear_run.disabled = not has_resume
		_btn_clear_run.text = "清除当前局中断点存档" if has_resume else "当前无局中断点存档"
		UiThemeV2.style_action_button(
			_btn_clear_run,
			UiThemeV2.CREAM_CARD if has_resume else UiThemeV2.CREAM_WARM,
			UiThemeV2.CREAM_BG,
			UiThemeV2.COCOA_DARK if has_resume else UiThemeV2.COCOA_SOFT
		)

	if _btn_reset_all != null:
		_btn_reset_all.visible = show_settings
		_btn_reset_all.text = "再次点击确认：清空所有厨神星、天赋与图鉴！" if _reset_armed else "重置全部局外存档（慎用）"
		UiThemeV2.style_action_button(
			_btn_reset_all,
			UiThemeV2.COL_DANGER if _reset_armed else UiThemeV2.CREAM_CARD,
			UiThemeV2.COL_DANGER.lightened(0.08) if _reset_armed else UiThemeV2.CREAM_BG,
			UiThemeV2.CREAM_BG if _reset_armed else UiThemeV2.COL_DANGER
		)

	if _btn_changelog != null:
		_btn_changelog.visible = show_settings
		UiThemeV2.style_action_button(_btn_changelog, UiThemeV2.RARITY_LEGEND_BG, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)
	if _btn_privacy != null:
		_btn_privacy.visible = show_settings
		UiThemeV2.style_action_button(_btn_privacy, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)

	if _btn_modal_close != null:
		_btn_modal_close.visible = show_settings or show_info_modal
		_btn_modal_close.text = "知道了！" if _modal_mode == "update_notes" else "返回大厅"
		UiThemeV2.style_action_button(_btn_modal_close, UiThemeV2.COL_BAKERY, UiThemeV2.COL_BAKERY.lightened(0.08), UiThemeV2.CREAM_BG)

	if _btn_confirm_no != null:
		_btn_confirm_no.visible = show_confirm
		_btn_confirm_no.text = "继续游玩" if _modal_mode == "confirm_exit" else "保留断点"
		UiThemeV2.style_action_button(_btn_confirm_no, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)
	if _btn_confirm_yes != null:
		_btn_confirm_yes.visible = show_confirm
		_btn_confirm_yes.text = "确认退出" if _modal_mode == "confirm_exit" else "覆盖断点并开新局"
		UiThemeV2.style_action_button(_btn_confirm_yes, UiThemeV2.COL_DANGER, UiThemeV2.COL_DANGER.lightened(0.08), UiThemeV2.CREAM_BG)


func _has_affordable_talent() -> bool:
	if profile == null:
		return false
	for tid: String in MetaProfile.TALENT_ORDER:
		if profile.can_upgrade_talent(tid):
			return true
	return false


# --- Button & Card Interactions ---

func _on_continue_pressed() -> void:
	if audio != null:
		audio.play_ui_click()
	continue_run_requested.emit()


func _on_start_pressed() -> void:
	if audio != null:
		audio.play_ui_click()
	if profile != null and profile.has_active_run():
		_modal_mode = "confirm_new_run"
		_layout_controls()
		_refresh_button_states()
		queue_redraw()
		return
	var cid: String = profile.selected_chef_id if profile != null else "bobo"
	start_new_run_requested.emit(cid)


func _on_confirm_new_run_yes() -> void:
	if audio != null:
		audio.play_ui_click()
	var is_exit: bool = (_modal_mode == "confirm_exit")
	close_modals()
	if is_exit:
		exit_confirmed.emit()
		return
	var cid: String = profile.selected_chef_id if profile != null else "bobo"
	start_new_run_requested.emit(cid)


func _on_bgm_toggle_pressed() -> void:
	if audio == null:
		return
	audio.toggle_bgm_muted()
	audio.play_ui_click()
	_refresh_button_states()
	queue_redraw()


func _on_sfx_toggle_pressed() -> void:
	if audio == null:
		return
	var m: bool = audio.toggle_sfx_muted()
	if not m:
		audio.play_ui_click()
	_refresh_button_states()
	queue_redraw()


func _on_bgm_slider_changed(val: float) -> void:
	if _syncing_sliders or audio == null:
		return
	audio.set_bgm_volume(val / 100.0, true)
	queue_redraw()


func _on_sfx_slider_changed(val: float) -> void:
	if _syncing_sliders or audio == null:
		return
	audio.set_sfx_volume(val / 100.0, true)
	queue_redraw()


func _on_clear_run_pressed() -> void:
	if audio != null:
		audio.play_ui_click()
	clear_active_run_requested.emit()
	refresh_view()


func _on_reset_all_pressed() -> void:
	if not _reset_armed:
		_reset_armed = true
		if audio != null:
			audio.play_error()
		_refresh_button_states()
		queue_redraw()
		return
	_reset_armed = false
	if audio != null:
		audio.play_ui_click()
	reset_profile_requested.emit()
	close_modals()
	refresh_view()


func _on_modal_close_pressed() -> void:
	if audio != null:
		audio.play_ui_click()
	close_modals()


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if not _modal_mode.is_empty():
		if event is InputEventMouseButton:
			var mb_m: InputEventMouseButton = event as InputEventMouseButton
			if mb_m.pressed and mb_m.button_index == MOUSE_BUTTON_LEFT and not _modal_card_rect.has_point(mb_m.position):
				if audio != null:
					audio.play_ui_click()
				close_modals()
				accept_event()
		return
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var new_h: String = ""
		if _chef_card_rect.has_point(mm.position):
			new_h = "chef_card"
		else:
			for k_v: Variant in _nav_rects.keys():
				var k: String = str(k_v)
				var r: Rect2 = _nav_rects[k] as Rect2
				if r.has_point(mm.position):
					new_h = k
					break
		if new_h != _hovered_nav:
			_hovered_nav = new_h
			queue_redraw()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if _chef_card_rect.has_point(mb.position):
				if audio != null:
					audio.play_ui_click()
				chef_select_requested.emit()
				accept_event()
				return
			if _asc_prev_rect.has_point(mb.position) and profile != null:
				if profile.selected_ascension > 0:
					profile.set_selected_ascension(profile.selected_ascension - 1, true)
					if audio != null:
						audio.play_ui_click()
					ascension_changed.emit(profile.selected_ascension)
					queue_redraw()
				elif audio != null:
					audio.play_error()
				accept_event()
				return
			if _asc_next_rect.has_point(mb.position) and profile != null:
				if profile.selected_ascension < profile.highest_ascension_unlocked:
					profile.set_selected_ascension(profile.selected_ascension + 1, true)
					if audio != null:
						audio.play_ui_click()
					ascension_changed.emit(profile.selected_ascension)
					queue_redraw()
				elif audio != null:
					audio.play_error()
				accept_event()
				return
			for k_v: Variant in _nav_rects.keys():
				var k: String = str(k_v)
				var r: Rect2 = _nav_rects[k] as Rect2
				if r.has_point(mb.position):
					if audio != null:
						audio.play_ui_click()
					match k:
						"chef":
							chef_select_requested.emit()
						"codex":
							codex_requested.emit()
						"talents":
							talent_tree_requested.emit()
						"settings":
							open_settings_modal()
					accept_event()
					return


func _process(delta: float) -> void:
	if not visible:
		return
	_anim_time += delta
	_idle_redraw_accum += delta
	if _idle_redraw_accum >= 0.065:
		_idle_redraw_accum = 0.0
		queue_redraw()


# --- Storybook Canvas Rendering ---

func _draw() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_reg: Font = UiThemeV2.get_font_regular()

	# 1. Warm bakery backdrop + cozy gingham weave + pendant lamp glow + rising bakery steam
	var full_rect := Rect2(Vector2.ZERO, Vector2(w, h))
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, full_rect, false)
		draw_rect(full_rect, Color(1.0, 0.96, 0.90, 0.58), true)
	else:
		draw_rect(full_rect, UiThemeV2.CREAM_BG, true)
	UiThemeV2.draw_tiled_texture(self, full_rect, UiThemeV2.TEX_GINGHAM_PATH, Color(1.0, 1.0, 1.0, 0.24))

	# Gently swaying overhead bakery pendant lamp warm aura
	var lamp_sway: float = sin(_anim_time * 0.95) * 18.0
	var lamp_pulse: float = 0.88 + 0.12 * sin(_anim_time * 1.8)
	var lamp_center := Vector2(w * 0.5 + lamp_sway, 128.0)
	draw_circle(lamp_center, w * 0.44, Color(1.0, 0.91, 0.68, 0.16 * lamp_pulse))
	draw_circle(lamp_center, w * 0.26, Color(1.0, 0.95, 0.80, 0.18 * lamp_pulse))

	# Rising warm bread steam wisps & golden flour motes (lightweight procedural idle ambiance)
	for s_i: int in range(6):
		var cyc: float = fmod(_anim_time * (0.14 + float(s_i % 3) * 0.03) + float(s_i) * 0.19, 1.0)
		var base_x: float = 70.0 + float(s_i) * (w - 140.0) / 5.0
		var wx: float = base_x + sin(_anim_time * 1.3 + float(s_i) * 1.7 + cyc * 4.5) * 22.0
		var wy: float = lerpf(h - 90.0, 120.0, cyc)
		var sa: float = sin(cyc * PI) * 0.22
		var sr: float = lerpf(10.0, 26.0, cyc)
		draw_circle(Vector2(wx, wy), sr, Color(1.0, 0.98, 0.93, sa))
		draw_circle(Vector2(wx + 6.0, wy - 7.0), sr * 0.62, Color(1.0, 0.95, 0.86, sa * 0.85))

	# Soft animated golden sparkles
	for i: int in range(8):
		var sx: float = 55.0 + float(i) * (w - 110.0) / 7.0
		var sy: float = 110.0 + sin(_anim_time * 1.4 + float(i) * 1.1) * 18.0 + float((i % 3) * 44)
		var pulse: float = 0.55 + 0.45 * sin(_anim_time * 2.5 + float(i) * 0.9)
		UiThemeV2.draw_sparkle(self, Vector2(sx, sy), 6.0 + pulse * 3.5, Color(1.0, 0.84, 0.30, 0.35 + pulse * 0.35))

	UiThemeV2.draw_vignette_overlay(self, full_rect, 0.34)

	_draw_top_status_bar(w, f_bold, f_reg)
	_draw_hero_banner(w, f_bold, f_reg)
	_draw_selected_chef_card(f_bold, f_reg)
	_draw_ascension_selector(f_bold, f_reg)
	_draw_nav_grid(f_bold, f_reg)

	# Minimal discreet version stamp tucked at bottom-right (no robotic tagline footer!)
	draw_string(f_reg, Vector2(20.0, h - 14.0), "v%s" % MetaProfile.CURRENT_APP_VERSION, HORIZONTAL_ALIGNMENT_RIGHT, w - 40.0, 11, Color(0.455, 0.306, 0.220, 0.48))

	if not _modal_mode.is_empty():
		_draw_modal_overlay(w, h, f_bold, f_reg)


func _draw_top_status_bar(w: float, f_bold: Font, _f_reg: Font) -> void:
	# Handcrafted Bakery Awning Canopy along top edge (terracotta & cream scalloped stripes!)
	var stripe_cnt: int = 12
	var sw: float = ceilf(w / float(stripe_cnt))
	for si: int in range(stripe_cnt):
		var sc: Color = Color(0.84, 0.39, 0.24, 0.92) if (si % 2 == 0) else Color(0.996, 0.955, 0.885, 0.94)
		draw_rect(Rect2(Vector2(float(si) * sw, 0.0), Vector2(sw + 1.0, 14.0)), sc, true)
		draw_circle(Vector2(float(si) * sw + sw * 0.5, 14.0), sw * 0.42, sc)
	draw_line(Vector2(0.0, 14.0), Vector2(w, 14.0), Color(0.30, 0.18, 0.12, 0.22), 2.0)

	var pad_x: float = 24.0
	var y: float = 26.0
	var pill_h: float = 38.0
	var stars: int = profile.chef_stars if profile != null else 0
	var best_st: int = profile.best_stage if profile != null else 0
	var dish_cnt: int = profile.unlocked_dishes.size() if profile != null else 0
	var fus_cnt: int = profile.unlocked_fusions.size() if profile != null else 0

	# Left: Chef Stars (dark cocoa walnut pill with gold rim)
	var star_rect := Rect2(Vector2(pad_x, y), Vector2(174.0, pill_h))
	UiThemeV2.draw_rounded_box(self, star_rect, Color(0.32, 0.20, 0.13, 0.94), UiThemeV2.RARITY_LEGEND_BORDER, 18.0, 2.2)
	UiThemeV2.draw_star(self, Vector2(star_rect.position.x + 22.0, y + pill_h * 0.5), 10.5, UiThemeV2.COL_CRIT_GOLD, UiThemeV2.COCOA_DARK, true, 1.4)
	draw_string(f_bold, Vector2(star_rect.position.x + 38.0, y + 25.5), "厨神星 %d" % stars, HORIZONTAL_ALIGNMENT_LEFT, 130.0, 17, UiThemeV2.COL_CRIT_GOLD)

	# Middle: Best record
	var mid_w: float = 212.0
	var mid_rect := Rect2(Vector2((w - mid_w) * 0.5 - 10.0, y), Vector2(mid_w, pill_h))
	UiThemeV2.draw_soft_pill(self, mid_rect, Color(0.996, 0.962, 0.905, 0.94), Color(0.68, 0.52, 0.36, 0.55), 18.0, true)
	var best_txt: String = "最高 第%d关 · %d连击" % [best_st, profile.best_combo if profile != null else 0] if best_st > 0 else "新店开张 · 待挑战"
	draw_string(f_bold, Vector2(mid_rect.position.x + 6.0, y + 25.0), best_txt, HORIZONTAL_ALIGNMENT_CENTER, mid_w - 12.0, 14, UiThemeV2.COCOA_DARK)

	# Right: Codex progress
	var right_w: float = 228.0
	var right_rect := Rect2(Vector2(w - pad_x - right_w, y), Vector2(right_w, pill_h))
	UiThemeV2.draw_soft_pill(self, right_rect, Color(0.996, 0.962, 0.905, 0.94), Color(0.68, 0.52, 0.36, 0.55), 18.0, true)
	draw_string(f_bold, Vector2(right_rect.position.x + 6.0, y + 25.0), "料理 %d/32 · 配方 %d/12" % [dish_cnt, fus_cnt], HORIZONTAL_ALIGNMENT_CENTER, right_w - 12.0, 14, UiThemeV2.COCOA_MID)


func _draw_hero_banner(w: float, f_bold: Font, f_reg: Font) -> void:
	var pad_x: float = 28.0
	var banner: Rect2 = _hero_banner_rect if _hero_banner_rect.size.y > 40.0 else Rect2(Vector2(pad_x, 82.0), Vector2(w - pad_x * 2.0, 212.0))

	# Hanging brass chains anchoring the wooden shop signboard
	for cx_chain: float in [banner.position.x + 74.0, banner.end.x - 74.0]:
		draw_line(Vector2(cx_chain, banner.position.y - 16.0), Vector2(cx_chain, banner.position.y + 8.0), UiThemeV2.COCOA_DARK, 4.0, true)
		draw_circle(Vector2(cx_chain, banner.position.y + 8.0), 5.0, UiThemeV2.RARITY_LEGEND_BORDER)

	# Handcrafted Roasted-Walnut Wooden Signboard (breaks white-box fatigue!)
	UiThemeV2.draw_rounded_box(self, Rect2(banner.position + Vector2(0.0, 6.0), banner.size), UiThemeV2.SHADOW_DEEP, Color(0, 0, 0, 0), 24.0, 0.0)
	UiThemeV2.draw_rounded_box(self, banner, Color(0.35, 0.22, 0.14, 0.98), UiThemeV2.COCOA_DARK, 24.0, 3.5)
	UiThemeV2.draw_tiled_texture(self, banner.grow(-6.0), UiThemeV2.TEX_WOOD_PATH, Color(0.72, 0.50, 0.32, 0.34))
	UiThemeV2.draw_rounded_box(self, banner.grow(-9.0), Color(0.996, 0.964, 0.905, 0.96), UiThemeV2.RARITY_LEGEND_BORDER, 17.0, 2.2)

	# Decorative dish medallions flanking the emblem
	var deco_spots: Array[Vector2] = [
		Vector2(banner.position.x + 58.0, banner.position.y + 66.0),
		Vector2(banner.end.x - 58.0, banner.position.y + 66.0),
		Vector2(banner.position.x + 70.0, banner.end.y - 68.0),
		Vector2(banner.end.x - 70.0, banner.end.y - 68.0),
	]
	for i: int in range(mini(_hero_dish_tex.size(), deco_spots.size())):
		var bob: float = sin(_anim_time * 2.2 + float(i) * 1.4) * 4.0
		var c: Vector2 = deco_spots[i] + Vector2(0.0, bob)
		draw_circle(c, 29.0, Color(1.0, 0.91, 0.74, 0.85))
		draw_arc(c, 29.0, 0.0, TAU, 24, UiThemeV2.WOOD_MID, 2.0, true)
		var dr := Rect2(c - Vector2(23.0, 23.0), Vector2(46.0, 46.0))
		draw_texture_rect(_hero_dish_tex[i], dr, false)

	# Title & warm atmospheric subtitle (no mechanical genre tags!)
	var f_disp: Font = UiThemeV2.get_font_display()
	UiThemeV2.draw_outlined_text(
		self, f_disp,
		Vector2(banner.position.x, banner.position.y + 84.0),
		"咕嘟便当",
		HORIZONTAL_ALIGNMENT_CENTER, banner.size.x, 52,
		UiThemeV2.COL_BAKERY, UiThemeV2.COCOA_DARK, 7
	)
	draw_string(
		f_bold,
		Vector2(banner.position.x, banner.position.y + 118.0),
		"暖火手作便当屋 · SIMMER PACK",
		HORIZONTAL_ALIGNMENT_CENTER, banner.size.x, 17, UiThemeV2.COCOA_MID
	)

	# Active global talent bonus strip
	var bonus_rect := Rect2(Vector2(banner.position.x + 92.0, banner.end.y - 50.0), Vector2(banner.size.x - 184.0, 32.0))
	UiThemeV2.draw_rounded_box(self, bonus_rect, Color(1.0, 0.935, 0.78, 0.96), UiThemeV2.RARITY_LEGEND_BORDER, 14.0, 1.6)
	var b_txt: String = profile.get_active_bonus_summary() if profile != null else "尚未点亮天赋"
	draw_string(f_reg, Vector2(bonus_rect.position.x + 8.0, bonus_rect.position.y + 21.5), b_txt, HORIZONTAL_ALIGNMENT_CENTER, bonus_rect.size.x - 16.0, 13, UiThemeV2.COCOA_DARK)


func _draw_selected_chef_card(f_bold: Font, f_reg: Font) -> void:
	var cid: String = profile.selected_chef_id if profile != null else "bobo"
	var chef: V2Types.ChefDef = catalog.get_chef(cid) if catalog != null else null
	var accent: Color = UiThemeV2.get_chef_color(cid)
	var hovered: bool = (_hovered_nav == "chef_card")

	var bg := Color(
		lerpf(0.996, accent.r, 0.10 if hovered else 0.06),
		lerpf(0.960, accent.g, 0.10 if hovered else 0.06),
		lerpf(0.900, accent.b, 0.10 if hovered else 0.06),
		0.98
	)
	UiThemeV2.draw_rounded_box(self, Rect2(_chef_card_rect.position + Vector2(0.0, 5.0), _chef_card_rect.size), UiThemeV2.SHADOW_DEEP, Color(0, 0, 0, 0), 22.0, 0.0)
	UiThemeV2.draw_rounded_box(self, _chef_card_rect, bg, accent if hovered else Color(accent.r, accent.g, accent.b, 0.65), 22.0, 2.6)

	# Left accent ribbon
	var strip := Rect2(_chef_card_rect.position + Vector2(10.0, 12.0), Vector2(8.0, _chef_card_rect.size.y - 24.0))
	UiThemeV2.draw_rounded_box(self, strip, accent, Color(0, 0, 0, 0), 4.0, 0.0)

	# Chef avatar emblem (cleanly cleared above clears pill)
	var ava_c := Vector2(_chef_card_rect.position.x + 84.0, _chef_card_rect.position.y + 76.0)
	_draw_chef_emblem(ava_c, 42.0, cid, accent)

	var clears: int = profile.get_chef_clears(cid) if profile != null else 0
	var clr_rect := Rect2(Vector2(_chef_card_rect.position.x + 34.0, _chef_card_rect.end.y - 40.0), Vector2(100.0, 28.0))
	UiThemeV2.draw_rounded_box(self, clr_rect, UiThemeV2.CREAM_WARM, UiThemeV2.COCOA_MID, 12.0, 1.5)
	draw_string(f_bold, Vector2(clr_rect.position.x, clr_rect.position.y + 20.0), "通关 %d 次" % clears, HORIZONTAL_ALIGNMENT_CENTER, clr_rect.size.x, 14, UiThemeV2.COCOA_DARK)

	if chef == null:
		return

	var tx: float = _chef_card_rect.position.x + 150.0
	var tw: float = _chef_card_rect.size.x - 168.0
	draw_string(f_bold, Vector2(tx, _chef_card_rect.position.y + 42.0), "当前主厨：%s · %s" % [chef.display_name, chef.title], HORIZONTAL_ALIGNMENT_LEFT, tw - 92.0, 21, UiThemeV2.COCOA_DARK)

	# Switch chef pill
	var sw_rect := Rect2(Vector2(_chef_card_rect.end.x - 108.0, _chef_card_rect.position.y + 18.0), Vector2(92.0, 30.0))
	UiThemeV2.draw_rounded_box(self, sw_rect, accent, UiThemeV2.COCOA_DARK, 12.0, 2.0)
	draw_string(f_bold, Vector2(sw_rect.position.x, sw_rect.position.y + 21.0), "换主厨 >", HORIZONTAL_ALIGNMENT_CENTER, sw_rect.size.x, 14, UiThemeV2.CREAM_BG)

	# Starter cell & archetype tag
	var cell_lbl: String = V2Types.cell_kind_label(chef.starter_cell_kind)
	var tag_rect := Rect2(Vector2(tx, _chef_card_rect.position.y + 54.0), Vector2(168.0, 26.0))
	UiThemeV2.draw_rounded_box(self, tag_rect, UiThemeV2.get_cell_fill(chef.starter_cell_kind), accent, 10.0, 1.5)
	draw_string(f_bold, Vector2(tag_rect.position.x + 6.0, tag_rect.position.y + 19.0), "自带2格 %s" % cell_lbl, HORIZONTAL_ALIGNMENT_CENTER, tag_rect.size.x - 12.0, 13, UiThemeV2.COCOA_DARK)

	# Starter dish icons next to tag
	var icon_x: float = tag_rect.end.x + 14.0
	for did: String in chef.starter_dishes:
		var def: V2Types.DishDef = catalog.get_dish(did)
		if def != null:
			var box := Rect2(Vector2(icon_x, _chef_card_rect.position.y + 49.0), Vector2(36.0, 36.0))
			UiThemeV2.draw_rounded_box(self, box, UiThemeV2.CREAM_BG, UiThemeV2.WOOD_MID, 8.0, 1.5)
			var tex: Texture2D = UiThemeV2.load_texture_cached(def.sprite_path)
			if tex != null:
				draw_texture_rect(tex, box.grow(-3.0), false)
			icon_x += 42.0

	# Passive multiline description (CJK-safe wrapping)
	var desc_clean: String = UiThemeV2.strip_emojis(chef.passive_desc)
	UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(tx, _chef_card_rect.position.y + 112.0), desc_clean, HORIZONTAL_ALIGNMENT_LEFT, tw, 15, 3, UiThemeV2.COCOA_MID)


func _draw_chef_emblem(center: Vector2, radius: float, chef_id: String, accent: Color) -> void:
	draw_circle(center, radius + 3.0, UiThemeV2.COCOA_DARK)
	draw_circle(center, radius, accent.lightened(0.55))
	var p_tex: Texture2D = UiThemeV2.load_chef_portrait(chef_id)
	if p_tex != null:
		var breath: float = sin(_anim_time * 2.4)
		var sx: float = 1.0 - breath * 0.022
		var sy: float = 1.0 + breath * 0.026
		var bob_y: float = -breath * 2.0
		var sz_w: float = radius * 1.94 * sx
		var sz_h: float = radius * 1.94 * sy
		draw_texture_rect(p_tex, Rect2(center + Vector2(-sz_w * 0.5, -sz_h * 0.52 + bob_y), Vector2(sz_w, sz_h)), false, Color.WHITE)
		draw_arc(center, radius + 1.5, 0.0, TAU, 32, UiThemeV2.COCOA_DARK, 3.0, true)
		if radius >= 30.0:
			var skey: String = "heat"
			if chef_id == "lulu":
				skey = "sweet"
			elif chef_id == "afu":
				skey = "gold"
			elif chef_id == "ajiao":
				skey = "spice"
			var bc := center + Vector2(radius * 0.74, radius * 0.72)
			draw_circle(bc, 13.0, UiThemeV2.CREAM_BG)
			draw_arc(bc, 13.0, 0.0, TAU, 18, UiThemeV2.COCOA_DARK, 2.2, true)
			UiThemeV2.draw_status_icon(self, skey, bc, 7.5)
	else:
		var brim := Rect2(center + Vector2(-radius * 0.56, -radius * 0.14), Vector2(radius * 1.12, radius * 0.28))
		UiThemeV2.draw_rounded_box(self, brim, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 5.0, 2.0)
		draw_circle(center + Vector2(-radius * 0.30, -radius * 0.34), radius * 0.28, UiThemeV2.CREAM_BG)
		draw_circle(center + Vector2(radius * 0.30, -radius * 0.34), radius * 0.28, UiThemeV2.CREAM_BG)
		draw_circle(center + Vector2(0.0, -radius * 0.46), radius * 0.34, UiThemeV2.CREAM_BG)
		draw_arc(center + Vector2(0.0, -radius * 0.46), radius * 0.34, PI * 1.05, PI * 1.95, 16, UiThemeV2.COCOA_DARK, 2.0, true)
		var skey: String = "heat"
		if chef_id == "lulu":
			skey = "sweet"
		elif chef_id == "afu":
			skey = "gold"
		elif chef_id == "ajiao":
			skey = "spice"
		UiThemeV2.draw_status_icon(self, skey, center + Vector2(0.0, radius * 0.46), radius * 0.30)


func _draw_ascension_selector(f_bold: Font, f_reg: Font) -> void:
	if _asc_bar_rect.size.y <= 10.0:
		return
	var cur_asc: int = profile.selected_ascension if profile != null else 0
	var max_unl: int = profile.highest_ascension_unlocked if profile != null else 0
	var asc_def: Dictionary = ItemCatalog.get_ascension_def(cur_asc)
	var is_hard: bool = (cur_asc > 0)
	var rim: Color = UiThemeV2.RARITY_LEGEND_BORDER if is_hard else UiThemeV2.WOOD_DARK
	var bg: Color = Color(1.0, 0.955, 0.820, 0.98) if is_hard else UiThemeV2.CREAM_CARD

	UiThemeV2.draw_rounded_box(self, _asc_bar_rect, bg, rim, 16.0, 2.4)

	# Left / Right step buttons
	var can_prev: bool = (cur_asc > 0)
	var can_next: bool = (cur_asc < max_unl)
	UiThemeV2.draw_rounded_box(self, _asc_prev_rect, UiThemeV2.CREAM_BG if can_prev else UiThemeV2.CREAM_WARM, UiThemeV2.COCOA_DARK if can_prev else UiThemeV2.COCOA_SOFT, 10.0, 1.8)
	draw_string(f_bold, Vector2(_asc_prev_rect.position.x, _asc_prev_rect.position.y + 27.0), "<", HORIZONTAL_ALIGNMENT_CENTER, _asc_prev_rect.size.x, 18, UiThemeV2.COCOA_DARK if can_prev else UiThemeV2.COCOA_SOFT)

	UiThemeV2.draw_rounded_box(self, _asc_next_rect, UiThemeV2.COL_BAKERY if can_next else UiThemeV2.CREAM_WARM, UiThemeV2.COCOA_DARK if can_next else UiThemeV2.COCOA_SOFT, 10.0, 1.8)
	draw_string(f_bold, Vector2(_asc_next_rect.position.x, _asc_next_rect.position.y + 27.0), ">", HORIZONTAL_ALIGNMENT_CENTER, _asc_next_rect.size.x, 18, UiThemeV2.CREAM_BG if can_next else UiThemeV2.COCOA_SOFT)

	var mid_x: float = _asc_prev_rect.end.x + 12.0
	var mid_w: float = _asc_next_rect.position.x - mid_x - 12.0
	var star_pct: int = int(roundf((float(asc_def.get("star_mult", 1.0)) - 1.0) * 100.0))
	var bonus_tag: String = " · 厨神星+%d%%" % star_pct if star_pct > 0 else ""
	var line1: String = "米其林难度：%s%s（已解锁 0★～%d★）" % [str(asc_def.get("name", "0★ 常规营业")), bonus_tag, max_unl]
	var line2: String = str(asc_def.get("short", "")) + (" · 通关当前星级解锁更高挑战！" if cur_asc == max_unl and max_unl < V2Types.MAX_ASCENSION else "")
	draw_string(f_bold, Vector2(mid_x, _asc_bar_rect.position.y + 23.0), line1, HORIZONTAL_ALIGNMENT_CENTER, mid_w, 15, UiThemeV2.COCOA_DARK)
	draw_string(f_reg, Vector2(mid_x, _asc_bar_rect.position.y + 44.0), line2, HORIZONTAL_ALIGNMENT_CENTER, mid_w, 12, UiThemeV2.COCOA_MID)


func _draw_nav_grid(f_bold: Font, f_reg: Font) -> void:
	var sel_id: String = profile.selected_chef_id if profile != null else "bobo"
	var sel_name: String = catalog.get_chef(sel_id).display_name if catalog != null else "波波"
	var dish_cnt: int = profile.unlocked_dishes.size() if profile != null else 0
	var fus_cnt: int = profile.unlocked_fusions.size() if profile != null else 0
	var tal_lv: int = profile.get_total_talent_levels() if profile != null else 0
	var tal_max: int = profile.get_max_total_talent_levels() if profile != null else 20
	var can_up: bool = _has_affordable_talent()
	var bgm_s: String = "静" if (audio != null and audio.bgm_muted) else "开"
	var sfx_s: String = "静" if (audio != null and audio.sfx_muted) else "开"

	var cards: Array[Dictionary] = [
		{
			"key": "chef",
			"title": "选主厨",
			"sub": "4位风味主厨与初始阵型",
			"badge": "当前：%s" % sel_name,
			"accent": UiThemeV2.COL_BAKERY,
			"highlight": false,
		},
		{
			"key": "codex",
			"title": "配方图鉴",
			"sub": "32道料理 · 12条传说融合",
			"badge": "已发现 %d/32 · %d/12" % [dish_cnt, fus_cnt],
			"accent": UiThemeV2.RARITY_EPIC_BORDER,
			"highlight": false,
		},
		{
			"key": "talents",
			"title": "厨房天赋树",
			"sub": "消耗厨神星永久强化开局",
			"badge": "可升级！" if can_up else "进度 %d/%d 级" % [tal_lv, tal_max],
			"accent": UiThemeV2.RARITY_LEGEND_BORDER,
			"highlight": can_up,
		},
		{
			"key": "settings",
			"title": "厨房设置",
			"sub": "音乐音效调节与存档管理",
			"badge": "音乐%s · 音效%s" % [bgm_s, sfx_s],
			"accent": UiThemeV2.COL_SHIELD,
			"highlight": false,
		},
	]

	for c: Dictionary in cards:
		var k: String = str(c["key"])
		if not _nav_rects.has(k):
			continue
		var rect: Rect2 = _nav_rects[k] as Rect2
		var accent: Color = c["accent"] as Color
		var is_h: bool = (_hovered_nav == k)
		var is_hi: bool = bool(c["highlight"])
		var fill: Color = Color(1.0, 0.982, 0.936, 0.99) if is_h else Color(0.996, 0.968, 0.916, 0.96)
		var border: Color = accent if (is_h or is_hi) else Color(0.66, 0.50, 0.36, 0.58)

		UiThemeV2.draw_rounded_box(self, Rect2(rect.position + Vector2(0.0, 4.0), rect.size), UiThemeV2.SHADOW_SOFT, Color(0, 0, 0, 0), 18.0, 0.0)
		UiThemeV2.draw_rounded_box(self, rect, fill, border, 18.0, 2.4 if (is_h or is_hi) else 1.6)
		# Crisp colored top accent bar for instant visual identity
		UiThemeV2.draw_rounded_box(self, Rect2(rect.position + Vector2(16.0, 4.0), Vector2(rect.size.x - 32.0, 4.5)), Color(accent.r, accent.g, accent.b, 0.85), Color(0, 0, 0, 0), 2.5, 0.0)

		# Vector emblem circle on top-left
		var ic := Vector2(rect.position.x + 48.0, rect.position.y + 52.0)
		draw_circle(ic, 28.0, accent.lightened(0.45))
		draw_arc(ic, 28.0, 0.0, TAU, 24, accent, 2.5, true)
		_draw_nav_icon(k, ic, accent)

		# Title & subtitle
		draw_string(f_bold, Vector2(rect.position.x + 88.0, rect.position.y + 50.0), str(c["title"]), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 102.0, 23, UiThemeV2.COCOA_DARK)
		draw_string(f_reg, Vector2(rect.position.x + 88.0, rect.position.y + 76.0), str(c["sub"]), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 102.0, 13, UiThemeV2.COCOA_MID)

		# Bottom status badge pill
		var badge_r := Rect2(Vector2(rect.position.x + 18.0, rect.end.y - 52.0), Vector2(rect.size.x - 36.0, 34.0))
		var b_bg: Color = accent if is_hi else UiThemeV2.CREAM_BG
		var b_tc: Color = UiThemeV2.COCOA_DARK if (is_hi and accent == UiThemeV2.RARITY_LEGEND_BORDER) else (UiThemeV2.CREAM_BG if is_hi else UiThemeV2.COCOA_DARK)
		UiThemeV2.draw_rounded_box(self, badge_r, b_bg, accent, 14.0, 2.0)
		draw_string(f_bold, Vector2(badge_r.position.x + 6.0, badge_r.position.y + 23.0), str(c["badge"]), HORIZONTAL_ALIGNMENT_CENTER, badge_r.size.x - 12.0, 15, b_tc)


func _draw_nav_icon(key: String, c: Vector2, accent: Color) -> void:
	match key:
		"chef":
			_draw_chef_emblem(c, 20.0, profile.selected_chef_id if profile != null else "bobo", accent)
		"codex":
			var bk := Rect2(c - Vector2(14.0, 15.0), Vector2(28.0, 30.0))
			UiThemeV2.draw_rounded_box(self, bk, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 4.0, 2.0)
			draw_line(Vector2(c.x, bk.position.y + 3.0), Vector2(c.x, bk.end.y - 3.0), UiThemeV2.COCOA_MID, 1.8, true)
			UiThemeV2.draw_star(self, c + Vector2(6.0, -3.0), 6.0, UiThemeV2.COL_CRIT_GOLD, UiThemeV2.COCOA_DARK, true, 1.2)
		"talents":
			UiThemeV2.draw_star(self, c, 16.0, UiThemeV2.COL_CRIT_GOLD, UiThemeV2.COCOA_DARK, true, 2.0)
		"settings":
			UiThemeV2.draw_speaker_icon(self, c, 15.0, UiThemeV2.COCOA_DARK, false)


func _draw_modal_overlay(w: float, h: float, f_bold: Font, f_reg: Font) -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.18, 0.11, 0.07, 0.62), true)
	UiThemeV2.draw_rounded_box(self, Rect2(_modal_card_rect.position + Vector2(0.0, 6.0), _modal_card_rect.size), UiThemeV2.SHADOW_DEEP, Color(0, 0, 0, 0), 22.0, 0.0)
	UiThemeV2.draw_rounded_box(self, _modal_card_rect, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 22.0, 3.5)

	if _modal_mode == "settings":
		var hdr := Rect2(_modal_card_rect.position, Vector2(_modal_card_rect.size.x, 70.0))
		UiThemeV2.draw_rounded_box(self, hdr, UiThemeV2.CREAM_WARM, UiThemeV2.COCOA_DARK, 20.0, 2.5)
		draw_string(f_bold, Vector2(hdr.position.x, hdr.position.y + 45.0), "厨房设置与存档管理", HORIZONTAL_ALIGNMENT_CENTER, hdr.size.x, 24, UiThemeV2.COCOA_DARK)

		var bgm_pct: int = int(roundf((audio.bgm_volume if audio != null else 0.78) * 100.0))
		var sfx_pct: int = int(roundf((audio.sfx_volume if audio != null else 0.90) * 100.0))
		draw_string(f_bold, Vector2(_modal_card_rect.position.x + 186.0, _modal_card_rect.position.y + 104.0), "背景音乐音量：%d%%" % bgm_pct, HORIZONTAL_ALIGNMENT_LEFT, 280.0, 15, UiThemeV2.COCOA_MID)
		draw_string(f_bold, Vector2(_modal_card_rect.position.x + 186.0, _modal_card_rect.position.y + 180.0), "交互与战斗音效：%d%%" % sfx_pct, HORIZONTAL_ALIGNMENT_LEFT, 280.0, 15, UiThemeV2.COCOA_MID)

		draw_line(
			Vector2(_modal_card_rect.position.x + 28.0, _modal_card_rect.position.y + 252.0),
			Vector2(_modal_card_rect.end.x - 28.0, _modal_card_rect.position.y + 252.0),
			UiThemeV2.WOOD_LIGHT, 2.0
		)
		var stats_line: String = "版本 v%s · 累计 %d 局 · 通关 %d 次 · 累计厨神星 %d" % [
			MetaProfile.CURRENT_APP_VERSION,
			profile.total_runs if profile != null else 0,
			profile.total_victories if profile != null else 0,
			profile.total_stars_earned if profile != null else 0,
		]
		draw_string(f_reg, Vector2(_modal_card_rect.position.x + 24.0, _modal_card_rect.position.y + 462.0), stats_line, HORIZONTAL_ALIGNMENT_CENTER, _modal_card_rect.size.x - 48.0, 14, UiThemeV2.COCOA_MID)

	elif _modal_mode == "confirm_new_run":
		var hdr2 := Rect2(_modal_card_rect.position, Vector2(_modal_card_rect.size.x, 66.0))
		UiThemeV2.draw_rounded_box(self, hdr2, UiThemeV2.COL_BAKERY.lightened(0.55), UiThemeV2.COCOA_DARK, 20.0, 2.5)
		draw_string(f_bold, Vector2(hdr2.position.x, hdr2.position.y + 42.0), "开启新一局确认", HORIZONTAL_ALIGNMENT_CENTER, hdr2.size.x, 23, UiThemeV2.COCOA_DARK)

		var sm: Dictionary = profile.get_active_run_summary() if profile != null else {}
		var msg: String = "当前已有进行中的第 %d 关断点存档（剩余 %d 颗红心）。\n开启新营业将会覆盖该断点进度，但永久天赋与图鉴都会保留。" % [
			int(sm.get("stage", 1)),
			int(sm.get("hearts", 5)),
		]
		UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(_modal_card_rect.position.x + 32.0, _modal_card_rect.position.y + 114.0), msg, HORIZONTAL_ALIGNMENT_CENTER, _modal_card_rect.size.x - 64.0, 16, 4, UiThemeV2.COCOA_DARK)

	elif _modal_mode == "confirm_exit":
		var hdr_ex := Rect2(_modal_card_rect.position, Vector2(_modal_card_rect.size.x, 66.0))
		UiThemeV2.draw_rounded_box(self, hdr_ex, UiThemeV2.CREAM_WARM, UiThemeV2.COCOA_DARK, 20.0, 2.5)
		draw_string(f_bold, Vector2(hdr_ex.position.x, hdr_ex.position.y + 42.0), "退出咕嘟便当", HORIZONTAL_ALIGNMENT_CENTER, hdr_ex.size.x, 23, UiThemeV2.COCOA_DARK)
		UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(_modal_card_rect.position.x + 32.0, _modal_card_rect.position.y + 126.0), UiThemeV2.strip_emojis("您的进度与断点已自动保存，确认要退出游戏吗?"), HORIZONTAL_ALIGNMENT_CENTER, _modal_card_rect.size.x - 64.0, 17, 3, UiThemeV2.COCOA_DARK)

	elif _modal_mode == "update_notes":
		var hdr_up := Rect2(_modal_card_rect.position, Vector2(_modal_card_rect.size.x, 68.0))
		UiThemeV2.draw_rounded_box(self, hdr_up, UiThemeV2.RARITY_LEGEND_BORDER, UiThemeV2.COCOA_DARK, 20.0, 2.5)
		draw_string(f_bold, Vector2(hdr_up.position.x, hdr_up.position.y + 43.0), "主厨更新黑板报 · v%s" % MetaProfile.CURRENT_APP_VERSION, HORIZONTAL_ALIGNMENT_CENTER, hdr_up.size.x, 23, UiThemeV2.COCOA_DARK)
		var notes: String = "1. 【第4位主厨·阿椒与猛火铁板格】全新川湘辛香流主厨「阿椒」登场！自带 2 格猛火铁板与必杀「红油爆锅」（2×辛香爆发不消层），老存档无损自动升级！\n2. 【锅气传导热链流水线】多款厨具与传说料理新增方向传导箭头，触发时向箭头格传递暖金热浪推进冷却，可构筑环形加速永动机！\n3. 【7种不占格调味瓶】商店专属位、奇遇与悬赏新增调味瓶，直接拖到料理上撒粉附魔（最多2枚，合成与融合可继承）！\n4. 【5大套餐羁绊 + 食客悬赏订单】凑齐烘焙坊/下午茶/川湘宴/满汉全席/主厨精选激活全局光环；第2～9关完成悬赏赢小费礼盒！\n5. 【视觉手感全面换骨】内嵌绘本字体与纸木微纹理、箔金卡光效、二阶弹簧手感、摆盘撤销与大招漫画 Cut-in 全面实装！"
		UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(_modal_card_rect.position.x + 28.0, _modal_card_rect.position.y + 100.0), notes, HORIZONTAL_ALIGNMENT_LEFT, _modal_card_rect.size.x - 56.0, 14, 20, UiThemeV2.COCOA_DARK)

	elif _modal_mode == "privacy":
		var hdr_pr := Rect2(_modal_card_rect.position, Vector2(_modal_card_rect.size.x, 68.0))
		UiThemeV2.draw_rounded_box(self, hdr_pr, UiThemeV2.COL_SHIELD, UiThemeV2.COCOA_DARK, 20.0, 2.5)
		draw_string(f_bold, Vector2(hdr_pr.position.x, hdr_pr.position.y + 43.0), "隐私政策与离线单机声明", HORIZONTAL_ALIGNMENT_CENTER, hdr_pr.size.x, 22, UiThemeV2.CREAM_BG)
		var ptxt: String = "《咕嘟便当》是一款纯本地单机独立游戏：\n• 不申请定位、通讯录、相机、麦克风及外部存储等任何敏感权限；\n• 不收集、不上传、也不向任何第三方共享您的个人身份信息或设备识别码；\n• 所有游戏进度、图鉴、天赋与设置仅保存在您设备本地的应用私有沙盒中，您可随时在「厨房设置」内一键重置清空。"
		UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(_modal_card_rect.position.x + 28.0, _modal_card_rect.position.y + 106.0), ptxt, HORIZONTAL_ALIGNMENT_LEFT, _modal_card_rect.size.x - 56.0, 15, 16, UiThemeV2.COCOA_DARK)
