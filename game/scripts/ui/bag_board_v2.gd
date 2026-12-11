class_name BagBoardV2
extends Control

signal dish_selected(uid: int)
signal board_drag_started(inst: V2Types.DishInstance, global_pos: Vector2)
signal dish_rotate_requested(uid: int)
signal dish_to_storage_requested(uid: int)
signal dish_inspect_requested(uid: int)
signal relic_clicked(relic_id: String)
signal synergies_clicked()
signal board_guide_requested()
signal empty_cell_clicked(cell_pos: Vector2i)
signal instant_fuse_requested(link_index: int)
signal pouch_place_requested(pos: Vector2i, rotation: int)
signal pouch_rotate_requested()
signal pouch_auto_place_requested()
signal board_undo_requested()
signal lobby_requested()

var run_state: RunStateV2 = null
var grid: BagGrid = null
var catalog: ItemCatalog = null

var cell_px: float = 72.0
var board_origin: Vector2 = Vector2(144.0, 46.0)
var battle_active: bool = false
var selected_uid: int = -1
var _inspect_override: String = ""

# Pending pouch placement state
var _pouch_def: V2Types.PouchDef = null
var _pouch_rot: int = 0
var _pouch_hover_cell: Vector2i = Vector2i(-1, -1)

# Active drag preview state (driven by main.gd across board/shop/bench)
var _drag_active: bool = false
var _drag_inst: V2Types.DishInstance = null
var _drag_def: V2Types.DishDef = null
var _drag_rot: int = 0
var _drag_ignore_uid: int = -1
var _drag_hover_cell: Vector2i = Vector2i(-1, -1)
var _drag_can_place: bool = false
var _drag_can_swap: bool = false
var _drag_swap_uids: Array[int] = []
var _drag_merge_target: V2Types.DishInstance = null

# Local pointer drag initiation
var _press_candidate_uid: int = -1
var _press_start_global: Vector2 = Vector2.ZERO
var _press_is_dragging: bool = false

# Cached board visual stats & interactive hit zones
var _anim_time: float = 0.0
var _idle_overlay_accum: float = 0.0
var _active_star_links: int = 0
var _fusion_dish_count: int = 0
var _fusion_links: Array[V2Types.FusionLink] = []
var _fusion_badge_rects: Array[Rect2] = []
var _fusion_strip_rects: Array[Dictionary] = [] # {"rect": Rect2, "index": int}
var _relic_hit_rects: Array[Dictionary] = [] # {"rect": Rect2, "id": String}
var _synergy_hit_rect: Rect2 = Rect2()
var _fusion_vfx: Array[Dictionary] = [] # {"a": Vector2, "b": Vector2, "c": Vector2, "t": float}
var _relay_vfx: Array[Dictionary] = [] # {"a": Vector2, "b": Vector2, "t": float}
var _garnish_drag_active: bool = false
var _garnish_drag_id: String = ""
var _garnish_hover_uid: int = -1
var _stamina_gen_ps: float = 1.55
var _stamina_use_ps: float = 0.0

# Scene child layers & buttons
var _tiles_root: Control = null
var _overlay_layer: Control = null
var _tile_by_uid: Dictionary = {} # uid -> DishTileV2

var _btn_rotate: Button = null
var _btn_store: Button = null
var _btn_inspect: Button = null
var _btn_fuse: Button = null
var _btn_auto_pouch: Button = null
var _btn_undo: Button = null
var _btn_guide: Button = null
var _btn_chef: Button = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiThemeV2.get_theme()

	_tiles_root = Control.new()
	_tiles_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tiles_root.z_index = 2
	add_child(_tiles_root)

	# Drawn ABOVE DishTiles so flowing golden fusion links, star beams & drag/pouch ghosts stay crystal clear
	_overlay_layer = Control.new()
	_overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.z_index = 6
	_overlay_layer.draw.connect(_draw_overlay)
	add_child(_overlay_layer)

	_build_buttons()
	_layout_board()


func _build_buttons() -> void:
	_btn_guide = Button.new()
	_btn_guide.text = "规则"
	_btn_guide.focus_mode = Control.FOCUS_NONE
	_btn_guide.z_index = 8
	_btn_guide.add_theme_font_size_override("font_size", 12)
	_btn_guide.pressed.connect(func() -> void: board_guide_requested.emit())
	UiThemeV2.style_action_button(_btn_guide, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_WARM, UiThemeV2.COCOA_DARK)
	add_child(_btn_guide)

	_btn_undo = Button.new()
	_btn_undo.text = "撤销"
	_btn_undo.focus_mode = Control.FOCUS_NONE
	_btn_undo.z_index = 8
	_btn_undo.add_theme_font_size_override("font_size", 13)
	_btn_undo.pressed.connect(func() -> void: board_undo_requested.emit())
	add_child(_btn_undo)

	_btn_chef = Button.new()
	_btn_chef.text = "< 回大厅"
	_btn_chef.focus_mode = Control.FOCUS_NONE
	_btn_chef.z_index = 8
	_btn_chef.add_theme_font_size_override("font_size", 12)
	_btn_chef.pressed.connect(func() -> void: lobby_requested.emit())
	add_child(_btn_chef)

	_btn_rotate = Button.new()
	_btn_rotate.text = "旋转" if OS.has_feature("mobile") else "旋转(R)"
	_btn_rotate.focus_mode = Control.FOCUS_NONE
	_btn_rotate.z_index = 8
	_btn_rotate.add_theme_font_size_override("font_size", 13)
	_btn_rotate.pressed.connect(_on_rotate_btn_pressed)
	add_child(_btn_rotate)

	_btn_store = Button.new()
	_btn_store.text = "收备菜"
	_btn_store.focus_mode = Control.FOCUS_NONE
	_btn_store.z_index = 8
	_btn_store.add_theme_font_size_override("font_size", 13)
	_btn_store.pressed.connect(_on_store_btn_pressed)
	add_child(_btn_store)

	_btn_inspect = Button.new()
	_btn_inspect.text = "详情"
	_btn_inspect.focus_mode = Control.FOCUS_NONE
	_btn_inspect.z_index = 8
	_btn_inspect.add_theme_font_size_override("font_size", 13)
	_btn_inspect.pressed.connect(_on_inspect_btn_pressed)
	add_child(_btn_inspect)

	_btn_fuse = Button.new()
	_btn_fuse.text = "2金催熟"
	_btn_fuse.focus_mode = Control.FOCUS_NONE
	_btn_fuse.z_index = 8
	_btn_fuse.add_theme_font_size_override("font_size", 13)
	_btn_fuse.pressed.connect(_on_fuse_btn_pressed)
	add_child(_btn_fuse)

	_btn_auto_pouch = Button.new()
	_btn_auto_pouch.text = "一键拼袋"
	_btn_auto_pouch.focus_mode = Control.FOCUS_NONE
	_btn_auto_pouch.z_index = 8
	_btn_auto_pouch.add_theme_font_size_override("font_size", 13)
	_btn_auto_pouch.pressed.connect(func() -> void: pouch_auto_place_requested.emit())
	add_child(_btn_auto_pouch)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_board()


func _layout_board() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(320.0, size.y)
	var top_area_h: float = 72.0 # Row 1 (status/buttons) + Row 2 (unified relics & fusion strip)
	var bottom_bar_h: float = 44.0
	var avail_w: float = w - 34.0
	var avail_h: float = maxf(220.0, h - top_area_h - bottom_bar_h - 18.0)

	cell_px = floorf(minf(avail_w / float(V2Types.GRID_COLS), avail_h / float(V2Types.GRID_ROWS)))
	cell_px = clampf(cell_px, 56.0, 108.0)

	var grid_w: float = cell_px * float(V2Types.GRID_COLS)
	var grid_h: float = cell_px * float(V2Types.GRID_ROWS)
	var gx: float = floorf((w - grid_w) * 0.5)
	var gy: float = floorf(top_area_h + 6.0 + (avail_h - grid_h) * 0.5)
	board_origin = Vector2(gx, gy)

	if _tiles_root != null:
		_tiles_root.position = Vector2.ZERO
		_tiles_root.size = Vector2(w, h)
	if _overlay_layer != null:
		_overlay_layer.position = Vector2.ZERO
		_overlay_layer.size = Vector2(w, h)

	# Top-right compact Guide + Back-to-Lobby buttons
	if _btn_chef != null:
		_btn_chef.position = Vector2(w - 98.0, 4.0)
		_btn_chef.size = Vector2(84.0, 29.0)
	if _btn_guide != null:
		_btn_guide.position = Vector2(w - 160.0, 4.0)
		_btn_guide.size = Vector2(56.0, 29.0)

	# Bottom-right contextual action buttons inside inspect strip
	var bar_y: float = h - bottom_bar_h + 6.0
	var btn_h: float = 32.0
	if _btn_fuse != null:
		_btn_fuse.position = Vector2(w - 92.0, bar_y)
		_btn_fuse.size = Vector2(74.0, btn_h)
	if _btn_auto_pouch != null:
		_btn_auto_pouch.position = Vector2(w - 102.0, bar_y)
		_btn_auto_pouch.size = Vector2(84.0, btn_h)
	if _btn_rotate != null:
		_btn_rotate.position = Vector2(w - 168.0, bar_y)
		_btn_rotate.size = Vector2(70.0, btn_h)
	if _btn_store != null:
		_btn_store.position = Vector2(w - 236.0, bar_y)
		_btn_store.size = Vector2(62.0, btn_h)
	if _btn_inspect != null:
		_btn_inspect.position = Vector2(w - 294.0, bar_y)
		_btn_inspect.size = Vector2(52.0, btn_h)

	_reposition_tiles()
	_refresh_buttons_visibility()
	queue_redraw()
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()


# --- Public Sync & Query API ---

func bind_state(p_run_state: RunStateV2) -> void:
	run_state = p_run_state
	if run_state != null:
		grid = run_state.grid
		catalog = run_state.catalog
	else:
		grid = null
		catalog = null
	refresh_board()


func set_inspect_message(msg: String) -> void:
	_inspect_override = msg
	queue_redraw()


func set_selected_uid(uid: int) -> void:
	selected_uid = uid
	_inspect_override = ""
	_update_tile_selection_and_star_highlights()
	_refresh_buttons_visibility()
	queue_redraw()
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()


func set_pouch_preview(pouch_def: V2Types.PouchDef, rotation: int) -> void:
	_pouch_def = pouch_def
	_pouch_rot = posmod(rotation, 4)
	if _pouch_def != null and grid != null:
		if _pouch_hover_cell.x < 0 or not grid.can_place_pouch(_pouch_def, _pouch_hover_cell, _pouch_rot):
			var auto_spot: Dictionary = grid.find_auto_pouch_placement(_pouch_def)
			if not auto_spot.is_empty():
				_pouch_hover_cell = auto_spot["pos"] as Vector2i
				_pouch_rot = int(auto_spot["rot"])
	else:
		_pouch_hover_cell = Vector2i(-1, -1)
	_refresh_buttons_visibility()
	queue_redraw()
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()


func update_drag_preview(
	inst: V2Types.DishInstance,
	dish_def: V2Types.DishDef,
	rotation: int,
	global_pos: Vector2,
	ignore_uid: int = -1,
	offer_star: int = 1
) -> void:
	_drag_active = (dish_def != null)
	_drag_inst = inst
	_drag_def = dish_def
	_drag_rot = posmod(rotation, 4)
	_drag_ignore_uid = ignore_uid
	_drag_can_place = false
	_drag_can_swap = false
	_drag_swap_uids.clear()
	_drag_merge_target = null
	_drag_hover_cell = Vector2i(-1, -1)

	if _drag_active and grid != null:
		var local_p: Vector2 = global_pos - global_position
		var anchor: Vector2i = _screen_to_anchor_cell(local_p, _drag_def.shape_kind, _drag_rot)
		if grid.is_in_bounds(anchor):
			_drag_hover_cell = anchor
			var raw_cell: Vector2i = screen_to_cell(global_pos)
			var probe: V2Types.DishInstance = _drag_inst
			if probe == null:
				probe = V2Types.DishInstance.new()
				probe.uid = -999
				probe.dish_id = _drag_def.id
				probe.star = clampi(offer_star, 1, V2Types.MAX_STAR)
			if grid.is_in_bounds(raw_cell):
				_drag_merge_target = grid.can_merge_at(probe, raw_cell)
			if _drag_merge_target == null:
				_drag_can_place = grid.can_place(probe, anchor, _drag_rot, ignore_uid)
				if not _drag_can_place and _drag_inst != null:
					var swap_plan: Dictionary = grid.plan_swap_place(_drag_inst, anchor, _drag_rot)
					if bool(swap_plan.get("ok", false)) and bool(swap_plan.get("is_swap", false)):
						_drag_can_swap = true
						var ouids: Array = swap_plan.get("overlapped_uids", []) as Array
						for ov: Variant in ouids:
							_drag_swap_uids.append(int(ov))

	_update_tile_selection_and_star_highlights()
	queue_redraw()
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()


func clear_drag_preview() -> void:
	_drag_active = false
	_drag_inst = null
	_drag_def = null
	_drag_ignore_uid = -1
	_drag_hover_cell = Vector2i(-1, -1)
	_drag_can_place = false
	_drag_can_swap = false
	_drag_swap_uids.clear()
	_drag_merge_target = null
	_press_candidate_uid = -1
	_press_is_dragging = false
	for uid_key: Variant in _tile_by_uid.keys():
		var t: DishTileV2 = _tile_by_uid[uid_key] as DishTileV2
		if t != null:
			t.modulate = Color.WHITE
	_update_tile_selection_and_star_highlights()
	queue_redraw()
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()


func get_drag_drop_target() -> Dictionary:
	return {
		"cell": _drag_hover_cell,
		"can_place": _drag_can_place,
		"can_swap": _drag_can_swap,
		"merge_target": _drag_merge_target,
		"rotation": _drag_rot,
	}


func is_global_point_in_grid(global_pos: Vector2) -> bool:
	var local_p: Vector2 = global_pos - global_position
	var grid_rect := Rect2(
		board_origin - Vector2(14.0, 14.0),
		Vector2(cell_px * float(V2Types.GRID_COLS) + 28.0, cell_px * float(V2Types.GRID_ROWS) + 28.0)
	)
	return grid_rect.has_point(local_p)


func screen_to_cell(global_pos: Vector2) -> Vector2i:
	var local_p: Vector2 = global_pos - global_position - board_origin
	var cx: int = int(floorf(local_p.x / cell_px))
	var cy: int = int(floorf(local_p.y / cell_px))
	return Vector2i(cx, cy)


func set_tile_drag_dim(uid: int, dimmed: bool) -> void:
	if _tile_by_uid.has(uid):
		var t: DishTileV2 = _tile_by_uid[uid] as DishTileV2
		if t != null:
			t.modulate = Color(1.0, 1.0, 1.0, 0.28) if dimmed else Color.WHITE


func play_tile_bounce(uid: int, strength: float = 1.0) -> void:
	if _tile_by_uid.has(uid):
		var t: DishTileV2 = _tile_by_uid[uid] as DishTileV2
		if t != null:
			t.play_drop_bounce(strength)


func refresh_board() -> void:
	if _tiles_root == null or grid == null or catalog == null:
		return
	for child: Node in _tiles_root.get_children():
		child.queue_free()
	_tile_by_uid.clear()
	_active_star_links = 0
	_fusion_dish_count = 0

	_fusion_links = grid.detect_fusion_links()
	var fusion_uids: Dictionary = {}
	for lk: V2Types.FusionLink in _fusion_links:
		fusion_uids[lk.uid_a] = true
		fusion_uids[lk.uid_b] = true

	var items: Array[V2Types.DishInstance] = grid.get_all_board_items()
	var selected_still_exists: bool = false
	for inst: V2Types.DishInstance in items:
		if inst.uid == selected_uid:
			selected_still_exists = true
		var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
		if def == null:
			continue
		if def.is_fusion:
			_fusion_dish_count += 1
		var tile := DishTileV2.new()
		tile.set_interactive(false)
		tile.setup(inst, def, catalog, cell_px)
		tile.position = board_origin + Vector2(float(inst.grid_pos.x) * cell_px, float(inst.grid_pos.y) * cell_px)
		tile.highlight_fusion_gold = fusion_uids.has(inst.uid)
		tile.set_battle_mode(battle_active)

		var rot_stars: Array[Vector2i] = V2Types.rotate_star_offsets(def.star_offsets, def.shape_kind, inst.rotation)
		var mask: Array[bool] = []
		for off: Vector2i in rot_stars:
			var world_c: Vector2i = inst.grid_pos + off
			var nb: V2Types.DishInstance = grid.get_item_at(world_c)
			var is_act: bool = _matches_star_rule(def, inst.uid, nb)
			if is_act:
				_active_star_links += 1
			mask.append(is_act)
		tile.set_star_active_mask(mask)

		_tiles_root.add_child(tile)
		_tile_by_uid[inst.uid] = tile

	if selected_uid >= 0 and not selected_still_exists:
		selected_uid = -1

	_compute_stamina_balance()
	_update_tile_selection_and_star_highlights()
	_refresh_buttons_visibility()
	queue_redraw()
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()


func set_battle_mode(active: bool) -> void:
	battle_active = active
	if active:
		clear_drag_preview()
		set_pouch_preview(null, 0)
	for uid_key: Variant in _tile_by_uid.keys():
		var tile: DishTileV2 = _tile_by_uid[uid_key] as DishTileV2
		if tile != null:
			tile.set_battle_mode(active)
	_refresh_buttons_visibility()
	queue_redraw()
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()


func sync_battle_cooldowns(sim: BattleSim) -> void:
	if sim == null:
		return
	for uid_key: Variant in _tile_by_uid.keys():
		var uid: int = int(uid_key)
		var tile: DishTileV2 = _tile_by_uid[uid_key] as DishTileV2
		if tile != null:
			tile.set_cooldown_ratio(sim.get_item_cd_ratio(uid))
			tile.set_frost_ratio(sim.get_item_frost_ratio(uid))


func play_fusion_vfx(pos_a: Vector2, pos_b: Vector2, pos_center: Vector2) -> void:
	_fusion_vfx.append({
		"a": pos_a,
		"b": pos_b,
		"c": pos_center,
		"t": 0.0,
	})
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()


func get_tile_local_center(uid: int) -> Vector2:
	if _tile_by_uid.has(uid):
		var t: DishTileV2 = _tile_by_uid[uid] as DishTileV2
		if t != null:
			return t.position + t.pivot_offset
	return board_origin + Vector2(cell_px * 3.0, cell_px * 2.5)


func trigger_dish_fire(uid: int, is_crit: bool) -> void:
	if _tile_by_uid.has(uid):
		var tile: DishTileV2 = _tile_by_uid[uid] as DishTileV2
		if tile != null:
			tile.trigger_fire(is_crit)


func trigger_dish_stall(uid: int) -> void:
	if _tile_by_uid.has(uid):
		var tile: DishTileV2 = _tile_by_uid[uid] as DishTileV2
		if tile != null:
			tile.trigger_stamina_stall()


func trigger_heat_relay(src_uid: int, tgt_uid: int) -> void:
	if not _tile_by_uid.has(src_uid) or not _tile_by_uid.has(tgt_uid):
		return
	var pa: Vector2 = get_tile_local_center(src_uid)
	var pb: Vector2 = get_tile_local_center(tgt_uid)
	_relay_vfx.append({"a": pa, "b": pb, "t": 0.0})
	if _relay_vfx.size() > 16:
		_relay_vfx.pop_front()
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()


func set_garnish_drag_preview(active: bool, garnish_id: String, hover_uid: int) -> void:
	_garnish_drag_active = active
	_garnish_drag_id = garnish_id
	_garnish_hover_uid = hover_uid
	if _overlay_layer != null:
		_overlay_layer.queue_redraw()


func get_tile_launch_positions() -> Dictionary:
	var out: Dictionary = {}
	for uid_key: Variant in _tile_by_uid.keys():
		var uid: int = int(uid_key)
		var tile: DishTileV2 = _tile_by_uid[uid_key] as DishTileV2
		if tile != null:
			out[uid] = tile.get_launch_global_pos()
	return out


# --- Input Handling ---

func _gui_input(event: InputEvent) -> void:
	if battle_active or grid == null:
		return

	# Pouch placement mode takes priority on the board
	if _pouch_def != null:
		if event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			var c: Vector2i = _screen_to_anchor_cell(mm.position, _pouch_def.shape_kind, _pouch_rot)
			if grid.is_in_bounds(c):
				_pouch_hover_cell = c
				queue_redraw()
				if _overlay_layer != null:
					_overlay_layer.queue_redraw()
		elif event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
				pouch_rotate_requested.emit()
				accept_event()
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var c: Vector2i = _screen_to_anchor_cell(mb.position, _pouch_def.shape_kind, _pouch_rot)
				if grid.is_in_bounds(c):
					_pouch_hover_cell = c
					if grid.can_place_pouch(_pouch_def, c, _pouch_rot):
						pouch_place_requested.emit(c, _pouch_rot)
						accept_event()
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var c_r: Vector2i = _local_to_cell(mb.position)
			var inst_r: V2Types.DishInstance = grid.get_item_at(c_r)
			if inst_r != null:
				set_selected_uid(inst_r.uid)
				dish_rotate_requested.emit(inst_r.uid)
				accept_event()
			elif selected_uid >= 0:
				dish_rotate_requested.emit(selected_uid)
				accept_event()
			return

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				# 1. Check clickable golden fusion emblems first (2-gold instant fuse!)
				for idx: int in range(_fusion_badge_rects.size()):
					if _fusion_badge_rects[idx].has_point(mb.position):
						instant_fuse_requested.emit(idx)
						accept_event()
						return

				# 1a. Check clickable unified fusion strip chips above tray
				for fs: Dictionary in _fusion_strip_rects:
					var fr: Rect2 = fs["rect"] as Rect2
					if fr.has_point(mb.position):
						instant_fuse_requested.emit(int(fs["index"]))
						accept_event()
						return

				# 1b. Check clickable owned relic chips in unified top strip
				for rh: Dictionary in _relic_hit_rects:
					var rr: Rect2 = rh["rect"] as Rect2
					if rr.has_point(mb.position):
						relic_clicked.emit(str(rh["id"]))
						accept_event()
						return

				# 1c. Check clickable Course Synergies badge strip
				if _synergy_hit_rect.size.x > 4.0 and _synergy_hit_rect.has_point(mb.position):
					synergies_clicked.emit()
					accept_event()
					return

				# 2. Check dish hit on 6x5 grid
				var c: Vector2i = _local_to_cell(mb.position)
				if grid.is_in_bounds(c):
					var inst: V2Types.DishInstance = grid.get_item_at(c)
					if inst != null:
						set_selected_uid(inst.uid)
						dish_selected.emit(inst.uid)
						_press_candidate_uid = inst.uid
						_press_start_global = get_global_mouse_position()
						_press_is_dragging = false
						accept_event()
					else:
						if grid.is_unlocked(c):
							empty_cell_clicked.emit(c)
						set_selected_uid(-1)
						dish_selected.emit(-1)
						accept_event()
			else:
				_press_candidate_uid = -1
				_press_is_dragging = false

	elif event is InputEventMouseMotion:
		if _press_candidate_uid >= 0 and not _press_is_dragging:
			var cur_g: Vector2 = get_global_mouse_position()
			if cur_g.distance_to(_press_start_global) >= 8.0:
				var inst_d: V2Types.DishInstance = grid.get_item_by_uid(_press_candidate_uid)
				if inst_d != null:
					_press_is_dragging = true
					set_tile_drag_dim(inst_d.uid, true)
					board_drag_started.emit(inst_d, cur_g)
					accept_event()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_anim_time += delta
	var has_vfx: bool = false
	if not _fusion_vfx.is_empty():
		var i: int = _fusion_vfx.size() - 1
		while i >= 0:
			var fx: Dictionary = _fusion_vfx[i]
			var t: float = float(fx["t"]) + delta / 0.55
			if t >= 1.0:
				_fusion_vfx.remove_at(i)
			else:
				fx["t"] = t
				_fusion_vfx[i] = fx
				has_vfx = true
			i -= 1
	if not _relay_vfx.is_empty():
		var ri: int = _relay_vfx.size() - 1
		while ri >= 0:
			var rfx: Dictionary = _relay_vfx[ri]
			var rt: float = float(rfx["t"]) + delta / 0.42
			if rt >= 1.0:
				_relay_vfx.remove_at(ri)
			else:
				rfx["t"] = rt
				_relay_vfx[ri] = rfx
				has_vfx = true
			ri -= 1
	if has_vfx or _drag_active or _garnish_drag_active:
		if _overlay_layer != null:
			_overlay_layer.queue_redraw()
	elif not battle_active and (not _fusion_links.is_empty() or _pouch_def != null or selected_uid >= 0):
		_idle_overlay_accum += delta
		if _idle_overlay_accum >= 0.05:
			_idle_overlay_accum = 0.0
			if _overlay_layer != null:
				_overlay_layer.queue_redraw()


# --- Internal Calculations & Helpers ---

func _reposition_tiles() -> void:
	if grid == null or catalog == null:
		return
	for uid_key: Variant in _tile_by_uid.keys():
		var uid: int = int(uid_key)
		var tile: DishTileV2 = _tile_by_uid[uid_key] as DishTileV2
		var inst: V2Types.DishInstance = grid.get_item_by_uid(uid)
		if tile != null and inst != null:
			var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
			tile.setup(inst, def, catalog, cell_px)
			tile.position = board_origin + Vector2(float(inst.grid_pos.x) * cell_px, float(inst.grid_pos.y) * cell_px)


func _compute_stamina_balance() -> void:
	if grid == null or catalog == null:
		_stamina_gen_ps = 1.55
		_stamina_use_ps = 0.0
		return
	var base_regen: float = 1.55
	if run_state != null and run_state.relics.has("stamina_spring"):
		base_regen = 2.20
	if run_state != null:
		base_regen += maxf(0.0, float(run_state.meta_bonuses.get("stamina_regen_bonus", 0.0)))
	var gen_sum: float = base_regen
	var use_sum: float = 0.0
	for inst: V2Types.DishInstance in grid.get_all_board_items():
		var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
		if def == null:
			continue
		var cd: float = maxf(0.65, def.cooldown)
		gen_sum += def.stamina_gain / cd
		use_sum += def.stamina_cost / cd
	_stamina_gen_ps = gen_sum
	_stamina_use_ps = use_sum


func _matches_star_rule(def: V2Types.DishDef, self_uid: int, nb: V2Types.DishInstance) -> bool:
	if def == null or nb == null or nb.uid == self_uid:
		return false
	if def.star_target_archetype < 0:
		return true
	var nb_def: V2Types.DishDef = catalog.get_dish(nb.dish_id)
	return nb_def != null and nb_def.archetype == def.star_target_archetype


func _update_tile_selection_and_star_highlights() -> void:
	var highlighted_targets: Dictionary = {}
	if not battle_active and grid != null and catalog != null:
		if _drag_active and _drag_def != null and _drag_hover_cell.x >= 0:
			var rot_stars: Array[Vector2i] = V2Types.rotate_star_offsets(_drag_def.star_offsets, _drag_def.shape_kind, _drag_rot)
			for off: Vector2i in rot_stars:
				var wc: Vector2i = _drag_hover_cell + off
				var nb: V2Types.DishInstance = grid.get_item_at(wc)
				if _matches_star_rule(_drag_def, _drag_ignore_uid, nb):
					highlighted_targets[nb.uid] = true
		elif selected_uid >= 0:
			var sel_inst: V2Types.DishInstance = grid.get_item_by_uid(selected_uid)
			if sel_inst != null and sel_inst.grid_pos.x >= 0:
				var sel_def: V2Types.DishDef = catalog.get_dish(sel_inst.dish_id)
				if sel_def != null:
					var targets: Array[V2Types.DishInstance] = grid.get_star_targets(sel_inst)
					for t_inst: V2Types.DishInstance in targets:
						highlighted_targets[t_inst.uid] = true

	for uid_key: Variant in _tile_by_uid.keys():
		var uid: int = int(uid_key)
		var tile: DishTileV2 = _tile_by_uid[uid_key] as DishTileV2
		if tile != null:
			tile.set_selected_state(not battle_active and uid == selected_uid)
			tile.set_star_target_highlight(highlighted_targets.has(uid))


func _refresh_buttons_visibility() -> void:
	if _btn_chef != null:
		_btn_chef.visible = (not battle_active and run_state != null)
		if run_state != null:
			_btn_chef.text = "< 回大厅"
			UiThemeV2.style_action_button(_btn_chef, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)
	if _btn_guide != null:
		var w_cur: float = maxf(360.0, size.x)
		var chef_vis: bool = (_btn_chef != null and _btn_chef.visible)
		_btn_guide.position = Vector2(w_cur - (160.0 if chef_vis else 70.0), 4.0)
		_btn_guide.size = Vector2(56.0, 29.0)

	var in_pouch: bool = (not battle_active and _pouch_def != null)
	var has_sel: bool = (not battle_active and not in_pouch and selected_uid >= 0 and grid != null and grid.get_item_by_uid(selected_uid) != null)
	var has_fuse: bool = (not battle_active and not in_pouch and not _fusion_links.is_empty())

	if _btn_auto_pouch != null:
		_btn_auto_pouch.visible = in_pouch
		UiThemeV2.style_action_button(_btn_auto_pouch, UiThemeV2.COL_SUCCESS, UiThemeV2.COL_SUCCESS.lightened(0.08), UiThemeV2.CREAM_BG)

	if _btn_rotate != null:
		_btn_rotate.visible = (in_pouch or has_sel)
		UiThemeV2.style_action_button(_btn_rotate, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)

	if _btn_store != null:
		_btn_store.visible = has_sel
		var can_store: bool = (grid != null and grid.storage.size() < V2Types.STORAGE_CAPACITY)
		_btn_store.disabled = not can_store
		UiThemeV2.style_action_button(_btn_store, UiThemeV2.CREAM_WARM, UiThemeV2.CREAM_CARD, UiThemeV2.COCOA_DARK)

	if _btn_inspect != null:
		_btn_inspect.visible = has_sel
		UiThemeV2.style_action_button(_btn_inspect, UiThemeV2.RARITY_RARE_BG, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)

	if _btn_fuse != null:
		_btn_fuse.visible = has_fuse
		var can_afford: bool = (run_state != null and run_state.gold >= RunStateV2.INSTANT_FUSE_COST)
		_btn_fuse.disabled = not can_afford
		if can_afford:
			UiThemeV2.style_action_button(_btn_fuse, UiThemeV2.RARITY_LEGEND_BORDER, UiThemeV2.RARITY_LEGEND_GLOW, UiThemeV2.COCOA_DARK)
		else:
			UiThemeV2.style_action_button(_btn_fuse, Color(0.84, 0.78, 0.70, 0.9), Color(0.84, 0.78, 0.70, 0.9), UiThemeV2.COCOA_SOFT)

	if _btn_undo != null:
		var can_undo: bool = (not battle_active and not in_pouch and run_state != null and run_state.can_undo_board())
		_btn_undo.visible = can_undo
		if can_undo:
			UiThemeV2.style_action_button(_btn_undo, Color(0.95, 0.89, 0.79, 1.0), UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)

	_layout_bottom_action_buttons()


func _layout_bottom_action_buttons() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(320.0, size.y)
	var bottom_bar_h: float = 44.0
	var bar_y: float = h - bottom_bar_h + 6.0
	var btn_h: float = 32.0
	var cursor_x: float = w - 18.0
	var gap: float = 6.0
	var specs: Array[Array] = [
		[_btn_auto_pouch, 84.0],
		[_btn_fuse, 74.0],
		[_btn_rotate, 68.0],
		[_btn_store, 56.0],
		[_btn_inspect, 50.0],
		[_btn_undo, 52.0],
	]
	for sp: Array in specs:
		var btn: Button = sp[0] as Button
		var bw: float = float(sp[1])
		if btn != null and btn.visible:
			cursor_x -= bw
			btn.position = Vector2(cursor_x, bar_y)
			btn.size = Vector2(bw, btn_h)
			cursor_x -= gap


func _on_rotate_btn_pressed() -> void:
	if _pouch_def != null:
		pouch_rotate_requested.emit()
	elif selected_uid >= 0:
		dish_rotate_requested.emit(selected_uid)


func _on_store_btn_pressed() -> void:
	if selected_uid >= 0:
		dish_to_storage_requested.emit(selected_uid)


func _on_inspect_btn_pressed() -> void:
	if selected_uid >= 0:
		dish_inspect_requested.emit(selected_uid)


func _on_fuse_btn_pressed() -> void:
	if _fusion_links.is_empty():
		return
	var target_idx: int = 0
	for i: int in range(_fusion_links.size()):
		if _fusion_links[i].uid_a == selected_uid or _fusion_links[i].uid_b == selected_uid:
			target_idx = i
			break
	instant_fuse_requested.emit(target_idx)


func _local_to_cell(local_p: Vector2) -> Vector2i:
	var rel: Vector2 = local_p - board_origin
	return Vector2i(int(floorf(rel.x / cell_px)), int(floorf(rel.y / cell_px)))


func _screen_to_anchor_cell(local_p: Vector2, shape_kind: int, rot: int) -> Vector2i:
	var offsets: Array[Vector2i] = V2Types.rotate_shape(shape_kind, rot)
	var max_x: int = 0
	var max_y: int = 0
	for o: Vector2i in offsets:
		max_x = maxi(max_x, o.x)
		max_y = maxi(max_y, o.y)
	var span_center := Vector2(float(max_x) * 0.5 * cell_px, float(max_y) * 0.5 * cell_px)
	var rel: Vector2 = local_p - board_origin - span_center
	return Vector2i(int(floorf(rel.x / cell_px)), int(floorf(rel.y / cell_px)))


func _cell_center(c: Vector2i) -> Vector2:
	return board_origin + Vector2((float(c.x) + 0.5) * cell_px, (float(c.y) + 0.5) * cell_px)


func _cell_rect(c: Vector2i, pad: float = 3.0) -> Rect2:
	return Rect2(
		board_origin + Vector2(float(c.x) * cell_px + pad, float(c.y) * cell_px + pad),
		Vector2(cell_px - pad * 2.0, cell_px - pad * 2.0)
	)


# --- Base Wooden Tray & Header/Footer Drawing ---

func _draw() -> void:
	if grid == null:
		return
	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_reg: Font = UiThemeV2.get_font_regular()
	var w: float = size.x
	var h: float = size.y

	# 1. Top Strategy Info Bar (rich dark-walnut wooden rail with brass trim for clear visual layering!)
	var chef_btn_vis: bool = (_btn_chef != null and _btn_chef.visible)
	var hdr_rect := Rect2(Vector2(14.0, 4.0), Vector2(w - (180.0 if chef_btn_vis else 90.0), 29.0))
	UiThemeV2.draw_rounded_box(self, hdr_rect, Color(0.325, 0.200, 0.130, 0.96), UiThemeV2.RARITY_LEGEND_BORDER, 10.0, 1.6)

	var unlocked_cnt: int = grid.get_unlocked_count()
	var total_cells: int = V2Types.GRID_COLS * V2Types.GRID_ROWS
	var stam_col: Color = UiThemeV2.COL_SUCCESS
	var stam_status: String = "充裕"
	if _stamina_use_ps > _stamina_gen_ps * 1.12:
		stam_col = UiThemeV2.COL_DANGER
		stam_status = "偏紧"
	elif _stamina_use_ps > _stamina_gen_ps * 0.88:
		stam_col = UiThemeV2.COL_BAKERY
		stam_status = "均衡"

	var left_txt: String = "便当 %d/%d · 星标联动 %d" % [
		unlocked_cnt,
		total_cells,
		_active_star_links,
	]
	draw_string(
		f_bold,
		Vector2(hdr_rect.position.x + 10.0, hdr_rect.position.y + 19.5),
		left_txt,
		HORIZONTAL_ALIGNMENT_LEFT,
		hdr_rect.size.x - 196.0,
		13,
		UiThemeV2.CREAM_BG
	)

	# Stamina balance pill inside walnut header
	var stam_pill := Rect2(Vector2(hdr_rect.end.x - 188.0, hdr_rect.position.y + 3.5), Vector2(182.0, 22.0))
	UiThemeV2.draw_rounded_box(self, stam_pill, Color(0.996, 0.968, 0.916, 0.96), stam_col, 8.0, 1.5)
	var stam_txt: String = "火候 %s (+%.1f/-%.1f/s)" % [stam_status, _stamina_gen_ps, _stamina_use_ps]
	draw_string(
		f_bold,
		Vector2(stam_pill.position.x + 2.0, stam_pill.position.y + 15.5),
		stam_txt,
		HORIZONTAL_ALIGNMENT_CENTER,
		stam_pill.size.x - 4.0,
		11,
		stam_col.darkened(0.18)
	)

	# 1b. Unified Compact Relic & Active Fusion Strip (replaces cluttered left/right sidebars!)
	_draw_unified_utility_strip(w)

	# 2. Wooden Bento Tray Outer & Inner Frame (grounded drop shadow + handcrafted wood depth!)
	var grid_w: float = cell_px * float(V2Types.GRID_COLS)
	var grid_h: float = cell_px * float(V2Types.GRID_ROWS)
	var tray_outer := Rect2(board_origin - Vector2(9.0, 9.0), Vector2(grid_w + 18.0, grid_h + 18.0))
	UiThemeV2.draw_rounded_box(self, Rect2(tray_outer.position + Vector2(0.0, 5.0), tray_outer.size), Color(0.24, 0.14, 0.08, 0.22), Color(0, 0, 0, 0), 18.0, 0.0)
	UiThemeV2.draw_rounded_box(self, tray_outer, UiThemeV2.WOOD_LIGHT, UiThemeV2.COCOA_DARK, 18.0, 2.8)
	UiThemeV2.draw_tiled_texture(self, tray_outer.grow(-6.0), UiThemeV2.TEX_WOOD_PATH, Color(1.0, 1.0, 1.0, 0.60))
	var tray_inner := Rect2(board_origin - Vector2(3.5, 3.5), Vector2(grid_w + 7.0, grid_h + 7.0))
	UiThemeV2.draw_rounded_box(self, tray_inner, Color(0.845, 0.720, 0.560, 0.94), Color(0.58, 0.40, 0.24, 0.65), 12.0, 1.4)
	UiThemeV2.draw_tiled_texture(self, tray_inner.grow(-4.0), UiThemeV2.TEX_WOOD_PATH, Color(1.0, 1.0, 1.0, 0.50))

	# 3. 6x5 Grid Cells (soft recessed wood pockets for locked cells, warm tactile slots for unlocked!)
	for y: int in range(V2Types.GRID_ROWS):
		for x: int in range(V2Types.GRID_COLS):
			var pos := Vector2i(x, y)
			var kind: int = grid.get_cell_kind(pos)
			var cell_r: Rect2 = _cell_rect(pos, 2.8)
			var fill_c: Color = UiThemeV2.get_cell_fill(kind)
			var acc_c: Color = UiThemeV2.get_cell_accent(kind)
			if kind == V2Types.CellKind.LOCKED:
				UiThemeV2.draw_rounded_box(self, cell_r, Color(0.79, 0.67, 0.52, 0.58), Color(0.62, 0.48, 0.34, 0.28), 10.0, 1.0)
			else:
				UiThemeV2.draw_rounded_box(self, cell_r, fill_c, acc_c, 10.0, 1.8)

			var cc: Vector2 = cell_r.get_center()
			if kind == V2Types.CellKind.LOCKED:
				# Subtle recessed cross-slot mark for locked cells
				var m: float = 5.0
				draw_line(cc - Vector2(m, 0.0), cc + Vector2(m, 0.0), Color(0.55, 0.43, 0.32, 0.35), 1.6, true)
				draw_line(cc - Vector2(0.0, m), cc + Vector2(0.0, m), Color(0.55, 0.43, 0.32, 0.35), 1.6, true)
			elif kind == V2Types.CellKind.HASTE:
				UiThemeV2.draw_status_icon(self, "heat", cc, 10.0)
				draw_string(f_bold, Vector2(cell_r.position.x, cell_r.end.y - 5.0), "疾风", HORIZONTAL_ALIGNMENT_CENTER, cell_r.size.x, 9, UiThemeV2.COL_BAKERY.darkened(0.15))
			elif kind == V2Types.CellKind.SWEET:
				UiThemeV2.draw_status_icon(self, "sweet", cc, 10.0)
				draw_string(f_bold, Vector2(cell_r.position.x, cell_r.end.y - 5.0), "糖霜", HORIZONTAL_ALIGNMENT_CENTER, cell_r.size.x, 9, UiThemeV2.COL_DESSERT.darkened(0.15))
			elif kind == V2Types.CellKind.FORTUNE:
				UiThemeV2.draw_status_icon(self, "gold", cc, 10.0)
				draw_string(f_bold, Vector2(cell_r.position.x, cell_r.end.y - 5.0), "聚宝", HORIZONTAL_ALIGNMENT_CENTER, cell_r.size.x, 9, UiThemeV2.COL_FORTUNE.darkened(0.22))
			elif kind == V2Types.CellKind.SPICE_GRILL:
				UiThemeV2.draw_status_icon(self, "spice", cc, 10.0)
				draw_string(f_bold, Vector2(cell_r.position.x, cell_r.end.y - 5.0), "铁板", HORIZONTAL_ALIGNMENT_CENTER, cell_r.size.x, 9, UiThemeV2.COL_SPICE.darkened(0.12))

	# 4. Bottom Selected Dish / Mode Detail Pill (clean airy parchment bar)
	var info_rect := Rect2(Vector2(14.0, h - 43.0), Vector2(w - 28.0, 38.0))
	if _pouch_def != null:
		UiThemeV2.draw_rounded_box(self, info_rect, Color(0.935, 0.992, 0.945, 0.98), UiThemeV2.COL_SUCCESS, 12.0, 2.0)
	else:
		UiThemeV2.draw_soft_pill(self, info_rect, Color(0.998, 0.974, 0.932, 0.95), Color(0.72, 0.56, 0.40, 0.45), 12.0, false)

	var left_btn_x: float = info_rect.end.x - 10.0
	if _btn_fuse != null and _btn_fuse.visible:
		left_btn_x = minf(left_btn_x, _btn_fuse.position.x)
	if _btn_auto_pouch != null and _btn_auto_pouch.visible:
		left_btn_x = minf(left_btn_x, _btn_auto_pouch.position.x)
	if _btn_rotate != null and _btn_rotate.visible:
		left_btn_x = minf(left_btn_x, _btn_rotate.position.x)
	if _btn_store != null and _btn_store.visible:
		left_btn_x = minf(left_btn_x, _btn_store.position.x)
	if _btn_inspect != null and _btn_inspect.visible:
		left_btn_x = minf(left_btn_x, _btn_inspect.position.x)
	var text_w: float = maxf(120.0, left_btn_x - (info_rect.position.x + 12.0) - 10.0)

	var detail_str: String = _build_bottom_detail_text()
	draw_string(
		f_reg,
		Vector2(info_rect.position.x + 12.0, info_rect.position.y + 24.0),
		detail_str,
		HORIZONTAL_ALIGNMENT_LEFT,
		text_w,
		12,
		UiThemeV2.COCOA_DARK,
		TextServer.JUSTIFICATION_NONE,
		TextServer.DIRECTION_AUTO,
		TextServer.ORIENTATION_HORIZONTAL
	)


func _draw_unified_utility_strip(w: float) -> void:
	_relic_hit_rects.clear()
	_fusion_strip_rects.clear()
	_synergy_hit_rect = Rect2()
	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_reg: Font = UiThemeV2.get_font_regular()

	var strip_r := Rect2(Vector2(14.0, 37.0), Vector2(w - 28.0, 28.0))
	UiThemeV2.draw_soft_pill(self, strip_r, Color(0.996, 0.962, 0.905, 0.90), Color(0.74, 0.58, 0.42, 0.38), 9.0, false)

	var mid_x: float = strip_r.position.x + strip_r.size.x * 0.54
	draw_line(Vector2(mid_x, strip_r.position.y + 5.0), Vector2(mid_x, strip_r.end.y - 5.0), Color(0.75, 0.60, 0.45, 0.55), 1.4)

	# Left half: Owned Chef Relics horizontal clickable pills
	var rel_x: float = strip_r.position.x + 8.0
	var rel_max_x: float = mid_x - 8.0
	var relic_count: int = run_state.relics.size() if run_state != null else 0
	draw_string(f_bold, Vector2(rel_x, strip_r.position.y + 18.5), "秘技", HORIZONTAL_ALIGNMENT_LEFT, 32.0, 12, UiThemeV2.COCOA_MID)
	rel_x += 34.0
	if relic_count == 0 or run_state == null or catalog == null:
		draw_string(f_reg, Vector2(rel_x, strip_r.position.y + 18.5), "过第 3/6/8 关 3 选 1 解锁", HORIZONTAL_ALIGNMENT_LEFT, rel_max_x - rel_x, 11, UiThemeV2.COCOA_SOFT)
	else:
		var avail_rw: float = maxf(60.0, rel_max_x - rel_x)
		var show_cnt: int = mini(5, relic_count)
		var gap_r: float = 4.0
		var pill_w: float = minf(76.0, floorf((avail_rw - gap_r * float(show_cnt - 1)) / float(show_cnt)))
		var f_sz: int = 11 if pill_w >= 62.0 else 9
		for i: int in range(show_cnt):
			var rid: String = run_state.relics[i]
			var rdef: V2Types.RelicDef = catalog.get_relic(rid)
			if rdef == null:
				continue
			var pr := Rect2(Vector2(rel_x + float(i) * (pill_w + gap_r), strip_r.position.y + 3.5), Vector2(pill_w, 21.0))
			UiThemeV2.draw_rounded_box(self, pr, UiThemeV2.get_rarity_bg(rdef.rarity), UiThemeV2.get_rarity_border(rdef.rarity), 6.0, 1.3)
			draw_string(f_bold, Vector2(pr.position.x + 2.0, pr.position.y + 15.0), rdef.display_name, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x - 4.0, f_sz, UiThemeV2.COCOA_DARK)
			_relic_hit_rects.append({"rect": pr, "id": rid})

	# Right half: Active Golden Fusion Line quick-fuse pill(s) OR Active Course Synergy badges
	var fx0: float = mid_x + 8.0
	var fw_avail: float = strip_r.end.x - fx0 - 8.0
	var active_syns: Array[Dictionary] = []
	if grid != null:
		for syn_info: Dictionary in grid.compute_course_synergies():
			if bool(syn_info.get("active", false)):
				active_syns.append(syn_info)

	if _fusion_links.is_empty():
		_synergy_hit_rect = Rect2(Vector2(fx0, strip_r.position.y + 2.0), Vector2(fw_avail, strip_r.size.y - 4.0))
		if not active_syns.is_empty():
			var show_s: int = mini(3, active_syns.size())
			var gap_s: float = 4.0
			var sp_w: float = floorf((fw_avail - gap_s * float(show_s - 1)) / float(show_s))
			for si: int in range(show_s):
				var sdef: V2Types.CourseSynergyDef = active_syns[si].get("def", null) as V2Types.CourseSynergyDef
				if sdef == null:
					continue
				var sr := Rect2(Vector2(fx0 + float(si) * (sp_w + gap_s), strip_r.position.y + 3.5), Vector2(sp_w, 21.0))
				var acc_c: Color = UiThemeV2.get_accent_color(sdef.accent_key)
				UiThemeV2.draw_rounded_box(self, sr, acc_c, UiThemeV2.COCOA_DARK, 7.0, 1.4)
				draw_string(f_bold, Vector2(sr.position.x + 2.0, sr.position.y + 15.0), sdef.display_name, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x - 4.0, 10, UiThemeV2.CREAM_BG)
		else:
			var syn_pill := Rect2(Vector2(fx0, strip_r.position.y + 3.5), Vector2(84.0, 21.0))
			UiThemeV2.draw_rounded_box(self, syn_pill, UiThemeV2.CREAM_WARM, UiThemeV2.WOOD_DARK, 7.0, 1.3)
			draw_string(f_bold, Vector2(syn_pill.position.x + 2.0, syn_pill.position.y + 15.0), "套餐羁绊 ?", HORIZONTAL_ALIGNMENT_CENTER, syn_pill.size.x - 4.0, 10, UiThemeV2.COCOA_DARK)
			draw_string(f_reg, Vector2(syn_pill.end.x + 6.0, strip_r.position.y + 18.5), "点查 5 大全局套餐", HORIZONTAL_ALIGNMENT_LEFT, fw_avail - 92.0, 11, UiThemeV2.COCOA_MID)
	else:
		var show_f: int = mini(2, _fusion_links.size())
		var gap_f: float = 5.0
		var fp_w: float = floorf((fw_avail - gap_f * float(show_f - 1)) / float(show_f))
		for fi: int in range(show_f):
			var lk: V2Types.FusionLink = _fusion_links[fi]
			var res_def: V2Types.DishDef = catalog.get_dish(lk.recipe.result_dish_id)
			var rname: String = res_def.display_name if res_def != null else lk.recipe.display_name
			var fpr := Rect2(Vector2(fx0 + float(fi) * (fp_w + gap_f), strip_r.position.y + 3.0), Vector2(fp_w, 22.0))
			UiThemeV2.draw_rounded_box(self, fpr, UiThemeV2.RARITY_LEGEND_BG, UiThemeV2.RARITY_LEGEND_BORDER, 7.0, 1.5)
			UiThemeV2.draw_sparkle(self, Vector2(fpr.position.x + 10.0, fpr.get_center().y), 5.0, UiThemeV2.RARITY_LEGEND_BORDER)
			var flabel: String = ("%s · 战后融合" if battle_active else "%s · 2金催熟") % rname if show_f == 1 else rname
			draw_string(f_bold, Vector2(fpr.position.x + 18.0, fpr.position.y + 15.5), flabel, HORIZONTAL_ALIGNMENT_LEFT, fpr.size.x - 22.0, 11, Color(0.45, 0.24, 0.04, 1.0))
			_fusion_strip_rects.append({"rect": fpr, "index": fi})


func _build_bottom_detail_text() -> String:
	if _pouch_def != null:
		return "拼袋模式：【%s】点击绿色高亮区拼接 · 右键/按钮旋转 · 或一键拼袋" % _pouch_def.display_name
	if not _inspect_override.is_empty():
		return _inspect_override
	if selected_uid >= 0 and grid != null and catalog != null:
		var inst: V2Types.DishInstance = grid.get_item_by_uid(selected_uid)
		if inst != null:
			var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
			if def != null:
				var ftag: String = "[传说]" if def.is_fusion else ""
				return "%s%s(%d星) CD%.1fs 耗%.1f · %s" % [
					ftag,
					def.display_name,
					inst.star,
					def.cooldown,
					def.stamina_cost,
					UiThemeV2.strip_emojis(def.description),
				]
	if battle_active:
		return "实时激战中！水波与扇形弧线为各料理冷却进度，美食弹丸自动齐射"
	return "拖拽可直接互换位置 · 同星叠放升星 · 相邻配方自动拉金线"


# --- Overlay Drawing (Flowing Golden Fusion Lines, Star Beams, Pouch/Drag Ghosts) ---

func _draw_overlay() -> void:
	if _overlay_layer == null or grid == null or catalog == null:
		return
	_fusion_badge_rects.clear()

	# 1. Flowing Golden Dashed Fusion Lines + Evolution Preview Emblem (always visible in Prep)
	if not battle_active:
		_draw_fusion_links_overlay()

	# 2. Star-Slot Synergy Beams & Wok-Hei Relay Arrows in Prep
	if not battle_active:
		_draw_star_synergy_overlay()
		_draw_relay_arrows_overlay()

	# 2b. Garnish Drop Target Highlight in Prep
	if not battle_active and _garnish_drag_active and not _garnish_drag_id.is_empty():
		_draw_garnish_targets_overlay()

	# 3. Drag Drop Ghost Preview
	if not battle_active and _drag_active and _drag_def != null and _drag_hover_cell.x >= 0:
		_draw_drag_ghost_overlay()

	# 4. Pouch Placement Ghost Preview
	if not battle_active and _pouch_def != null:
		_draw_pouch_ghost_overlay()

	# 5. Legendary Fusion Convergence Burst VFX (0.55s)
	if not _fusion_vfx.is_empty():
		_draw_fusion_vfx_overlay()

	# 6. Battle Wok-Hei Flowing Heat-Wave Beams (0.42s)
	if not _relay_vfx.is_empty():
		_draw_relay_vfx_overlay()


func _draw_fusion_vfx_overlay() -> void:
	for fx: Dictionary in _fusion_vfx:
		var t: float = clampf(float(fx["t"]), 0.0, 1.0)
		var pa: Vector2 = fx["a"] as Vector2
		var pb: Vector2 = fx["b"] as Vector2
		var pc: Vector2 = fx["c"] as Vector2
		if t < 0.55:
			var p: float = t / 0.55
			var ease_p: float = p * p
			var cur_a: Vector2 = pa.lerp(pc, ease_p)
			var cur_b: Vector2 = pb.lerp(pc, ease_p)
			_overlay_layer.draw_circle(cur_a, 16.0 * (1.0 - p * 0.3), Color(1.0, 0.86, 0.25, 0.85))
			_overlay_layer.draw_circle(cur_b, 16.0 * (1.0 - p * 0.3), Color(1.0, 0.94, 0.55, 0.85))
			UiThemeV2.draw_sparkle(_overlay_layer, cur_a, 14.0, Color(1.0, 0.98, 0.80, 0.95))
			UiThemeV2.draw_sparkle(_overlay_layer, cur_b, 14.0, Color(1.0, 0.98, 0.80, 0.95))
		else:
			var bp: float = (t - 0.55) / 0.45
			var rad: float = lerpf(18.0, 96.0, 1.0 - pow(1.0 - bp, 2.0))
			var alpha: float = (1.0 - bp)
			_overlay_layer.draw_circle(pc, rad * 0.58, Color(1.0, 0.92, 0.48, 0.50 * alpha))
			_overlay_layer.draw_arc(pc, rad, 0.0, TAU, 32, Color(1.0, 0.82, 0.16, alpha), 5.0 * alpha, true)
			UiThemeV2.draw_sparkle(_overlay_layer, pc, 26.0 * (1.0 - bp * 0.4), Color(1.0, 0.98, 0.82, alpha))


func _draw_fusion_links_overlay() -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	for idx: int in range(_fusion_links.size()):
		var lk: V2Types.FusionLink = _fusion_links[idx]
		var tile_a: DishTileV2 = _tile_by_uid.get(lk.uid_a, null) as DishTileV2
		var tile_b: DishTileV2 = _tile_by_uid.get(lk.uid_b, null) as DishTileV2
		if tile_a == null or tile_b == null:
			continue
		var pa: Vector2 = tile_a.position + tile_a.pivot_offset
		var pb: Vector2 = tile_b.position + tile_b.pivot_offset
		var diff: Vector2 = pb - pa
		var dist: float = diff.length()
		if dist < 4.0:
			continue
		var dir: Vector2 = diff / dist

		# Outer warm golden halo beam
		var pulse: float = 0.65 + 0.35 * sin(_anim_time * 5.2 + float(idx))
		_overlay_layer.draw_line(pa, pb, Color(1.0, 0.80, 0.16, 0.32 * pulse), 10.0, true)

		# Marching animated golden dashes!
		var dash_len: float = 10.0
		var gap_len: float = 7.0
		var period: float = dash_len + gap_len
		var phase_off: float = fmod(_anim_time * 36.0, period)
		var cur_d: float = -period + phase_off
		while cur_d < dist:
			var s_d: float = maxf(0.0, cur_d)
			var e_d: float = minf(dist, cur_d + dash_len)
			if e_d > s_d + 1.0:
				_overlay_layer.draw_line(
					pa + dir * s_d,
					pa + dir * e_d,
					Color(1.0, 0.90, 0.30, 0.96),
					4.2,
					true
				)
			cur_d += period

		# Flowing sparkle orb along the link
		var orb_t: float = fmod(_anim_time * 0.85 + float(idx) * 0.33, 1.0)
		var orb_p: Vector2 = pa.lerp(pb, orb_t)
		UiThemeV2.draw_sparkle(_overlay_layer, orb_p, 7.5, Color(1.0, 0.98, 0.78, 0.98))

		# Center Clickable Fusion Preview Emblem (2-gold instant fuse trigger!)
		var mid: Vector2 = (pa + pb) * 0.5 - Vector2(0.0, 9.0)
		var badge_r: float = 15.0 + 1.2 * sin(_anim_time * 6.0)
		_overlay_layer.draw_circle(mid, badge_r + 3.0, Color(1.0, 0.84, 0.20, 0.38 * pulse))
		_overlay_layer.draw_circle(mid, badge_r, UiThemeV2.RARITY_LEGEND_BG)
		_overlay_layer.draw_arc(mid, badge_r, 0.0, TAU, 24, UiThemeV2.RARITY_LEGEND_BORDER, 2.5, true)
		_overlay_layer.draw_arc(mid, badge_r - 3.0, 0.0, TAU, 20, UiThemeV2.COCOA_DARK, 1.1, true)
		UiThemeV2.draw_sparkle(_overlay_layer, mid - Vector2(0.0, 4.0), 5.5, UiThemeV2.RARITY_LEGEND_BORDER)
		_overlay_layer.draw_string(
			f_bold,
			Vector2(mid.x - 15.0, mid.y + 10.5),
			"融合",
			HORIZONTAL_ALIGNMENT_CENTER,
			30.0,
			9,
			UiThemeV2.COCOA_DARK
		)

		# Small legendary name banner right under the emblem
		var res_def: V2Types.DishDef = catalog.get_dish(lk.recipe.result_dish_id)
		var r_name: String = res_def.display_name if res_def != null else lk.recipe.display_name
		var pill_w: float = clampf(float(r_name.length()) * 10.5 + 14.0, 62.0, 102.0)
		var pill_r := Rect2(Vector2(mid.x - pill_w * 0.5, mid.y + badge_r - 1.0), Vector2(pill_w, 16.0))
		UiThemeV2.draw_rounded_box(_overlay_layer, pill_r, Color(0.38, 0.21, 0.07, 0.94), UiThemeV2.COL_CRIT_GOLD, 7.0, 1.3)
		_overlay_layer.draw_string(
			f_bold,
			Vector2(pill_r.position.x + 2.0, pill_r.position.y + 11.8),
			r_name,
			HORIZONTAL_ALIGNMENT_CENTER,
			pill_r.size.x - 4.0,
			10,
			UiThemeV2.COL_CRIT_GOLD
		)

		var hit_rect := Rect2(mid - Vector2(badge_r + 6.0, badge_r + 6.0), Vector2((badge_r + 6.0) * 2.0, (badge_r + 6.0) * 2.0 + 16.0))
		_fusion_badge_rects.append(hit_rect)


func _draw_star_synergy_overlay() -> void:
	var src_def: V2Types.DishDef = null
	var src_anchor: Vector2i = Vector2i(-1, -1)
	var src_rot: int = 0
	var src_uid: int = -1

	if _drag_active and _drag_def != null and _drag_hover_cell.x >= 0:
		src_def = _drag_def
		src_anchor = _drag_hover_cell
		src_rot = _drag_rot
		src_uid = _drag_ignore_uid
	elif selected_uid >= 0:
		var inst: V2Types.DishInstance = grid.get_item_by_uid(selected_uid)
		if inst != null and inst.grid_pos.x >= 0:
			src_def = catalog.get_dish(inst.dish_id)
			src_anchor = inst.grid_pos
			src_rot = inst.rotation
			src_uid = inst.uid

	if src_def == null:
		return
	var star_offs: Array[Vector2i] = src_def.star_offsets.duplicate()
	if src_uid >= 0:
		var sel_i: V2Types.DishInstance = grid.get_item_by_uid(src_uid)
		if sel_i != null:
			star_offs = grid.get_effective_star_offsets(sel_i)
	if star_offs.is_empty():
		return

	var own_offsets: Array[Vector2i] = V2Types.rotate_shape(src_def.shape_kind, src_rot)
	var rot_stars: Array[Vector2i] = V2Types.rotate_star_offsets(star_offs, src_def.shape_kind, src_rot)
	var pulse: float = 0.72 + 0.28 * sin(_anim_time * 6.5)

	for off: Vector2i in rot_stars:
		var wc: Vector2i = src_anchor + off
		if not grid.is_in_bounds(wc):
			continue
		var nb: V2Types.DishInstance = grid.get_item_at(wc)
		var is_act: bool = _matches_star_rule(src_def, src_uid, nb)

		# Nearest occupied cell of source -> target star cell beam
		var nearest_own: Vector2i = src_anchor + own_offsets[0]
		var best_d: int = 999
		for o: Vector2i in own_offsets:
			var oc: Vector2i = src_anchor + o
			var d: int = absi(wc.x - oc.x) + absi(wc.y - oc.y)
			if d < best_d:
				best_d = d
				nearest_own = oc

		var p_from: Vector2 = _cell_center(nearest_own)
		var p_to: Vector2 = _cell_center(wc)
		var star_r: Rect2 = _cell_rect(wc, 4.0)

		if is_act:
			_overlay_layer.draw_line(p_from, p_to, Color(1.0, 0.84, 0.20, 0.78 * pulse), 3.6, true)
			UiThemeV2.draw_rounded_box(
				_overlay_layer,
				star_r,
				Color(1.0, 0.88, 0.28, 0.22 * pulse),
				Color(1.0, 0.80, 0.14, 0.96),
				10.0,
				2.6
			)
			UiThemeV2.draw_star(_overlay_layer, p_to, 11.0, UiThemeV2.COL_CRIT_GOLD, UiThemeV2.COCOA_DARK, true, 1.8)
		else:
			_overlay_layer.draw_line(p_from, p_to, Color(1.0, 0.96, 0.84, 0.55), 2.0, true)
			UiThemeV2.draw_rounded_box(
				_overlay_layer,
				star_r,
				Color(1.0, 0.96, 0.86, 0.16),
				Color(1.0, 0.92, 0.72, 0.80),
				10.0,
				1.8
			)
			UiThemeV2.draw_star(_overlay_layer, p_to, 9.5, Color(1.0, 0.97, 0.88, 0.85), UiThemeV2.COCOA_DARK, false, 1.6)


func _draw_relay_arrows_overlay() -> void:
	var src_def: V2Types.DishDef = null
	var src_anchor: Vector2i = Vector2i(-1, -1)
	var src_rot: int = 0
	var src_uid: int = -1
	if _drag_active and _drag_def != null and _drag_hover_cell.x >= 0:
		src_def = _drag_def
		src_anchor = _drag_hover_cell
		src_rot = _drag_rot
		src_uid = _drag_ignore_uid
	elif selected_uid >= 0:
		var inst: V2Types.DishInstance = grid.get_item_by_uid(selected_uid)
		if inst != null and inst.grid_pos.x >= 0:
			src_def = catalog.get_dish(inst.dish_id)
			src_anchor = inst.grid_pos
			src_rot = inst.rotation
			src_uid = inst.uid

	if src_def == null or src_def.relay_offsets.is_empty() or src_def.relay_cd_boost <= 0.0:
		return

	var own_offsets: Array[Vector2i] = V2Types.rotate_shape(src_def.shape_kind, src_rot)
	var rot_relays: Array[Vector2i] = V2Types.rotate_star_offsets(src_def.relay_offsets, src_def.shape_kind, src_rot)
	var pulse: float = 0.72 + 0.28 * sin(_anim_time * 7.5)
	for off: Vector2i in rot_relays:
		var wc: Vector2i = src_anchor + off
		if not grid.is_in_bounds(wc):
			continue
		var nearest_own: Vector2i = src_anchor + own_offsets[0]
		var best_d: int = 999
		for o: Vector2i in own_offsets:
			var oc: Vector2i = src_anchor + o
			var d: int = absi(wc.x - oc.x) + absi(wc.y - oc.y)
			if d < best_d:
				best_d = d
				nearest_own = oc
		var p_from: Vector2 = _cell_center(nearest_own)
		var p_to: Vector2 = _cell_center(wc)
		var nb: V2Types.DishInstance = grid.get_item_at(wc)
		var linked: bool = (nb != null and nb.uid != src_uid)
		var col: Color = Color(1.0, 0.76, 0.14, 0.94 * pulse) if linked else Color(1.0, 0.84, 0.36, 0.65)
		_overlay_layer.draw_line(p_from, p_to, Color(1.0, 0.65, 0.10, 0.35 * pulse), 9.0, true)
		_overlay_layer.draw_line(p_from, p_to, col, 3.8, true)
		var dir: Vector2 = (p_to - p_from).normalized()
		var perp := Vector2(-dir.y, dir.x)
		var tip: Vector2 = p_to - dir * 10.0
		var tri := PackedVector2Array([tip, tip - dir * 12.0 + perp * 7.5, tip - dir * 12.0 - perp * 7.5])
		_overlay_layer.draw_colored_polygon(tri, col)


func _draw_relay_vfx_overlay() -> void:
	for fx: Dictionary in _relay_vfx:
		var t: float = clampf(float(fx["t"]), 0.0, 1.0)
		var pa: Vector2 = fx["a"] as Vector2
		var pb: Vector2 = fx["b"] as Vector2
		var alpha: float = sin(t * PI)
		_overlay_layer.draw_line(pa, pb, Color(1.0, 0.78, 0.16, 0.45 * alpha), 8.0, true)
		_overlay_layer.draw_line(pa, pb, Color(1.0, 0.96, 0.64, 0.92 * alpha), 3.0, true)
		var orb_p: Vector2 = pa.lerp(pb, t)
		_overlay_layer.draw_circle(orb_p, 8.5 * (1.0 - t * 0.25), Color(1.0, 0.86, 0.22, 0.95 * alpha))
		UiThemeV2.draw_sparkle(_overlay_layer, orb_p, 11.0 * alpha, Color(1.0, 0.98, 0.80, alpha))


func _draw_garnish_targets_overlay() -> void:
	var pulse: float = 0.7 + 0.3 * sin(_anim_time * 8.0)
	for inst: V2Types.DishInstance in grid.get_all_board_items():
		var ok: bool = grid.can_apply_garnish(inst, _garnish_drag_id)
		var is_hov: bool = (inst.uid == _garnish_hover_uid)
		for c: Vector2i in grid.get_item_cells(inst):
			var r: Rect2 = _cell_rect(c, 2.5)
			if ok:
				var fill_c: Color = Color(1.0, 0.86, 0.24, 0.38 if is_hov else 0.18 * pulse)
				var rim_c: Color = UiThemeV2.COL_CRIT_GOLD if is_hov else UiThemeV2.COL_SUCCESS
				UiThemeV2.draw_rounded_box(_overlay_layer, r, fill_c, rim_c, 11.0, 3.2 if is_hov else 2.0)
			elif is_hov:
				UiThemeV2.draw_rounded_box(_overlay_layer, r, Color(0.90, 0.26, 0.22, 0.28), UiThemeV2.COL_DANGER, 11.0, 2.4)


func _draw_drag_ghost_overlay() -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	if _drag_merge_target != null:
		var m_cells: Array[Vector2i] = grid.get_item_cells(_drag_merge_target)
		var center_sum := Vector2.ZERO
		for mc: Vector2i in m_cells:
			var r: Rect2 = _cell_rect(mc, 2.0)
			UiThemeV2.draw_rounded_box(_overlay_layer, r, Color(1.0, 0.86, 0.24, 0.34), UiThemeV2.COL_CRIT_GOLD, 12.0, 3.2)
			center_sum += r.get_center()
		if not m_cells.is_empty():
			var mid: Vector2 = center_sum / float(m_cells.size())
			var pill := Rect2(Vector2(mid.x - 52.0, mid.y - 13.0), Vector2(104.0, 26.0))
			UiThemeV2.draw_rounded_box(_overlay_layer, pill, UiThemeV2.RARITY_LEGEND_BORDER, UiThemeV2.COCOA_DARK, 10.0, 2.0)
			_overlay_layer.draw_string(f_bold, Vector2(pill.position.x, pill.position.y + 18.0), "松手升至 %d星!" % (_drag_merge_target.star + 1), HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 12, UiThemeV2.CREAM_BG)
		return

	var offsets: Array[Vector2i] = V2Types.rotate_shape(_drag_def.shape_kind, _drag_rot)
	var fill_c: Color = Color(0.92, 0.24, 0.22, 0.32)
	var border_c: Color = UiThemeV2.COL_DANGER
	if _drag_can_place:
		fill_c = Color(0.24, 0.78, 0.44, 0.32)
		border_c = UiThemeV2.COL_SUCCESS
	elif _drag_can_swap:
		fill_c = Color(0.24, 0.62, 0.94, 0.34)
		border_c = UiThemeV2.COL_SHIELD

	var all_in_bounds: bool = true
	var min_c := Vector2i(99, 99)
	var max_c := Vector2i(-99, -99)
	var center_sum_g := Vector2.ZERO
	var valid_cnt: int = 0
	for o: Vector2i in offsets:
		var c: Vector2i = _drag_hover_cell + o
		if grid.is_in_bounds(c):
			min_c.x = mini(min_c.x, c.x)
			min_c.y = mini(min_c.y, c.y)
			max_c.x = maxi(max_c.x, c.x)
			max_c.y = maxi(max_c.y, c.y)
			center_sum_g += _cell_center(c)
			valid_cnt += 1
		else:
			all_in_bounds = false

	var span_area: int = (max_c.x - min_c.x + 1) * (max_c.y - min_c.y + 1)
	if all_in_bounds and valid_cnt > 0 and span_area == offsets.size():
		# Draw ONE unified multi-cell ghost rectangle (zero gap between 1x2 / 2x1 cells!)
		var ur := Rect2(
			board_origin + Vector2(float(min_c.x) * cell_px + 2.5, float(min_c.y) * cell_px + 2.5),
			Vector2(float(max_c.x - min_c.x + 1) * cell_px - 5.0, float(max_c.y - min_c.y + 1) * cell_px - 5.0)
		)
		UiThemeV2.draw_rounded_box(_overlay_layer, ur, fill_c, border_c, 12.0, 3.2)
	else:
		for o2: Vector2i in offsets:
			var c2: Vector2i = _drag_hover_cell + o2
			if grid.is_in_bounds(c2):
				UiThemeV2.draw_rounded_box(_overlay_layer, _cell_rect(c2, 2.5), fill_c, border_c, 11.0, 3.0)

	if _drag_can_swap and valid_cnt > 0:
		var mid_g: Vector2 = center_sum_g / float(valid_cnt)
		var sp_pill := Rect2(Vector2(mid_g.x - 50.0, mid_g.y - 13.0), Vector2(100.0, 26.0))
		UiThemeV2.draw_rounded_box(_overlay_layer, sp_pill, UiThemeV2.COL_SHIELD, UiThemeV2.COCOA_DARK, 10.0, 2.0)
		_overlay_layer.draw_string(f_bold, Vector2(sp_pill.position.x, sp_pill.position.y + 18.0), "松手互换位置", HORIZONTAL_ALIGNMENT_CENTER, sp_pill.size.x, 12, UiThemeV2.CREAM_BG)


func _draw_pouch_ghost_overlay() -> void:
	if _pouch_def == null:
		return
	var f_bold: Font = UiThemeV2.get_font_bold()
	var pulse: float = 0.65 + 0.35 * sin(_anim_time * 6.0)

	# Highlight all unlocked-adjacent locked boundary cells softly so player immediately sees valid expansion frontier!
	for y: int in range(V2Types.GRID_ROWS):
		for x: int in range(V2Types.GRID_COLS):
			var c := Vector2i(x, y)
			if grid.is_unlocked(c):
				continue
			var touches: bool = false
			for d: Vector2i in V2Types.ORTHO_DIRS:
				if grid.is_unlocked(c + d):
					touches = true
					break
			if touches:
				var hr: Rect2 = _cell_rect(c, 4.0)
				UiThemeV2.draw_rounded_box(
					_overlay_layer,
					hr,
					Color(0.32, 0.80, 0.48, 0.14 * pulse),
					Color(0.28, 0.72, 0.44, 0.55 * pulse),
					9.0,
					1.6
				)

	# Draw active pouch hover preview cells
	if _pouch_hover_cell.x >= 0:
		var p_cells: Array[Vector2i] = grid.get_pouch_cells_for(_pouch_def, _pouch_hover_cell, _pouch_rot)
		var valid: bool = grid.can_place_pouch(_pouch_def, _pouch_hover_cell, _pouch_rot)
		var base_fill: Color = UiThemeV2.get_cell_fill(_pouch_def.cell_kind)
		var fill_c: Color = Color(base_fill.r, base_fill.g, base_fill.b, 0.72) if valid else Color(0.92, 0.24, 0.22, 0.36)
		var rim_c: Color = UiThemeV2.COL_SUCCESS if valid else UiThemeV2.COL_DANGER
		for pc: Vector2i in p_cells:
			if grid.is_in_bounds(pc):
				var r: Rect2 = _cell_rect(pc, 2.0)
				UiThemeV2.draw_rounded_box(_overlay_layer, r, fill_c, rim_c, 11.0, 3.2)
				if valid:
					_overlay_layer.draw_string(f_bold, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 5.0), "+", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22, UiThemeV2.COL_SUCCESS.darkened(0.18))
