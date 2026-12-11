extends Control

const ARENA_RATIO: float = 0.336
const BOARD_RATIO: float = 0.372
const CHEF_CYCLE: Array[String] = ["bobo", "lulu", "afu", "ajiao"]

enum AppScreen {
	LOBBY = 0,
	CHEF_SELECT = 1,
	CODEX = 2,
	TALENT_TREE = 3,
	GAMEPLAY = 4,
}

var catalog: ItemCatalog = null
var meta_profile: MetaProfile = null
var run_state: RunStateV2 = null
var active_sim: BattleSim = null
var _current_screen: int = AppScreen.LOBBY

var battle_running: bool = false
var sim_accum: float = 0.0
var _post_battle_delay: float = -1.0
var _pending_battle_result: V2Types.BattleResult = null
var _battle_stage_snapshot: int = 1
var _pouch_rot: int = 0
var _selected_storage_uid: int = -1

# Cross-widget drag state
var _drag_mode: String = "" # "", "board", "storage", "offer", "garnish_offer", "garnish_pantry"
var _drag_inst: V2Types.DishInstance = null
var _drag_offer_idx: int = -1
var _drag_def: V2Types.DishDef = null
var _drag_garnish_def: V2Types.GarnishDef = null
var _drag_garnish_badge: Control = null
var _drag_rot: int = 0
var _drag_floating_tile: DishTileV2 = null
var _drag_prev_x: float = 0.0
var _drag_prev_pos: Vector2 = Vector2.ZERO
var _drag_tilt: float = 0.0
var _drag_tilt_v2: Vector2 = Vector2.ZERO
var _drag_tilt_spring: SpringDynamicsV2 = SpringDynamicsV2.new(5.6, 0.52, 1.15, 0.0, Vector2.ZERO)

# UI Hierarchy
var _bg_tex: Texture2D = null
var _audio: AudioManagerV2 = null
var _arena: KitchenArenaView = null
var _board: BagBoardV2 = null
var _shop: ShopBarV2 = null
var _drag_layer: Control = null
var _drag_rotate_btn: Button = null
var _tutorial_overlay: TutorialOverlayV2 = null
var _recap_modal: BattleRecapModal = null
var _event_modal: EventModalV2 = null
var _inspector_popup: DishInspectorPopup = null
var _lobby_view: LobbyViewV2 = null
var _chef_select_view: ChefSelectViewV2 = null
var _codex_view: CodexViewV2 = null
var _talent_tree_view: TalentTreeViewV2 = null
var _prev_fusion_keys: Dictionary = {} # String -> true

# Optional automated screenshot capture mode (--m3-capture=<dir> / --m4-capture=<dir> / --m5-capture=<dir> / --m6-capture=<dir>)
var _capture_dir: String = ""
var _capture_mode: String = ""
var _capture_step: int = 0
var _capture_timer: float = 0.0

# Mobile notch / cutout / gesture-bar safe area insets (in logical viewport pixels)
var _safe_sim_override: Vector4 = Vector4.ZERO # (left, top, right, bottom) when --safe-area-sim is used
var _safe_insets: Dictionary = {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}


func _ready() -> void:
	theme = UiThemeV2.get_theme()
	_bg_tex = UiThemeV2.load_texture_cached("res://assets/sprites/bg_kitchen.png")
	catalog = ItemCatalog.new()
	run_state = RunStateV2.new(catalog)

	_parse_capture_arg()
	var profile_path: String = "user://m5_capture_profile_tmp.json" if not _capture_dir.is_empty() else MetaProfile.DEFAULT_SAVE_PATH
	meta_profile = MetaProfile.new(profile_path)
	if _capture_dir.is_empty():
		meta_profile.load_profile()

	_build_ui()

	if _capture_mode == "v110":
		_setup_v110_capture_showcase()
	elif _capture_mode == "demo_video":
		_setup_demo_video()
	elif _capture_mode == "android_qa":
		_setup_android_qa_capture()
	elif _capture_mode == "m6":
		_setup_m6_capture_showcase()
	elif _capture_mode == "m5":
		_setup_m5_capture_showcase()
	elif not _capture_dir.is_empty():
		_show_screen(AppScreen.GAMEPLAY)
		_setup_capture_showcase_state()
	else:
		_show_screen(AppScreen.LOBBY)
		if _audio != null:
			_audio.play_prep_bgm(0.60)
		if meta_profile != null and meta_profile.should_show_update_notes():
			meta_profile.mark_version_seen(MetaProfile.CURRENT_APP_VERSION, true)
			if _lobby_view != null:
				_lobby_view.open_update_notes_modal()


func _parse_capture_arg() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--m3-capture="):
			_capture_dir = arg.trim_prefix("--m3-capture=").strip_edges()
			_capture_mode = "m3"
		elif arg.begins_with("--m4-capture="):
			_capture_dir = arg.trim_prefix("--m4-capture=").strip_edges()
			_capture_mode = "m4"
		elif arg.begins_with("--m5-capture="):
			_capture_dir = arg.trim_prefix("--m5-capture=").strip_edges()
			_capture_mode = "m5"
		elif arg.begins_with("--m6-capture="):
			_capture_dir = arg.trim_prefix("--m6-capture=").strip_edges()
			_capture_mode = "m6"
		elif arg.begins_with("--android-qa="):
			_capture_dir = arg.trim_prefix("--android-qa=").strip_edges()
			_capture_mode = "android_qa"
		elif arg == "--demo-video":
			_capture_dir = "demo_video"
			_capture_mode = "demo_video"
		elif arg.begins_with("--v110-capture="):
			_capture_dir = arg.trim_prefix("--v110-capture=").strip_edges()
			_capture_mode = "v110"
		elif arg.begins_with("--safe-area-sim="):
			var raw: String = arg.trim_prefix("--safe-area-sim=").strip_edges()
			var parts: PackedStringArray = raw.split(",")
			if parts.size() >= 2:
				_safe_sim_override = Vector4(0.0, maxf(0.0, float(parts[0])), 0.0, maxf(0.0, float(parts[1])))
			if parts.size() >= 4:
				_safe_sim_override = Vector4(
					maxf(0.0, float(parts[0])),
					maxf(0.0, float(parts[1])),
					maxf(0.0, float(parts[2])),
					maxf(0.0, float(parts[3]))
				)


func _build_ui() -> void:
	# 0. Commercial Soundscape & SFX Manager (persistent independent BGM/SFX settings)
	_audio = AudioManagerV2.new()
	_audio.name = "AudioManagerV2"
	add_child(_audio)
	_audio.settings_changed.connect(_on_audio_settings_changed)

	# 1. Middle 6x5 Bento Board
	_board = BagBoardV2.new()
	_board.z_index = 4
	_board.dish_selected.connect(_on_board_dish_selected)
	_board.board_drag_started.connect(_on_board_drag_started)
	_board.dish_rotate_requested.connect(_on_dish_rotate_requested)
	_board.dish_to_storage_requested.connect(_on_dish_to_storage_requested)
	_board.dish_inspect_requested.connect(_on_dish_inspect_requested)
	_board.relic_clicked.connect(_on_relic_clicked)
	_board.synergies_clicked.connect(_on_synergies_clicked)
	_board.board_guide_requested.connect(_on_board_guide_requested)
	_board.empty_cell_clicked.connect(_on_board_empty_cell_clicked)
	_board.instant_fuse_requested.connect(_on_instant_fuse_requested)
	_board.pouch_place_requested.connect(_on_pouch_place_requested)
	_board.pouch_rotate_requested.connect(_on_pouch_rotate_requested)
	_board.pouch_auto_place_requested.connect(_on_pouch_auto_place_requested)
	_board.board_undo_requested.connect(_on_board_undo_requested)
	_board.lobby_requested.connect(_on_board_lobby_requested)
	add_child(_board)

	# 2. Bottom 5-Slot Shop + 4-Slot Prep Bench + Sell Zone
	_shop = ShopBarV2.new()
	_shop.z_index = 5
	_shop.offer_buy_requested.connect(_on_shop_buy_requested)
	_shop.offer_lock_toggled.connect(_on_shop_lock_toggled)
	_shop.offer_drag_started.connect(_on_shop_drag_started)
	_shop.garnish_offer_drag_started.connect(_on_garnish_offer_drag_started)
	_shop.pantry_garnish_clicked.connect(_on_pantry_garnish_clicked)
	_shop.pantry_garnish_drag_started.connect(_on_pantry_garnish_drag_started)
	_shop.storage_dish_clicked.connect(_on_storage_dish_clicked)
	_shop.storage_drag_started.connect(_on_storage_drag_started)
	_shop.reroll_requested.connect(_on_shop_reroll_requested)
	_shop.battle_start_requested.connect(_on_battle_start_requested)
	_shop.hover_hint_changed.connect(_on_shop_hover_hint)
	add_child(_shop)

	# 3. Top Kitchen Real-Time Arena (higher z so unclipped food projectiles fly cleanly over board!)
	_arena = KitchenArenaView.new()
	_arena.z_index = 12
	_arena.speed_changed.connect(_on_speed_changed)
	_arena.bgm_toggle_requested.connect(_on_bgm_toggle_requested)
	_arena.sfx_toggle_requested.connect(_on_sfx_toggle_requested)
	_arena.ultimate_requested.connect(_on_ultimate_requested)
	_arena.auto_ult_toggled.connect(_on_auto_ult_toggled)
	_arena.status_clicked.connect(_on_status_clicked)
	add_child(_arena)
	_arena.set_audio_manager(_audio)
	if meta_profile != null:
		_arena.set_auto_ult_state(meta_profile.auto_ult_enabled)

	# 4. Floating Drag Ghost Layer + Mobile Mid-Drag Rotate Pill
	_drag_layer = Control.new()
	_drag_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_layer.z_index = 35
	add_child(_drag_layer)

	_drag_rotate_btn = Button.new()
	_drag_rotate_btn.text = "旋转"
	_drag_rotate_btn.visible = false
	_drag_rotate_btn.focus_mode = Control.FOCUS_NONE
	_drag_rotate_btn.z_index = 36
	_drag_rotate_btn.add_theme_font_size_override("font_size", 15)
	_drag_rotate_btn.pressed.connect(_rotate_active_drag)
	UiThemeV2.style_action_button(_drag_rotate_btn, UiThemeV2.COL_FORTUNE, UiThemeV2.COL_FORTUNE.lightened(0.08), UiThemeV2.COCOA_DARK)
	add_child(_drag_rotate_btn)

	# 4b. Lightweight Interactive 4-Step First-Run Tutorial Coachmark
	_tutorial_overlay = TutorialOverlayV2.new()
	_tutorial_overlay.z_index = 38
	_tutorial_overlay.set_audio_manager(_audio)
	_tutorial_overlay.tutorial_finished.connect(_on_tutorial_finished)
	add_child(_tutorial_overlay)

	# 5. Fullscreen Post-Battle Recap / Fusion Reveal / Relic 3-Choose-1 / Victory / Game Over Modal
	_recap_modal = BattleRecapModal.new()
	_recap_modal.z_index = 40
	_recap_modal.continue_prep_requested.connect(_on_recap_continue_prep)
	_recap_modal.event_select_requested.connect(_on_recap_open_event_select)
	_recap_modal.relic_chosen.connect(_on_relic_chosen)
	_recap_modal.enter_endless_requested.connect(_on_enter_endless_requested)
	_recap_modal.restart_run_requested.connect(_on_restart_run_requested)
	_recap_modal.return_lobby_requested.connect(_on_recap_return_lobby)
	add_child(_recap_modal)

	# 5b. Kitchen Adventure Event Modal (3-Choose-1)
	_event_modal = EventModalV2.new()
	_event_modal.z_index = 42
	_event_modal.set_audio_manager(_audio)
	_event_modal.option_chosen.connect(_on_event_option_chosen)
	add_child(_event_modal)

	# 5c. Dish Real-Time Inspector / Status & Relic Encyclopedia Popup
	_inspector_popup = DishInspectorPopup.new()
	_inspector_popup.z_index = 46
	add_child(_inspector_popup)

	# 6. M5 Meta Screens (Main Lobby / Chef Select / Codex / Kitchen Talent Tree)
	_lobby_view = LobbyViewV2.new()
	_lobby_view.z_index = 50
	_lobby_view.bind(catalog, meta_profile, _audio)
	_lobby_view.start_new_run_requested.connect(_on_lobby_start_new_run)
	_lobby_view.continue_run_requested.connect(_on_lobby_continue_run)
	_lobby_view.chef_select_requested.connect(func() -> void: _show_screen(AppScreen.CHEF_SELECT))
	_lobby_view.codex_requested.connect(func() -> void: _show_screen(AppScreen.CODEX))
	_lobby_view.talent_tree_requested.connect(func() -> void: _show_screen(AppScreen.TALENT_TREE))
	_lobby_view.clear_active_run_requested.connect(_on_lobby_clear_active_run)
	_lobby_view.reset_profile_requested.connect(_on_lobby_reset_profile)
	_lobby_view.exit_confirmed.connect(func() -> void: get_tree().quit(0))
	add_child(_lobby_view)

	_chef_select_view = ChefSelectViewV2.new()
	_chef_select_view.z_index = 50
	_chef_select_view.bind(catalog, meta_profile, _audio)
	_chef_select_view.back_requested.connect(func() -> void: _show_screen(AppScreen.LOBBY))
	_chef_select_view.chef_selected.connect(_on_meta_chef_selected)
	_chef_select_view.start_with_chef_requested.connect(_on_chef_select_start_requested)
	add_child(_chef_select_view)

	_codex_view = CodexViewV2.new()
	_codex_view.z_index = 50
	_codex_view.bind(catalog, meta_profile, _audio)
	_codex_view.back_requested.connect(func() -> void: _show_screen(AppScreen.LOBBY))
	add_child(_codex_view)

	_talent_tree_view = TalentTreeViewV2.new()
	_talent_tree_view.z_index = 50
	_talent_tree_view.bind(meta_profile, _audio)
	_talent_tree_view.back_requested.connect(func() -> void: _show_screen(AppScreen.LOBBY))
	_talent_tree_view.talent_upgraded.connect(_on_talent_upgraded)
	add_child(_talent_tree_view)

	_layout_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_ui()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_android_back_request()


func _handle_android_back_request() -> void:
	if _inspector_popup != null and _inspector_popup.visible:
		_inspector_popup.close_popup()
		return
	match _current_screen:
		AppScreen.LOBBY:
			if _lobby_view != null and _lobby_view.has_open_modal():
				_lobby_view.close_modals()
			elif _lobby_view != null:
				_lobby_view.open_exit_confirm_modal()
		AppScreen.CHEF_SELECT, AppScreen.CODEX, AppScreen.TALENT_TREE:
			if _audio != null:
				_audio.play_ui_click()
			_show_screen(AppScreen.LOBBY)
		AppScreen.GAMEPLAY:
			if battle_running or _post_battle_delay > 0.0:
				return
			if _recap_modal != null and _recap_modal.visible:
				return
			if _event_modal != null and _event_modal.visible:
				return
			_on_board_lobby_requested()


static func compute_safe_insets(win_size: Vector2i, safe_rect: Rect2i, vp_size: Vector2) -> Dictionary:
	var result: Dictionary = {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if win_size.x <= 0 or win_size.y <= 0 or vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return result
	if safe_rect.size.x <= 0 or safe_rect.size.y <= 0:
		return result
	var sx: float = vp_size.x / float(win_size.x)
	var sy: float = vp_size.y / float(win_size.y)
	var left_px: float = maxf(0.0, float(safe_rect.position.x)) * sx
	var top_px: float = maxf(0.0, float(safe_rect.position.y)) * sy
	var right_px: float = maxf(0.0, float(win_size.x - safe_rect.end.x)) * sx
	var bottom_px: float = maxf(0.0, float(win_size.y - safe_rect.end.y)) * sy
	result["left"] = clampf(roundf(left_px), 0.0, floorf(vp_size.x * 0.10))
	result["right"] = clampf(roundf(right_px), 0.0, floorf(vp_size.x * 0.10))
	result["top"] = clampf(roundf(top_px), 0.0, floorf(vp_size.y * 0.14))
	result["bottom"] = clampf(roundf(bottom_px), 0.0, floorf(vp_size.y * 0.12))
	return result


func _resolve_active_safe_insets(vp_size: Vector2) -> Dictionary:
	if _safe_sim_override != Vector4.ZERO:
		return {
			"left": clampf(_safe_sim_override.x, 0.0, floorf(vp_size.x * 0.10)),
			"top": clampf(_safe_sim_override.y, 0.0, floorf(vp_size.y * 0.14)),
			"right": clampf(_safe_sim_override.z, 0.0, floorf(vp_size.x * 0.10)),
			"bottom": clampf(_safe_sim_override.w, 0.0, floorf(vp_size.y * 0.12)),
		}
	if OS.has_feature("mobile"):
		var win_sz: Vector2i = DisplayServer.window_get_size()
		if win_sz.x <= 0 or win_sz.y <= 0:
			win_sz = DisplayServer.screen_get_size()
		var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
		return compute_safe_insets(win_sz, safe_rect, vp_size)
	return {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}


func _layout_ui() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(640.0, size.y)
	_safe_insets = _resolve_active_safe_insets(Vector2(w, h))
	var pad_l: float = float(_safe_insets.get("left", 0.0))
	var pad_t: float = float(_safe_insets.get("top", 0.0))
	var pad_r: float = float(_safe_insets.get("right", 0.0))
	var pad_b: float = float(_safe_insets.get("bottom", 0.0))

	var safe_pos := Vector2(pad_l, pad_t)
	var safe_w: float = maxf(320.0, w - pad_l - pad_r)
	var safe_h: float = maxf(560.0, h - pad_t - pad_b)
	# Smart vertical budgeting: cap Arena & Shop so central 6x5 Bento Board scales generously on 16:9 and 20:9 phones!
	var arena_h: float = clampf(roundf(safe_h * 0.302), 382.0, 412.0)
	var shop_h: float = clampf(roundf(safe_h * 0.270), 336.0, 368.0)
	var board_h: float = maxf(340.0, safe_h - arena_h - shop_h)

	if _arena != null:
		_arena.position = safe_pos
		_arena.size = Vector2(safe_w, arena_h)
	if _board != null:
		_board.position = Vector2(safe_pos.x, safe_pos.y + arena_h)
		_board.size = Vector2(safe_w, board_h)
	if _shop != null:
		_shop.position = Vector2(safe_pos.x, safe_pos.y + arena_h + board_h)
		_shop.size = Vector2(safe_w, shop_h)
	if _drag_layer != null:
		_drag_layer.position = Vector2.ZERO
		_drag_layer.size = Vector2(w, h)
	if _drag_rotate_btn != null:
		_drag_rotate_btn.position = Vector2(safe_pos.x + safe_w - 94.0, safe_pos.y + arena_h + 44.0)
		_drag_rotate_btn.size = Vector2(82.0, 38.0)
	if _tutorial_overlay != null:
		_tutorial_overlay.position = safe_pos
		_tutorial_overlay.size = Vector2(safe_w, safe_h)
	if _recap_modal != null:
		_recap_modal.position = safe_pos
		_recap_modal.size = Vector2(safe_w, safe_h)
	if _event_modal != null:
		_event_modal.position = safe_pos
		_event_modal.size = Vector2(safe_w, safe_h)
	if _inspector_popup != null:
		_inspector_popup.position = safe_pos
		_inspector_popup.size = Vector2(safe_w, safe_h)
	for meta_view: Control in [_lobby_view, _chef_select_view, _codex_view, _talent_tree_view]:
		if meta_view != null:
			meta_view.position = safe_pos
			meta_view.size = Vector2(safe_w, safe_h)

	queue_redraw()


# --- Screen Navigation & Meta Persistence ---

func _show_screen(screen: int) -> void:
	_current_screen = screen
	var in_game: bool = (screen == AppScreen.GAMEPLAY)
	if not in_game:
		_end_drag()

	if _arena != null:
		_arena.visible = in_game
	if _board != null:
		_board.visible = in_game
	if _shop != null:
		_shop.visible = in_game
	if _drag_layer != null:
		_drag_layer.visible = in_game
	if _recap_modal != null and not in_game:
		_recap_modal.close_modal()
	if _event_modal != null and not in_game:
		_event_modal.close_modal()
	if _inspector_popup != null and not in_game:
		_inspector_popup.close_popup()
	if _tutorial_overlay != null and not in_game:
		_tutorial_overlay.close_tutorial()

	if _lobby_view != null:
		_lobby_view.visible = (screen == AppScreen.LOBBY)
		if _lobby_view.visible:
			_lobby_view.close_modals()
			_lobby_view.refresh_view()
	if _chef_select_view != null:
		_chef_select_view.visible = (screen == AppScreen.CHEF_SELECT)
		if _chef_select_view.visible:
			_chef_select_view.refresh_view()
	if _codex_view != null:
		_codex_view.visible = (screen == AppScreen.CODEX)
		if _codex_view.visible:
			_codex_view.refresh_view()
	if _talent_tree_view != null:
		_talent_tree_view.visible = (screen == AppScreen.TALENT_TREE)
		if _talent_tree_view.visible:
			_talent_tree_view.refresh_view()


func _autosave_run() -> void:
	if meta_profile == null or run_state == null:
		return
	meta_profile.save_active_run(run_state, true)


func _on_meta_chef_selected(chef_id: String) -> void:
	if meta_profile != null:
		meta_profile.set_selected_chef(chef_id, true)


func _on_talent_upgraded(_talent_id: String, _new_level: int) -> void:
	if _lobby_view != null:
		_lobby_view.refresh_view()


func _on_lobby_start_new_run(chef_id: String) -> void:
	if meta_profile != null:
		meta_profile.set_selected_chef(chef_id, true)
	_show_screen(AppScreen.GAMEPLAY)
	_start_new_run(chef_id, 0)


func _on_chef_select_start_requested(chef_id: String) -> void:
	if meta_profile != null:
		meta_profile.set_selected_chef(chef_id, true)
		if meta_profile.has_active_run():
			_show_screen(AppScreen.LOBBY)
			if _lobby_view != null:
				_lobby_view.open_confirm_new_run_modal()
			return
	_on_lobby_start_new_run(chef_id)


func _on_lobby_continue_run() -> void:
	if meta_profile == null or not meta_profile.has_active_run():
		return
	if not meta_profile.restore_active_run(run_state):
		return
	_end_drag()
	battle_running = false
	active_sim = null
	_pending_battle_result = null
	_post_battle_delay = -1.0
	_pouch_rot = 0
	_selected_storage_uid = -1

	_show_screen(AppScreen.GAMEPLAY)
	if _recap_modal != null:
		_recap_modal.close_modal()
	_sync_all_views()
	_prev_fusion_keys = _collect_fusion_link_keys()
	if _audio != null:
		_audio.play_prep_bgm(0.55)

	if run_state.phase == RunStateV2.Phase.RELIC_SELECT and not run_state.pending_relic_choices.is_empty():
		_recap_modal.open_relic_select(run_state)
	elif run_state.phase == RunStateV2.Phase.EVENT_SELECT and not run_state.pending_event_id.is_empty():
		var ev_def: V2Types.KitchenEventDef = catalog.get_event(run_state.pending_event_id)
		if ev_def != null and _event_modal != null:
			_event_modal.open_event(run_state, ev_def)
	elif run_state.phase == RunStateV2.Phase.PLACE_POUCH:
		_board.set_inspect_message("已恢复断点！请先将已购格子袋拼接到绿色高亮边界")
	else:
		var chef: V2Types.ChefDef = run_state.get_chef()
		var asc_txt: String = " · %d★进阶" % run_state.ascension_level if run_state.ascension_level > 0 else ""
		_board.set_inspect_message("已恢复断点！主厨【%s】%s · 第 %d 关（%d/%d 红心 · %d 金）" % [chef.display_name, asc_txt, run_state.stage, run_state.hearts, run_state.max_hearts, run_state.gold])


func _on_lobby_clear_active_run() -> void:
	if meta_profile != null:
		meta_profile.clear_active_run(true)


func _on_lobby_reset_profile() -> void:
	if meta_profile != null:
		meta_profile.reset_all_progress(true)


func _on_board_lobby_requested() -> void:
	if battle_running or _post_battle_delay > 0.0:
		return
	if _audio != null:
		_audio.play_ui_click()
	_autosave_run()
	_show_screen(AppScreen.LOBBY)


func _on_recap_return_lobby() -> void:
	if _audio != null:
		_audio.play_ui_click()
	if meta_profile != null and run_state != null:
		if run_state.phase == RunStateV2.Phase.VICTORY or run_state.phase == RunStateV2.Phase.GAME_OVER:
			meta_profile.clear_active_run(true)
		else:
			meta_profile.save_active_run(run_state, true)
	_show_screen(AppScreen.LOBBY)


# --- Run Lifecycle & UI Synchronization ---

func _start_new_run(chef_id: String, seed_val: int = 0) -> void:
	_end_drag()
	battle_running = false
	active_sim = null
	_pending_battle_result = null
	_post_battle_delay = -1.0
	_pouch_rot = 0
	_selected_storage_uid = -1

	var bonuses: Dictionary = meta_profile.get_active_bonuses() if meta_profile != null else {}
	var asc_lv: int = meta_profile.selected_ascension if meta_profile != null else 0
	var show_tut: bool = (meta_profile != null and meta_profile.should_show_tutorial() and _capture_dir.is_empty())
	run_state.start_new_run(chef_id, seed_val, bonuses, asc_lv)
	if _recap_modal != null:
		_recap_modal.close_modal()
	if _event_modal != null:
		_event_modal.close_modal()
	if _inspector_popup != null:
		_inspector_popup.close_popup()
	_autosave_run()
	_sync_all_views()
	_prev_fusion_keys = _collect_fusion_link_keys()
	if _audio != null:
		_audio.play_prep_bgm(0.60)
	var chef: V2Types.ChefDef = run_state.get_chef()
	var bonus_g: int = int(bonuses.get("bonus_gold", 0))
	var bonus_tag: String = "（天赋+%d金）" % bonus_g if bonus_g > 0 else ""
	var asc_tag: String = " · 米其林%d★" % asc_lv if asc_lv > 0 else ""
	_board.set_inspect_message("新营业开启！主厨【%s】%s%s · %s" % [chef.display_name, asc_tag, bonus_tag, UiThemeV2.strip_emojis(chef.passive_desc)])
	if show_tut and _tutorial_overlay != null:
		_tutorial_overlay.start_tutorial()


func _collect_fusion_link_keys() -> Dictionary:
	var out: Dictionary = {}
	if run_state == null or run_state.grid == null:
		return out
	var links: Array[V2Types.FusionLink] = run_state.grid.detect_fusion_links()
	for lk: V2Types.FusionLink in links:
		var a_id: int = mini(lk.uid_a, lk.uid_b)
		var b_id: int = maxi(lk.uid_a, lk.uid_b)
		var rec_id: String = lk.recipe.id if lk.recipe != null else ""
		out["%d:%d:%s" % [a_id, b_id, rec_id]] = true
	return out


func _check_new_fusion_links() -> bool:
	var current: Dictionary = _collect_fusion_link_keys()
	var has_new: bool = false
	for k_v: Variant in current.keys():
		var k: String = str(k_v)
		if not _prev_fusion_keys.has(k):
			has_new = true
			break
	_prev_fusion_keys = current
	if has_new and _audio != null:
		_audio.play_fusion_link()
	return has_new


func _on_audio_settings_changed(bgm_m: bool, sfx_m: bool, _bgm_v: float, _sfx_v: float) -> void:
	if _arena != null:
		_arena.set_audio_states(bgm_m, sfx_m)


func _on_bgm_toggle_requested() -> void:
	if _audio == null:
		return
	var muted: bool = _audio.toggle_bgm_muted()
	_audio.play_ui_click()
	if _board != null:
		_board.set_inspect_message("背景音乐已静音（偏好已保存）" if muted else "背景音乐已开启（法式烘焙屋声景）")


func _on_sfx_toggle_requested() -> void:
	if _audio == null:
		return
	var muted: bool = _audio.toggle_sfx_muted()
	if not muted:
		_audio.play_ui_click()
	if _board != null:
		_board.set_inspect_message("交互与战斗音效已静音（偏好已保存）" if muted else "交互与战斗音效已开启")


func _sync_all_views() -> void:
	if run_state == null:
		return
	if _arena != null and not battle_running:
		_arena.setup_preview(
			catalog,
			run_state.get_chef(),
			run_state.get_current_customer(),
			run_state.stage,
			run_state.hearts,
			run_state.max_hearts,
			run_state.ascension_level
		)
		_arena.set_bounty_order(run_state.active_bounty)
		if meta_profile != null:
			_arena.set_auto_ult_state(meta_profile.auto_ult_enabled)
	if _board != null:
		_board.bind_state(run_state)
		_board.set_battle_mode(battle_running)
		if not battle_running and run_state.phase == RunStateV2.Phase.PLACE_POUCH and not run_state.pending_pouch_id.is_empty():
			var pdef: V2Types.PouchDef = catalog.get_pouch(run_state.pending_pouch_id)
			_board.set_pouch_preview(pdef, _pouch_rot)
		else:
			_board.set_pouch_preview(null, 0)
	if _shop != null:
		_shop.bind_state(run_state)
		_shop.set_battle_mode(battle_running)
		_shop.set_selected_storage_uid(_selected_storage_uid)


# --- Cross-Widget Drag & Keyboard Handling ---

func _input(event: InputEvent) -> void:
	if _current_screen != AppScreen.GAMEPLAY:
		return
	if _recap_modal != null and _recap_modal.visible:
		return
	if _event_modal != null and _event_modal.visible:
		return
	if _inspector_popup != null and _inspector_popup.visible:
		return
	if battle_running or _post_battle_delay > 0.0:
		return

	if event is InputEventKey:
		var ek: InputEventKey = event as InputEventKey
		if ek.pressed and not ek.echo and ek.keycode == KEY_R:
			_handle_rotate_shortcut()
			return
		if ek.pressed and not ek.echo and ek.keycode == KEY_Z and ek.ctrl_pressed and _drag_mode.is_empty():
			_on_board_undo_requested()
			get_viewport().set_input_as_handled()
			return

	if _drag_mode.is_empty():
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_rotate_active_drag()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_finish_active_drag(get_global_mouse_position())
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		_update_active_drag(get_global_mouse_position())


func _handle_rotate_shortcut() -> void:
	if not _drag_mode.is_empty():
		_rotate_active_drag()
	elif run_state.phase == RunStateV2.Phase.PLACE_POUCH:
		_on_pouch_rotate_requested()
	elif _board != null and _board.selected_uid >= 0:
		_on_dish_rotate_requested(_board.selected_uid)


func _begin_drag(mode: String, inst: V2Types.DishInstance, def: V2Types.DishDef, offer_idx: int, global_pos: Vector2) -> void:
	_end_drag()
	if def == null:
		return
	_drag_mode = mode
	_drag_inst = inst
	_drag_def = def
	_drag_offer_idx = offer_idx
	_drag_rot = inst.rotation if inst != null else 0

	var preview_inst: V2Types.DishInstance = inst
	if preview_inst == null:
		preview_inst = V2Types.DishInstance.new()
		preview_inst.uid = -999
		preview_inst.dish_id = def.id
		var o_star: int = 1
		if mode == "offer" and offer_idx >= 0 and offer_idx < run_state.shop_offers.size():
			o_star = clampi(int(run_state.shop_offers[offer_idx].get("star", 1)), 1, V2Types.MAX_STAR)
		preview_inst.star = o_star
		preview_inst.rotation = _drag_rot

	_drag_floating_tile = DishTileV2.new()
	_drag_floating_tile.set_interactive(false)
	_drag_floating_tile.setup(preview_inst, def, catalog, _board.cell_px if _board != null else 72.0)
	_drag_floating_tile.scale = Vector2(1.06, 1.06)
	_drag_floating_tile.modulate = Color(1.0, 1.0, 1.0, 0.94)
	_drag_prev_x = global_pos.x
	_drag_prev_pos = global_pos
	_drag_tilt = 0.0
	_drag_tilt_v2 = Vector2.ZERO
	_drag_tilt_spring.reset(0.0)
	_drag_tilt_spring.reset_v2(Vector2.ZERO)
	_drag_layer.add_child(_drag_floating_tile)
	if _drag_rotate_btn != null:
		_drag_rotate_btn.visible = (def.shape_kind != V2Types.ShapeKind.CELL_1X1)

	_update_active_drag(global_pos)


func _get_active_drag_star() -> int:
	if _drag_inst != null:
		return clampi(_drag_inst.star, 1, V2Types.MAX_STAR)
	if _drag_mode == "offer" and run_state != null and _drag_offer_idx >= 0 and _drag_offer_idx < run_state.shop_offers.size():
		return clampi(int(run_state.shop_offers[_drag_offer_idx].get("star", 1)), 1, V2Types.MAX_STAR)
	return 1


func _rotate_active_drag() -> void:
	if _drag_mode.is_empty() or _drag_def == null:
		return
	_drag_rot = posmod(_drag_rot + 1, 4)
	if _audio != null:
		_audio.play_rotate_click()
	if _drag_floating_tile != null:
		var tmp := V2Types.DishInstance.new()
		tmp.uid = _drag_inst.uid if _drag_inst != null else -999
		tmp.dish_id = _drag_def.id
		tmp.star = _get_active_drag_star()
		tmp.rotation = _drag_rot
		_drag_floating_tile.setup(tmp, _drag_def, catalog, _board.cell_px if _board != null else 72.0)
	_update_active_drag(get_global_mouse_position())


func _update_active_drag(global_pos: Vector2) -> void:
	if _drag_mode == "garnish_offer" or _drag_mode == "garnish_pantry":
		if _drag_garnish_badge != null:
			_drag_garnish_badge.position = global_pos - _drag_layer.global_position - _drag_garnish_badge.size * 0.5
		if _board != null and _drag_garnish_def != null:
			var hov_uid: int = -1
			if _board.is_global_point_in_grid(global_pos):
				var hc: Vector2i = _board.screen_to_cell(global_pos)
				var hinst: V2Types.DishInstance = run_state.grid.get_item_at(hc) if run_state.grid.is_in_bounds(hc) else null
				if hinst != null:
					hov_uid = hinst.uid
			_board.set_garnish_drag_preview(true, _drag_garnish_def.id, hov_uid)
		return

	if _drag_floating_tile != null:
		var delta_p: Vector2 = global_pos - _drag_prev_pos
		_drag_prev_x = global_pos.x
		_drag_prev_pos = global_pos
		var vel_impulse: float = clampf(delta_p.x * 0.042, -0.85, 0.85)
		_drag_tilt_spring.impulse(vel_impulse)
		_drag_tilt_spring.impulse_v2(Vector2(clampf(delta_p.x * 0.14, -2.5, 2.5), clampf(delta_p.y * 0.14, -2.5, 2.5)))
		_drag_tilt = clampf(_drag_tilt_spring.value, -0.18, 0.18)
		_drag_tilt_v2 = Vector2(clampf(_drag_tilt_spring.value_v2.x, -1.0, 1.0), clampf(_drag_tilt_spring.value_v2.y, -1.0, 1.0))
		_drag_floating_tile.rotation = _drag_tilt
		_drag_floating_tile.set_foil_tilt(_drag_tilt_v2.x, _drag_tilt_v2.y)
		_drag_floating_tile.position = global_pos - _drag_layer.global_position - _drag_floating_tile.size * 0.5

	var ignore_uid: int = _drag_inst.uid if (_drag_mode == "board" and _drag_inst != null) else -1
	if _board != null:
		if _board.is_global_point_in_grid(global_pos):
			_board.update_drag_preview(_drag_inst, _drag_def, _drag_rot, global_pos, ignore_uid, _get_active_drag_star())
		else:
			_board.clear_drag_preview()
			if _drag_mode == "board" and _drag_inst != null:
				_board.set_tile_drag_dim(_drag_inst.uid, true)

	if _shop != null:
		var can_sell: bool = (_drag_mode == "board" or _drag_mode == "storage") and _drag_inst != null
		var sell_h: bool = can_sell and _shop.is_global_point_in_sell_zone(global_pos)
		var stor_h: bool = (_drag_mode == "board" or _drag_mode == "offer") and _shop.is_global_point_in_storage(global_pos)
		var refund: int = run_state.get_sell_value(_drag_inst) if can_sell else 0
		var drag_st_uid: int = _drag_inst.uid if (_drag_mode == "storage" and _drag_inst != null) else -1
		_shop.set_drag_feedback(can_sell, sell_h, stor_h, refund, drag_st_uid)


func _finish_active_drag(global_pos: Vector2) -> void:
	var mode: String = _drag_mode
	var inst: V2Types.DishInstance = _drag_inst
	var def: V2Types.DishDef = _drag_def
	var gdef: V2Types.GarnishDef = _drag_garnish_def
	var offer_idx: int = _drag_offer_idx
	var rot: int = _drag_rot
	var drop_info: Dictionary = _board.get_drag_drop_target() if _board != null else {}
	var in_grid: bool = (_board != null and _board.is_global_point_in_grid(global_pos))
	var in_sell: bool = (_shop != null and _shop.is_global_point_in_sell_zone(global_pos))
	var in_storage: bool = (_shop != null and _shop.is_global_point_in_storage(global_pos))

	_end_drag()

	if mode == "garnish_offer" or mode == "garnish_pantry":
		var g_feedback: String = ""
		var g_bounce_uid: int = -1
		if in_grid and gdef != null:
			var drop_c: Vector2i = _board.screen_to_cell(global_pos)
			var target_d: V2Types.DishInstance = run_state.grid.get_item_at(drop_c) if run_state.grid.is_in_bounds(drop_c) else null
			if target_d != null:
				var ok_apply: bool = false
				if mode == "garnish_offer":
					var bres: Dictionary = run_state.buy_garnish_offer_to_dish(offer_idx, target_d.uid)
					ok_apply = bool(bres.get("applied", false))
				else:
					ok_apply = run_state.apply_pantry_garnish(offer_idx, target_d.uid)
				if ok_apply:
					var tdef: V2Types.DishDef = catalog.get_dish(target_d.dish_id)
					g_feedback = "附魔成功！已为【%s】撒上【%s】！" % [tdef.display_name if tdef != null else target_d.dish_id, gdef.display_name]
					g_bounce_uid = target_d.uid
					if _audio != null:
						_audio.play_fusion_link()
				else:
					g_feedback = "无法附魔：该料理已有 2 枚调味或已附魔相同风味"
					if _audio != null:
						_audio.play_error()
		_autosave_run()
		_sync_all_views()
		if g_bounce_uid >= 0 and _board != null:
			_board.play_tile_bounce(g_bounce_uid, 1.35)
		if not g_feedback.is_empty() and _board != null:
			_board.set_inspect_message(g_feedback)
		return

	var feedback: String = ""
	var bounce_uid: int = -1
	var bounce_strength: float = 1.0
	if mode == "board" or mode == "storage":
		if inst == null:
			_sync_all_views()
			return
		if in_sell:
			var dname: String = def.display_name if def != null else inst.dish_id
			var refund: int = run_state.sell_item(inst.uid)
			if refund > 0:
				feedback = "已出售【%s】回收 +%d 金币！" % [dname, refund]
				_selected_storage_uid = -1
				if _audio != null:
					_audio.play_coin()
				_prev_fusion_keys = _collect_fusion_link_keys()
		elif in_storage and mode == "board":
			if run_state.grid.storage.size() < V2Types.STORAGE_CAPACITY:
				run_state.push_board_undo_snapshot()
			if run_state.grid.move_to_storage(inst):
				feedback = "已将【%s】收进备菜区" % (def.display_name if def != null else inst.dish_id)
				if _audio != null:
					_audio.play_wood_place()
				_prev_fusion_keys = _collect_fusion_link_keys()
			else:
				feedback = "备菜区已满 (4/4)，无法收入"
				if _audio != null:
					_audio.play_error()
		elif in_grid:
			var merge_tgt: V2Types.DishInstance = drop_info.get("merge_target", null) as V2Types.DishInstance
			var cell: Vector2i = drop_info.get("cell", Vector2i(-1, -1)) as Vector2i
			var can_place: bool = bool(drop_info.get("can_place", false))
			var can_swap: bool = bool(drop_info.get("can_swap", false))
			if merge_tgt != null:
				run_state.push_board_undo_snapshot()
				if run_state.merge_by_uids(inst.uid, merge_tgt.uid):
					feedback = "升星成功！【%s】升至 %d 星！" % [def.display_name if def != null else merge_tgt.dish_id, merge_tgt.star]
					_board.set_selected_uid(merge_tgt.uid)
					bounce_uid = merge_tgt.uid
					bounce_strength = 1.45
					_selected_storage_uid = -1
					if _audio != null:
						_audio.play_fusion_link()
					_prev_fusion_keys = _collect_fusion_link_keys()
			elif can_place and cell.x >= 0:
				var moved_or_rotated: bool = (mode == "storage" or inst.grid_pos != cell or inst.rotation != rot)
				if moved_or_rotated:
					run_state.push_board_undo_snapshot()
				if run_state.grid.place_item(inst, cell, rot):
					_board.set_selected_uid(inst.uid)
					bounce_uid = inst.uid
					bounce_strength = 1.0
					_selected_storage_uid = -1
					if _audio != null:
						_audio.play_wood_place()
					_check_new_fusion_links()
			elif can_swap and cell.x >= 0:
				run_state.push_board_undo_snapshot()
				var swap_res: Dictionary = run_state.grid.execute_swap_place(inst, cell, rot)
				if bool(swap_res.get("ok", false)):
					_board.set_selected_uid(inst.uid)
					bounce_uid = inst.uid
					bounce_strength = 1.15
					_selected_storage_uid = -1
					if _audio != null:
						_audio.play_wood_place()
					_check_new_fusion_links()
					feedback = "已互换【%s】位置！" % (def.display_name if def != null else inst.dish_id)
				else:
					if _audio != null:
						_audio.play_error()
	elif mode == "offer" and offer_idx >= 0:
		if in_grid:
			var cell: Vector2i = drop_info.get("cell", Vector2i(-1, -1)) as Vector2i
			var can_place: bool = bool(drop_info.get("can_place", false))
			var raw_cell: Vector2i = _board.screen_to_cell(global_pos)
			var existing_at: V2Types.DishInstance = run_state.grid.get_item_at(raw_cell) if run_state.grid.is_in_bounds(raw_cell) else null
			var offer_star: int = clampi(int(run_state.shop_offers[offer_idx].get("star", 1)), 1, V2Types.MAX_STAR) if offer_idx < run_state.shop_offers.size() else 1
			var want_merge: bool = (existing_at != null and def != null and existing_at.dish_id == def.id and existing_at.star == offer_star and existing_at.star < V2Types.MAX_STAR)

			if can_place or want_merge:
				var drop_cell: Vector2i = raw_cell if want_merge else cell
				var bought: Dictionary = run_state.buy_offer_to_board(offer_idx, drop_cell, rot)
				if not bought.is_empty():
					if _audio != null:
						_audio.play_coin()
					var b_inst: V2Types.DishInstance = bought.get("instance", null) as V2Types.DishInstance
					var auto_m: bool = bool(bought.get("auto_merged", false))
					if auto_m and b_inst != null:
						feedback = "购买并合成！【%s】升至 %d 星！" % [def.display_name, b_inst.star]
						_board.set_selected_uid(b_inst.uid)
						bounce_uid = b_inst.uid
						bounce_strength = 1.45
						if _audio != null:
							_audio.play_fusion_link()
						_prev_fusion_keys = _collect_fusion_link_keys()
					elif b_inst != null:
						feedback = "已购入并摆盘【%s】" % def.display_name
						_board.set_selected_uid(b_inst.uid)
						bounce_uid = b_inst.uid
						bounce_strength = 1.15
						if _audio != null:
							_audio.play_wood_place()
						var got_fuse: bool = _check_new_fusion_links()
						if _tutorial_overlay != null:
							_tutorial_overlay.advance_if_step(0)
							if got_fuse:
								_tutorial_overlay.advance_if_step(1)
				else:
					if _audio != null:
						_audio.play_error()
		elif in_storage:
			_on_shop_buy_requested(offer_idx)
			return

	_autosave_run()
	_sync_all_views()
	if bounce_uid >= 0 and _board != null:
		_board.play_tile_bounce(bounce_uid, bounce_strength)
	if not feedback.is_empty():
		_board.set_inspect_message(feedback)


func _end_drag() -> void:
	_drag_mode = ""
	_drag_inst = null
	_drag_def = null
	_drag_garnish_def = null
	_drag_offer_idx = -1
	_drag_rot = 0
	if _drag_floating_tile != null:
		_drag_floating_tile.queue_free()
		_drag_floating_tile = null
	if _drag_garnish_badge != null:
		_drag_garnish_badge.queue_free()
		_drag_garnish_badge = null
	if _drag_rotate_btn != null:
		_drag_rotate_btn.visible = false
	if _board != null:
		_board.clear_drag_preview()
		_board.set_garnish_drag_preview(false, "", -1)
	if _shop != null:
		_shop.set_drag_feedback(false, false, false, 0, -1)


func _begin_garnish_drag(mode: String, idx: int, gdef: V2Types.GarnishDef, global_pos: Vector2) -> void:
	_end_drag()
	if gdef == null:
		return
	_drag_mode = mode
	_drag_offer_idx = idx
	_drag_garnish_def = gdef
	var badge := Panel.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size = Vector2(96.0, 38.0)
	var acc: Color = UiThemeV2.get_accent_color(gdef.accent_key)
	badge.add_theme_stylebox_override("panel", UiThemeV2.make_panel_style(acc, UiThemeV2.COCOA_DARK, 12, 2, 4))
	var lbl := Label.new()
	lbl.text = "撒·" + gdef.display_name
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.size = badge.size
	lbl.add_theme_font_override("font", UiThemeV2.get_font_bold())
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", UiThemeV2.CREAM_BG)
	badge.add_child(lbl)
	_drag_garnish_badge = badge
	_drag_layer.add_child(_drag_garnish_badge)
	_update_active_drag(global_pos)


# --- Board & Shop Signals ---

func _on_board_dish_selected(uid: int) -> void:
	if uid >= 0:
		_selected_storage_uid = -1
		if _shop != null:
			_shop.set_selected_storage_uid(-1)


func _on_board_drag_started(inst: V2Types.DishInstance, global_pos: Vector2) -> void:
	if run_state.phase != RunStateV2.Phase.PREP or inst == null:
		return
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	_begin_drag("board", inst, def, -1, global_pos)


func _on_dish_rotate_requested(uid: int) -> void:
	if run_state.phase != RunStateV2.Phase.PREP:
		return
	var before_snap: Dictionary = run_state.grid.to_dict()
	if run_state.grid.rotate_placed_item(uid):
		if JSON.stringify(before_snap) != JSON.stringify(run_state.grid.to_dict()):
			run_state._board_undo_stack.append(before_snap)
			if run_state._board_undo_stack.size() > RunStateV2.MAX_BOARD_UNDO_STEPS:
				run_state._board_undo_stack.pop_front()
		if _audio != null:
			_audio.play_rotate_click()
		_check_new_fusion_links()
		_autosave_run()
		_sync_all_views()
		_board.set_selected_uid(uid)
		_board.play_tile_bounce(uid, 0.85)
	else:
		if _audio != null:
			_audio.play_error()
		_board.set_inspect_message("周围空间不足，无法原地旋转（可先拖拽到空旷位置旋转）")


func _on_dish_to_storage_requested(uid: int) -> void:
	if run_state.phase != RunStateV2.Phase.PREP:
		return
	var inst: V2Types.DishInstance = run_state.grid.get_item_by_uid(uid)
	if inst == null:
		return
	if run_state.grid.storage.size() < V2Types.STORAGE_CAPACITY:
		run_state.push_board_undo_snapshot()
	if run_state.grid.move_to_storage(inst):
		if _audio != null:
			_audio.play_wood_place()
		_prev_fusion_keys = _collect_fusion_link_keys()
		_board.set_selected_uid(-1)
		_autosave_run()
		_sync_all_views()
		_board.set_inspect_message("已收进备菜区")
	else:
		if _audio != null:
			_audio.play_error()
		_board.set_inspect_message("备菜区已满 (4/4)")


func _on_board_empty_cell_clicked(cell_pos: Vector2i) -> void:
	if run_state.phase != RunStateV2.Phase.PREP or _selected_storage_uid < 0:
		return
	var inst: V2Types.DishInstance = run_state.grid.get_item_by_uid(_selected_storage_uid)
	if inst == null:
		_selected_storage_uid = -1
		return
	for rot_try: int in range(4):
		if run_state.grid.can_place(inst, cell_pos, rot_try, inst.uid):
			run_state.push_board_undo_snapshot()
			run_state.grid.place_item(inst, cell_pos, rot_try)
			_selected_storage_uid = -1
			if _audio != null:
				_audio.play_wood_place()
			_check_new_fusion_links()
			_autosave_run()
			_sync_all_views()
			_board.set_selected_uid(inst.uid)
			_board.play_tile_bounce(inst.uid, 1.0)
			return
	if _audio != null:
		_audio.play_error()
	_board.set_inspect_message("该位置放不下这件料理，请点击其他空位或拖拽摆盘")


func _on_board_undo_requested() -> void:
	if battle_running or _post_battle_delay > 0.0 or run_state == null:
		return
	if run_state.phase != RunStateV2.Phase.PREP:
		return
	if run_state.undo_last_board_action():
		_selected_storage_uid = -1
		if _audio != null:
			_audio.play_ui_click()
		_prev_fusion_keys = _collect_fusion_link_keys()
		_autosave_run()
		_sync_all_views()
		if _board != null:
			_board.set_selected_uid(-1)
			_board.set_inspect_message("已撤销上一步摆盘操作（剩余可撤销 %d 步）" % run_state.get_board_undo_count())
	else:
		if _audio != null:
			_audio.play_error()


func _on_instant_fuse_requested(link_index: int) -> void:
	if run_state.phase != RunStateV2.Phase.PREP:
		return
	if run_state.gold < RunStateV2.INSTANT_FUSE_COST:
		if _audio != null:
			_audio.play_error()
		_board.set_inspect_message("提前催熟需要 %d 金币（打完本关也会免费自动融合！）" % RunStateV2.INSTANT_FUSE_COST)
		return
	var links_before: Array[V2Types.FusionLink] = run_state.grid.detect_fusion_links()
	var pos_a: Vector2 = Vector2.ZERO
	var pos_b: Vector2 = Vector2.ZERO
	var has_vfx_pos: bool = false
	if link_index >= 0 and link_index < links_before.size():
		pos_a = _board.get_tile_local_center(links_before[link_index].uid_a)
		pos_b = _board.get_tile_local_center(links_before[link_index].uid_b)
		has_vfx_pos = true
	var fused: V2Types.DishInstance = run_state.instant_fuse_link(link_index)
	if fused != null:
		if _audio != null:
			_audio.play_fusion_legend()
		_prev_fusion_keys = _collect_fusion_link_keys()
		var fdef: V2Types.DishDef = catalog.get_dish(fused.dish_id)
		_autosave_run()
		_sync_all_views()
		_board.set_selected_uid(fused.uid)
		if has_vfx_pos:
			var pos_c: Vector2 = _board.get_tile_local_center(fused.uid)
			_board.play_fusion_vfx(pos_a, pos_b, pos_c)
		_board.set_inspect_message("催熟成功！传说料理【%s(%d星)】立刻上场！" % [fdef.display_name if fdef != null else fused.dish_id, fused.star])


func _on_dish_inspect_requested(uid: int) -> void:
	if _inspector_popup == null or run_state == null:
		return
	var inst: V2Types.DishInstance = run_state.grid.get_item_by_uid(uid)
	if inst == null:
		return
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	if def != null:
		if _audio != null:
			_audio.play_ui_click()
		_inspector_popup.open_dish(inst, def, run_state, catalog, meta_profile)


func _on_relic_clicked(relic_id: String) -> void:
	if _inspector_popup == null or catalog == null:
		return
	var rdef: V2Types.RelicDef = catalog.get_relic(relic_id)
	if rdef != null:
		if _audio != null:
			_audio.play_ui_click()
		_inspector_popup.open_relic(rdef)


func _on_synergies_clicked() -> void:
	if run_state == null or run_state.grid == null or _inspector_popup == null:
		return
	if _audio != null:
		_audio.play_ui_click()
	_inspector_popup.open_course_synergies(run_state.grid.compute_course_synergies())


func _on_board_guide_requested() -> void:
	if _inspector_popup == null:
		return
	if _audio != null:
		_audio.play_ui_click()
	_inspector_popup.open_board_guide()


func _on_status_clicked(status_key: String) -> void:
	if _inspector_popup == null:
		return
	if _audio != null:
		_audio.play_ui_click()
	_inspector_popup.open_status(status_key)


func _on_tutorial_finished() -> void:
	if _audio != null:
		_audio.play_ui_click()
	if meta_profile != null:
		meta_profile.mark_tutorial_completed(true)


func _on_ultimate_requested() -> void:
	if not battle_running or active_sim == null or active_sim.finished:
		return
	var evs: Array[V2Types.BattleEvent] = active_sim.try_trigger_ultimate()
	if not evs.is_empty():
		var pos_map: Dictionary = _board.get_tile_launch_positions()
		_arena.sync_from_sim(active_sim)
		_arena.handle_battle_events(evs, pos_map)
		_board.sync_battle_cooldowns(active_sim)
		if active_sim.finished:
			_pending_battle_result = active_sim.build_result()
			battle_running = false
			_post_battle_delay = 0.72


func _on_auto_ult_toggled(enabled: bool) -> void:
	if _audio != null:
		_audio.play_ui_click()
	if meta_profile != null:
		meta_profile.set_auto_ult_enabled(enabled, true)
	if active_sim != null:
		active_sim.set_auto_ult_enabled(enabled)
	if _board != null:
		_board.set_inspect_message("主厨必杀已切换为【自动释放】（能量满立刻施放）" if enabled else "主厨必杀已切换为【手动释放】（满能点击左侧按钮释放）")


func _on_pouch_place_requested(pos: Vector2i, rotation: int) -> void:
	if run_state.place_pending_pouch(pos, rotation):
		_pouch_rot = 0
		if _audio != null:
			_audio.play_pouch_expand()
		_autosave_run()
		_sync_all_views()
		_board.set_inspect_message("拼袋成功！便当盘已扩容至 %d/30 格" % run_state.grid.get_unlocked_count())
	else:
		if _audio != null:
			_audio.play_error()


func _on_pouch_rotate_requested() -> void:
	if run_state.phase != RunStateV2.Phase.PLACE_POUCH:
		return
	_pouch_rot = posmod(_pouch_rot + 1, 4)
	if _audio != null:
		_audio.play_rotate_click()
	var pdef: V2Types.PouchDef = catalog.get_pouch(run_state.pending_pouch_id)
	_board.set_pouch_preview(pdef, _pouch_rot)


func _on_pouch_auto_place_requested() -> void:
	if run_state.auto_place_pending_pouch():
		_pouch_rot = 0
		if _audio != null:
			_audio.play_pouch_expand()
		if _tutorial_overlay != null:
			_tutorial_overlay.advance_if_step(3)
		_autosave_run()
		_sync_all_views()
		_board.set_inspect_message("自动拼袋完成！当前便当盘 %d/30 格" % run_state.grid.get_unlocked_count())
	else:
		if _audio != null:
			_audio.play_error()


func _on_shop_lock_toggled(offer_index: int) -> void:
	if run_state.toggle_offer_lock(offer_index):
		if _audio != null:
			_audio.play_ui_click()
		_autosave_run()
		_shop.refresh_shop()
		var locked: bool = bool(run_state.shop_offers[offer_index].get("locked", false))
		_board.set_inspect_message("已锁定该商品（刷新和过关都会保留）" if locked else "已取消锁定")


func _on_shop_buy_requested(offer_index: int) -> void:
	if run_state.phase != RunStateV2.Phase.PREP:
		return
	if offer_index < 0 or offer_index >= run_state.shop_offers.size():
		return
	var offer: Dictionary = run_state.shop_offers[offer_index]
	if bool(offer.get("sold", false)):
		return
	var cost: int = int(offer.get("cost", 999))
	if run_state.gold < cost:
		if _audio != null:
			_audio.play_error()
		_board.set_inspect_message("金币不足（需要 %d 金，当前 %d 金）" % [cost, run_state.gold])
		return

	var res: Dictionary = run_state.buy_offer(offer_index)
	if res.is_empty():
		if _audio != null:
			_audio.play_error()
		_board.set_inspect_message("备菜区已满 (4/4) 或便当盘已满，请先腾出空间")
		return

	if _audio != null:
		_audio.play_coin()
	var kind: String = str(res.get("kind", "dish"))
	if kind == "pouch":
		_pouch_rot = 0
		_autosave_run()
		_sync_all_views()
	elif kind == "garnish":
		var gid_b: String = str(res.get("garnish_id", ""))
		var gdef_b: V2Types.GarnishDef = catalog.get_garnish(gid_b)
		_autosave_run()
		_sync_all_views()
		_board.set_inspect_message("已购入调味瓶【%s】至备菜区上方调味架！拖到盘面料理即可撒粉附魔" % (gdef_b.display_name if gdef_b != null else gid_b))
	else:
		var inst: V2Types.DishInstance = res.get("instance", null) as V2Types.DishInstance
		var auto_m: bool = bool(res.get("auto_merged", false))
		var def: V2Types.DishDef = catalog.get_dish(inst.dish_id) if inst != null else null
		_autosave_run()
		_sync_all_views()
		if auto_m and inst != null:
			if _audio != null:
				_audio.play_fusion_link()
			_prev_fusion_keys = _collect_fusion_link_keys()
			_board.set_inspect_message("已购入并自动合成！【%s】升至 %d 星！" % [def.display_name if def != null else inst.dish_id, inst.star])
		elif inst != null:
			_selected_storage_uid = inst.uid
			_shop.set_selected_storage_uid(inst.uid)
			_board.set_inspect_message("已购入【%s】至备菜区！点击备菜区自动上盘，或拖拽至任意位置" % (def.display_name if def != null else inst.dish_id))


func _on_shop_drag_started(offer_index: int, dish_def: V2Types.DishDef, global_pos: Vector2) -> void:
	if run_state.phase != RunStateV2.Phase.PREP:
		return
	_begin_drag("offer", null, dish_def, offer_index, global_pos)


func _on_garnish_offer_drag_started(offer_index: int, gdef: V2Types.GarnishDef, global_pos: Vector2) -> void:
	if run_state.phase != RunStateV2.Phase.PREP:
		return
	_begin_garnish_drag("garnish_offer", offer_index, gdef, global_pos)


func _on_pantry_garnish_drag_started(pantry_index: int, gdef: V2Types.GarnishDef, global_pos: Vector2) -> void:
	if run_state.phase != RunStateV2.Phase.PREP:
		return
	_begin_garnish_drag("garnish_pantry", pantry_index, gdef, global_pos)


func _on_pantry_garnish_clicked(pantry_index: int) -> void:
	if run_state.phase != RunStateV2.Phase.PREP or pantry_index < 0 or pantry_index >= run_state.garnish_pantry.size():
		return
	var gid: String = run_state.garnish_pantry[pantry_index]
	var gdef: V2Types.GarnishDef = catalog.get_garnish(gid)
	if _board != null and _board.selected_uid >= 0:
		var sel_uid: int = _board.selected_uid
		if run_state.apply_pantry_garnish(pantry_index, sel_uid):
			var inst: V2Types.DishInstance = run_state.grid.get_item_by_uid(sel_uid)
			var ddef: V2Types.DishDef = catalog.get_dish(inst.dish_id) if inst != null else null
			if _audio != null:
				_audio.play_fusion_link()
			_autosave_run()
			_sync_all_views()
			_board.play_tile_bounce(sel_uid, 1.35)
			_board.set_inspect_message("附魔成功！已为【%s】撒上【%s】！" % [ddef.display_name if ddef != null else "", gdef.display_name if gdef != null else gid])
			return
	if _board != null:
		_board.set_inspect_message("请把【%s】直接拖到盘面任意料理上撒粉附魔（或先点选料理再点击调味瓶）" % (gdef.display_name if gdef != null else gid))


func _on_storage_dish_clicked(uid: int) -> void:
	if run_state.phase != RunStateV2.Phase.PREP:
		return
	var inst: V2Types.DishInstance = run_state.grid.get_item_by_uid(uid)
	if inst == null:
		return
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	# Mobile-friendly tap: try auto-placing onto board first; if board tight, keep selected
	var pre_snap: Dictionary = run_state.grid.to_dict()
	if run_state.grid.try_place_auto(inst):
		run_state._board_undo_stack.append(pre_snap)
		if run_state._board_undo_stack.size() > RunStateV2.MAX_BOARD_UNDO_STEPS:
			run_state._board_undo_stack.pop_front()
		_selected_storage_uid = -1
		if _audio != null:
			_audio.play_wood_place()
		_check_new_fusion_links()
		_autosave_run()
		_sync_all_views()
		_board.set_selected_uid(inst.uid)
		_board.play_tile_bounce(inst.uid, 1.0)
		_board.set_inspect_message("已自动摆盘【%s】，可继续拖拽微调或旋转！" % (def.display_name if def != null else inst.dish_id))
	else:
		_selected_storage_uid = uid
		_shop.set_selected_storage_uid(uid)
		if _audio != null:
			_audio.play_ui_click()
		_board.set_inspect_message("盘面暂满！请购买格子袋扩容，或拖到同星料理上合成升星")


func _on_storage_drag_started(inst: V2Types.DishInstance, global_pos: Vector2) -> void:
	if run_state.phase != RunStateV2.Phase.PREP or inst == null:
		return
	var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
	_begin_drag("storage", inst, def, -1, global_pos)


func _on_shop_reroll_requested() -> void:
	if run_state.roll_shop(true):
		if _audio != null:
			_audio.play_coin()
		_autosave_run()
		_shop.refresh_shop()
		_board.set_inspect_message("商店已刷新！留意 50% OFF 半价红签与可融合提示")
	else:
		if _audio != null:
			_audio.play_error()
		_board.set_inspect_message("金币不足，无法刷新商店")


func _on_shop_hover_hint(text: String) -> void:
	if not battle_running and run_state.phase == RunStateV2.Phase.PREP and _drag_mode.is_empty():
		_board.set_inspect_message(text)


func _on_speed_changed(mult: float) -> void:
	if _audio != null:
		_audio.play_ui_click()
	_board.set_inspect_message("战斗倍速已切换为 %s" % ("2× 极速" if mult >= 1.5 else "1× 标准"))


# --- Live Real-Time Battle Loop & Post-Battle Recap ---

func _on_battle_start_requested() -> void:
	if battle_running or run_state.phase != RunStateV2.Phase.PREP:
		return
	if run_state.grid.get_all_board_items().is_empty():
		if _audio != null:
			_audio.play_error()
		_board.set_inspect_message("便当盘里还没有料理，请先摆上料理再开餐！")
		return

	_end_drag()
	_selected_storage_uid = -1
	_battle_stage_snapshot = run_state.stage
	var auto_ult_pref: bool = meta_profile.auto_ult_enabled if meta_profile != null else false
	active_sim = run_state.begin_battle(auto_ult_pref)
	if active_sim == null:
		return
	if _tutorial_overlay != null:
		_tutorial_overlay.advance_if_step(2)
	battle_running = true
	sim_accum = 0.0
	_post_battle_delay = -1.0
	_pending_battle_result = null

	_board.set_battle_mode(true)
	_board.sync_battle_cooldowns(active_sim)
	_shop.set_battle_mode(true)
	_arena.start_battle_view(active_sim)
	if _audio != null:
		_audio.play_ui_click()
		_audio.play_battle_bgm(0.45)


func _process(delta: float) -> void:
	if _drag_floating_tile != null:
		_drag_tilt = clampf(_drag_tilt_spring.step(delta, 0.0), -0.18, 0.18)
		var v2_t: Vector2 = _drag_tilt_spring.step_v2(delta, Vector2.ZERO)
		_drag_tilt_v2 = Vector2(clampf(v2_t.x, -1.0, 1.0), clampf(v2_t.y, -1.0, 1.0))
		_drag_floating_tile.rotation = _drag_tilt
		_drag_floating_tile.set_foil_tilt(_drag_tilt_v2.x, _drag_tilt_v2.y)

	if battle_running and active_sim != null and not active_sim.finished:
		var mult: float = _arena.get_speed_multiplier() if _arena != null else 1.0
		sim_accum += delta * mult
		var all_events: Array[V2Types.BattleEvent] = []
		var max_steps: int = 8
		var steps_done: int = 0
		while sim_accum >= BattleSim.SIM_FIXED_DT and not active_sim.finished and steps_done < max_steps:
			sim_accum -= BattleSim.SIM_FIXED_DT
			steps_done += 1
			var evs: Array[V2Types.BattleEvent] = active_sim.step(BattleSim.SIM_FIXED_DT)
			for ev: V2Types.BattleEvent in evs:
				all_events.append(ev)

		_board.sync_battle_cooldowns(active_sim)
		var pos_map: Dictionary = _board.get_tile_launch_positions()

		for ev: V2Types.BattleEvent in all_events:
			if ev.kind == "dish_trigger":
				_board.trigger_dish_fire(ev.source_uid, ev.is_crit)
			elif ev.kind == "stamina_stall":
				_board.trigger_dish_stall(ev.source_uid)
			elif ev.kind == "heat_relay":
				_board.trigger_heat_relay(ev.source_uid, ev.target_uid)

		_arena.sync_from_sim(active_sim)
		if not all_events.is_empty():
			_arena.handle_battle_events(all_events, pos_map)

		if active_sim.finished:
			_pending_battle_result = active_sim.build_result()
			battle_running = false
			_post_battle_delay = 0.72

	elif _post_battle_delay > 0.0:
		_post_battle_delay -= delta
		if _post_battle_delay <= 0.0:
			_post_battle_delay = -1.0
			_commit_and_open_recap()

	if not _capture_dir.is_empty():
		if _capture_mode == "v110":
			_step_v110_auto_capture(delta)
		elif _capture_mode == "demo_video":
			_step_demo_video(delta)
		elif _capture_mode == "android_qa":
			_step_android_qa_capture(delta)
		elif _capture_mode == "m6":
			_step_m6_auto_capture(delta)
		elif _capture_mode == "m5":
			_step_m5_auto_capture(delta)
		elif _capture_mode == "m4":
			_step_m4_auto_capture(delta)
		else:
			_step_m3_auto_capture(delta)


func _commit_and_open_recap() -> void:
	var res: V2Types.BattleResult = _pending_battle_result
	_pending_battle_result = null
	active_sim = null
	if res == null:
		return
	var info: Dictionary = run_state.commit_battle_result(res)
	_prev_fusion_keys = _collect_fusion_link_keys()

	if meta_profile != null:
		if run_state.phase == RunStateV2.Phase.VICTORY:
			var star_info: Dictionary = meta_profile.record_run_settlement(run_state, true, false, true)
			_recap_modal.set_star_reward_info(star_info)
		elif run_state.phase == RunStateV2.Phase.GAME_OVER:
			var star_info: Dictionary = meta_profile.record_run_settlement(run_state, false, true, true)
			_recap_modal.set_star_reward_info(star_info)
		else:
			meta_profile.save_active_run(run_state, true)

	_sync_all_views()
	if _audio != null:
		_audio.play_prep_bgm(0.85)
		var raw_fused: Variant = info.get("newly_fused", [])
		if raw_fused is Array and not (raw_fused as Array).is_empty():
			_audio.play_fusion_legend()
	_recap_modal.open_battle_recap(run_state, res, info, _battle_stage_snapshot)


func _on_recap_continue_prep() -> void:
	if _audio != null:
		_audio.play_ui_click()
	_autosave_run()
	_sync_all_views()
	_board.set_inspect_message("第 %d 关备战开始！善用锁定、半价特惠与格子袋扩张阵型" % run_state.stage)


func _on_recap_open_event_select() -> void:
	if _audio != null:
		_audio.play_ui_click()
	if run_state == null or run_state.phase != RunStateV2.Phase.EVENT_SELECT:
		_sync_all_views()
		return
	var ev_def: V2Types.KitchenEventDef = catalog.get_event(run_state.pending_event_id)
	if ev_def != null and _event_modal != null:
		_event_modal.open_event(run_state, ev_def)
	else:
		run_state.phase = RunStateV2.Phase.PREP
		run_state.roll_shop(false)
		_autosave_run()
		_sync_all_views()


func _on_event_option_chosen(option_index: int) -> void:
	var res: Dictionary = run_state.resolve_event_choice(option_index)
	if not bool(res.get("ok", false)):
		if _audio != null:
			_audio.play_error()
		return
	if _audio != null:
		_audio.play_fusion_link()
	if _event_modal != null:
		_event_modal.close_modal()
	_autosave_run()
	_sync_all_views()
	var msg: String = str(res.get("summary", ""))
	if run_state.phase == RunStateV2.Phase.RELIC_SELECT and not run_state.pending_relic_choices.is_empty():
		_recap_modal.open_relic_select(run_state)
	elif not msg.is_empty():
		_board.set_inspect_message(msg)


func _on_relic_chosen(relic_id: String) -> void:
	if run_state.choose_relic(relic_id):
		if _audio != null:
			_audio.play_fusion_link()
		var rdef: V2Types.RelicDef = catalog.get_relic(relic_id)
		_autosave_run()
		_sync_all_views()
		_board.set_inspect_message("已获得主厨秘技【%s】！第 %d 关备战开始" % [rdef.display_name if rdef != null else relic_id, run_state.stage])


func _on_enter_endless_requested() -> void:
	if run_state.enter_endless_mode():
		if _audio != null:
			_audio.play_victory()
		_autosave_run()
		if run_state.phase == RunStateV2.Phase.RELIC_SELECT:
			_recap_modal.open_relic_select(run_state)
		else:
			_recap_modal.close_modal()
			_sync_all_views()


func _on_restart_run_requested(chef_id: String) -> void:
	if _audio != null:
		_audio.play_ui_click()
	if meta_profile != null:
		meta_profile.set_selected_chef(chef_id, true)
	_start_new_run(chef_id, 0)


# --- Automated M3 Visual Verification Capture (--m3-capture=<dir>) ---

func _setup_capture_showcase_state() -> void:
	run_state.start_new_run("bobo", 2026)
	run_state.stage = 3
	run_state.gold = 26
	run_state.hearts = 4
	run_state.relics = ["crit_feast"]

	# Showcase all 4 pouch cell kinds on the 6x5 board
	run_state.grid.place_pouch(catalog.get_pouch("pouch_haste"), Vector2i(0, 1), 1)
	run_state.grid.place_pouch(catalog.get_pouch("pouch_sweet"), Vector2i(4, 1), 1)
	run_state.grid.place_pouch(catalog.get_pouch("pouch_fortune"), Vector2i(1, 0), 0)

	# Build a vivid board with active ★ stars + 2 active golden fusion links!
	run_state.grid.items.clear()
	run_state.grid.cell_to_uid.clear()
	run_state.grid._item_cells.clear()
	run_state.grid.storage.clear()

	var board_plan: Array[Array] = [
		["mini_stove", 2, Vector2i(1, 2), 0],       # Fuses with butter_splitter -> 熔岩黄油炉!
		["butter_splitter", 1, Vector2i(2, 2), 0],
		["strawberry_mochi", 2, Vector2i(3, 2), 0], # Fuses with cream_puff -> 草莓云朵圣代!
		["cream_puff", 1, Vector2i(4, 2), 0],
		["croissant_bridge", 2, Vector2i(1, 1), 0],
		["whirl_whisk", 1, Vector2i(3, 1), 0],
		["honey_jar", 1, Vector2i(2, 3), 0],
		["lucky_taiyaki", 1, Vector2i(1, 3), 0],
	]
	for entry: Array in board_plan:
		var inst: V2Types.DishInstance = run_state.create_dish_instance(str(entry[0]), int(entry[1]))
		run_state.grid.place_item(inst, entry[2] as Vector2i, int(entry[3]))

	# Populate 2 storage bench slots
	run_state.grid.move_to_storage(run_state.create_dish_instance("cinnamon_stick", 1))
	run_state.grid.move_to_storage(run_state.create_dish_instance("vanilla_pod", 1))

	# Craft rich 5-slot shop with Lock + 50% OFF + 4-tier rarity glow + Pouch slot
	run_state.shop_offers = [
		{"kind": "dish", "item_id": "magic_skillet", "base_cost": 8, "cost": 4, "on_sale": true, "locked": true, "sold": false},
		{"kind": "dish", "item_id": "caramel_pudding", "base_cost": 5, "cost": 5, "on_sale": false, "locked": false, "sold": false},
		{"kind": "dish", "item_id": "chili_oil", "base_cost": 5, "cost": 3, "on_sale": true, "locked": false, "sold": false},
		{"kind": "dish", "item_id": "gold_frosting", "base_cost": 8, "cost": 8, "on_sale": false, "locked": false, "sold": false},
		{"kind": "pouch", "item_id": "pouch_fortune", "base_cost": 6, "cost": 6, "on_sale": false, "locked": false, "sold": false},
	]

	_sync_all_views()
	# Select croissant_bridge (uid 5) to highlight its glowing ★ star beams!
	var items: Array[V2Types.DishInstance] = run_state.grid.get_all_board_items()
	for it: V2Types.DishInstance in items:
		if it.dish_id == "croissant_bridge":
			_board.set_selected_uid(it.uid)
			break


func _step_m3_auto_capture(delta: float) -> void:
	_capture_timer += delta
	if _capture_step == 0 and _capture_timer >= 0.45:
		_save_viewport_png("m3_01_prep_fusion_shop.png")
		# Enter Pouch Placement mode by buying slot 4 (pouch_fortune)
		_on_shop_buy_requested(4)
		_capture_step = 1
		_capture_timer = 0.0
	elif _capture_step == 1 and _capture_timer >= 0.40:
		_save_viewport_png("m3_02_pouch_placement.png")
		# Auto-place pouch and run a few seconds of live battle to verify Blue Picky Shield + Goal Pill!
		_on_pouch_auto_place_requested()
		_on_battle_start_requested()
		if _arena != null:
			_arena.set_speed_multiplier(2.0)
		_capture_step = 2
		_capture_timer = 0.0
	elif _capture_step == 2 and _capture_timer >= 1.95:
		_save_viewport_png("m3_03_live_battle_shield.png")
		# Finish battle cleanly for authentic Post-Battle Fusion Reveal + MVP DPS Recap!
		if active_sim != null:
			var res: V2Types.BattleResult = active_sim.run_to_completion()
			battle_running = false
			_post_battle_delay = -1.0
			_pending_battle_result = res
			_commit_and_open_recap()
		_capture_step = 3
		_capture_timer = 0.0
	elif _capture_step == 3 and _capture_timer >= 0.55:
		_save_viewport_png("m3_04_battle_recap_fusion_dps.png")
		if run_state.pending_relic_choices.is_empty():
			run_state.pending_relic_choices = ["turbo_oven", "crit_feast", "fusion_catalyst"]
			run_state.phase = RunStateV2.Phase.RELIC_SELECT
		_recap_modal.open_relic_select(run_state)
		_capture_step = 4
		_capture_timer = 0.0
	elif _capture_step == 4 and _capture_timer >= 0.45:
		_save_viewport_png("m3_05_relic_select.png")
		_capture_step = 5
		get_tree().quit(0)


func _step_m4_auto_capture(delta: float) -> void:
	_capture_timer += delta
	if _capture_step == 0 and _capture_timer >= 0.45:
		if _audio != null:
			_audio.set_bgm_muted(false, false)
			_audio.set_sfx_muted(false, false)
		_save_viewport_png("m4_01_topbar_audio_on.png")
		if _audio != null:
			_audio.set_bgm_muted(true, false)
			_audio.set_sfx_muted(true, false)
		_board.set_inspect_message("音乐与音效已独立静音（偏好自动持久化至本地配置）")
		_capture_step = 1
		_capture_timer = 0.0
	elif _capture_step == 1 and _capture_timer >= 0.35:
		_save_viewport_png("m4_02_topbar_audio_muted.png")
		if _audio != null:
			_audio.set_bgm_muted(false, false)
			_audio.set_sfx_muted(false, false)
		_capture_step = 2
		get_tree().quit(0)


func _setup_m5_capture_showcase() -> void:
	# Rich authentic profile snapshot for M5 visual QA (isolated from real user save)
	meta_profile.reset_all_progress(false)
	meta_profile.chef_stars = 9
	meta_profile.total_stars_earned = 26
	meta_profile.selected_chef_id = "bobo"
	meta_profile.talent_levels["starter_gold"] = 2
	meta_profile.talent_levels["stamina_boost"] = 1
	meta_profile.talent_levels["crit_mastery"] = 1
	meta_profile.talent_levels["shop_discount"] = 0
	meta_profile.best_stage = 10
	meta_profile.best_combo = 28
	meta_profile.total_runs = 6
	meta_profile.total_victories = 2
	meta_profile.chef_clears = {"bobo": 1, "lulu": 1, "afu": 0}
	for did: String in [
		"mini_stove", "butter_splitter", "croissant_bridge", "caramel_pudding", "whirl_whisk",
		"strawberry_mochi", "cream_puff", "honey_jar", "cinnamon_stick", "vanilla_pod", "lucky_taiyaki",
	]:
		meta_profile.unlock_dish(did)
	for fid: String in ["molten_butter_oven", "berry_cloud_sundae", "star_spice_mill"]:
		meta_profile.unlock_fusion(fid)

	# Create a live mid-run checkpoint at Stage 3 so Lobby showcases "继续营业"
	run_state.start_new_run("bobo", 2026, meta_profile.get_active_bonuses())
	run_state.stage = 3
	run_state.hearts = 4
	run_state.gold = 22
	meta_profile.save_active_run(run_state, false)

	_show_screen(AppScreen.LOBBY)
	_capture_step = 0
	_capture_timer = 0.0


func _step_m5_auto_capture(delta: float) -> void:
	_capture_timer += delta
	if _capture_step == 0 and _capture_timer >= 0.40:
		_save_viewport_png("m5_01_lobby_resume.png")
		_lobby_view.open_settings_modal()
		_capture_step = 1
		_capture_timer = 0.0
	elif _capture_step == 1 and _capture_timer >= 0.35:
		_save_viewport_png("m5_02_lobby_settings.png")
		_show_screen(AppScreen.CHEF_SELECT)
		_capture_step = 2
		_capture_timer = 0.0
	elif _capture_step == 2 and _capture_timer >= 0.35:
		_save_viewport_png("m5_03_chef_select.png")
		_show_screen(AppScreen.CODEX)
		_codex_view.set_active_tab(CodexViewV2.Tab.DISHES)
		_capture_step = 3
		_capture_timer = 0.0
	elif _capture_step == 3 and _capture_timer >= 0.35:
		_save_viewport_png("m5_04_codex_dishes.png")
		_codex_view.set_active_tab(CodexViewV2.Tab.RECIPES)
		_capture_step = 4
		_capture_timer = 0.0
	elif _capture_step == 4 and _capture_timer >= 0.35:
		_save_viewport_png("m5_05_codex_recipes.png")
		_show_screen(AppScreen.TALENT_TREE)
		_capture_step = 5
		_capture_timer = 0.0
	elif _capture_step == 5 and _capture_timer >= 0.35:
		_save_viewport_png("m5_06_talent_tree.png")
		_capture_step = 6
		get_tree().quit(0)


func _setup_android_qa_capture() -> void:
	meta_profile.reset_all_progress(false)
	meta_profile.selected_chef_id = "afu"
	_safe_sim_override = Vector4(0.0, 52.0, 0.0, 28.0)
	_layout_ui()
	_show_screen(AppScreen.LOBBY)
	_lobby_view.open_settings_modal()
	_capture_step = 0
	_capture_timer = 0.0


func _step_android_qa_capture(delta: float) -> void:
	_capture_timer += delta
	if _capture_step == 0 and _capture_timer >= 0.40:
		_save_viewport_png("qa_01_lobby_settings_20_9.png")
		_lobby_view.close_modals()
		_capture_step = 1
		_capture_timer = 0.0
	elif _capture_step == 1 and _capture_timer >= 0.35:
		_save_viewport_png("qa_02_lobby_clean_20_9.png")
		_show_screen(AppScreen.TALENT_TREE)
		_capture_step = 2
		_capture_timer = 0.0
	elif _capture_step == 2 and _capture_timer >= 0.35:
		_save_viewport_png("qa_03_talent_tree_20_9.png")
		_show_screen(AppScreen.CODEX)
		_codex_view.set_active_tab(CodexViewV2.Tab.DISHES)
		_capture_step = 3
		_capture_timer = 0.0
	elif _capture_step == 3 and _capture_timer >= 0.35:
		_save_viewport_png("qa_04_codex_locked_20_9.png")
		_codex_view.set_active_tab(CodexViewV2.Tab.RECIPES)
		_capture_step = 4
		_capture_timer = 0.0
	elif _capture_step == 4 and _capture_timer >= 0.35:
		_save_viewport_png("qa_05_codex_recipes_locked_20_9.png")
		_show_screen(AppScreen.CHEF_SELECT)
		_capture_step = 5
		_capture_timer = 0.0
	elif _capture_step == 5 and _capture_timer >= 0.35:
		_save_viewport_png("qa_06_chef_select_20_9.png")
		_show_screen(AppScreen.GAMEPLAY)
		run_state.start_new_run("afu", 2026, meta_profile.get_active_bonuses())
		_sync_all_views()
		_capture_step = 6
		_capture_timer = 0.0
	elif _capture_step == 6 and _capture_timer >= 0.40:
		_save_viewport_png("qa_07_gameplay_20_9.png")
		_capture_step = 7
		get_tree().quit(0)


func _setup_m6_capture_showcase() -> void:
	meta_profile.reset_all_progress(false)
	meta_profile.chef_stars = 14
	meta_profile.total_stars_earned = 42
	meta_profile.selected_chef_id = "lulu"
	meta_profile.best_stage = 10
	meta_profile.best_combo = 36
	meta_profile.total_runs = 9
	meta_profile.total_victories = 4
	meta_profile.chef_clears = {"bobo": 2, "lulu": 1, "afu": 1}
	for did: String in catalog.get_all_dish_ids():
		meta_profile.unlock_dish(did)
	for rec: V2Types.FusionRecipe in catalog.get_all_recipes():
		meta_profile.unlock_fusion(rec.result_dish_id)

	run_state.start_new_run("lulu", 2026, meta_profile.get_active_bonuses())
	run_state.stage = 6
	run_state.hearts = 5
	run_state.gold = 28
	meta_profile.save_active_run(run_state, false)

	_show_screen(AppScreen.CHEF_SELECT)
	_capture_step = 0
	_capture_timer = 0.0


func _step_m6_auto_capture(delta: float) -> void:
	_capture_timer += delta
	if _capture_step == 0 and _capture_timer >= 0.40:
		_save_viewport_png("m6_01_chef_portraits.png")
		_show_screen(AppScreen.CODEX)
		_codex_view.set_active_tab(CodexViewV2.Tab.RECIPES)
		_capture_step = 1
		_capture_timer = 0.0
	elif _capture_step == 1 and _capture_timer >= 0.40:
		_save_viewport_png("m6_02_codex_legendary_art.png")
		# Showcase bespoke legendary dishes + bespoke chef portrait in gameplay!
		_show_screen(AppScreen.GAMEPLAY)
		run_state.start_new_run("bobo", 2026, meta_profile.get_active_bonuses())
		run_state.stage = 6
		run_state.gold = 32
		run_state.grid.cells[Vector2i(1, 0)] = V2Types.CellKind.HASTE
		run_state.grid.cells[Vector2i(2, 0)] = V2Types.CellKind.HASTE
		run_state.grid.cells[Vector2i(3, 0)] = V2Types.CellKind.SWEET
		run_state.grid.cells[Vector2i(4, 0)] = V2Types.CellKind.FORTUNE
		run_state.grid.cells[Vector2i(0, 1)] = V2Types.CellKind.HASTE
		run_state.grid.cells[Vector2i(0, 2)] = V2Types.CellKind.SWEET
		run_state.grid.cells[Vector2i(0, 3)] = V2Types.CellKind.FORTUNE
		for old_it: V2Types.DishInstance in run_state.grid.get_all_board_items():
			run_state.grid.remove_from_board(old_it.uid)
		var leg_plan: Array[Array] = [
			["molten_butter_oven", 2, Vector2i(1, 1), 0],
			["caramel_mille_feuille", 2, Vector2i(2, 1), 0],
			["berry_cloud_sundae", 2, Vector2i(4, 1), 0],
			["royal_gold_palace", 3, Vector2i(1, 2), 0],
			["inferno_chili_wok", 2, Vector2i(2, 2), 0],
			["fortune_treasure_boat", 2, Vector2i(3, 2), 0],
			["kyoto_matcha_cup", 2, Vector2i(1, 3), 0],
			["michelin_codex", 2, Vector2i(3, 3), 0],
		]
		for e: Array in leg_plan:
			var inst: V2Types.DishInstance = run_state.create_dish_instance(str(e[0]), int(e[1]))
			run_state.grid.place_item(inst, e[2] as Vector2i, int(e[3]))
		_sync_all_views()
		_capture_step = 2
		_capture_timer = 0.0
	elif _capture_step == 2 and _capture_timer >= 0.45:
		_save_viewport_png("m6_03_gameplay_legendary_board.png")
		# Simulate notch + gesture bar safe area (top 54px, bottom 32px)
		_safe_sim_override = Vector4(0.0, 54.0, 0.0, 32.0)
		_layout_ui()
		_sync_all_views()
		_capture_step = 3
		_capture_timer = 0.0
	elif _capture_step == 3 and _capture_timer >= 0.45:
		_save_viewport_png("m6_04_safe_area_notch_gameplay.png")
		_capture_step = 4
		get_tree().quit(0)


func _setup_demo_video() -> void:
	meta_profile.reset_all_progress(false)
	_show_screen(AppScreen.GAMEPLAY)
	run_state.start_new_run("bobo", 2026, meta_profile.get_active_bonuses())
	run_state.stage = 6
	run_state.hearts = 5
	run_state.gold = 28
	run_state.grid.cells[Vector2i(1, 0)] = V2Types.CellKind.HASTE
	run_state.grid.cells[Vector2i(2, 0)] = V2Types.CellKind.HASTE
	run_state.grid.cells[Vector2i(3, 0)] = V2Types.CellKind.SWEET
	run_state.grid.cells[Vector2i(4, 0)] = V2Types.CellKind.FORTUNE
	run_state.grid.cells[Vector2i(0, 1)] = V2Types.CellKind.HASTE
	run_state.grid.cells[Vector2i(0, 2)] = V2Types.CellKind.SWEET
	run_state.grid.cells[Vector2i(0, 3)] = V2Types.CellKind.FORTUNE
	for old_it: V2Types.DishInstance in run_state.grid.get_all_board_items():
		run_state.grid.remove_from_board(old_it.uid)
	var demo_plan: Array[Array] = [
		["molten_butter_oven", 2, Vector2i(1, 1), 0],
		["caramel_mille_feuille", 2, Vector2i(2, 1), 0],
		["berry_cloud_sundae", 2, Vector2i(4, 1), 0],
		["royal_gold_palace", 2, Vector2i(1, 2), 0],
		["inferno_chili_wok", 2, Vector2i(2, 2), 0],
		["fortune_treasure_boat", 2, Vector2i(3, 2), 0],
		["kyoto_matcha_cup", 2, Vector2i(1, 3), 0],
		["michelin_codex", 2, Vector2i(3, 3), 0],
	]
	for e: Array in demo_plan:
		var inst: V2Types.DishInstance = run_state.create_dish_instance(str(e[0]), int(e[1]))
		run_state.grid.place_item(inst, e[2] as Vector2i, int(e[3]))
	_sync_all_views()
	_capture_step = 0
	_capture_timer = 0.0


func _step_demo_video(delta: float) -> void:
	_capture_timer += delta
	if _capture_step == 0 and _capture_timer >= 1.2:
		_on_shop_reroll_requested()
		_capture_step = 1
	elif _capture_step == 1 and _capture_timer >= 2.6:
		_on_battle_start_requested()
		_capture_step = 2
	elif _capture_step == 2 and _recap_modal != null and _recap_modal.visible:
		_capture_step = 3
		_capture_timer = 0.0
	elif _capture_step == 3 and _capture_timer >= 3.2:
		get_tree().quit(0)
	elif _capture_step == 2 and _capture_timer >= 22.0:
		get_tree().quit(0)


func _setup_v110_capture_showcase() -> void:
	meta_profile.reset_all_progress(false)
	meta_profile.chef_stars = 12
	meta_profile.total_stars_earned = 35
	meta_profile.selected_chef_id = "bobo"
	meta_profile.highest_ascension_unlocked = 3
	meta_profile.selected_ascension = 2
	meta_profile.tutorial_completed = true
	meta_profile.last_seen_version = MetaProfile.CURRENT_APP_VERSION
	meta_profile.best_stage = 10
	meta_profile.best_combo = 38
	meta_profile.total_runs = 8
	meta_profile.total_victories = 3
	meta_profile.chef_clears = {"bobo": 2, "lulu": 1, "afu": 0}
	meta_profile.chef_max_ascension = {"bobo": 2, "lulu": 1, "afu": -1}
	for did: String in catalog.get_all_dish_ids():
		meta_profile.unlock_dish(did)
	for rec: V2Types.FusionRecipe in catalog.get_all_recipes():
		meta_profile.unlock_fusion(rec.result_dish_id)
	_show_screen(AppScreen.LOBBY)
	_capture_step = 0
	_capture_timer = 0.0


func _step_v110_auto_capture(delta: float) -> void:
	_capture_timer += delta
	if _capture_step == 0 and _capture_timer >= 0.40:
		_save_viewport_png("v110_01_lobby_ascension.png")
		_lobby_view.open_update_notes_modal()
		_capture_step = 1
		_capture_timer = 0.0
	elif _capture_step == 1 and _capture_timer >= 0.35:
		_save_viewport_png("v110_02_update_notes.png")
		_lobby_view.close_modals()
		_show_screen(AppScreen.GAMEPLAY)
		run_state.start_new_run("bobo", 2026, meta_profile.get_active_bonuses(), 2)
		run_state.stage = 3
		run_state.gold = 24
		run_state.relics = ["turbo_oven", "crit_feast"]
		var m_inst: V2Types.DishInstance = run_state.create_dish_instance("butter_splitter", 1)
		run_state.grid.place_item(m_inst, Vector2i(1, 1), 0)
		var leg_2x1: V2Types.DishInstance = run_state.create_dish_instance("caramel_mille_feuille", 2)
		run_state.grid.place_item(leg_2x1, Vector2i(1, 3), 0)
		if run_state.shop_offers.size() > 2:
			run_state.shop_offers[2]["star"] = 2
			run_state.shop_offers[2]["cost"] = int(run_state.shop_offers[2].get("base_cost", 4)) * 2
		_sync_all_views()
		var items_v: Array[V2Types.DishInstance] = run_state.grid.get_all_board_items()
		if not items_v.is_empty():
			_board.set_selected_uid(items_v[0].uid)
			_on_dish_inspect_requested(items_v[0].uid)
		_capture_step = 2
		_capture_timer = 0.0
	elif _capture_step == 2 and _capture_timer >= 0.40:
		_save_viewport_png("v110_03_dish_inspector.png")
		_inspector_popup.close_popup()
		run_state.phase = RunStateV2.Phase.EVENT_SELECT
		run_state.pending_event_id = "stove_upgrade"
		_event_modal.open_event(run_state, catalog.get_event("stove_upgrade"))
		_capture_step = 3
		_capture_timer = 0.0
	elif _capture_step == 3 and _capture_timer >= 0.40:
		_save_viewport_png("v110_04_kitchen_event.png")
		_event_modal.close_modal()
		run_state.phase = RunStateV2.Phase.PREP
		_on_battle_start_requested()
		if active_sim != null:
			active_sim.ult_charge = 100.0
			_arena.sync_from_sim(active_sim)
		_capture_step = 4
		_capture_timer = 0.0
	elif _capture_step == 4 and _capture_timer >= 0.45:
		_save_viewport_png("v110_05_battle_ult_ready.png")
		_capture_step = 5
		get_tree().quit(0)


func _save_viewport_png(filename: String) -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		var out_path: String = _capture_dir.path_join(filename)
		var err: Error = img.save_png(out_path)
		print("[M3_CAPTURE] Saved %s (%dx%d, err=%d)" % [out_path, img.get_width(), img.get_height(), err])


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, rect, false)
	else:
		draw_rect(rect, UiThemeV2.CREAM_BG, true)
	# Subtle warm wood-cream framing in notch/status-bar and bottom gesture-bar safe insets
	var pad_t: float = float(_safe_insets.get("top", 0.0))
	var pad_b: float = float(_safe_insets.get("bottom", 0.0))
	if pad_t > 0.5:
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, pad_t)), Color(0.294, 0.180, 0.125, 0.18), true)
		draw_line(Vector2(0.0, pad_t), Vector2(size.x, pad_t), Color(0.294, 0.180, 0.125, 0.35), 2.0)
	if pad_b > 0.5:
		draw_rect(Rect2(Vector2(0.0, size.y - pad_b), Vector2(size.x, pad_b)), Color(0.294, 0.180, 0.125, 0.16), true)
		draw_line(Vector2(0.0, size.y - pad_b), Vector2(size.x, size.y - pad_b), Color(0.294, 0.180, 0.125, 0.30), 2.0)
