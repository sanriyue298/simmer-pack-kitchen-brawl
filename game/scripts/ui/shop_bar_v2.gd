class_name ShopBarV2
extends Control

signal offer_buy_requested(offer_index: int)
signal offer_lock_toggled(offer_index: int)
signal offer_drag_started(offer_index: int, dish_def: V2Types.DishDef, global_pos: Vector2)
signal garnish_offer_drag_started(offer_index: int, garnish_def: V2Types.GarnishDef, global_pos: Vector2)
signal pantry_garnish_clicked(pantry_index: int)
signal pantry_garnish_drag_started(pantry_index: int, garnish_def: V2Types.GarnishDef, global_pos: Vector2)
signal storage_dish_clicked(uid: int)
signal storage_drag_started(inst: V2Types.DishInstance, global_pos: Vector2)
signal reroll_requested()
signal battle_start_requested()
signal hover_hint_changed(text: String)

var run_state: RunStateV2 = null
var battle_active: bool = false
var selected_storage_uid: int = -1

# Drag-over feedback state (driven by main.gd)
var _drag_in_progress: bool = false
var _sell_hovered: bool = false
var _sell_refund_preview: int = 0
var _storage_hovered: bool = false
var _dragged_storage_uid: int = -1

# Cached layout rects (in local coords)
var _offer_rects: Array[Rect2] = []
var _lock_rects: Array[Rect2] = []
var _storage_rects: Array[Rect2] = []
var _pantry_rects: Array[Rect2] = []
var _storage_panel_rect: Rect2 = Rect2()
var _sell_zone_rect: Rect2 = Rect2()

# Pointer drag tracking
var _press_kind: String = "" # "offer" or "storage"
var _press_idx: int = -1
var _press_uid: int = -1
var _press_start_global: Vector2 = Vector2.ZERO
var _press_dragged: bool = false

var _anim_time: float = 0.0
var _idle_redraw_accum: float = 0.0
var _btn_reroll: Button = null
var _btn_battle: Button = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiThemeV2.get_theme()
	_build_buttons()
	_layout_zones()


func _build_buttons() -> void:
	_btn_reroll = Button.new()
	_btn_reroll.text = "刷新商店 (2金)"
	_btn_reroll.focus_mode = Control.FOCUS_NONE
	_btn_reroll.add_theme_font_size_override("font_size", 15)
	_btn_reroll.pressed.connect(func() -> void: reroll_requested.emit())
	add_child(_btn_reroll)

	_btn_battle = Button.new()
	_btn_battle.text = "开餐！实时厨房对抗"
	_btn_battle.focus_mode = Control.FOCUS_NONE
	_btn_battle.add_theme_font_size_override("font_size", 19)
	_btn_battle.pressed.connect(func() -> void: battle_start_requested.emit())
	add_child(_btn_battle)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_zones()


func _layout_zones() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(300.0, size.y)
	var margin_x: float = 14.0

	# Row 1: Economy & Primary Battle CTA (y = 8..52)
	var top_y: float = 8.0
	var top_h: float = 42.0
	var gold_w: float = 204.0
	var reroll_w: float = 166.0
	var gap_top: float = 10.0
	var battle_x: float = margin_x + gold_w + gap_top + reroll_w + gap_top
	var battle_w: float = maxf(160.0, w - battle_x - margin_x)

	if _btn_reroll != null:
		_btn_reroll.position = Vector2(margin_x + gold_w + gap_top, top_y)
		_btn_reroll.size = Vector2(reroll_w, top_h)
	if _btn_battle != null:
		_btn_battle.position = Vector2(battle_x, top_y)
		_btn_battle.size = Vector2(battle_w, top_h)

	# Row 2: 6 Shop Offers (4 dishes + 1 pouch + 1 garnish bottle)
	_offer_rects.clear()
	_lock_rects.clear()
	var card_gap: float = 6.0
	var card_y: float = 58.0
	var card_h: float = clampf(h * 0.49, 152.0, 206.0)
	var total_cards: int = RunStateV2.SHOP_TOTAL_SLOTS
	var card_w: float = floorf((w - margin_x * 2.0 - card_gap * float(total_cards - 1)) / float(total_cards))
	for i: int in range(total_cards):
		var cx: float = margin_x + float(i) * (card_w + card_gap)
		var r := Rect2(Vector2(cx, card_y), Vector2(card_w, card_h))
		_offer_rects.append(r)
		_lock_rects.append(Rect2(Vector2(cx + 2.0, card_y + 2.0), Vector2(32.0, 32.0)))

	# Row 3: 4-Slot Prep Bench (left) + Drag-to-Sell Zone (right)
	var row3_y: float = card_y + card_h + 10.0
	var row3_h: float = clampf(h - row3_y - 8.0, 96.0, 152.0)
	var sell_w: float = clampf(w * 0.295, 184.0, 214.0)
	var bench_w: float = w - margin_x * 2.0 - sell_w - 10.0

	_storage_panel_rect = Rect2(Vector2(margin_x, row3_y), Vector2(bench_w, row3_h))
	_sell_zone_rect = Rect2(Vector2(margin_x + bench_w + 10.0, row3_y), Vector2(sell_w, row3_h))

	_storage_rects.clear()
	var s_pad_x: float = 8.0
	var s_gap: float = 7.0
	var s_top: float = row3_y + 24.0
	var s_h: float = maxf(66.0, row3_h - 32.0)
	var s_w: float = floorf((bench_w - s_pad_x * 2.0 - s_gap * float(V2Types.STORAGE_CAPACITY - 1)) / float(V2Types.STORAGE_CAPACITY))
	for j: int in range(V2Types.STORAGE_CAPACITY):
		var sx: float = margin_x + s_pad_x + float(j) * (s_w + s_gap)
		_storage_rects.append(Rect2(Vector2(sx, s_top), Vector2(s_w, s_h)))

	_refresh_buttons()
	queue_redraw()


func bind_state(p_run_state: RunStateV2) -> void:
	run_state = p_run_state
	refresh_shop()


func refresh_shop() -> void:
	_refresh_buttons()
	queue_redraw()


func set_battle_mode(active: bool) -> void:
	battle_active = active
	if active:
		set_drag_feedback(false, false, false, 0, -1)
	_refresh_buttons()
	queue_redraw()


func set_selected_storage_uid(uid: int) -> void:
	selected_storage_uid = uid
	queue_redraw()


func set_drag_feedback(
	active: bool,
	sell_hovered: bool,
	storage_hovered: bool,
	refund_gold: int,
	dragged_storage_uid: int = -1
) -> void:
	_drag_in_progress = active
	_sell_hovered = sell_hovered
	_storage_hovered = storage_hovered
	_sell_refund_preview = refund_gold
	_dragged_storage_uid = dragged_storage_uid
	queue_redraw()


func is_global_point_in_sell_zone(global_pos: Vector2) -> bool:
	var lp: Vector2 = global_pos - global_position
	return _sell_zone_rect.grow(6.0).has_point(lp)


func is_global_point_in_storage(global_pos: Vector2) -> bool:
	var lp: Vector2 = global_pos - global_position
	return _storage_panel_rect.grow(4.0).has_point(lp)


func _refresh_buttons() -> void:
	if run_state == null:
		return
	var in_prep: bool = (not battle_active and run_state.phase == RunStateV2.Phase.PREP)
	var in_pouch: bool = (not battle_active and run_state.phase == RunStateV2.Phase.PLACE_POUCH)

	if _btn_reroll != null:
		if run_state.free_reroll_available:
			_btn_reroll.text = "免费刷新!"
			_btn_reroll.disabled = not in_prep
			UiThemeV2.style_action_button(_btn_reroll, UiThemeV2.COL_FORTUNE, UiThemeV2.COL_FORTUNE.lightened(0.08), UiThemeV2.COCOA_DARK)
		else:
			_btn_reroll.text = "刷新 (%d金)" % run_state.reroll_cost
			var can_roll: bool = in_prep and run_state.gold >= run_state.reroll_cost
			_btn_reroll.disabled = not can_roll
			if can_roll:
				UiThemeV2.style_action_button(_btn_reroll, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)
			else:
				UiThemeV2.style_action_button(_btn_reroll, Color(0.86, 0.80, 0.72, 0.9), Color(0.86, 0.80, 0.72, 0.9), UiThemeV2.COCOA_SOFT)

	if _btn_battle != null:
		if battle_active:
			_btn_battle.text = "激战中..."
			_btn_battle.disabled = true
			UiThemeV2.style_action_button(_btn_battle, UiThemeV2.WOOD_MID, UiThemeV2.WOOD_MID, UiThemeV2.CREAM_BG)
		elif in_pouch:
			_btn_battle.text = "请先在上方拼装格子袋"
			_btn_battle.disabled = true
			UiThemeV2.style_action_button(_btn_battle, UiThemeV2.COL_SUCCESS.darkened(0.1), UiThemeV2.COL_SUCCESS, UiThemeV2.CREAM_BG)
		else:
			var board_empty: bool = run_state.grid.get_all_board_items().is_empty()
			_btn_battle.text = "请先放料理上盘" if board_empty else "开餐！第%d关实时对抗" % run_state.stage
			_btn_battle.disabled = (not in_prep) or board_empty
			if _btn_battle.disabled:
				UiThemeV2.style_action_button(_btn_battle, UiThemeV2.WOOD_MID, UiThemeV2.WOOD_MID, UiThemeV2.CREAM_WARM)
			else:
				UiThemeV2.style_action_button(_btn_battle, UiThemeV2.COL_BAKERY, UiThemeV2.COL_BAKERY.lightened(0.08), UiThemeV2.CREAM_BG)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_anim_time += delta
	if _drag_in_progress:
		queue_redraw()
	elif not battle_active:
		_idle_redraw_accum += delta
		if _idle_redraw_accum >= 0.065:
			_idle_redraw_accum = 0.0
			queue_redraw()


# --- Input Handling ---

func _gui_input(event: InputEvent) -> void:
	if battle_active or run_state == null or run_state.phase != RunStateV2.Phase.PREP:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			# 1. Check Lock buttons on 5 shop cards first
			for i: int in range(mini(_lock_rects.size(), run_state.shop_offers.size())):
				if _lock_rects[i].has_point(mb.position):
					var offer: Dictionary = run_state.shop_offers[i]
					if not bool(offer.get("sold", false)):
						offer_lock_toggled.emit(i)
						accept_event()
						return

			# 2. Check 5 shop cards
			for i: int in range(mini(_offer_rects.size(), run_state.shop_offers.size())):
				if _offer_rects[i].has_point(mb.position):
					var offer: Dictionary = run_state.shop_offers[i]
					_emit_offer_hint(offer)
					if not bool(offer.get("sold", false)):
						_press_kind = "offer"
						_press_idx = i
						_press_uid = -1
						_press_start_global = get_global_mouse_position()
						_press_dragged = false
					accept_event()
					return

			# 2b. Check owned Garnish Pantry chips in bench header
			for pi: int in range(mini(_pantry_rects.size(), run_state.garnish_pantry.size())):
				if _pantry_rects[pi].has_point(mb.position):
					var gid_p: String = run_state.garnish_pantry[pi]
					var gdef_p: V2Types.GarnishDef = run_state.catalog.get_garnish(gid_p)
					if gdef_p != null:
						hover_hint_changed.emit("【调味架】%s · 拖到盘面料理撒粉附魔！%s" % [gdef_p.display_name, UiThemeV2.strip_emojis(gdef_p.description)])
					_press_kind = "pantry"
					_press_idx = pi
					_press_uid = -1
					_press_start_global = get_global_mouse_position()
					_press_dragged = false
					accept_event()
					return

			# 3. Check 4 storage bench slots
			for j: int in range(_storage_rects.size()):
				if _storage_rects[j].has_point(mb.position):
					if j < run_state.grid.storage.size():
						var inst: V2Types.DishInstance = run_state.grid.storage[j]
						_press_kind = "storage"
						_press_idx = j
						_press_uid = inst.uid
						_press_start_global = get_global_mouse_position()
						_press_dragged = false
						_emit_dish_hint(inst)
					accept_event()
					return
		else:
			if not _press_dragged:
				if _press_kind == "offer" and _press_idx >= 0 and _press_idx < _offer_rects.size():
					if _offer_rects[_press_idx].has_point(mb.position):
						offer_buy_requested.emit(_press_idx)
				elif _press_kind == "storage" and _press_uid >= 0 and _press_idx >= 0 and _press_idx < _storage_rects.size():
					if _storage_rects[_press_idx].has_point(mb.position):
						storage_dish_clicked.emit(_press_uid)
				elif _press_kind == "pantry" and _press_idx >= 0 and _press_idx < _pantry_rects.size():
					if _pantry_rects[_press_idx].has_point(mb.position):
						pantry_garnish_clicked.emit(_press_idx)
			_press_kind = ""
			_press_idx = -1
			_press_uid = -1
			_press_dragged = false

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if not _press_kind.is_empty() and not _press_dragged:
			var cur_g: Vector2 = get_global_mouse_position()
			if cur_g.distance_to(_press_start_global) >= 8.0:
				if _press_kind == "offer" and _press_idx >= 0 and _press_idx < run_state.shop_offers.size():
					var offer: Dictionary = run_state.shop_offers[_press_idx]
					var kind: String = str(offer.get("kind", "dish"))
					var cost: int = int(offer.get("cost", 999))
					if kind == "dish" and not bool(offer.get("sold", false)) and run_state.gold >= cost:
						var def: V2Types.DishDef = run_state.catalog.get_dish(str(offer.get("item_id", "")))
						if def != null:
							_press_dragged = true
							offer_drag_started.emit(_press_idx, def, cur_g)
							accept_event()
					elif kind == "garnish" and not bool(offer.get("sold", false)) and run_state.gold >= cost:
						var gdef: V2Types.GarnishDef = run_state.catalog.get_garnish(str(offer.get("item_id", "")))
						if gdef != null:
							_press_dragged = true
							garnish_offer_drag_started.emit(_press_idx, gdef, cur_g)
							accept_event()
				elif _press_kind == "pantry" and _press_idx >= 0 and _press_idx < run_state.garnish_pantry.size():
					var gdef2: V2Types.GarnishDef = run_state.catalog.get_garnish(run_state.garnish_pantry[_press_idx])
					if gdef2 != null:
						_press_dragged = true
						pantry_garnish_drag_started.emit(_press_idx, gdef2, cur_g)
						accept_event()
				elif _press_kind == "storage" and _press_uid >= 0:
					var inst: V2Types.DishInstance = run_state.grid.get_item_by_uid(_press_uid)
					if inst != null:
						_press_dragged = true
						storage_drag_started.emit(inst, cur_g)
						accept_event()
		elif _press_kind.is_empty():
			# Lightweight hover hint for shop cards
			for i: int in range(mini(_offer_rects.size(), run_state.shop_offers.size())):
				if _offer_rects[i].has_point(mm.position):
					_emit_offer_hint(run_state.shop_offers[i])
					break


func _emit_offer_hint(offer: Dictionary) -> void:
	if run_state == null or bool(offer.get("sold", false)):
		return
	var kind: String = str(offer.get("kind", "dish"))
	var item_id: String = str(offer.get("item_id", ""))
	if kind == "pouch":
		var pdef: V2Types.PouchDef = run_state.catalog.get_pouch(item_id)
		if pdef != null:
			hover_hint_changed.emit("【格子袋】%s (%d金) · %s" % [pdef.display_name, int(offer.get("cost", pdef.cost)), UiThemeV2.strip_emojis(pdef.description)])
	elif kind == "garnish":
		var gdef: V2Types.GarnishDef = run_state.catalog.get_garnish(item_id)
		if gdef != null:
			hover_hint_changed.emit("【调味瓶】%s (%d金) · 拖到盘面料理撒粉附魔！%s" % [gdef.display_name, int(offer.get("cost", gdef.cost)), UiThemeV2.strip_emojis(gdef.description)])
	else:
		var def: V2Types.DishDef = run_state.catalog.get_dish(item_id)
		if def != null:
			var o_star: int = clampi(int(offer.get("star", 1)), 1, V2Types.MAX_STAR)
			hover_hint_changed.emit("【商店】%s(%d星) %d金 · CD%.1fs · 耗%.1f · %s" % [def.display_name, o_star, int(offer.get("cost", def.cost)), def.cooldown, def.stamina_cost, UiThemeV2.strip_emojis(def.description)])


func _emit_dish_hint(inst: V2Types.DishInstance) -> void:
	if run_state == null or inst == null:
		return
	var def: V2Types.DishDef = run_state.catalog.get_dish(inst.dish_id)
	if def != null:
		hover_hint_changed.emit("【备菜区】%s(%d星) · 点击自动上盘或拖拽摆盘 · %s" % [def.display_name, inst.star, UiThemeV2.strip_emojis(def.description)])


# --- Smart Synergy Helper (Merge / Fusion Hint Badges on Shop Cards) ---

func _compute_offer_synergy_tag(dish_id: String, offer_star: int = 1) -> Dictionary:
	if run_state == null or run_state.grid == null:
		return {}
	var owned: Array[V2Types.DishInstance] = run_state.grid.get_all_items()
	var can_fuse: bool = false
	var can_merge: bool = false
	for inst: V2Types.DishInstance in owned:
		if run_state.catalog.find_recipe_for_pair(inst.dish_id, dish_id) != null:
			can_fuse = true
		if inst.dish_id == dish_id and inst.star == offer_star and inst.star < V2Types.MAX_STAR:
			can_merge = true
	if can_fuse:
		return {"text": "可融合!", "bg": UiThemeV2.RARITY_LEGEND_BORDER, "fg": UiThemeV2.CREAM_BG}
	if can_merge:
		return {"text": "可升星", "bg": UiThemeV2.RARITY_RARE_BORDER, "fg": UiThemeV2.CREAM_BG}
	return {}


# --- Drawing ---

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 10.0 or h < 10.0:
		return

	# Outer dark-walnut bakery wooden counter frame with cozy gingham mat inside!
	var panel_r := Rect2(Vector2(6.0, 2.0), Vector2(w - 12.0, h - 6.0))
	UiThemeV2.draw_rounded_box(self, panel_r, Color(0.35, 0.22, 0.14, 0.98), UiThemeV2.COCOA_DARK, 18.0, 2.8)
	UiThemeV2.draw_tiled_texture(self, panel_r.grow(-4.0), UiThemeV2.TEX_WOOD_PATH, Color(0.70, 0.50, 0.34, 0.32))
	var mat_r := Rect2(panel_r.position + Vector2(6.0, 52.0), Vector2(panel_r.size.x - 12.0, panel_r.size.y - 58.0))
	UiThemeV2.draw_rounded_box(self, mat_r, Color(0.982, 0.938, 0.862, 0.98), UiThemeV2.WOOD_MID, 14.0, 1.6)
	UiThemeV2.draw_tiled_texture(self, mat_r.grow(-4.0), UiThemeV2.TEX_GINGHAM_PATH, Color(1.0, 1.0, 1.0, 0.38))

	if run_state == null:
		return

	_draw_gold_pill()
	_draw_shop_offers()
	_draw_storage_bench()
	_draw_sell_zone()


func _draw_gold_pill() -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	var r := Rect2(Vector2(14.0, 8.0), Vector2(204.0, 42.0))
	UiThemeV2.draw_rounded_box(self, r, Color(1.0, 0.960, 0.840, 1.0), UiThemeV2.COL_FORTUNE.darkened(0.15), 14.0, 2.4)

	UiThemeV2.draw_status_icon(self, "gold", Vector2(r.position.x + 22.0, r.position.y + 21.0), 12.0)
	draw_string(
		f_bold,
		Vector2(r.position.x + 38.0, r.position.y + 28.0),
		"%d 金" % run_state.gold,
		HORIZONTAL_ALIGNMENT_LEFT,
		90.0,
		20,
		UiThemeV2.COCOA_DARK
	)

	var cap: int = 8 if run_state.relics.has("golden_interest") else 5
	var interest: int = mini(cap, int(run_state.gold / 10))
	var int_pill := Rect2(Vector2(r.end.x - 84.0, r.position.y + 8.0), Vector2(76.0, 26.0))
	var int_bg: Color = Color(0.94, 0.74, 0.18, 0.28) if interest > 0 else Color(0.84, 0.76, 0.66, 0.35)
	UiThemeV2.draw_rounded_box(self, int_pill, int_bg, UiThemeV2.COL_FORTUNE.darkened(0.12), 9.0, 1.4)
	draw_string(
		f_bold,
		Vector2(int_pill.position.x, int_pill.position.y + 18.0),
		"过关+%d息" % interest,
		HORIZONTAL_ALIGNMENT_CENTER,
		int_pill.size.x,
		12,
		UiThemeV2.COCOA_DARK
	)


func _draw_shop_offers() -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	for i: int in range(mini(_offer_rects.size(), run_state.shop_offers.size())):
		var r: Rect2 = _offer_rects[i]
		var offer: Dictionary = run_state.shop_offers[i]
		var sold: bool = bool(offer.get("sold", false))
		var locked: bool = bool(offer.get("locked", false))
		var on_sale: bool = bool(offer.get("on_sale", false))
		var cost: int = int(offer.get("cost", 0))
		var base_cost: int = int(offer.get("base_cost", cost))
		var offer_star: int = clampi(int(offer.get("star", 1)), 1, V2Types.MAX_STAR)
		var kind: String = str(offer.get("kind", "dish"))
		var item_id: String = str(offer.get("item_id", ""))

		if sold:
			UiThemeV2.draw_rounded_box(self, r, Color(0.90, 0.84, 0.76, 0.65), UiThemeV2.WOOD_MID, 14.0, 1.8)
			var stamp := Rect2(Vector2(r.position.x + 18.0, r.get_center().y - 16.0), Vector2(r.size.x - 36.0, 32.0))
			UiThemeV2.draw_rounded_box(self, stamp, Color(0.84, 0.76, 0.66, 0.85), UiThemeV2.COCOA_SOFT, 8.0, 1.6)
			draw_string(f_bold, Vector2(stamp.position.x, stamp.position.y + 21.0), "已售罄", HORIZONTAL_ALIGNMENT_CENTER, stamp.size.x, 14, UiThemeV2.COCOA_MID)
			continue

		var rarity: int = V2Types.Rarity.COMMON
		var title: String = ""
		var shape_kind: int = V2Types.ShapeKind.CELL_1X1
		var arch: int = -1
		var dish_def: V2Types.DishDef = null
		var pouch_def: V2Types.PouchDef = null
		var garnish_def: V2Types.GarnishDef = null

		if kind == "pouch":
			pouch_def = run_state.catalog.get_pouch(item_id)
			if pouch_def != null:
				rarity = pouch_def.rarity
				title = pouch_def.display_name
				shape_kind = pouch_def.shape_kind
		elif kind == "garnish":
			garnish_def = run_state.catalog.get_garnish(item_id)
			if garnish_def != null:
				rarity = garnish_def.rarity
				title = garnish_def.display_name
		else:
			dish_def = run_state.catalog.get_dish(item_id)
			if dish_def != null:
				rarity = dish_def.rarity
				title = dish_def.display_name
				shape_kind = dish_def.shape_kind
				arch = dish_def.archetype

		var bg_c: Color = UiThemeV2.get_rarity_bg(rarity)
		var rim_c: Color = UiThemeV2.get_rarity_border(rarity)
		var affordable: bool = (run_state.gold >= cost)

		# 4-tier Rarity (or 2★ Golden Offer!) outer glow
		if offer_star >= 2 or rarity >= V2Types.Rarity.RARE:
			var glow_p: float = 0.55 + 0.45 * sin(_anim_time * 3.8 + float(i))
			var g_col: Color = UiThemeV2.COL_CRIT_GOLD if offer_star >= 2 else rim_c
			var g_alpha: float = 0.44 if offer_star >= 2 else (0.24 if rarity == V2Types.Rarity.RARE else (0.36 if rarity == V2Types.Rarity.EPIC else 0.48))
			UiThemeV2.draw_rounded_box(
				self,
				r.grow(2.5),
				Color(g_col.r, g_col.g, g_col.b, g_alpha * 0.55 * glow_p),
				Color(g_col.r, g_col.g, g_col.b, minf(1.0, g_alpha * 2.2 * glow_p)),
				16.0,
				2.6 if offer_star >= 2 else 2.4
			)

		# Tactile 3D bottom lip + Main card body
		var card_border: Color = UiThemeV2.COL_CRIT_GOLD if (locked or offer_star >= 2) else rim_c
		var bw: float = 3.0 if (locked or offer_star >= 2 or rarity >= V2Types.Rarity.EPIC) else 2.0
		UiThemeV2.draw_rounded_box(self, Rect2(r.position + Vector2(0.0, 3.0), r.size), card_border.darkened(0.24), Color(0, 0, 0, 0), 14.0, 0.0)
		UiThemeV2.draw_rounded_box(self, r, bg_c, card_border, 14.0, bw)
		# Subtle top header band by archetype or pouch cell color + delicate creamy top gloss
		var band_col: Color = UiThemeV2.get_cell_accent(pouch_def.cell_kind) if pouch_def != null else (UiThemeV2.get_accent_color(garnish_def.accent_key) if garnish_def != null else UiThemeV2.get_archetype_color(arch))
		var band_r := Rect2(Vector2(r.position.x + 8.0, r.position.y + 3.0), Vector2(r.size.x - 16.0, 4.5))
		UiThemeV2.draw_rounded_box(self, band_r, Color(band_col.r, band_col.g, band_col.b, 0.82), Color(0, 0, 0, 0), 2.5, 0.0)
		UiThemeV2.draw_rounded_box(self, Rect2(Vector2(r.position.x + 12.0, r.position.y + 8.5), Vector2(r.size.x - 24.0, 3.0)), Color(1.0, 1.0, 1.0, 0.45), Color(0, 0, 0, 0), 2.0, 0.0)
		# Animated diagonal warm-gold foil sheen on 50% OFF sale & 2-Star cards
		if on_sale or offer_star >= 2:
			var sweep_t: float = fmod(_anim_time * 0.55 + float(i) * 0.27, 1.6)
			if sweep_t <= 1.0:
				var sx0: float = lerpf(r.position.x - 18.0, r.end.x + 12.0, sweep_t)
				var sx1: float = clampf(sx0 + 18.0, r.position.x + 4.0, r.end.x - 4.0)
				var sx0_c: float = clampf(sx0, r.position.x + 4.0, r.end.x - 4.0)
				var sx0_b: float = clampf(sx0 - 24.0, r.position.x + 4.0, r.end.x - 4.0)
				var sx1_b: float = clampf(sx0 - 6.0, r.position.x + 4.0, r.end.x - 4.0)
				if sx1 > sx0_c + 1.0 or sx1_b > sx0_b + 1.0:
					var sheen_col: Color = Color(1.0, 0.94, 0.62, 0.28) if offer_star >= 2 else Color(1.0, 0.96, 0.86, 0.24)
					var poly := PackedVector2Array([
						Vector2(sx0_c, r.position.y + 6.0),
						Vector2(sx1, r.position.y + 6.0),
						Vector2(sx1_b, r.end.y - 6.0),
						Vector2(sx0_b, r.end.y - 6.0),
					])
					draw_colored_polygon(poly, sheen_col)

		# Responsive vertical layout inside offer card (adapts cleanly to notch/safe-area heights)
		var price_h: float = 26.0
		var price_r := Rect2(Vector2(r.position.x + 9.0, r.end.y - price_h - 6.0), Vector2(r.size.x - 18.0, price_h))
		var sub_y: float = price_r.position.y - 5.0
		var title_y: float = sub_y - 16.0
		var art_top: float = r.position.y + 30.0
		var art_bot: float = title_y - 14.0
		var art_h: float = maxf(46.0, art_bot - art_top)
		var art_center := Vector2(r.get_center().x, art_top + art_h * 0.5)
		if pouch_def != null:
			_draw_pouch_preview_art(art_center, pouch_def)
			# Dedicated pouch tag (shifts below lock icon when 50% OFF badge occupies top-right!)
			var ptag := Rect2(Vector2(r.position.x + 5.0, r.position.y + 37.0), Vector2(46.0, 17.0)) if on_sale else Rect2(Vector2(r.position.x + 34.0, r.position.y + 10.0), Vector2(48.0, 18.0))
			UiThemeV2.draw_rounded_box(self, ptag, UiThemeV2.WOOD_DARK, UiThemeV2.COCOA_DARK, 6.5, 1.2)
			draw_string(f_bold, Vector2(ptag.position.x, ptag.position.y + (12.5 if on_sale else 13.5)), "格子袋", HORIZONTAL_ALIGNMENT_CENTER, ptag.size.x, 9 if on_sale else 10, UiThemeV2.CREAM_BG)
		elif garnish_def != null:
			_draw_garnish_bottle_art(art_center, garnish_def)
			var gtag := Rect2(Vector2(r.position.x + 5.0, r.position.y + 37.0), Vector2(46.0, 17.0)) if on_sale else Rect2(Vector2(r.position.x + 34.0, r.position.y + 10.0), Vector2(48.0, 18.0))
			UiThemeV2.draw_rounded_box(self, gtag, band_col, UiThemeV2.COCOA_DARK, 6.5, 1.2)
			draw_string(f_bold, Vector2(gtag.position.x, gtag.position.y + (12.5 if on_sale else 13.5)), "调味瓶", HORIZONTAL_ALIGNMENT_CENTER, gtag.size.x, 9 if on_sale else 10, UiThemeV2.CREAM_BG)
		elif dish_def != null:
			if offer_star >= 2:
				draw_circle(art_center, 34.0, Color(1.0, 0.86, 0.28, 0.34))
			var tex: Texture2D = UiThemeV2.load_texture_cached(dish_def.sprite_path)
			if tex != null:
				var icon_sz: float = clampf(art_h * 0.96, 52.0, 72.0)
				draw_texture_rect(tex, Rect2(art_center - Vector2(icon_sz, icon_sz) * 0.5, Vector2(icon_sz, icon_sz)), false, Color.WHITE)
			# Mini shape footprint indicator (bottom-right of art area)
			_draw_mini_shape_dots(Vector2(r.end.x - 28.0, art_bot - 4.0), shape_kind, band_col)
			# Distinct Star Tier Badge (top-right, or directly below 50%OFF if on sale!)
			var star_pill_w: float = 10.0 + float(offer_star) * 11.5
			var star_y: float = r.position.y + (29.0 if on_sale else 7.0)
			_draw_star_badge_pill(Vector2(r.end.x - star_pill_w - 6.0, star_y), offer_star)
			# Synergy hint badge ("可融合!" / "可升星") placed cleanly below top-left lock to never collide with 50%OFF
			var syn: Dictionary = _compute_offer_synergy_tag(dish_def.id, offer_star)
			if not syn.is_empty():
				var s_pill := Rect2(Vector2(r.position.x + 5.0, r.position.y + 37.0), Vector2(46.0, 17.0))
				UiThemeV2.draw_rounded_box(self, s_pill, syn["bg"] as Color, UiThemeV2.COCOA_DARK, 6.0, 1.2)
				draw_string(f_bold, Vector2(s_pill.position.x, s_pill.position.y + 12.5), str(syn["text"]), HORIZONTAL_ALIGNMENT_CENTER, s_pill.size.x, 9, syn["fg"] as Color)

		# Top-left Padlock Toggle Button (compact 24x24 visual badge for crisp 6-slot spacing)
		var visual_lock := Rect2(_lock_rects[i].position + Vector2(2.0, 2.0), Vector2(24.0, 24.0))
		_draw_padlock_button(visual_lock, locked)

		# Top-right 50% OFF Crimson Sale Badge!
		if on_sale:
			var sale_r := Rect2(Vector2(r.end.x - 48.0, r.position.y + 6.0), Vector2(44.0, 18.0))
			UiThemeV2.draw_rounded_box(self, sale_r, UiThemeV2.COL_CRIT_RED, UiThemeV2.COL_CRIT_GOLD, 6.0, 1.5)
			draw_string(f_bold, Vector2(sale_r.position.x, sale_r.position.y + 13.0), "半价", HORIZONTAL_ALIGNMENT_CENTER, sale_r.size.x, 10, UiThemeV2.CREAM_BG)

		# Dish / Pouch / Garnish Title + Sub-stat line (narrow-safe for 6-slot 720px layout)
		var name_sz: int = 11 if title.length() <= 5 else 10
		draw_string(f_bold, Vector2(r.position.x + 3.0, title_y), title, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 6.0, name_sz, UiThemeV2.COCOA_DARK)

		var sub_txt: String = ""
		if pouch_def != null:
			sub_txt = V2Types.cell_kind_label(pouch_def.cell_kind)
		elif garnish_def != null:
			sub_txt = "不占格·拖撒"
		elif dish_def != null:
			sub_txt = "%s · %.1fs" % [V2Types.archetype_label(dish_def.archetype), dish_def.cooldown]
		draw_string(UiThemeV2.get_font_regular(), Vector2(r.position.x + 3.0, sub_y), sub_txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 6.0, 10, UiThemeV2.COCOA_MID)

		# Bottom Price Pill (3D tactile clay button lip + subtle glossy top shine!)
		var p_bg: Color = UiThemeV2.COL_SUCCESS if affordable else Color(0.76, 0.34, 0.30, 0.85)
		if on_sale and affordable:
			p_bg = UiThemeV2.COL_CRIT_RED
		UiThemeV2.draw_rounded_box(self, Rect2(price_r.position + Vector2(0.0, 2.4), price_r.size), p_bg.darkened(0.32), Color(0, 0, 0, 0), 9.0, 0.0)
		UiThemeV2.draw_rounded_box(self, price_r, p_bg, UiThemeV2.COCOA_DARK, 9.0, 1.5)
		UiThemeV2.draw_rounded_box(self, Rect2(price_r.position + Vector2(5.0, 2.0), Vector2(price_r.size.x - 10.0, 4.0)), Color(1.0, 1.0, 1.0, 0.32), Color(0, 0, 0, 0), 2.5, 0.0)
		UiThemeV2.draw_status_icon(self, "gold", Vector2(price_r.position.x + 13.0, price_r.get_center().y), 6.5)
		var price_str: String = "%d金" % cost
		if on_sale and base_cost > cost:
			price_str = "%d金(原%d)" % [cost, base_cost]
		draw_string(f_bold, Vector2(price_r.position.x + 16.0, price_r.position.y + 18.0), price_str, HORIZONTAL_ALIGNMENT_CENTER, price_r.size.x - 18.0, 11 if not on_sale else 9, UiThemeV2.CREAM_BG)


func _draw_pouch_preview_art(center: Vector2, pouch: V2Types.PouchDef) -> void:
	var cells: Array[Vector2i] = V2Types.shape_base_cells(pouch.shape_kind)
	var max_x: int = 0
	var max_y: int = 0
	for c: Vector2i in cells:
		max_x = maxi(max_x, c.x)
		max_y = maxi(max_y, c.y)
	var unit: float = 28.0
	var total_w: float = float(max_x + 1) * unit
	var total_h: float = float(max_y + 1) * unit
	var origin: Vector2 = center - Vector2(total_w, total_h) * 0.5 + Vector2(0.0, 6.0)
	var fill_c: Color = UiThemeV2.get_cell_fill(pouch.cell_kind)
	var acc_c: Color = UiThemeV2.get_cell_accent(pouch.cell_kind)
	var icon_key: String = ""
	if pouch.cell_kind == V2Types.CellKind.HASTE:
		icon_key = "heat"
	elif pouch.cell_kind == V2Types.CellKind.SWEET:
		icon_key = "sweet"
	elif pouch.cell_kind == V2Types.CellKind.FORTUNE:
		icon_key = "gold"
	elif pouch.cell_kind == V2Types.CellKind.SPICE_GRILL:
		icon_key = "spice"

	for c: Vector2i in cells:
		var cr := Rect2(origin + Vector2(float(c.x) * unit + 1.5, float(c.y) * unit + 1.5), Vector2(unit - 3.0, unit - 3.0))
		UiThemeV2.draw_rounded_box(self, cr, fill_c, acc_c, 6.0, 2.0)
		if not icon_key.is_empty():
			UiThemeV2.draw_status_icon(self, icon_key, cr.get_center(), 6.5)


func _draw_garnish_bottle_art(center: Vector2, gdef: V2Types.GarnishDef) -> void:
	var acc: Color = UiThemeV2.get_accent_color(gdef.accent_key)
	var f_bold: Font = UiThemeV2.get_font_bold()
	# Cork stopper + bottle neck + rounded glass flask body
	var cork := Rect2(center + Vector2(-8.0, -28.0), Vector2(16.0, 9.0))
	UiThemeV2.draw_rounded_box(self, cork, UiThemeV2.WOOD_MID, UiThemeV2.COCOA_DARK, 3.0, 1.5)
	var neck := Rect2(center + Vector2(-10.0, -20.0), Vector2(20.0, 9.0))
	UiThemeV2.draw_rounded_box(self, neck, Color(0.98, 0.96, 0.90, 0.96), UiThemeV2.COCOA_DARK, 3.0, 1.5)
	var body := Rect2(center + Vector2(-20.0, -12.0), Vector2(40.0, 38.0))
	UiThemeV2.draw_rounded_box(self, body, acc.lightened(0.45), UiThemeV2.COCOA_DARK, 12.0, 2.2)
	var liquid := Rect2(center + Vector2(-16.0, -2.0), Vector2(32.0, 24.0))
	UiThemeV2.draw_rounded_box(self, liquid, acc, Color(0, 0, 0, 0), 8.0, 0.0)
	draw_circle(center + Vector2(0.0, 10.0), 11.0, UiThemeV2.CREAM_BG)
	draw_arc(center + Vector2(0.0, 10.0), 11.0, 0.0, TAU, 18, UiThemeV2.COCOA_DARK, 1.6, true)
	draw_string(f_bold, Vector2(center.x - 10.0, center.y + 15.0), gdef.short_tag, HORIZONTAL_ALIGNMENT_CENTER, 20.0, 12, UiThemeV2.COCOA_DARK)


func _draw_mini_shape_dots(origin: Vector2, shape_kind: int, col: Color) -> void:
	var cells: Array[Vector2i] = V2Types.shape_base_cells(shape_kind)
	var u: float = 9.0
	for c: Vector2i in cells:
		var r := Rect2(origin + Vector2(float(c.x) * u, float(c.y) * u), Vector2(u - 2.0, u - 2.0))
		UiThemeV2.draw_rounded_box(self, r, col, UiThemeV2.COCOA_DARK, 2.0, 1.0)


func _draw_star_badge_pill(pos: Vector2, star_lv: int) -> void:
	var lv: int = clampi(star_lv, 1, V2Types.MAX_STAR)
	var step_x: float = 11.5
	var pill_w: float = 10.0 + float(lv) * step_x
	var pill_h: float = 17.0
	var pr := Rect2(pos, Vector2(pill_w, pill_h))
	var bg: Color = Color(0.36, 0.24, 0.16, 0.90)
	var rim: Color = Color(0.86, 0.72, 0.52, 0.95)
	var sc_col: Color = Color(1.0, 0.88, 0.45, 1.0)
	if lv == 2:
		bg = Color(0.76, 0.42, 0.08, 0.96)
		rim = Color(1.0, 0.90, 0.42, 1.0)
		sc_col = Color(1.0, 0.95, 0.58, 1.0)
	elif lv >= 3:
		bg = Color(0.62, 0.16, 0.42, 0.96)
		rim = UiThemeV2.COL_CRIT_GOLD
		sc_col = UiThemeV2.COL_CRIT_GOLD
	UiThemeV2.draw_rounded_box(self, pr, bg, rim, 8.0, 1.4)
	var cy: float = pr.position.y + pill_h * 0.5
	for i: int in range(lv):
		UiThemeV2.draw_star(self, Vector2(pr.position.x + 10.5 + float(i) * step_x, cy), 5.0, sc_col, UiThemeV2.COCOA_DARK, true, 1.0)


func _draw_padlock_button(rect: Rect2, locked: bool) -> void:
	var bg: Color = UiThemeV2.COL_CRIT_GOLD if locked else Color(1.0, 0.97, 0.91, 0.92)
	var rim: Color = UiThemeV2.COCOA_DARK if locked else UiThemeV2.WOOD_DARK
	UiThemeV2.draw_rounded_box(self, rect, bg, rim, 7.0, 1.6)
	var c: Vector2 = rect.get_center()
	# Padlock shackle arc
	var shackle_x: float = c.x if locked else (c.x + 2.0)
	draw_arc(Vector2(shackle_x, c.y - 3.5), 4.8, PI, TAU, 10, UiThemeV2.COCOA_DARK, 2.0, true)
	# Padlock body
	var body := Rect2(Vector2(c.x - 6.0, c.y - 2.0), Vector2(12.0, 9.5))
	var body_col: Color = UiThemeV2.COCOA_DARK if locked else UiThemeV2.WOOD_MID
	UiThemeV2.draw_rounded_box(self, body, body_col, UiThemeV2.COCOA_DARK, 2.5, 1.2)
	draw_circle(Vector2(c.x, c.y + 2.5), 1.6, UiThemeV2.CREAM_BG)


func _draw_storage_bench() -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	var border_c: Color = UiThemeV2.COL_SUCCESS if _storage_hovered else UiThemeV2.WOOD_DARK
	var bg_c: Color = Color(0.92, 0.98, 0.92, 0.96) if _storage_hovered else Color(0.935, 0.855, 0.745, 0.95)
	UiThemeV2.draw_rounded_box(self, _storage_panel_rect, bg_c, border_c, 14.0, 2.4 if _storage_hovered else 2.0)

	var used: int = run_state.grid.storage.size()
	var overflow_tag: String = " (+%d溢出)" % (used - V2Types.STORAGE_CAPACITY) if used > V2Types.STORAGE_CAPACITY else ""
	var hdr: String = "备菜区 %d/%d%s · 拖上盘或点选" % [mini(used, V2Types.STORAGE_CAPACITY), V2Types.STORAGE_CAPACITY, overflow_tag]
	if _storage_hovered:
		hdr = "松手收入备菜区 (%d/%d)" % [used, V2Types.STORAGE_CAPACITY]
	draw_string(
		f_bold,
		Vector2(_storage_panel_rect.position.x + 10.0, _storage_panel_rect.position.y + 18.0),
		hdr,
		HORIZONTAL_ALIGNMENT_LEFT,
		_storage_panel_rect.size.x - 20.0,
		12,
		UiThemeV2.COL_SUCCESS.darkened(0.2) if _storage_hovered else UiThemeV2.COCOA_DARK
	)

	# Owned Garnish Pantry chips along right side of bench header (draggable onto board dishes!)
	_pantry_rects.clear()
	if not run_state.garnish_pantry.is_empty():
		var chip_w: float = 42.0
		var chip_h: float = 19.0
		var chip_gap: float = 4.0
		var show_p: int = mini(5, run_state.garnish_pantry.size())
		var px_right: float = _storage_panel_rect.end.x - 8.0
		var py: float = _storage_panel_rect.position.y + 3.0
		for pi: int in range(show_p):
			var gid_p: String = run_state.garnish_pantry[pi]
			var gdef_p: V2Types.GarnishDef = run_state.catalog.get_garnish(gid_p)
			var acc_p: Color = UiThemeV2.get_accent_color(gdef_p.accent_key) if gdef_p != null else UiThemeV2.COL_FORTUNE
			var rx: float = px_right - float(show_p - pi) * chip_w - float(show_p - 1 - pi) * chip_gap
			var pr := Rect2(Vector2(rx, py), Vector2(chip_w, chip_h))
			_pantry_rects.append(pr)
			UiThemeV2.draw_rounded_box(self, pr, acc_p, UiThemeV2.COCOA_DARK, 7.0, 1.4)
			var lbl: String = "瓶·" + (gdef_p.short_tag if gdef_p != null else "调")
			draw_string(f_bold, Vector2(pr.position.x, pr.position.y + 14.0), lbl, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 10, UiThemeV2.CREAM_BG)

	for j: int in range(_storage_rects.size()):
		var sr: Rect2 = _storage_rects[j]
		if j >= run_state.grid.storage.size():
			UiThemeV2.draw_rounded_box(self, sr, Color(0.86, 0.77, 0.66, 0.56), Color(0.68, 0.54, 0.40, 0.32), 10.0, 1.1)
			draw_string(UiThemeV2.get_font_regular(), Vector2(sr.position.x, sr.get_center().y + 4.0), "空备菜格", HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 11, UiThemeV2.COCOA_SOFT)
			continue

		var inst: V2Types.DishInstance = run_state.grid.storage[j]
		var def: V2Types.DishDef = run_state.catalog.get_dish(inst.dish_id)
		if def == null:
			continue
		var is_sel: bool = (inst.uid == selected_storage_uid)
		var is_dragged: bool = (inst.uid == _dragged_storage_uid)
		var alpha: float = 0.35 if is_dragged else 1.0
		var bg: Color = UiThemeV2.get_rarity_bg(def.rarity)
		bg.a *= alpha
		var rim: Color = UiThemeV2.COL_CRIT_GOLD if is_sel else UiThemeV2.get_rarity_border(def.rarity)
		UiThemeV2.draw_rounded_box(self, sr, bg, rim, 10.0, 2.8 if is_sel else 2.0)

		var tex: Texture2D = UiThemeV2.load_texture_cached(def.sprite_path)
		if tex != null:
			var isz: float = 50.0
			var ic := Vector2(sr.get_center().x, sr.position.y + 33.0)
			draw_texture_rect(tex, Rect2(ic - Vector2(isz, isz) * 0.5, Vector2(isz, isz)), false, Color(1.0, 1.0, 1.0, alpha))

		# Distinct pill-backed star badge top-left (matches board & shop cards)
		_draw_star_badge_pill(Vector2(sr.position.x + 4.0, sr.position.y + 4.0), inst.star)

		# Mini shape indicator top-right
		_draw_mini_shape_dots(Vector2(sr.end.x - 22.0, sr.position.y + 6.0), def.shape_kind, UiThemeV2.get_archetype_color(def.archetype))

		# Bottom name pill
		var np := Rect2(Vector2(sr.position.x + 4.0, sr.end.y - 20.0), Vector2(sr.size.x - 8.0, 16.0))
		UiThemeV2.draw_rounded_box(self, np, Color(0.294, 0.180, 0.125, 0.85 * alpha), Color(1.0, 0.93, 0.78, 0.45), 6.0, 1.0)
		var fsz: int = 10 if def.display_name.length() <= 5 else 9
		draw_string(f_bold, Vector2(np.position.x + 1.0, np.position.y + 12.0), def.display_name, HORIZONTAL_ALIGNMENT_CENTER, np.size.x - 2.0, fsz, Color(1.0, 0.98, 0.93, alpha))


func _draw_sell_zone() -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	var r: Rect2 = _sell_zone_rect

	if _drag_in_progress:
		var pulse: float = 0.65 + 0.35 * sin(_anim_time * 8.0)
		var bg: Color = Color(0.92, 0.24, 0.22, 0.92) if _sell_hovered else Color(0.96, 0.84, 0.72, 0.96)
		var rim: Color = UiThemeV2.COL_CRIT_GOLD if _sell_hovered else Color(0.90, 0.30, 0.24, 0.75 + 0.25 * pulse)
		UiThemeV2.draw_rounded_box(self, r, bg, rim, 14.0, 3.2 if _sell_hovered else 2.4)
		var txt_col: Color = UiThemeV2.CREAM_BG if _sell_hovered else UiThemeV2.COL_DANGER
		UiThemeV2.draw_status_icon(self, "gold", Vector2(r.get_center().x, r.position.y + 30.0), 15.0)
		draw_string(f_bold, Vector2(r.position.x + 6.0, r.position.y + 68.0), "松手出售!" if _sell_hovered else "拖入此处出售", HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 12.0, 17, txt_col)
		draw_string(f_bold, Vector2(r.position.x + 6.0, r.position.y + 96.0), "+%d 金币" % _sell_refund_preview, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 12.0, 19, UiThemeV2.COL_CRIT_GOLD if _sell_hovered else UiThemeV2.COCOA_DARK)
	else:
		UiThemeV2.draw_soft_pill(self, r, Color(0.945, 0.875, 0.775, 0.90), Color(0.68, 0.54, 0.40, 0.52), 14.0, false)
		UiThemeV2.draw_status_icon(self, "gold", Vector2(r.get_center().x, r.position.y + 32.0), 13.0)
		draw_string(f_bold, Vector2(r.position.x + 6.0, r.position.y + 68.0), "拖拽出售区", HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 12.0, 15, UiThemeV2.COCOA_DARK)
		draw_string(UiThemeV2.get_font_regular(), Vector2(r.position.x + 6.0, r.position.y + 92.0), "拖入回收 60% 金币", HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 12.0, 12, UiThemeV2.COCOA_MID)
