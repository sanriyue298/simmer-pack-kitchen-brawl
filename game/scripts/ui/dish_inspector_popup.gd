class_name DishInspectorPopup
extends Control

signal closed()

enum Mode {
	NONE = 0,
	DISH = 1,
	STATUS = 2,
	RELIC = 3,
	GUIDE = 4,
	SYNERGIES = 5,
}

var mode: int = Mode.NONE
var _dish_inst: V2Types.DishInstance = null
var _dish_def: V2Types.DishDef = null
var _live_stats: Dictionary = {}
var _recipes_for_dish: Array[V2Types.FusionRecipe] = []
var _catalog: ItemCatalog = null
var _profile: MetaProfile = null

var _status_key: String = ""
var _status_info: Dictionary = {}
var _relic_def: V2Types.RelicDef = null
var _synergy_rows: Array[Dictionary] = []

var _card_rect: Rect2 = Rect2()
var _btn_close: Button = null


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiThemeV2.get_theme()
	_btn_close = Button.new()
	_btn_close.text = "知道了"
	_btn_close.focus_mode = Control.FOCUS_NONE
	_btn_close.add_theme_font_size_override("font_size", 17)
	_btn_close.pressed.connect(close_popup)
	UiThemeV2.style_action_button(_btn_close, UiThemeV2.COL_BAKERY, UiThemeV2.COL_BAKERY.lightened(0.08), UiThemeV2.CREAM_BG)
	add_child(_btn_close)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_card()


func open_dish(
	inst: V2Types.DishInstance,
	def: V2Types.DishDef,
	run_state: RunStateV2,
	p_catalog: ItemCatalog,
	p_profile: MetaProfile = null
) -> void:
	if def == null:
		return
	mode = Mode.DISH
	_dish_inst = inst
	_dish_def = def
	_catalog = p_catalog
	_profile = p_profile
	_recipes_for_dish = p_catalog.get_recipes_involving(def.id) if p_catalog != null else []
	if inst != null and run_state != null and run_state.grid != null:
		_live_stats = run_state.grid.compute_dish_live_stats(inst, run_state.relics, run_state.gold, run_state.get_chef())
	else:
		var tmp := V2Types.DishInstance.new()
		tmp.uid = -1
		tmp.dish_id = def.id
		tmp.star = inst.star if inst != null else 1
		var g_ref: BagGrid = run_state.grid if run_state != null else null
		if g_ref != null:
			_live_stats = g_ref.compute_dish_live_stats(tmp, run_state.relics, run_state.gold, run_state.get_chef())
		else:
			_live_stats = {}
	visible = true
	_layout_card()
	queue_redraw()


func open_status(status_key: String) -> void:
	mode = Mode.STATUS
	_status_key = status_key
	_status_info = ItemCatalog.get_status_encyclopedia(status_key)
	visible = true
	_layout_card()
	queue_redraw()


func open_relic(rdef: V2Types.RelicDef) -> void:
	if rdef == null:
		return
	mode = Mode.RELIC
	_relic_def = rdef
	visible = true
	_layout_card()
	queue_redraw()


func open_board_guide() -> void:
	mode = Mode.GUIDE
	visible = true
	_layout_card()
	queue_redraw()


func open_course_synergies(rows: Array[Dictionary]) -> void:
	mode = Mode.SYNERGIES
	_synergy_rows = rows.duplicate(true)
	visible = true
	_layout_card()
	queue_redraw()


func close_popup() -> void:
	if not visible:
		return
	mode = Mode.NONE
	visible = false
	closed.emit()


func _layout_card() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	var cw: float = minf(610.0, w - 48.0)
	var ch: float = 560.0 if (mode == Mode.DISH or mode == Mode.GUIDE or mode == Mode.SYNERGIES) else 340.0
	ch = minf(ch, h - 120.0)
	_card_rect = Rect2(Vector2((w - cw) * 0.5, (h - ch) * 0.5), Vector2(cw, ch))
	if _btn_close != null:
		_btn_close.position = Vector2(_card_rect.position.x + 28.0, _card_rect.end.y - 66.0)
		_btn_close.size = Vector2(cw - 56.0, 46.0)


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if not _card_rect.has_point(mb.position):
				close_popup()
				accept_event()


func _draw() -> void:
	if not visible or mode == Mode.NONE:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.09, 0.06, 0.62), true)
	UiThemeV2.draw_rounded_box(self, Rect2(_card_rect.position + Vector2(0.0, 6.0), _card_rect.size), UiThemeV2.SHADOW_DEEP, Color(0, 0, 0, 0), 22.0, 0.0)
	UiThemeV2.draw_rounded_box(self, _card_rect, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 22.0, 3.2)
	UiThemeV2.draw_rounded_box(self, _card_rect.grow(-8.0), Color(0.996, 0.964, 0.910, 0.96), UiThemeV2.WOOD_MID, 16.0, 1.6)

	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_reg: Font = UiThemeV2.get_font_regular()
	match mode:
		Mode.DISH:
			_draw_dish_body(f_bold, f_reg)
		Mode.STATUS:
			_draw_status_body(f_bold, f_reg)
		Mode.RELIC:
			_draw_relic_body(f_bold, f_reg)
		Mode.GUIDE:
			_draw_guide_body(f_bold, f_reg)
		Mode.SYNERGIES:
			_draw_synergies_body(f_bold, f_reg)


func _draw_dish_body(f_bold: Font, f_reg: Font) -> void:
	if _dish_def == null:
		return
	var x0: float = _card_rect.position.x + 24.0
	var cw: float = _card_rect.size.x - 48.0
	var y: float = _card_rect.position.y + 24.0

	var icon_box := Rect2(Vector2(x0, y), Vector2(96.0, 96.0))
	UiThemeV2.draw_rounded_box(self, icon_box, UiThemeV2.get_rarity_bg(_dish_def.rarity), UiThemeV2.get_rarity_border(_dish_def.rarity), 16.0, 2.5)
	var tex: Texture2D = UiThemeV2.load_texture_cached(_dish_def.sprite_path)
	if tex != null:
		draw_texture_rect(tex, icon_box.grow(-8.0), false)

	var tx: float = icon_box.end.x + 16.0
	var tw: float = _card_rect.end.x - tx - 24.0
	var star_lv: int = _dish_inst.star if _dish_inst != null else 1
	var title_txt: String = "%s (%d星)" % [_dish_def.display_name, star_lv]
	if _dish_def.is_fusion:
		title_txt = "【传说】" + title_txt
	draw_string(f_bold, Vector2(tx, y + 28.0), title_txt, HORIZONTAL_ALIGNMENT_LEFT, tw, 22, UiThemeV2.COCOA_DARK)

	var shape_txt: String = "1×1 单格"
	if _dish_def.shape_kind == V2Types.ShapeKind.BAR_1X2:
		shape_txt = "1×2 长条"
	elif _dish_def.shape_kind == V2Types.ShapeKind.L_3:
		shape_txt = "L形 3格"
	elif _dish_def.shape_kind == V2Types.ShapeKind.SQUARE_2X2:
		shape_txt = "2×2 大方"
	var sub_tag: String = "%s · %s · %s · 售价 %d金" % [
		V2Types.archetype_label(_dish_def.archetype),
		V2Types.rarity_label(_dish_def.rarity),
		shape_txt,
		_dish_def.cost,
	]
	draw_string(f_bold, Vector2(tx, y + 54.0), sub_tag, HORIZONTAL_ALIGNMENT_LEFT, tw, 13, UiThemeV2.COCOA_MID)

	var on_board: bool = bool(_live_stats.get("on_board", false))
	var haste_pct: int = int(_live_stats.get("total_haste_pct", 0))
	var base_cd: float = float(_live_stats.get("base_cd", _dish_def.cooldown))
	var eff_cd: float = float(_live_stats.get("eff_cd", base_cd))
	var base_dmg: float = float(_live_stats.get("base_dmg", _dish_def.base_damage))
	var eff_dmg: float = float(_live_stats.get("eff_total_dmg", base_dmg))
	var hits: int = maxi(1, int(_live_stats.get("hits", _dish_def.hit_count)))
	var per_hit: float = float(_live_stats.get("eff_per_hit", eff_dmg / float(hits)))
	var eff_sh: float = float(_live_stats.get("eff_shield", _dish_def.shield_gain))
	var perm_b: float = float(_live_stats.get("perm_dmg_bonus", 0.0))

	var badge_str: String = "当前已上盘 · 星标激活 %d/%d" % [int(_live_stats.get("filled_stars", 0)), int(_live_stats.get("total_stars", 0))] if on_board else "未上盘预览（上盘可吃满星标与功能格加成）"
	draw_string(f_bold, Vector2(tx, y + 80.0), badge_str, HORIZONTAL_ALIGNMENT_LEFT, tw, 13, UiThemeV2.COL_SUCCESS if on_board else UiThemeV2.COCOA_SOFT)

	# Real-Time Computed Stats Box (Base -> Live Boosted!)
	y += 110.0
	var stat_r := Rect2(Vector2(x0, y), Vector2(cw, 98.0))
	UiThemeV2.draw_rounded_box(self, stat_r, UiThemeV2.CREAM_CARD, UiThemeV2.WOOD_DARK, 14.0, 1.8)
	var cd_line: String = "冷却：%.2fs → 实时 %.2fs (+%d%%速)" % [base_cd, eff_cd, haste_pct] if haste_pct > 0 else "冷却：%.2fs（基础）" % base_cd
	var stam_line: String = "火候：消耗 %.2f" % _dish_def.stamina_cost if _dish_def.stamina_cost > 0.0 else "火候：0 消耗"
	if _dish_def.stamina_gain > 0.0:
		stam_line += " · 回复 +%.2f" % _dish_def.stamina_gain
	draw_string(f_bold, Vector2(x0 + 14.0, y + 26.0), cd_line, HORIZONTAL_ALIGNMENT_LEFT, cw * 0.56, 14, UiThemeV2.COL_SUCCESS.darkened(0.12) if haste_pct > 0 else UiThemeV2.COCOA_DARK)
	draw_string(f_bold, Vector2(x0 + cw * 0.56, y + 26.0), stam_line, HORIZONTAL_ALIGNMENT_LEFT, cw * 0.42, 13, UiThemeV2.COCOA_MID)

	var dmg_line: String = "总美味：%.0f" % eff_dmg
	if hits > 1:
		dmg_line = "总美味：%.0f（分%d段 × %.1f）" % [eff_dmg, hits, per_hit]
	if eff_dmg > base_dmg + 0.4:
		dmg_line += "（基础%.0f）" % base_dmg
	draw_string(f_bold, Vector2(x0 + 14.0, y + 54.0), dmg_line, HORIZONTAL_ALIGNMENT_LEFT, cw - 28.0, 15, UiThemeV2.COL_BAKERY.darkened(0.12) if eff_dmg > base_dmg + 0.4 else UiThemeV2.COCOA_DARK)

	var extra_parts: Array[String] = []
	if eff_sh > 0.5:
		extra_parts.append("护盾 +%.0f" % eff_sh)
	if _dish_def.heal_hp > 0.5:
		extra_parts.append("回口碑 +%.0f" % (_dish_def.heal_hp * (_dish_inst.star_scale() if _dish_inst != null else 1.0)))
	if _dish_def.gold_gain > 0:
		extra_parts.append("战中掉金 +%d" % _dish_def.gold_gain)
	if perm_b > 0.1:
		extra_parts.append("已继承永久成长 +%.1f伤" % perm_b)
	if int(_live_stats.get("extra_spice", 0)) > 0:
		extra_parts.append("附魔/铁板 +%d辛香" % int(_live_stats.get("extra_spice", 0)))
	if int(_live_stats.get("relay_boost_pct", 0)) > 0:
		extra_parts.append("锅气传导 +%d%%冷却" % int(_live_stats.get("relay_boost_pct", 0)))
	var raw_g_list: Variant = _live_stats.get("garnishes", [])
	if raw_g_list is Array and not (raw_g_list as Array).is_empty() and _catalog != null:
		var g_names: Array[String] = []
		for gv: Variant in (raw_g_list as Array):
			var gdef: V2Types.GarnishDef = _catalog.get_garnish(str(gv))
			if gdef != null:
				g_names.append(gdef.display_name)
		if not g_names.is_empty():
			extra_parts.append("已附魔：" + "+".join(g_names))
	var extra_str: String = " · ".join(extra_parts) if not extra_parts.is_empty() else "提示：拖到疾风/糖霜/聚宝/铁板格或撒调味料可叠高额加成"
	draw_string(f_reg, Vector2(x0 + 14.0, y + 82.0), extra_str, HORIZONTAL_ALIGNMENT_LEFT, cw - 28.0, 12, UiThemeV2.COCOA_MID)

	# Dish Description
	y += 110.0
	var desc_r := Rect2(Vector2(x0, y), Vector2(cw, 82.0))
	UiThemeV2.draw_rounded_box(self, desc_r, Color(1.0, 0.985, 0.945, 0.96), UiThemeV2.WOOD_LIGHT, 12.0, 1.5)
	UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(x0 + 14.0, y + 24.0), UiThemeV2.strip_emojis(_dish_def.description), HORIZONTAL_ALIGNMENT_LEFT, cw - 28.0, 14, 3, UiThemeV2.COCOA_DARK)

	# Active Buff Sources + Fusion Recipe Clue
	y += 94.0
	var raw_sources: Variant = _live_stats.get("buff_sources", [])
	var sources: Array = raw_sources as Array if raw_sources is Array else []
	var src_txt: String = "生效加成源：" + (" · ".join(PackedStringArray(sources)) if not sources.is_empty() else "暂无邻格/功能格加成")
	UiThemeV2.draw_cjk_multiline(self, f_bold, Vector2(x0 + 4.0, y + 16.0), src_txt, HORIZONTAL_ALIGNMENT_LEFT, cw - 8.0, 13, 2, UiThemeV2.COL_SUCCESS.darkened(0.15) if not sources.is_empty() else UiThemeV2.COCOA_SOFT)

	y += 46.0
	var f_box := Rect2(Vector2(x0, y), Vector2(cw, 66.0))
	UiThemeV2.draw_rounded_box(self, f_box, UiThemeV2.RARITY_LEGEND_BG, UiThemeV2.RARITY_LEGEND_BORDER, 12.0, 1.8)
	var f_line: String = ""
	if _dish_def.is_fusion and _catalog != null:
		var da: V2Types.DishDef = _catalog.get_dish(_dish_def.fusion_a)
		var db: V2Types.DishDef = _catalog.get_dish(_dish_def.fusion_b)
		f_line = "传说融合配方：【%s】 + 【%s】" % [da.display_name if da != null else _dish_def.fusion_a, db.display_name if db != null else _dish_def.fusion_b]
	elif not _recipes_for_dish.is_empty() and _catalog != null:
		var clues: Array[String] = []
		for rec: V2Types.FusionRecipe in _recipes_for_dish:
			var partner_id: String = rec.ingredient_b if rec.ingredient_a == _dish_def.id else rec.ingredient_a
			var pdef: V2Types.DishDef = _catalog.get_dish(partner_id)
			var known: bool = (_profile != null and _profile.is_fusion_unlocked(rec.result_dish_id))
			if known:
				clues.append("+【%s】→【%s】" % [pdef.display_name if pdef != null else partner_id, rec.display_name])
			else:
				clues.append("+【%s流派食材】→ 神秘传说" % (V2Types.archetype_label(pdef.archetype) if pdef != null else "未知"))
		f_line = "融合线索：" + "；".join(clues)
	else:
		f_line = "独立招牌料理：支持同星叠放升至 3 星！"
	UiThemeV2.draw_cjk_multiline(self, f_bold, Vector2(f_box.position.x + 12.0, f_box.position.y + 24.0), f_line, HORIZONTAL_ALIGNMENT_LEFT, f_box.size.x - 24.0, 13, 2, Color(0.45, 0.25, 0.05, 1.0))


func _draw_status_body(f_bold: Font, f_reg: Font) -> void:
	var x0: float = _card_rect.position.x + 28.0
	var cw: float = _card_rect.size.x - 56.0
	var y: float = _card_rect.position.y + 34.0
	var col: Color = UiThemeV2.get_status_color(_status_key)

	var ic := Vector2(x0 + 34.0, y + 32.0)
	draw_circle(ic, 30.0, col.lightened(0.60))
	draw_arc(ic, 30.0, 0.0, TAU, 24, col, 2.8, true)
	UiThemeV2.draw_status_icon(self, _status_key, ic, 16.0)

	draw_string(f_bold, Vector2(x0 + 80.0, y + 28.0), str(_status_info.get("title", "状态说明")), HORIZONTAL_ALIGNMENT_LEFT, cw - 80.0, 23, UiThemeV2.COCOA_DARK)
	draw_string(f_bold, Vector2(x0 + 80.0, y + 54.0), "实时战斗机制百科", HORIZONTAL_ALIGNMENT_LEFT, cw - 80.0, 14, col.darkened(0.15))

	var box := Rect2(Vector2(x0, y + 80.0), Vector2(cw, 132.0))
	UiThemeV2.draw_rounded_box(self, box, UiThemeV2.CREAM_CARD, col, 14.0, 2.0)
	UiThemeV2.draw_cjk_multiline(self, f_bold, Vector2(x0 + 16.0, box.position.y + 28.0), "规则公式：" + str(_status_info.get("formula", "")), HORIZONTAL_ALIGNMENT_LEFT, cw - 32.0, 15, 3, UiThemeV2.COCOA_DARK)
	UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(x0 + 16.0, box.position.y + 82.0), "实战技巧：" + str(_status_info.get("tip", "")), HORIZONTAL_ALIGNMENT_LEFT, cw - 32.0, 14, 3, UiThemeV2.COCOA_MID)


func _draw_relic_body(f_bold: Font, f_reg: Font) -> void:
	if _relic_def == null:
		return
	var x0: float = _card_rect.position.x + 28.0
	var cw: float = _card_rect.size.x - 56.0
	var y: float = _card_rect.position.y + 34.0
	var rim: Color = UiThemeV2.get_rarity_border(_relic_def.rarity)

	var badge := Rect2(Vector2(x0, y + 6.0), Vector2(64.0, 28.0))
	UiThemeV2.draw_rounded_box(self, badge, rim, UiThemeV2.COCOA_DARK, 9.0, 1.8)
	draw_string(f_bold, Vector2(badge.position.x, badge.position.y + 20.0), V2Types.rarity_label(_relic_def.rarity), HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 14, UiThemeV2.CREAM_BG)
	draw_string(f_bold, Vector2(x0 + 76.0, y + 28.0), "主厨秘技 · " + _relic_def.display_name, HORIZONTAL_ALIGNMENT_LEFT, cw - 76.0, 23, UiThemeV2.COCOA_DARK)
	draw_string(f_bold, Vector2(x0, y + 60.0), "本局永久生效", HORIZONTAL_ALIGNMENT_LEFT, cw, 14, UiThemeV2.COL_SUCCESS.darkened(0.1))

	var box := Rect2(Vector2(x0, y + 76.0), Vector2(cw, 134.0))
	UiThemeV2.draw_rounded_box(self, box, UiThemeV2.get_rarity_bg(_relic_def.rarity), rim, 14.0, 2.2)
	UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(x0 + 18.0, box.position.y + 34.0), UiThemeV2.strip_emojis(_relic_def.description), HORIZONTAL_ALIGNMENT_LEFT, cw - 36.0, 17, 4, UiThemeV2.COCOA_DARK)


func _draw_guide_body(f_bold: Font, f_reg: Font) -> void:
	var x0: float = _card_rect.position.x + 24.0
	var cw: float = _card_rect.size.x - 48.0
	var y: float = _card_rect.position.y + 24.0

	draw_string(f_bold, Vector2(x0, y + 24.0), "厨房摆盘与规则速查", HORIZONTAL_ALIGNMENT_CENTER, cw, 22, UiThemeV2.COCOA_DARK)
	y += 40.0

	# Section 1: 4 Pouch Cell Kinds (2x2 grid)
	var sec1 := Rect2(Vector2(x0, y), Vector2(cw, 142.0))
	UiThemeV2.draw_rounded_box(self, sec1, UiThemeV2.CREAM_CARD, UiThemeV2.WOOD_MID, 14.0, 1.8)
	draw_string(f_bold, Vector2(x0 + 14.0, y + 22.0), "一、功能格加成（买格子袋扩盘获得）", HORIZONTAL_ALIGNMENT_LEFT, cw - 28.0, 14, UiThemeV2.COCOA_DARK)

	var entries: Array[Array] = [
		[V2Types.CellKind.HASTE, "疾风烤盘", "格上料理冷却加速 +15%（可叠加）"],
		[V2Types.CellKind.SWEET, "糖霜托盘", "开战每格提供 +6 护盾保护口碑"],
		[V2Types.CellKind.FORTUNE, "聚宝木盒", "开战每格额外赚取 +1 战斗金币"],
		[V2Types.CellKind.SPICE_GRILL, "猛火铁板", "格上料理触发额外叠 +1 层辛香"],
	]
	var half_w: float = (cw - 32.0) * 0.5
	for i: int in range(entries.size()):
		var col_i: int = i % 2
		var row_i: int = int(i / 2)
		var ex: float = x0 + 14.0 + float(col_i) * (half_w + 8.0)
		var ey: float = y + 36.0 + float(row_i) * 50.0
		var ck: int = int(entries[i][0])
		var sw := Rect2(Vector2(ex, ey + 4.0), Vector2(26.0, 26.0))
		UiThemeV2.draw_rounded_box(self, sw, UiThemeV2.get_cell_fill(ck), UiThemeV2.get_cell_accent(ck), 7.0, 2.0)
		draw_string(f_bold, Vector2(ex + 34.0, ey + 16.0), str(entries[i][1]), HORIZONTAL_ALIGNMENT_LEFT, half_w - 36.0, 13, UiThemeV2.COCOA_DARK)
		draw_string(f_reg, Vector2(ex + 34.0, ey + 34.0), str(entries[i][2]), HORIZONTAL_ALIGNMENT_LEFT, half_w - 36.0, 11, UiThemeV2.COCOA_MID)

	y += 154.0

	# Section 2: Golden Fusion Line
	var sec2 := Rect2(Vector2(x0, y), Vector2(cw, 112.0))
	UiThemeV2.draw_rounded_box(self, sec2, UiThemeV2.RARITY_LEGEND_BG, UiThemeV2.RARITY_LEGEND_BORDER, 14.0, 2.0)
	draw_string(f_bold, Vector2(x0 + 14.0, y + 24.0), "二、金色融合线与传说进化", HORIZONTAL_ALIGNMENT_LEFT, cw - 28.0, 14, Color(0.45, 0.24, 0.04, 1.0))
	var fuse_txt: String = "将配对食材上下或左右相邻摆放，会自动拉出流动金色虚线！打完本关（无论胜负）免费进化为强力传说大菜；也可点击棋盘金标或上方融合条花费 2 金立刻催熟上场。"
	UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(x0 + 14.0, y + 48.0), fuse_txt, HORIZONTAL_ALIGNMENT_LEFT, cw - 28.0, 13, 3, UiThemeV2.COCOA_DARK)

	y += 124.0

	# Section 3: Drag Swap, Merge & Star Synergy
	var sec3 := Rect2(Vector2(x0, y), Vector2(cw, 116.0))
	UiThemeV2.draw_rounded_box(self, sec3, Color(0.94, 0.975, 1.0, 0.96), UiThemeV2.COL_SHIELD, 14.0, 1.8)
	draw_string(f_bold, Vector2(x0 + 14.0, y + 24.0), "三、顺手摆盘技巧（互换 · 升星 · 联动）", HORIZONTAL_ALIGNMENT_LEFT, cw - 28.0, 14, UiThemeV2.COL_SHIELD.darkened(0.22))
	var tip_txt: String = "• 锅气传导：带金色箭头的引擎菜触发时，向箭头格传递热浪推进 +18%~28% 冷却！\n• 调味瓶附魔：把调味瓶直接拖到盘面料理上撒粉（不占格，每道最多 2 枚，融合可继承）。\n• 套餐羁绊 & 悬赏：凑齐 5 大套餐激活全局光环，完成 2~9 关食客悬赏赢免费调味瓶！"
	UiThemeV2.draw_cjk_multiline(self, f_reg, Vector2(x0 + 14.0, y + 48.0), tip_txt, HORIZONTAL_ALIGNMENT_LEFT, cw - 28.0, 12, 4, UiThemeV2.COCOA_DARK)


func _draw_synergies_body(f_bold: Font, f_reg: Font) -> void:
	var x0: float = _card_rect.position.x + 24.0
	var cw: float = _card_rect.size.x - 48.0
	var y: float = _card_rect.position.y + 24.0
	draw_string(f_bold, Vector2(x0, y + 24.0), "5 大套餐菜单羁绊（全局光环）", HORIZONTAL_ALIGNMENT_CENTER, cw, 21, UiThemeV2.COCOA_DARK)
	y += 40.0
	var row_h: float = 78.0
	var gap: float = 8.0
	for row: Dictionary in _synergy_rows:
		var sdef: V2Types.CourseSynergyDef = row.get("def", null) as V2Types.CourseSynergyDef
		if sdef == null:
			continue
		var act: bool = bool(row.get("active", false))
		var st_txt: String = str(row.get("status_text", ""))
		var acc: Color = UiThemeV2.get_accent_color(sdef.accent_key)
		var rr := Rect2(Vector2(x0, y), Vector2(cw, row_h))
		var bg_c: Color = Color(0.935, 0.992, 0.942, 0.98) if act else UiThemeV2.CREAM_CARD
		var rim_c: Color = acc if act else UiThemeV2.WOOD_MID
		UiThemeV2.draw_rounded_box(self, rr, bg_c, rim_c, 13.0, 2.2 if act else 1.5)
		UiThemeV2.draw_rounded_box(self, Rect2(rr.position + Vector2(6.0, 10.0), Vector2(6.0, row_h - 20.0)), acc, Color(0, 0, 0, 0), 3.0, 0.0)
		draw_string(f_bold, Vector2(rr.position.x + 20.0, rr.position.y + 23.0), sdef.display_name, HORIZONTAL_ALIGNMENT_LEFT, cw - 130.0, 16, UiThemeV2.COCOA_DARK)
		var pill := Rect2(Vector2(rr.end.x - 108.0, rr.position.y + 8.0), Vector2(98.0, 22.0))
		UiThemeV2.draw_rounded_box(self, pill, UiThemeV2.COL_SUCCESS if act else UiThemeV2.CREAM_WARM, UiThemeV2.COCOA_DARK if act else UiThemeV2.WOOD_MID, 9.0, 1.3)
		draw_string(f_bold, Vector2(pill.position.x, pill.position.y + 15.5), "已激活 ✓" if act else st_txt, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 11, UiThemeV2.CREAM_BG if act else UiThemeV2.COCOA_MID)
		draw_string(f_bold, Vector2(rr.position.x + 20.0, rr.position.y + 44.0), "条件：" + sdef.requirement_desc, HORIZONTAL_ALIGNMENT_LEFT, cw - 32.0, 12, UiThemeV2.COCOA_MID)
		draw_string(f_reg, Vector2(rr.position.x + 20.0, rr.position.y + 64.0), "效果：" + UiThemeV2.strip_emojis(sdef.bonus_desc), HORIZONTAL_ALIGNMENT_LEFT, cw - 32.0, 12, acc.darkened(0.18) if act else UiThemeV2.COCOA_DARK)
		y += row_h + gap
