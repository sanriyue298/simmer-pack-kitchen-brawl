class_name BagBoardV2
extends Control

signal dish_selected(uid: int)
signal board_drag_started(inst: V2Types.DishInstance, global_pos: Vector2)
signal dish_rotate_requested(uid: int)
signal dish_to_storage_requested(uid: int)
signal empty_cell_clicked(cell_pos: Vector2i)
signal instant_fuse_requested(link_index: int)
signal pouch_place_requested(pos: Vector2i, rotation: int)
signal pouch_rotate_requested()
signal pouch_auto_place_requested()
signal chef_switch_requested()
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
var _drag_merge_target: V2Types.DishInstance = null

# Local pointer drag initiation
var _press_candidate_uid: int = -1
var _press_start_global: Vector2 = Vector2.ZERO
var _press_is_dragging: bool = false

# Cached board visual stats & interactive hit zones
var _anim_time: float = 0.0
var _active_star_links: int = 0
var _fusion_dish_count: int = 0
var _fusion_links: Array[V2Types.FusionLink] = []
var _fusion_badge_rects: Array[Rect2] = []
var _stamina_gen_ps: float = 1.55
var _stamina_use_ps: float = 0.0

# Scene child layers & buttons
var _tiles_root: Control = null
var _overlay_layer: Control = null
var _tile_by_uid: Dictionary = {} # uid -> DishTileV2

var _btn_rotate: Button = null
var _btn_store: Button = null
var _btn_fuse: Button = null
var _btn_auto_pouch: Button = null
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
	var top_bar_h: float = 36.0
	var bottom_bar_h: float = 46.0
	var avail_w: float = w - 28.0
	var avail_h: float = maxf(220.0, h - top_bar_h - bottom_bar_h - 18.0)

	cell_px = floorf(minf(avail_w / float(V2Types.GRID_COLS), avail_h / float(V2Types.GRID_ROWS)))
	cell_px = clampf(cell_px, 54.0, 76.0)

	var grid_w: float = cell_px * float(V2Types.GRID_COLS)
	var grid_h: float = cell_px * float(V2Types.GRID_ROWS)
	var gx: float = floorf((w - grid_w) * 0.5)
	var gy: float = floorf(top_bar_h + 8.0 + (avail_h - grid_h) * 0.5)
	board_origin = Vector2(gx, gy)

	if _tiles_root != null:
		_tiles_root.position = Vector2.ZERO
		_tiles_root.size = Vector2(w, h)
	if _overlay_layer != null:
		_overlay_layer.position = Vector2.ZERO
		_overlay_layer.size = Vector2(w, h)

	# Top-right compact Chef switcher chip
	if _btn_chef != null:
		_btn_chef.position = Vector2(w - 114.0, 6.0)
		_btn_chef.size = Vector2(100.0, 28.0)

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
	ignore_uid: int = -1
) -> void:
	_drag_active = (dish_def != null)
	_drag_inst = inst
	_drag_def = dish_def
	_drag_rot = posmod(rotation, 4)
	_drag_ignore_uid = ignore_uid
	_drag_can_place = false
	_drag_merge_target = null
	_drag_hover_cell = Vector2i(-1, -1)

	if _drag_active and grid != null:
		var local_p: Vector2 = global_pos - global_position
		var anchor: Vector2i = _screen_to_anchor_cell(local_p, _drag_def.shape_kind, _drag_rot)
		if grid.is_in_bounds(anchor):
			_drag_hover_cell = anchor
			var raw_cell: Vector2i = screen_to_cell(global_pos)
			if _drag_inst != null and grid.is_in_bounds(raw_cell):
				_drag_merge_target = grid.can_merge_at(_drag_inst, raw_cell)
			if _drag_merge_target == null:
				var probe: V2Types.DishInstance = _drag_inst
				if probe == null:
					probe = V2Types.DishInstance.new()
					probe.uid = -999
					probe.dish_id = _drag_def.id
					probe.star = 1
				_drag_can_place = grid.can_place(probe, anchor, _drag_rot, ignore_uid)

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
	_anim_time += delta
	if not _fusion_links.is_empty() or _pouch_def != null or _drag_active or selected_uid >= 0:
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

	if _btn_fuse != null:
		_btn_fuse.visible = has_fuse
		var can_afford: bool = (run_state != null and run_state.gold >= RunStateV2.INSTANT_FUSE_COST)
		_btn_fuse.disabled = not can_afford
		if can_afford:
			UiThemeV2.style_action_button(_btn_fuse, UiThemeV2.RARITY_LEGEND_BORDER, UiThemeV2.RARITY_LEGEND_GLOW, UiThemeV2.COCOA_DARK)
		else:
			UiThemeV2.style_action_button(_btn_fuse, Color(0.84, 0.78, 0.70, 0.9), Color(0.84, 0.78, 0.70, 0.9), UiThemeV2.COCOA_SOFT)


func _on_rotate_btn_pressed() -> void:
	if _pouch_def != null:
		pouch_rotate_requested.emit()
	elif selected_uid >= 0:
		dish_rotate_requested.emit(selected_uid)


func _on_store_btn_pressed() -> void:
	if selected_uid >= 0:
		dish_to_storage_requested.emit(selected_uid)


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

	# 1. Top Strategy Info Bar (Zero Score Spoiler: Grid, Stars, Fusions, Stamina Balance)
	var hdr_rect := Rect2(Vector2(14.0, 5.0), Vector2(w - 134.0, 30.0))
	UiThemeV2.draw_rounded_box(self, hdr_rect, Color(1.0, 0.968, 0.910, 0.96), UiThemeV2.WOOD_DARK, 11.0, 2.0)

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

	var left_txt: String = "便当格 %d/%d  ·  星标联动 %d  ·  融合线 %d" % [
		unlocked_cnt,
		total_cells,
		_active_star_links,
		_fusion_links.size(),
	]
	draw_string(
		f_bold,
		Vector2(hdr_rect.position.x + 10.0, hdr_rect.position.y + 20.5),
		left_txt,
		HORIZONTAL_ALIGNMENT_LEFT,
		hdr_rect.size.x - 196.0,
		13,
		UiThemeV2.COCOA_DARK
	)

	# Stamina balance pill inside header
	var stam_pill := Rect2(Vector2(hdr_rect.end.x - 188.0, hdr_rect.position.y + 4.0), Vector2(182.0, 22.0))
	UiThemeV2.draw_rounded_box(self, stam_pill, Color(stam_col.r, stam_col.g, stam_col.b, 0.16), stam_col, 8.0, 1.4)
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

	# 2. Wooden Bento Tray Outer & Inner Frame
	var grid_w: float = cell_px * float(V2Types.GRID_COLS)
	var grid_h: float = cell_px * float(V2Types.GRID_ROWS)
	var tray_outer := Rect2(board_origin - Vector2(10.0, 10.0), Vector2(grid_w + 20.0, grid_h + 20.0))
	UiThemeV2.draw_rounded_box(self, tray_outer, UiThemeV2.WOOD_LIGHT, UiThemeV2.COCOA_DARK, 18.0, 3.0)
	var tray_inner := Rect2(board_origin - Vector2(4.0, 4.0), Vector2(grid_w + 8.0, grid_h + 8.0))
	UiThemeV2.draw_rounded_box(self, tray_inner, Color(0.845, 0.720, 0.560, 0.94), UiThemeV2.WOOD_DARK, 12.0, 1.6)

	# Left & Right subtle decorative pouch legend cards on wide margins (720px has ~134px on each side!)
	_draw_flank_legends(tray_outer)

	# 3. 6x5 Grid Cells (Locked vs Normal / Haste / Sweet / Fortune)
	for y: int in range(V2Types.GRID_ROWS):
		for x: int in range(V2Types.GRID_COLS):
			var pos := Vector2i(x, y)
			var kind: int = grid.get_cell_kind(pos)
			var cell_r: Rect2 = _cell_rect(pos, 2.8)
			var fill_c: Color = UiThemeV2.get_cell_fill(kind)
			var acc_c: Color = UiThemeV2.get_cell_accent(kind)
			var bw: float = 1.4 if kind == V2Types.CellKind.LOCKED else 2.2
			UiThemeV2.draw_rounded_box(self, cell_r, fill_c, acc_c, 10.0, bw)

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

	# 4. Bottom Selected Dish / Mode Detail Pill
	var info_rect := Rect2(Vector2(14.0, h - 43.0), Vector2(w - 28.0, 38.0))
	var info_border: Color = UiThemeV2.COL_SUCCESS if _pouch_def != null else UiThemeV2.WOOD_DARK
	var info_bg: Color = Color(0.935, 0.992, 0.945, 0.98) if _pouch_def != null else Color(0.996, 0.968, 0.918, 0.96)
	UiThemeV2.draw_rounded_box(self, info_rect, info_bg, info_border, 12.0, 2.0)

	var left_btn_x: float = info_rect.end.x - 10.0
	if _btn_fuse != null and _btn_fuse.visible:
		left_btn_x = minf(left_btn_x, _btn_fuse.position.x)
	if _btn_auto_pouch != null and _btn_auto_pouch.visible:
		left_btn_x = minf(left_btn_x, _btn_auto_pouch.position.x)
	if _btn_rotate != null and _btn_rotate.visible:
		left_btn_x = minf(left_btn_x, _btn_rotate.position.x)
	if _btn_store != null and _btn_store.visible:
		left_btn_x = minf(left_btn_x, _btn_store.position.x)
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


func _draw_flank_legends(tray_outer: Rect2) -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	var left_space: float = tray_outer.position.x - 16.0
	if left_space < 96.0:
		return

	# Left flank: 4 Pouch Cell Kinds legend card
	var leg_w: float = minf(114.0, left_space - 6.0)
	var leg_h: float = 166.0
	var leg_rect := Rect2(Vector2(12.0, tray_outer.position.y + 8.0), Vector2(leg_w, leg_h))
	UiThemeV2.draw_rounded_box(self, leg_rect, Color(1.0, 0.968, 0.914, 0.92), UiThemeV2.WOOD_MID, 12.0, 1.8)
	draw_string(f_bold, Vector2(leg_rect.position.x, leg_rect.position.y + 20.0), "功能格加成", HORIZONTAL_ALIGNMENT_CENTER, leg_w, 12, UiThemeV2.COCOA_DARK)

	var entries: Array[Array] = [
		[V2Types.CellKind.NORMAL, "暖木", "基础格"],
		[V2Types.CellKind.HASTE, "疾风", "+15%速"],
		[V2Types.CellKind.SWEET, "糖霜", "+6护盾"],
		[V2Types.CellKind.FORTUNE, "聚宝", "+1战金"],
	]
	for i: int in range(entries.size()):
		var ey: float = leg_rect.position.y + 32.0 + float(i) * 32.0
		var ck: int = int(entries[i][0])
		var sw := Rect2(Vector2(leg_rect.position.x + 8.0, ey + 2.0), Vector2(18.0, 18.0))
		UiThemeV2.draw_rounded_box(self, sw, UiThemeV2.get_cell_fill(ck), UiThemeV2.get_cell_accent(ck), 5.0, 1.6)
		draw_string(f_bold, Vector2(leg_rect.position.x + 30.0, ey + 15.0), "%s %s" % [str(entries[i][1]), str(entries[i][2])], HORIZONTAL_ALIGNMENT_LEFT, leg_w - 34.0, 11, UiThemeV2.COCOA_MID)

	# Left lower card: Owned Chef Relics summary
	if run_state != null:
		var rel_rect := Rect2(Vector2(12.0, leg_rect.end.y + 10.0), Vector2(leg_w, maxf(104.0, tray_outer.end.y - leg_rect.end.y - 18.0)))
		UiThemeV2.draw_rounded_box(self, rel_rect, Color(1.0, 0.965, 0.905, 0.92), UiThemeV2.WOOD_MID, 12.0, 1.8)
		draw_string(f_bold, Vector2(rel_rect.position.x, rel_rect.position.y + 20.0), "主厨秘技(%d)" % run_state.relics.size(), HORIZONTAL_ALIGNMENT_CENTER, leg_w, 12, UiThemeV2.COCOA_DARK)
		if run_state.relics.is_empty():
			draw_string(UiThemeV2.get_font_regular(), Vector2(rel_rect.position.x + 6.0, rel_rect.position.y + 52.0), "过第3/6/8关", HORIZONTAL_ALIGNMENT_CENTER, leg_w - 12.0, 11, UiThemeV2.COCOA_SOFT)
			draw_string(UiThemeV2.get_font_regular(), Vector2(rel_rect.position.x + 6.0, rel_rect.position.y + 70.0), "3选1解锁", HORIZONTAL_ALIGNMENT_CENTER, leg_w - 12.0, 11, UiThemeV2.COCOA_SOFT)
		else:
			for i: int in range(mini(4, run_state.relics.size())):
				var rdef: V2Types.RelicDef = catalog.get_relic(run_state.relics[i])
				if rdef == null:
					continue
				var ry: float = rel_rect.position.y + 30.0 + float(i) * 28.0
				var pill := Rect2(Vector2(rel_rect.position.x + 6.0, ry), Vector2(leg_w - 12.0, 22.0))
				UiThemeV2.draw_rounded_box(self, pill, UiThemeV2.get_rarity_bg(rdef.rarity), UiThemeV2.get_rarity_border(rdef.rarity), 7.0, 1.4)
				draw_string(f_bold, Vector2(pill.position.x + 2.0, pill.position.y + 15.5), rdef.display_name, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x - 4.0, 11, UiThemeV2.COCOA_DARK)

	# Right flank: Active Fusion Recipes & Quick Tip card
	var right_x: float = tray_outer.end.x + 8.0
	var right_w: float = size.x - right_x - 12.0
	if right_w >= 96.0:
		var tip_rect := Rect2(Vector2(right_x, tray_outer.position.y + 8.0), Vector2(right_w, tray_outer.size.y - 16.0))
		UiThemeV2.draw_rounded_box(self, tip_rect, Color(1.0, 0.968, 0.914, 0.92), UiThemeV2.WOOD_MID, 12.0, 1.8)
		draw_string(f_bold, Vector2(tip_rect.position.x, tip_rect.position.y + 20.0), "金色融合线", HORIZONTAL_ALIGNMENT_CENTER, right_w, 12, UiThemeV2.COCOA_DARK)
		if _fusion_links.is_empty():
			var lines: Array[String] = [
				"相邻摆放配方",
				"自动拉出金线",
				"",
				"战后免费进化",
				"传说级大料理!",
				"",
				"也可花2金",
				"立刻提前催熟",
			]
			for li: int in range(lines.size()):
				draw_string(
					UiThemeV2.get_font_regular(),
					Vector2(tip_rect.position.x + 4.0, tip_rect.position.y + 46.0 + float(li) * 22.0),
					lines[li],
					HORIZONTAL_ALIGNMENT_CENTER,
					right_w - 8.0,
					11,
					UiThemeV2.COCOA_MID
				)
		else:
			for fi: int in range(mini(3, _fusion_links.size())):
				var lk: V2Types.FusionLink = _fusion_links[fi]
				var fy: float = tip_rect.position.y + 32.0 + float(fi) * 86.0
				var fcard := Rect2(Vector2(tip_rect.position.x + 6.0, fy), Vector2(right_w - 12.0, 76.0))
				UiThemeV2.draw_rounded_box(self, fcard, UiThemeV2.RARITY_LEGEND_BG, UiThemeV2.RARITY_LEGEND_BORDER, 10.0, 1.8)
				var res_def: V2Types.DishDef = catalog.get_dish(lk.recipe.result_dish_id)
				var rname: String = res_def.display_name if res_def != null else lk.recipe.display_name
				UiThemeV2.draw_sparkle(self, Vector2(fcard.get_center().x, fcard.position.y + 15.0), 7.0, UiThemeV2.RARITY_LEGEND_BORDER)
				draw_string(f_bold, Vector2(fcard.position.x + 3.0, fcard.position.y + 39.0), rname, HORIZONTAL_ALIGNMENT_CENTER, fcard.size.x - 6.0, 11, UiThemeV2.COCOA_DARK)
				draw_string(UiThemeV2.get_font_regular(), Vector2(fcard.position.x + 3.0, fcard.position.y + 56.0), "战后自动融合", HORIZONTAL_ALIGNMENT_CENTER, fcard.size.x - 6.0, 10, UiThemeV2.COL_BAKERY.darkened(0.15))
				draw_string(f_bold, Vector2(fcard.position.x + 3.0, fcard.position.y + 70.0), "点金标2金催熟", HORIZONTAL_ALIGNMENT_CENTER, fcard.size.x - 6.0, 10, UiThemeV2.COCOA_MID)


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
	return "拖拽料理排兵布阵 · 同星叠放升星 · 相邻配方拉出金色融合线"


# --- Overlay Drawing (Flowing Golden Fusion Lines, Star Beams, Pouch/Drag Ghosts) ---

func _draw_overlay() -> void:
	if _overlay_layer == null or grid == null or catalog == null:
		return
	_fusion_badge_rects.clear()

	# 1. Flowing Golden Dashed Fusion Lines + Evolution Preview Emblem (always visible in Prep)
	if not battle_active:
		_draw_fusion_links_overlay()

	# 2. Star-Slot Synergy Beams & Cell Outlines for Selected or Dragged Dish
	if not battle_active:
		_draw_star_synergy_overlay()

	# 3. Drag Drop Ghost Preview
	if not battle_active and _drag_active and _drag_def != null and _drag_hover_cell.x >= 0:
		_draw_drag_ghost_overlay()

	# 4. Pouch Placement Ghost Preview
	if not battle_active and _pouch_def != null:
		_draw_pouch_ghost_overlay()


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

	if src_def == null or src_def.star_offsets.is_empty():
		return

	var own_offsets: Array[Vector2i] = V2Types.rotate_shape(src_def.shape_kind, src_rot)
	var rot_stars: Array[Vector2i] = V2Types.rotate_star_offsets(src_def.star_offsets, src_def.shape_kind, src_rot)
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
	var fill_c: Color = Color(0.24, 0.78, 0.44, 0.32) if _drag_can_place else Color(0.92, 0.24, 0.22, 0.32)
	var border_c: Color = UiThemeV2.COL_SUCCESS if _drag_can_place else UiThemeV2.COL_DANGER
	for o: Vector2i in offsets:
		var c: Vector2i = _drag_hover_cell + o
		if grid.is_in_bounds(c):
			UiThemeV2.draw_rounded_box(_overlay_layer, _cell_rect(c, 2.5), fill_c, border_c, 11.0, 3.0)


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
