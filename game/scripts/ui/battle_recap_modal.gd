class_name BattleRecapModal
extends Control

signal continue_prep_requested()
signal event_select_requested()
signal relic_chosen(relic_id: String)
signal enter_endless_requested()
signal restart_run_requested(chef_id: String)
signal return_lobby_requested()

enum ModalView {
	HIDDEN = 0,
	RECAP = 1,
	RELIC_SELECT = 2,
	VICTORY = 3,
	GAME_OVER = 4,
}

var current_view: int = ModalView.HIDDEN
var run_state: RunStateV2 = null
var battle_result: V2Types.BattleResult = null
var commit_info: Dictionary = {}
var _sorted_stats: Array[V2Types.ItemBattleStat] = []
var _newly_fused: Array[V2Types.DishInstance] = []
var _cleared_stage: int = 1
var _selected_restart_chef: String = "bobo"
var _star_reward_info: Dictionary = {}

var _anim_time: float = 0.0
var _open_progress: float = 0.0
var _hovered_relic_idx: int = -1

# Cached interactive rects (relative to this Control)
var _card_rect: Rect2 = Rect2()
var _relic_rects: Array[Rect2] = []
var _chef_pill_rects: Dictionary = {} # chef_id -> Rect2

var _primary_btn: Button = null
var _secondary_btn: Button = null


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiThemeV2.get_theme()
	_build_buttons()


func _build_buttons() -> void:
	_primary_btn = Button.new()
	_primary_btn.focus_mode = Control.FOCUS_NONE
	_primary_btn.add_theme_font_size_override("font_size", 20)
	_primary_btn.pressed.connect(_on_primary_pressed)
	add_child(_primary_btn)

	_secondary_btn = Button.new()
	_secondary_btn.focus_mode = Control.FOCUS_NONE
	_secondary_btn.add_theme_font_size_override("font_size", 17)
	_secondary_btn.pressed.connect(_on_secondary_pressed)
	add_child(_secondary_btn)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_modal()


func open_battle_recap(
	p_run_state: RunStateV2,
	p_result: V2Types.BattleResult,
	p_commit_info: Dictionary,
	p_cleared_stage: int
) -> void:
	run_state = p_run_state
	battle_result = p_result
	commit_info = p_commit_info
	_cleared_stage = p_cleared_stage
	_selected_restart_chef = run_state.chef_id if run_state != null else "bobo"
	_open_progress = 0.0
	_hovered_relic_idx = -1

	_newly_fused.clear()
	var raw_fused: Variant = commit_info.get("newly_fused", [])
	if raw_fused is Array:
		for item: Variant in (raw_fused as Array):
			var inst: V2Types.DishInstance = item as V2Types.DishInstance
			if inst != null:
				_newly_fused.append(inst)

	_sorted_stats.clear()
	if battle_result != null:
		for st: V2Types.ItemBattleStat in battle_result.item_stats:
			_sorted_stats.append(st)
		_sorted_stats.sort_custom(_sort_stat_contrib)

	current_view = ModalView.RECAP
	visible = true
	_layout_modal()
	_refresh_buttons()
	queue_redraw()


func open_relic_select(p_run_state: RunStateV2) -> void:
	run_state = p_run_state
	_open_progress = 0.0
	_hovered_relic_idx = -1
	current_view = ModalView.RELIC_SELECT
	visible = true
	_layout_modal()
	_refresh_buttons()
	queue_redraw()


func open_victory_summary(p_run_state: RunStateV2) -> void:
	run_state = p_run_state
	_selected_restart_chef = run_state.chef_id if run_state != null else "bobo"
	_open_progress = 0.0
	current_view = ModalView.VICTORY
	visible = true
	_layout_modal()
	_refresh_buttons()
	queue_redraw()


func open_game_over_summary(p_run_state: RunStateV2) -> void:
	run_state = p_run_state
	_selected_restart_chef = run_state.chef_id if run_state != null else "bobo"
	_open_progress = 0.0
	current_view = ModalView.GAME_OVER
	visible = true
	_layout_modal()
	_refresh_buttons()
	queue_redraw()


func set_star_reward_info(info: Dictionary) -> void:
	_star_reward_info = info.duplicate(true)
	queue_redraw()


func close_modal() -> void:
	current_view = ModalView.HIDDEN
	visible = false


func _layout_modal() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	var card_w: float = minf(644.0, w - 36.0)
	var card_h: float = 930.0
	if current_view == ModalView.RELIC_SELECT:
		card_h = 680.0
	elif current_view == ModalView.VICTORY or current_view == ModalView.GAME_OVER:
		card_h = 720.0
	elif _newly_fused.is_empty():
		card_h = 770.0
	card_h = minf(card_h, h - 76.0)
	_card_rect = Rect2(Vector2((w - card_w) * 0.5, (h - card_h) * 0.5), Vector2(card_w, card_h))

	# Layout Relic Cards if in RELIC_SELECT
	_relic_rects.clear()
	if current_view == ModalView.RELIC_SELECT:
		var r_top: float = _card_rect.position.y + 116.0
		var r_h: float = 152.0
		var r_gap: float = 16.0
		for i: int in range(3):
			_relic_rects.append(Rect2(Vector2(_card_rect.position.x + 26.0, r_top + float(i) * (r_h + r_gap)), Vector2(card_w - 52.0, r_h)))

	# Layout Chef Selector Pills ONLY for GAME_OVER (VICTORY has Endless/Lobby buttons, no restart!)
	_chef_pill_rects.clear()
	if current_view == ModalView.GAME_OVER:
		var c_ids: Array[String] = ["bobo", "lulu", "afu", "ajiao"]
		var pill_gap: float = 8.0
		var pill_w: float = (card_w - 56.0 - pill_gap * float(c_ids.size() - 1)) / float(c_ids.size())
		var py: float = _card_rect.end.y - 160.0
		for i: int in range(c_ids.size()):
			_chef_pill_rects[c_ids[i]] = Rect2(Vector2(_card_rect.position.x + 28.0 + float(i) * (pill_w + pill_gap), py), Vector2(pill_w, 46.0))

	# Layout Bottom CTA Buttons
	var btn_y: float = _card_rect.end.y - 78.0
	var btn_h: float = 54.0
	if current_view == ModalView.VICTORY or current_view == ModalView.GAME_OVER:
		var half_w: float = (card_w - 68.0) * 0.5
		var primary_extra: float = 34.0 if current_view == ModalView.VICTORY else 16.0
		if _primary_btn != null:
			_primary_btn.position = Vector2(_card_rect.position.x + 28.0, btn_y)
			_primary_btn.size = Vector2(half_w + primary_extra, btn_h)
		if _secondary_btn != null:
			_secondary_btn.position = Vector2(_card_rect.position.x + 28.0 + half_w + primary_extra + 12.0, btn_y)
			_secondary_btn.size = Vector2(half_w - primary_extra, btn_h)
	else:
		if _primary_btn != null:
			_primary_btn.position = Vector2(_card_rect.position.x + 28.0, btn_y)
			_primary_btn.size = Vector2(card_w - 56.0, btn_h)
		if _secondary_btn != null:
			_secondary_btn.visible = false


func _refresh_buttons() -> void:
	if _primary_btn == null or _secondary_btn == null:
		return
	match current_view:
		ModalView.RECAP:
			_primary_btn.visible = true
			_secondary_btn.visible = false
			if run_state != null and run_state.phase == RunStateV2.Phase.RELIC_SELECT:
				_primary_btn.text = "下一步：挑选主厨秘技 (3选1)"
				UiThemeV2.style_action_button(_primary_btn, UiThemeV2.RARITY_EPIC_BORDER, UiThemeV2.RARITY_EPIC_BORDER.lightened(0.1), UiThemeV2.CREAM_BG)
			elif run_state != null and run_state.phase == RunStateV2.Phase.EVENT_SELECT:
				_primary_btn.text = "下一步：触发厨房奇遇 (3选1)"
				UiThemeV2.style_action_button(_primary_btn, UiThemeV2.COL_FORTUNE, UiThemeV2.COL_FORTUNE.lightened(0.1), UiThemeV2.COCOA_DARK)
			elif run_state != null and run_state.phase == RunStateV2.Phase.VICTORY:
				_primary_btn.text = "进入十关厨王荣耀结算!"
				UiThemeV2.style_action_button(_primary_btn, UiThemeV2.RARITY_LEGEND_BORDER, UiThemeV2.RARITY_LEGEND_GLOW, UiThemeV2.COCOA_DARK)
			elif run_state != null and run_state.phase == RunStateV2.Phase.GAME_OVER:
				_primary_btn.text = "查看本局营业结算"
				UiThemeV2.style_action_button(_primary_btn, UiThemeV2.COL_DANGER, UiThemeV2.COL_DANGER.lightened(0.08), UiThemeV2.CREAM_BG)
			else:
				var won: bool = bool(commit_info.get("won", false))
				var next_st: int = run_state.stage if run_state != null else (_cleared_stage + 1)
				_primary_btn.text = "继续备战 · 前往第%d关" % next_st if won else "领安慰金重整背包 · 再战第%d关" % next_st
				var col: Color = UiThemeV2.COL_SUCCESS if won else UiThemeV2.COL_BAKERY
				UiThemeV2.style_action_button(_primary_btn, col, col.lightened(0.08), UiThemeV2.CREAM_BG)
		ModalView.RELIC_SELECT:
			_primary_btn.visible = false
			_secondary_btn.visible = false
		ModalView.VICTORY:
			_primary_btn.visible = true
			_secondary_btn.visible = true
			_primary_btn.text = "挑战无尽模式 (+2红心+秘技)"
			_secondary_btn.text = "返回大厅"
			UiThemeV2.style_action_button(_primary_btn, UiThemeV2.RARITY_LEGEND_BORDER, UiThemeV2.RARITY_LEGEND_GLOW, UiThemeV2.COCOA_DARK)
			UiThemeV2.style_action_button(_secondary_btn, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)
		ModalView.GAME_OVER:
			_primary_btn.visible = true
			_secondary_btn.visible = true
			_primary_btn.text = "重振旗鼓！开启新一局"
			_secondary_btn.text = "返回大厅"
			UiThemeV2.style_action_button(_primary_btn, UiThemeV2.COL_BAKERY, UiThemeV2.COL_BAKERY.lightened(0.08), UiThemeV2.CREAM_BG)
			UiThemeV2.style_action_button(_secondary_btn, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)
		_:
			_primary_btn.visible = false
			_secondary_btn.visible = false


func _on_primary_pressed() -> void:
	match current_view:
		ModalView.RECAP:
			if run_state != null and run_state.phase == RunStateV2.Phase.RELIC_SELECT:
				open_relic_select(run_state)
			elif run_state != null and run_state.phase == RunStateV2.Phase.EVENT_SELECT:
				close_modal()
				event_select_requested.emit()
			elif run_state != null and run_state.phase == RunStateV2.Phase.VICTORY:
				open_victory_summary(run_state)
			elif run_state != null and run_state.phase == RunStateV2.Phase.GAME_OVER:
				open_game_over_summary(run_state)
			else:
				close_modal()
				continue_prep_requested.emit()
		ModalView.VICTORY:
			enter_endless_requested.emit()
		ModalView.GAME_OVER:
			close_modal()
			restart_run_requested.emit(_selected_restart_chef)


func _on_secondary_pressed() -> void:
	if current_view == ModalView.VICTORY or current_view == ModalView.GAME_OVER:
		close_modal()
		return_lobby_requested.emit()


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if current_view == ModalView.RELIC_SELECT and run_state != null:
		if event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			var new_h: int = -1
			for i: int in range(mini(_relic_rects.size(), run_state.pending_relic_choices.size())):
				if _relic_rects[i].has_point(mm.position):
					new_h = i
					break
			if new_h != _hovered_relic_idx:
				_hovered_relic_idx = new_h
				queue_redraw()
		elif event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				for i: int in range(mini(_relic_rects.size(), run_state.pending_relic_choices.size())):
					if _relic_rects[i].has_point(mb.position):
						var rid: String = run_state.pending_relic_choices[i]
						close_modal()
						relic_chosen.emit(rid)
						accept_event()
						return
	elif current_view == ModalView.GAME_OVER:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				for cid_key: Variant in _chef_pill_rects.keys():
					var rect: Rect2 = _chef_pill_rects[cid_key] as Rect2
					if rect.has_point(mb.position):
						_selected_restart_chef = str(cid_key)
						queue_redraw()
						accept_event()
						return


func _process(delta: float) -> void:
	if not visible:
		return
	_anim_time += delta
	_open_progress = minf(1.0, _open_progress + delta * 2.8)
	queue_redraw()


static func _contrib_score(st: V2Types.ItemBattleStat) -> float:
	return st.total_damage + st.total_shield * 1.4 + float(st.total_gold) * 28.0


static func _sort_stat_contrib(a: V2Types.ItemBattleStat, b: V2Types.ItemBattleStat) -> bool:
	return _contrib_score(a) > _contrib_score(b)


# --- Modal Rendering ---

func _draw() -> void:
	if not visible or current_view == ModalView.HIDDEN:
		return

	# Dimmed storybook backdrop
	var bg_alpha: float = 0.64 * clampf(_open_progress * 1.5, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.09, 0.06, bg_alpha), true)

	# Smooth subtle pop-in scale for the modal panel
	var ease_p: float = 1.0 - pow(1.0 - clampf(_open_progress, 0.0, 1.0), 3.0)
	var sc: float = lerpf(0.92, 1.0, ease_p)
	var center: Vector2 = _card_rect.get_center()
	draw_set_transform(center - center * sc, 0.0, Vector2(sc, sc))

	# Outer warm cocoa shadow & wooden storybook modal frame
	var sh_rect := Rect2(_card_rect.position + Vector2(0.0, 8.0), _card_rect.size)
	UiThemeV2.draw_rounded_box(self, sh_rect, Color(0.12, 0.06, 0.04, 0.38), Color(0, 0, 0, 0), 26.0, 0.0)
	UiThemeV2.draw_rounded_box(self, _card_rect, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 24.0, 3.5)
	var inner_trim := _card_rect.grow(-8.0)
	UiThemeV2.draw_rounded_box(self, inner_trim, Color(0.996, 0.962, 0.905, 0.95), UiThemeV2.WOOD_MID, 18.0, 1.8)

	match current_view:
		ModalView.RECAP:
			_draw_recap_view(ease_p)
		ModalView.RELIC_SELECT:
			_draw_relic_select_view()
		ModalView.VICTORY:
			_draw_end_summary_view(true)
		ModalView.GAME_OVER:
			_draw_end_summary_view(false)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_recap_view(ease_p: float) -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_reg: Font = UiThemeV2.get_font_regular()
	var x0: float = _card_rect.position.x + 24.0
	var cw: float = _card_rect.size.x - 48.0
	var y: float = _card_rect.position.y + 22.0

	var won: bool = bool(commit_info.get("won", false))
	var reward_g: int = int(commit_info.get("reward_gold", 0))
	var interest_g: int = int(commit_info.get("interest_gold", 0))
	var battle_g: int = int(commit_info.get("battle_gold", 0))
	var heart_lost: bool = bool(commit_info.get("heart_lost", false))
	var hearts_left: int = int(commit_info.get("hearts_left", run_state.hearts if run_state != null else 5))
	var max_h: int = run_state.max_hearts if run_state != null else V2Types.MAX_HEARTS

	# 1. Outcome Banner
	var ban_r := Rect2(Vector2(x0, y), Vector2(cw, 66.0))
	var ban_bg: Color = UiThemeV2.COL_SUCCESS if won else UiThemeV2.COL_DANGER
	var ban_rim: Color = UiThemeV2.COL_CRIT_GOLD if won else UiThemeV2.COCOA_DARK
	UiThemeV2.draw_rounded_box(self, ban_r, ban_bg, ban_rim, 16.0, 2.8)
	var title_txt: String = "第%d关大胜利！食客幸福爆表" % _cleared_stage if won else "第%d关惜败 · 扣除 1 颗口碑红心" % _cleared_stage
	UiThemeV2.draw_outlined_text(self, f_bold, Vector2(ban_r.position.x, ban_r.position.y + 34.0), title_txt, HORIZONTAL_ALIGNMENT_CENTER, ban_r.size.x, 24, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 4)

	var dur_s: float = battle_result.duration if battle_result != null else 0.0
	var combo_s: int = battle_result.max_combo if battle_result != null else 0
	var crits_s: int = battle_result.total_crits if battle_result != null else 0
	var sub_txt: String = "耗时 %.1fs · 最高 %d 连击 · 暴击 %d 次" % [dur_s, combo_s, crits_s]
	draw_string(f_bold, Vector2(ban_r.position.x, ban_r.position.y + 56.0), sub_txt, HORIZONTAL_ALIGNMENT_CENTER, ban_r.size.x, 13, Color(1.0, 0.96, 0.86, 0.95))
	y += 76.0

	# 2. 5-Heart Reputation Feedback + Gold Income Breakdown Strip
	var strip_r := Rect2(Vector2(x0, y), Vector2(cw, 58.0))
	UiThemeV2.draw_rounded_box(self, strip_r, UiThemeV2.CREAM_CARD, UiThemeV2.WOOD_DARK, 14.0, 2.0)

	# Left half: 5 Hearts visual feedback
	var hx0: float = strip_r.position.x + 26.0
	var hy: float = strip_r.position.y + 22.0
	for i: int in range(max_h):
		var filled: bool = (i < hearts_left)
		var is_just_lost: bool = (heart_lost and i == hearts_left)
		var h_col: Color = Color(0.92, 0.25, 0.30, 1.0) if filled else Color(0.80, 0.72, 0.64, 0.55)
		var h_sz: float = 21.0
		if is_just_lost:
			var pulse: float = 0.5 + 0.5 * sin(_anim_time * 10.0)
			h_col = Color(0.96, 0.24, 0.22, 0.35 + 0.45 * pulse)
			h_sz = 23.0 + pulse * 3.0
		UiThemeV2.draw_heart(self, Vector2(hx0 + float(i) * 32.0, hy), h_sz, h_col, UiThemeV2.COCOA_DARK, filled or is_just_lost)
		if is_just_lost:
			var cx: float = hx0 + float(i) * 32.0
			draw_line(Vector2(cx - 7.0, hy - 7.0), Vector2(cx + 7.0, hy + 7.0), UiThemeV2.COCOA_DARK, 2.4, true)
			draw_line(Vector2(cx + 7.0, hy - 7.0), Vector2(cx - 7.0, hy + 7.0), UiThemeV2.COCOA_DARK, 2.4, true)

	var h_note: String = "剩余 %d/%d 颗口碑红心" % [hearts_left, max_h]
	if heart_lost and hearts_left > 0:
		h_note = "已扣 1 心！获安慰金续调阵型"
	elif heart_lost and hearts_left <= 0:
		h_note = "口碑红心已归零"
	draw_string(f_bold, Vector2(strip_r.position.x + 12.0, strip_r.position.y + 49.0), h_note, HORIZONTAL_ALIGNMENT_LEFT, 220.0, 12, UiThemeV2.COL_DANGER if heart_lost else UiThemeV2.COCOA_MID)

	# Right half: Gold Breakdown
	var gx: float = strip_r.position.x + 236.0
	var gw: float = strip_r.size.x - 248.0
	var g_box := Rect2(Vector2(gx, strip_r.position.y + 8.0), Vector2(gw, 42.0))
	UiThemeV2.draw_rounded_box(self, g_box, Color(1.0, 0.965, 0.855, 0.98), UiThemeV2.COL_FORTUNE.darkened(0.15), 11.0, 1.6)
	UiThemeV2.draw_status_icon(self, "gold", Vector2(g_box.position.x + 20.0, g_box.get_center().y), 11.0)
	var total_g: int = reward_g + battle_g
	var base_g: int = maxi(0, reward_g - interest_g)
	var g_line: String = "+%d 金  (%s%d · 息+%d · 战+%d)" % [
		total_g,
		"赏金" if won else "安慰",
		base_g,
		interest_g,
		battle_g,
	]
	draw_string(f_bold, Vector2(g_box.position.x + 36.0, g_box.position.y + 26.5), g_line, HORIZONTAL_ALIGNMENT_LEFT, g_box.size.x - 42.0, 13, UiThemeV2.COCOA_DARK)
	y += 68.0

	# 2b. Customer Bounty Order Result Strip (Stage 2-9)
	var raw_bounty: Variant = commit_info.get("bounty_result", {})
	if raw_bounty is Dictionary and bool((raw_bounty as Dictionary).get("had_bounty", false)):
		var br: Dictionary = raw_bounty as Dictionary
		var b_done: bool = bool(br.get("completed", false))
		var b_rect := Rect2(Vector2(x0, y), Vector2(cw, 36.0))
		var b_bg: Color = Color(0.92, 0.985, 0.91, 0.98) if b_done else Color(0.96, 0.93, 0.88, 0.92)
		var b_rim: Color = UiThemeV2.COL_SUCCESS if b_done else UiThemeV2.WOOD_MID
		UiThemeV2.draw_rounded_box(self, b_rect, b_bg, b_rim, 11.0, 1.8)
		var b_txt: String = "悬赏达成！【%s】→ %s" % [str(br.get("title", "")), str(br.get("reward_text", ""))] if b_done else "本关悬赏【%s】未达成（%s）" % [str(br.get("title", "")), str(br.get("desc", ""))]
		draw_string(f_bold, Vector2(b_rect.position.x + 12.0, b_rect.position.y + 23.0), b_txt, HORIZONTAL_ALIGNMENT_CENTER, b_rect.size.x - 24.0, 13, UiThemeV2.COL_SUCCESS.darkened(0.22) if b_done else UiThemeV2.COCOA_MID)
		y += 44.0

	# 3. Post-Battle Legendary Fusion Reveal Showcase (if any forged!)
	if not _newly_fused.is_empty():
		var f_h: float = 148.0
		var f_box := Rect2(Vector2(x0, y), Vector2(cw, f_h))
		var g_pulse: float = 0.65 + 0.35 * sin(_anim_time * 4.8)
		UiThemeV2.draw_rounded_box(self, f_box.grow(2.5), Color(1.0, 0.85, 0.24, 0.26 * g_pulse), UiThemeV2.RARITY_LEGEND_GLOW, 18.0, 2.6)
		UiThemeV2.draw_rounded_box(self, f_box, UiThemeV2.RARITY_LEGEND_BG, UiThemeV2.RARITY_LEGEND_BORDER, 16.0, 2.6)

		var f_hdr: String = "传说融合进化揭晓！新增 %d 道传说大料理" % _newly_fused.size()
		UiThemeV2.draw_sparkle(self, Vector2(f_box.position.x + 22.0, f_box.position.y + 20.0), 8.0, UiThemeV2.RARITY_LEGEND_BORDER)
		UiThemeV2.draw_sparkle(self, Vector2(f_box.end.x - 22.0, f_box.position.y + 20.0), 8.0, UiThemeV2.RARITY_LEGEND_BORDER)
		draw_string(f_bold, Vector2(f_box.position.x, f_box.position.y + 26.0), f_hdr, HORIZONTAL_ALIGNMENT_CENTER, f_box.size.x, 16, Color(0.48, 0.26, 0.04, 1.0))

		var show_cnt: int = mini(2, _newly_fused.size())
		var slot_w: float = (cw - 24.0 - float(show_cnt - 1) * 12.0) / float(show_cnt)
		for idx: int in range(show_cnt):
			var fused: V2Types.DishInstance = _newly_fused[idx]
			var fdef: V2Types.DishDef = run_state.catalog.get_dish(fused.dish_id) if run_state != null else null
			if fdef == null:
				continue
			var sr := Rect2(Vector2(x0 + 12.0 + float(idx) * (slot_w + 12.0), y + 36.0), Vector2(slot_w, 102.0))
			UiThemeV2.draw_rounded_box(self, sr, Color(1.0, 0.985, 0.925, 0.96), UiThemeV2.RARITY_LEGEND_BORDER, 12.0, 1.8)
			_draw_fusion_reveal_card(sr, fused, fdef, ease_p)

		y += f_h + 12.0

	# 4. Per-Dish MVP DPS / Shield / Gold Contribution Leaderboard
	var board_bottom: float = _card_rect.end.y - 92.0
	var lb_h: float = maxf(210.0, board_bottom - y)
	var lb_rect := Rect2(Vector2(x0, y), Vector2(cw, lb_h))
	UiThemeV2.draw_rounded_box(self, lb_rect, Color(1.0, 0.976, 0.935, 0.96), UiThemeV2.WOOD_DARK, 16.0, 2.0)
	draw_string(f_bold, Vector2(lb_rect.position.x + 14.0, lb_rect.position.y + 24.0), "本场料理 MVP 贡献复盘榜（美味伤害 / 护盾 / 掉金）", HORIZONTAL_ALIGNMENT_LEFT, lb_rect.size.x - 28.0, 15, UiThemeV2.COCOA_DARK)

	if _sorted_stats.is_empty():
		draw_string(f_reg, Vector2(lb_rect.position.x, lb_rect.get_center().y), "本场暂无料理出手数据", HORIZONTAL_ALIGNMENT_CENTER, lb_rect.size.x, 14, UiThemeV2.COCOA_SOFT)
		return

	var max_contrib: float = maxf(1.0, _contrib_score(_sorted_stats[0]))
	var avail_rows_h: float = lb_h - 40.0
	var max_rows: int = clampi(int(floorf(avail_rows_h / 56.0)), 3, 7)
	var display_cnt: int = mini(max_rows, _sorted_stats.size())
	var row_h: float = minf(60.0, (avail_rows_h - float(display_cnt - 1) * 6.0) / float(maxi(1, display_cnt)))

	for idx: int in range(display_cnt):
		var st: V2Types.ItemBattleStat = _sorted_stats[idx]
		var def: V2Types.DishDef = run_state.catalog.get_dish(st.dish_id) if run_state != null else null
		var ry: float = lb_rect.position.y + 34.0 + float(idx) * (row_h + 6.0)
		var rr := Rect2(Vector2(lb_rect.position.x + 10.0, ry), Vector2(lb_rect.size.x - 20.0, row_h))
		var is_mvp: bool = (idx == 0)
		var row_bg: Color = Color(1.0, 0.955, 0.820, 0.96) if is_mvp else Color(0.985, 0.945, 0.885, 0.92)
		var row_rim: Color = UiThemeV2.RARITY_LEGEND_BORDER if is_mvp else UiThemeV2.WOOD_LIGHT
		UiThemeV2.draw_rounded_box(self, rr, row_bg, row_rim, 11.0, 2.2 if is_mvp else 1.4)

		# Rank badge / MVP Crown
		var rank_c := Vector2(rr.position.x + 24.0, rr.get_center().y)
		if is_mvp:
			_draw_mvp_crown(rank_c - Vector2(0.0, 8.0), 12.0)
			draw_string(f_bold, Vector2(rr.position.x + 4.0, rr.end.y - 8.0), "MVP", HORIZONTAL_ALIGNMENT_CENTER, 40.0, 11, UiThemeV2.COL_CRIT_RED)
		else:
			draw_circle(rank_c, 12.0, UiThemeV2.WOOD_LIGHT)
			draw_string(f_bold, Vector2(rank_c.x - 12.0, rank_c.y + 5.0), "#%d" % (idx + 1), HORIZONTAL_ALIGNMENT_CENTER, 24.0, 12, UiThemeV2.COCOA_DARK)

		# Dish Thumbnail (dual-sprite if fusion)
		var icon_c := Vector2(rr.position.x + 68.0, rr.get_center().y)
		_draw_mini_dish_icon(icon_c, def, 38.0)

		# Name + Star + Bars
		var bar_x: float = rr.position.x + 96.0
		var bar_w: float = rr.size.x - 266.0
		var dname: String = def.display_name if def != null else st.dish_id
		var title_line: String = "%s (%d星)" % [dname, st.star]
		if def != null and def.is_fusion:
			title_line = "[传说] " + title_line
		draw_string(f_bold, Vector2(bar_x, rr.position.y + 20.0), title_line, HORIZONTAL_ALIGNMENT_LEFT, bar_w + 20.0, 13, UiThemeV2.COCOA_DARK)

		# Contribution Progress Bar (segmented: Damage orange + Shield blue + Gold yellow)
		var track_r := Rect2(Vector2(bar_x, rr.position.y + 29.0), Vector2(maxf(80.0, bar_w), 15.0))
		UiThemeV2.draw_rounded_box(self, track_r, Color(0.86, 0.78, 0.68, 0.75), UiThemeV2.WOOD_MID, 7.0, 1.2)
		var total_w: float = (track_r.size.x - 4.0) * clampf(_contrib_score(st) / max_contrib, 0.03, 1.0) * ease_p
		var c_tot: float = maxf(0.01, _contrib_score(st))
		var w_dmg: float = total_w * (st.total_damage / c_tot)
		var w_shd: float = total_w * ((st.total_shield * 1.4) / c_tot)
		var w_gld: float = maxf(0.0, total_w - w_dmg - w_shd)
		var cur_x: float = track_r.position.x + 2.0
		if w_dmg > 1.0:
			draw_rect(Rect2(Vector2(cur_x, track_r.position.y + 2.0), Vector2(w_dmg, track_r.size.y - 4.0)), UiThemeV2.COL_BAKERY, true)
			cur_x += w_dmg
		if w_shd > 1.0:
			draw_rect(Rect2(Vector2(cur_x, track_r.position.y + 2.0), Vector2(w_shd, track_r.size.y - 4.0)), UiThemeV2.COL_SHIELD, true)
			cur_x += w_shd
		if w_gld > 1.0:
			draw_rect(Rect2(Vector2(cur_x, track_r.position.y + 2.0), Vector2(w_gld, track_r.size.y - 4.0)), UiThemeV2.COL_FORTUNE, true)

		# Right Metrics Column
		var m_x: float = rr.end.x - 162.0
		var m_parts: Array[String] = []
		if st.total_damage >= 1.0:
			m_parts.append("伤%d" % int(roundf(st.total_damage)))
		if st.total_shield >= 1.0:
			m_parts.append("盾%d" % int(roundf(st.total_shield)))
		if st.total_gold > 0:
			m_parts.append("+%d金" % st.total_gold)
		if m_parts.is_empty():
			m_parts.append("辅助触发")
		draw_string(f_bold, Vector2(m_x, rr.position.y + 22.0), " · ".join(m_parts), HORIZONTAL_ALIGNMENT_RIGHT, 152.0, 13, UiThemeV2.COCOA_DARK)
		var stat_sub: String = "触发%d次 · 暴击%d" % [st.triggers, st.crits]
		if st.stamina_stalls > 0:
			stat_sub += " · 缺火%d" % st.stamina_stalls
		draw_string(f_reg, Vector2(m_x, rr.position.y + 42.0), stat_sub, HORIZONTAL_ALIGNMENT_RIGHT, 152.0, 11, UiThemeV2.COCOA_MID)


func _draw_fusion_reveal_card(sr: Rect2, fused: V2Types.DishInstance, fdef: V2Types.DishDef, ease_p: float) -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_reg: Font = UiThemeV2.get_font_regular()
	var cy: float = sr.position.y + 38.0

	var tex_a: Texture2D = UiThemeV2.load_texture_cached("res://assets/sprites/dishes/%s.png" % fdef.fusion_a)
	var tex_b: Texture2D = UiThemeV2.load_texture_cached("res://assets/sprites/dishes/%s.png" % fdef.fusion_b)

	var clean_desc: String = UiThemeV2.strip_emojis(fdef.description).replace("【传说融合】", "").strip_edges()
	if sr.size.x >= 420.0:
		# Wide single-fusion cinematic layout: [A] + [B]  ==>  [LEGENDARY FUSED] + Name & Desc
		if tex_a != null:
			draw_texture_rect(tex_a, Rect2(Vector2(sr.position.x + 18.0, cy - 22.0), Vector2(44.0, 44.0)), false, Color.WHITE)
		draw_string(f_bold, Vector2(sr.position.x + 64.0, cy + 7.0), "+", HORIZONTAL_ALIGNMENT_CENTER, 20.0, 20, UiThemeV2.COL_BAKERY)
		if tex_b != null:
			draw_texture_rect(tex_b, Rect2(Vector2(sr.position.x + 86.0, cy - 22.0), Vector2(44.0, 44.0)), false, Color.WHITE)
		draw_string(f_bold, Vector2(sr.position.x + 134.0, cy + 7.0), ">>", HORIZONTAL_ALIGNMENT_CENTER, 30.0, 18, UiThemeV2.RARITY_LEGEND_BORDER)

		var glow_r: float = 28.0 + 4.0 * sin(_anim_time * 6.0)
		var res_c := Vector2(sr.position.x + 196.0, cy)
		draw_circle(res_c, glow_r * ease_p, Color(1.0, 0.88, 0.34, 0.45))
		_draw_mini_dish_icon(res_c, fdef, 52.0)

		var tx: float = sr.position.x + 236.0
		var tw: float = sr.end.x - tx - 12.0
		draw_string(f_bold, Vector2(tx, sr.position.y + 28.0), "【传说】%s (%d星)" % [fdef.display_name, fused.star], HORIZONTAL_ALIGNMENT_LEFT, tw, 16, UiThemeV2.COCOA_DARK)
		UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(tx, sr.position.y + 49.0), clean_desc, HORIZONTAL_ALIGNMENT_LEFT, tw, 12, 2, UiThemeV2.COCOA_MID)
		draw_string(f_bold, Vector2(sr.position.x + 16.0, sr.end.y - 8.0), "已自动继承最高星级与永久成长并落位便当盘！", HORIZONTAL_ALIGNMENT_LEFT, sr.size.x - 32.0, 11, UiThemeV2.COL_BAKERY.darkened(0.12))
	else:
		# Compact dual-fusion card layout (2 fusions side-by-side)
		var res_c := Vector2(sr.position.x + 34.0, sr.get_center().y)
		draw_circle(res_c, 25.0, Color(1.0, 0.88, 0.34, 0.42))
		_draw_mini_dish_icon(res_c, fdef, 44.0)
		var tx: float = sr.position.x + 66.0
		var tw: float = sr.end.x - tx - 8.0
		draw_string(f_bold, Vector2(tx, sr.position.y + 24.0), "%s(%d星)" % [fdef.display_name, fused.star], HORIZONTAL_ALIGNMENT_LEFT, tw, 14, UiThemeV2.COCOA_DARK)
		UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(tx, sr.position.y + 44.0), clean_desc, HORIZONTAL_ALIGNMENT_LEFT, tw, 11, 2, UiThemeV2.COCOA_MID)
		draw_string(f_bold, Vector2(tx, sr.end.y - 10.0), "已自动落位便当盘", HORIZONTAL_ALIGNMENT_LEFT, tw, 11, UiThemeV2.COL_BAKERY)


func _draw_relic_select_view() -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_reg: Font = UiThemeV2.get_font_regular()
	if run_state == null:
		return

	var x0: float = _card_rect.position.x + 26.0
	var cw: float = _card_rect.size.x - 52.0
	var y0: float = _card_rect.position.y + 24.0

	var hdr_r := Rect2(Vector2(x0, y0), Vector2(cw, 74.0))
	UiThemeV2.draw_rounded_box(self, hdr_r, UiThemeV2.RARITY_EPIC_BORDER, UiThemeV2.COL_CRIT_GOLD, 16.0, 2.8)
	UiThemeV2.draw_outlined_text(self, f_bold, Vector2(hdr_r.position.x, hdr_r.position.y + 38.0), "主厨秘技 3 选 1", HORIZONTAL_ALIGNMENT_CENTER, cw, 26, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 4)
	draw_string(f_bold, Vector2(hdr_r.position.x, hdr_r.position.y + 62.0), "点击任意秘技卡永久生效，助力挑战更高关卡！", HORIZONTAL_ALIGNMENT_CENTER, cw, 13, Color(1.0, 0.95, 0.85, 0.95))

	for i: int in range(mini(_relic_rects.size(), run_state.pending_relic_choices.size())):
		var rid: String = run_state.pending_relic_choices[i]
		var rdef: V2Types.RelicDef = run_state.catalog.get_relic(rid)
		if rdef == null:
			continue
		var rr: Rect2 = _relic_rects[i]
		var is_h: bool = (i == _hovered_relic_idx)
		var bg: Color = UiThemeV2.get_rarity_bg(rdef.rarity)
		var rim: Color = UiThemeV2.COL_CRIT_GOLD if is_h else UiThemeV2.get_rarity_border(rdef.rarity)
		if is_h:
			UiThemeV2.draw_rounded_box(self, rr.grow(3.0), Color(1.0, 0.86, 0.25, 0.28), UiThemeV2.COL_CRIT_GOLD, 18.0, 3.0)
		UiThemeV2.draw_rounded_box(self, rr, bg, rim, 16.0, 3.0 if is_h else 2.2)

		# Left vector emblem medallion
		var mc := Vector2(rr.position.x + 56.0, rr.get_center().y)
		draw_circle(mc, 36.0, Color(rim.r, rim.g, rim.b, 0.20))
		draw_circle(mc, 28.0, UiThemeV2.CREAM_BG)
		draw_arc(mc, 28.0, 0.0, TAU, 24, rim, 2.6, true)
		var icon_key: String = _relic_icon_key(rid)
		if icon_key == "shield":
			UiThemeV2.draw_shield(self, mc, 28.0, UiThemeV2.COL_SHIELD, UiThemeV2.COCOA_DARK)
		elif icon_key == "sparkle":
			UiThemeV2.draw_sparkle(self, mc, 16.0, UiThemeV2.RARITY_LEGEND_BORDER)
		else:
			UiThemeV2.draw_status_icon(self, icon_key, mc, 15.0)

		# Rarity tag + Title + Description
		var tx: float = rr.position.x + 108.0
		var tw: float = rr.size.x - 196.0
		var rar_pill := Rect2(Vector2(tx, rr.position.y + 18.0), Vector2(54.0, 22.0))
		UiThemeV2.draw_rounded_box(self, rar_pill, UiThemeV2.get_rarity_border(rdef.rarity), UiThemeV2.COCOA_DARK, 7.0, 1.4)
		draw_string(f_bold, Vector2(rar_pill.position.x, rar_pill.position.y + 16.0), V2Types.rarity_label(rdef.rarity), HORIZONTAL_ALIGNMENT_CENTER, rar_pill.size.x, 12, UiThemeV2.CREAM_BG)
		draw_string(f_bold, Vector2(tx + 62.0, rr.position.y + 36.0), rdef.display_name, HORIZONTAL_ALIGNMENT_LEFT, tw - 62.0, 20, UiThemeV2.COCOA_DARK)
		draw_string(f_reg, Vector2(tx, rr.position.y + 72.0), UiThemeV2.strip_emojis(rdef.description), HORIZONTAL_ALIGNMENT_LEFT, tw, 15, UiThemeV2.COCOA_MID)
		draw_string(f_bold, Vector2(tx, rr.position.y + 106.0), "永久生效 · 立即加入本局秘技栏", HORIZONTAL_ALIGNMENT_LEFT, tw, 12, UiThemeV2.COL_BAKERY.darkened(0.1))

		# Right Pick CTA Pill
		var cta := Rect2(Vector2(rr.end.x - 86.0, rr.get_center().y - 22.0), Vector2(72.0, 44.0))
		UiThemeV2.draw_rounded_box(self, cta, UiThemeV2.COL_SUCCESS if is_h else UiThemeV2.COL_BAKERY, UiThemeV2.COCOA_DARK, 12.0, 2.0)
		draw_string(f_bold, Vector2(cta.position.x, cta.position.y + 28.0), "选择", HORIZONTAL_ALIGNMENT_CENTER, cta.size.x, 16, UiThemeV2.CREAM_BG)


func _draw_end_summary_view(is_victory: bool) -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	if run_state == null:
		return
	var x0: float = _card_rect.position.x + 28.0
	var cw: float = _card_rect.size.x - 56.0
	var y: float = _card_rect.position.y + 28.0

	var hdr := Rect2(Vector2(x0, y), Vector2(cw, 96.0))
	var h_bg: Color = UiThemeV2.RARITY_LEGEND_BORDER if is_victory else UiThemeV2.COL_DANGER
	UiThemeV2.draw_rounded_box(self, hdr, h_bg, UiThemeV2.COCOA_DARK, 18.0, 3.0)
	if is_victory:
		_draw_mvp_crown(Vector2(hdr.get_center().x, hdr.position.y + 24.0), 18.0)
	var title: String = "十关厨王大满贯！" if is_victory else "五心归零 · 营业结算"
	UiThemeV2.draw_outlined_text(self, f_bold, Vector2(hdr.position.x, hdr.position.y + 62.0), title, HORIZONTAL_ALIGNMENT_CENTER, cw, 28, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 5)
	var sub: String = "征服终极大胃王蛋糕龙！可继续挑战无尽模式" if is_victory else "止步第 %d 关 · 换套流派或主厨再战！" % run_state.stage
	draw_string(f_bold, Vector2(hdr.position.x, hdr.position.y + 86.0), sub, HORIZONTAL_ALIGNMENT_CENTER, cw, 13, Color(1.0, 0.96, 0.86, 0.96))
	y += 116.0

	# 2x3 Run Stats Summary Grid
	var chef: V2Types.ChefDef = run_state.get_chef()
	var metrics: Array[Array] = [
		["出战主厨", "%s · %s" % [chef.display_name, chef.title]],
		["胜场 / 败场", "%d 胜 / %d 败" % [run_state.battles_won, run_state.battles_lost]],
		["传说融合", "%d 次（解锁 %d 种）" % [run_state.total_fusions, run_state.discovered_fusions.size()]],
		["最高连击", "%d COMBO" % run_state.highest_combo],
		["剩余红心", "%d / %d 颗" % [run_state.hearts, run_state.max_hearts]],
		["收集秘技", "%d 项 · %d 格便当盘" % [run_state.relics.size(), run_state.grid.get_unlocked_count()]],
	]
	var col_w: float = (cw - 14.0) * 0.5
	var cell_h: float = 68.0
	for idx: int in range(metrics.size()):
		var col_i: int = idx % 2
		var row_i: int = int(idx / 2)
		var mr := Rect2(Vector2(x0 + float(col_i) * (col_w + 14.0), y + float(row_i) * (cell_h + 12.0)), Vector2(col_w, cell_h))
		UiThemeV2.draw_rounded_box(self, mr, UiThemeV2.CREAM_CARD, UiThemeV2.WOOD_MID, 12.0, 1.8)
		draw_string(UiThemeV2.get_font_regular(), Vector2(mr.position.x + 12.0, mr.position.y + 24.0), str(metrics[idx][0]), HORIZONTAL_ALIGNMENT_LEFT, mr.size.x - 24.0, 12, UiThemeV2.COCOA_MID)
		draw_string(f_bold, Vector2(mr.position.x + 12.0, mr.position.y + 52.0), str(metrics[idx][1]), HORIZONTAL_ALIGNMENT_LEFT, mr.size.x - 24.0, 16, UiThemeV2.COCOA_DARK)

	# Chef Stars meta reward banner
	var star_y: float = y + 3.0 * (cell_h + 12.0) + 6.0
	var star_r := Rect2(Vector2(x0, star_y), Vector2(cw, 66.0))
	UiThemeV2.draw_rounded_box(self, star_r, Color(1.0, 0.955, 0.80, 0.98), UiThemeV2.RARITY_LEGEND_BORDER, 14.0, 2.4)
	UiThemeV2.draw_star(self, Vector2(star_r.position.x + 30.0, star_r.get_center().y), 14.0, UiThemeV2.COL_CRIT_GOLD, UiThemeV2.COCOA_DARK, true, 1.8)
	var delta_stars: int = int(_star_reward_info.get("delta", 0))
	var total_stars: int = int(_star_reward_info.get("total", delta_stars))
	var show_stars: int = delta_stars if delta_stars > 0 else total_stars
	var st_s: int = int(_star_reward_info.get("stage_stars", 0))
	var fu_s: int = int(_star_reward_info.get("fusion_stars", 0))
	var cl_s: int = int(_star_reward_info.get("clear_stars", 0))
	var en_s: int = int(_star_reward_info.get("endless_stars", 0))
	var asc_b: int = int(_star_reward_info.get("ascension_bonus", 0))
	var detail_parts: Array[String] = ["胜场+%d" % st_s]
	if fu_s > 0:
		detail_parts.append("融合+%d" % fu_s)
	if cl_s > 0:
		detail_parts.append("十关通关+%d" % cl_s)
	if en_s > 0:
		detail_parts.append("无尽+%d" % en_s)
	if asc_b > 0:
		detail_parts.append("进阶+%d" % asc_b)
	draw_string(f_bold, Vector2(star_r.position.x + 54.0, star_r.position.y + 27.0), "本局收获 +%d 厨神星！（已永久存入局外天赋库）" % show_stars, HORIZONTAL_ALIGNMENT_LEFT, cw - 66.0, 17, UiThemeV2.COCOA_DARK)
	draw_string(UiThemeV2.get_font_regular(), Vector2(star_r.position.x + 54.0, star_r.position.y + 52.0), "明细：" + " · ".join(detail_parts) + " · 可返回大厅升级天赋树", HORIZONTAL_ALIGNMENT_LEFT, cw - 66.0, 13, UiThemeV2.COCOA_MID)

	if is_victory:
		var unlocked_asc: int = int(_star_reward_info.get("unlocked_ascension", -1))
		var v_box := Rect2(Vector2(x0, _card_rect.end.y - 164.0), Vector2(cw, 66.0))
		UiThemeV2.draw_rounded_box(self, v_box, Color(0.955, 0.992, 0.945, 0.98), UiThemeV2.COL_SUCCESS, 14.0, 2.2)
		var v_title: String = "荣耀解锁！米其林 %d★ 进阶挑战已开放！" % unlocked_asc if unlocked_asc > 0 else "已完成米其林 %d★ 挑战！继续冲击无尽模式吧" % run_state.ascension_level
		draw_string(f_bold, Vector2(v_box.position.x + 14.0, v_box.position.y + 28.0), v_title, HORIZONTAL_ALIGNMENT_CENTER, cw - 28.0, 16, UiThemeV2.COL_SUCCESS.darkened(0.20))
		var v_sub: String = "可在大厅自由切换星级难度，更高星级附带强力词缀与高额厨神星加成！" if unlocked_asc > 0 else "点击下方进入无尽模式（回 +2 红心 + 挑 1 项新秘技）或返回大厅切换难度！"
		draw_string(UiThemeV2.get_font_regular(), Vector2(v_box.position.x + 14.0, v_box.position.y + 52.0), v_sub, HORIZONTAL_ALIGNMENT_CENTER, cw - 28.0, 13, UiThemeV2.COCOA_MID)
	else:
		# Chef selector pills above Restart button (GAME_OVER only)
		draw_string(f_bold, Vector2(x0, _card_rect.end.y - 172.0), "下局出战主厨选择：", HORIZONTAL_ALIGNMENT_LEFT, cw, 13, UiThemeV2.COCOA_MID)
		var labels: Dictionary = {
			"bobo": "波波 · 烘焙",
			"lulu": "露露 · 甜点",
			"afu": "阿福 · 招财",
			"ajiao": "阿椒 · 辛香",
		}
		for cid_key: Variant in _chef_pill_rects.keys():
			var cid: String = str(cid_key)
			var pr: Rect2 = _chef_pill_rects[cid_key] as Rect2
			var sel: bool = (cid == _selected_restart_chef)
			var c_col: Color = UiThemeV2.get_chef_color(cid)
			UiThemeV2.draw_rounded_box(self, pr, c_col if sel else UiThemeV2.CREAM_CARD, UiThemeV2.COCOA_DARK, 12.0, 2.6 if sel else 1.8)
			draw_string(f_bold, Vector2(pr.position.x, pr.position.y + 29.0), str(labels.get(cid, cid)), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 14, UiThemeV2.CREAM_BG if sel else UiThemeV2.COCOA_DARK)


func _draw_mini_dish_icon(center: Vector2, def: V2Types.DishDef, icon_sz: float) -> void:
	if def == null:
		return
	var t: Texture2D = UiThemeV2.load_texture_cached(def.sprite_path)
	if t != null:
		draw_texture_rect(t, Rect2(center - Vector2(icon_sz, icon_sz) * 0.5, Vector2(icon_sz, icon_sz)), false, Color.WHITE)
		if def.is_fusion:
			UiThemeV2.draw_sparkle(self, center + Vector2(icon_sz * 0.36, -icon_sz * 0.36), 5.0, UiThemeV2.COL_CRIT_GOLD)
	elif def.is_fusion:
		var ta: Texture2D = UiThemeV2.load_texture_cached("res://assets/sprites/dishes/%s.png" % def.fusion_a)
		var tb: Texture2D = UiThemeV2.load_texture_cached("res://assets/sprites/dishes/%s.png" % def.fusion_b)
		var sub_sz: float = icon_sz * 0.78
		if tb != null:
			draw_texture_rect(tb, Rect2(center + Vector2(icon_sz * 0.14, -icon_sz * 0.14) - Vector2(sub_sz, sub_sz) * 0.5, Vector2(sub_sz, sub_sz)), false, Color.WHITE)
		if ta != null:
			draw_texture_rect(ta, Rect2(center + Vector2(-icon_sz * 0.12, icon_sz * 0.10) - Vector2(sub_sz, sub_sz) * 0.5, Vector2(sub_sz, sub_sz)), false, Color.WHITE)
		UiThemeV2.draw_sparkle(self, center, 5.5, UiThemeV2.COL_CRIT_GOLD)


func _draw_mvp_crown(center: Vector2, r: float) -> void:
	var pts := PackedVector2Array([
		center + Vector2(-r, r * 0.65),
		center + Vector2(-r * 1.05, -r * 0.45),
		center + Vector2(-r * 0.42, r * 0.05),
		center + Vector2(0.0, -r * 0.75),
		center + Vector2(r * 0.42, r * 0.05),
		center + Vector2(r * 1.05, -r * 0.45),
		center + Vector2(r, r * 0.65),
	])
	draw_colored_polygon(pts, UiThemeV2.COL_CRIT_GOLD)
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	draw_polyline(closed, UiThemeV2.COCOA_DARK, 1.8, true)


func _relic_icon_key(rid: String) -> String:
	match rid:
		"turbo_oven", "stamina_spring":
			return "heat"
		"crit_feast":
			return "luck"
		"spice_overload":
			return "spice"
		"golden_membership", "golden_interest":
			return "gold"
		"sweet_fortress":
			return "shield"
		_:
			return "sparkle"
