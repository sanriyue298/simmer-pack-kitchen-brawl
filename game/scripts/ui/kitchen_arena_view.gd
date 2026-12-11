class_name KitchenArenaView
extends Control

signal speed_changed(multiplier: float)
signal bgm_toggle_requested()
signal sfx_toggle_requested()
signal ultimate_requested()
signal auto_ult_toggled(enabled: bool)
signal status_clicked(status_key: String)

const SPEED_OPTIONS: Array[float] = [1.0, 2.0]
const STATUS_KEYS: Array[String] = ["heat", "sweet", "spice", "luck", "chill", "gold"]

var catalog: ItemCatalog = null
var audio: AudioManagerV2 = null
var chef_def: V2Types.ChefDef = null
var customer_def: V2Types.CustomerDef = null
var stage_num: int = 1
var ascension_level: int = 0
var hearts_left: int = V2Types.MAX_HEARTS
var max_hearts: int = V2Types.MAX_HEARTS
var battle_active: bool = false
var speed_index: int = 0
var speed_multiplier: float = 1.0
var _bgm_muted: bool = false
var _sfx_muted: bool = false
var _customer_warn_played: bool = false

# Chef active ultimate HUD state
var _ult_ratio: float = 0.0
var _ult_ready: bool = false
var _ult_used: bool = false
var _auto_ult_enabled: bool = false
var _status_rects: Dictionary = {} # key -> Rect2

# Live mirrored battle stats (smoothly interpolated for juicy bar response)
var _elapsed: float = 0.0
var _frenzy_active: bool = false
var _frenzy_mult: float = 1.0

var _chef_max_hp: float = 100.0
var _chef_hp: float = 100.0
var _disp_chef_hp: float = 100.0
var _chef_shield: float = 0.0

var _max_stamina: float = 6.0
var _stamina: float = 4.5
var _disp_stamina: float = 4.5
var _stamina_flash: float = 0.0

var _customer_target: float = 280.0
var _customer_hunger: float = 0.0
var _disp_hunger: float = 0.0
var _ghost_hunger: float = 0.0
var _ghost_chef_hp: float = 120.0
var _customer_shield: float = 0.0
var _prev_customer_shield: float = 0.0
var _cust_shield_break_flash: float = 0.0
var _customer_atk_ratio: float = 0.0

var _status_values: Dictionary = {
	"heat": 0,
	"sweet": 0,
	"spice": 0,
	"luck": 0,
	"chill": 0,
	"gold": 0,
}
var _status_pops: Dictionary = {
	"heat": 0.0,
	"sweet": 0.0,
	"spice": 0.0,
	"luck": 0.0,
	"chill": 0.0,
	"gold": 0.0,
}

var _combo_count: int = 0
var _combo_pop: float = 0.0
var _total_crits: int = 0
var _ticker_text: String = "备战就绪 · 点击下方「开餐！」开始实时厨房对战"

# Character animation & screen shake states
var _anim_time: float = 0.0
var _idle_redraw_accum: float = 0.0
var _shake_mag: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO

var _chef_lunge: float = 0.0
var _chef_hit_flash: float = 0.0
var _chef_squash: float = 0.0
var _chef_shield_pulse: float = 0.0

var _cust_hit_flash: float = 0.0
var _cust_squash: float = 0.0
var _cust_lunge: float = 0.0
var _cust_knockback: float = 0.0

var _banner_text: String = ""
var _banner_col: Color = UiThemeV2.COL_CRIT_GOLD
var _banner_timer: float = 0.0

# Visual-only Hitstop, Camera Micro-Punch & Manga Ultimate Cut-in (zero impact on 60Hz BattleSim!)
var _hitstop_timer: float = 0.0
var _hitstop_cooldown: float = 0.0
var _cam_zoom_punch: float = 0.0
var _ult_cutin_timer: float = 0.0
var _ult_cutin_duration: float = 0.68
var _ult_cutin_title: String = ""
var _ult_cutin_chef_id: String = "bobo"
var _ult_cutin_col: Color = UiThemeV2.COL_BAKERY

# VFX pools
var _projectiles: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _floaters: Array[Dictionary] = []

# Child nodes
var _bg_tex: Texture2D = null
var _cust_sprite: TextureRect = null
var _cust_shader_mat: ShaderMaterial = null
var _bgm_btn: Button = null
var _sfx_btn: Button = null
var _speed_btn: Button = null
var _ult_btn: Button = null
var _auto_ult_btn: Button = null
var _vfx_layer: Control = null


func _ready() -> void:
	clip_contents = false
	theme = UiThemeV2.get_theme()
	_bg_tex = UiThemeV2.load_texture_cached("res://assets/sprites/bg_kitchen.png")

	# Customer TextureRect with silhouette white hit-flash shader
	_cust_sprite = TextureRect.new()
	_cust_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cust_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cust_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cust_sprite.z_index = 4
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.98, 0.92, 1.0);
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	c.rgb = mix(c.rgb, flash_color.rgb, flash);
	COLOR = c;
}
"""
	_cust_shader_mat = ShaderMaterial.new()
	_cust_shader_mat.shader = sh
	_cust_shader_mat.set_shader_parameter("flash", 0.0)
	_cust_sprite.material = _cust_shader_mat
	add_child(_cust_sprite)

	# Independent Top-Bar BGM & SFX Toggle Buttons
	_bgm_btn = Button.new()
	_bgm_btn.z_index = 10
	_bgm_btn.focus_mode = Control.FOCUS_NONE
	_bgm_btn.tooltip_text = "切换背景音乐开关"
	_bgm_btn.pressed.connect(_on_bgm_btn_pressed)
	_bgm_btn.draw.connect(_draw_bgm_btn_content)
	add_child(_bgm_btn)

	_sfx_btn = Button.new()
	_sfx_btn.z_index = 10
	_sfx_btn.focus_mode = Control.FOCUS_NONE
	_sfx_btn.tooltip_text = "切换交互与战斗音效开关"
	_sfx_btn.pressed.connect(_on_sfx_btn_pressed)
	_sfx_btn.draw.connect(_draw_sfx_btn_content)
	add_child(_sfx_btn)
	_refresh_audio_buttons()

	# Interactive 1x / 2x Speed Toggle Button
	_speed_btn = Button.new()
	_speed_btn.z_index = 10
	_speed_btn.focus_mode = Control.FOCUS_NONE
	_speed_btn.add_theme_font_size_override("font_size", 15)
	_speed_btn.pressed.connect(_on_speed_btn_pressed)
	add_child(_speed_btn)
	_refresh_speed_button()

	# Chef Active Ultimate Button + Auto/Manual Toggle Chip
	_ult_btn = Button.new()
	_ult_btn.z_index = 12
	_ult_btn.focus_mode = Control.FOCUS_NONE
	_ult_btn.clip_text = true
	_ult_btn.add_theme_font_size_override("font_size", 12)
	_ult_btn.pressed.connect(_on_ult_btn_pressed)
	add_child(_ult_btn)

	_auto_ult_btn = Button.new()
	_auto_ult_btn.z_index = 12
	_auto_ult_btn.focus_mode = Control.FOCUS_NONE
	_auto_ult_btn.clip_text = true
	_auto_ult_btn.add_theme_font_size_override("font_size", 11)
	_auto_ult_btn.pressed.connect(_on_auto_ult_btn_pressed)
	add_child(_auto_ult_btn)
	_refresh_ult_buttons()

	# Unclipped Top VFX Layer for cross-screen food projectiles, trails, impacts & damage numbers
	_vfx_layer = Control.new()
	_vfx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vfx_layer.clip_contents = false
	_vfx_layer.z_index = 25
	_vfx_layer.draw.connect(_draw_vfx_overlay)
	add_child(_vfx_layer)

	_layout_children()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_children()
		queue_redraw()


func _layout_children() -> void:
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(380.0, size.y)
	if _bgm_btn != null:
		_bgm_btn.position = Vector2(w - 252.0, 10.0)
		_bgm_btn.size = Vector2(72.0, 40.0)
	if _sfx_btn != null:
		_sfx_btn.position = Vector2(w - 174.0, 10.0)
		_sfx_btn.size = Vector2(72.0, 40.0)
	if _speed_btn != null:
		_speed_btn.position = Vector2(w - 96.0, 10.0)
		_speed_btn.size = Vector2(84.0, 40.0)
	if _ult_btn != null:
		_ult_btn.position = Vector2(12.0, h * 0.305)
		_ult_btn.size = Vector2(114.0, 36.0)
	if _auto_ult_btn != null:
		_auto_ult_btn.position = Vector2(12.0, h * 0.305 + 42.0)
		_auto_ult_btn.size = Vector2(114.0, 26.0)
	if _vfx_layer != null:
		_vfx_layer.position = Vector2.ZERO
		_vfx_layer.size = Vector2(w, h)
	if _cust_sprite != null:
		var sprite_sz: float = clampf(h * 0.30, 118.0, 150.0)
		_cust_sprite.size = Vector2(sprite_sz, sprite_sz)
		_cust_sprite.pivot_offset = Vector2(sprite_sz * 0.5, sprite_sz * 0.82)
		_update_customer_sprite_transform()


func set_audio_manager(p_audio: AudioManagerV2) -> void:
	audio = p_audio
	if audio != null:
		set_audio_states(audio.bgm_muted, audio.sfx_muted)


func set_audio_states(bgm_muted: bool, sfx_muted: bool) -> void:
	_bgm_muted = bgm_muted
	_sfx_muted = sfx_muted
	_refresh_audio_buttons()


func set_auto_ult_state(enabled: bool) -> void:
	_auto_ult_enabled = enabled
	_refresh_ult_buttons()


var active_bounty: V2Types.BountyOrder = null


func set_bounty_order(b: V2Types.BountyOrder) -> void:
	active_bounty = b
	queue_redraw()


func setup_preview(
	p_catalog: ItemCatalog,
	p_chef: V2Types.ChefDef,
	p_customer: V2Types.CustomerDef,
	p_stage: int,
	p_hearts: int,
	p_max_hearts: int = V2Types.MAX_HEARTS,
	p_ascension: int = 0
) -> void:
	catalog = p_catalog
	chef_def = p_chef
	customer_def = p_customer
	stage_num = maxi(1, p_stage)
	ascension_level = clampi(p_ascension, 0, V2Types.MAX_ASCENSION)
	hearts_left = clampi(p_hearts, 0, p_max_hearts)
	max_hearts = maxi(1, p_max_hearts)
	battle_active = false
	_ult_ratio = 0.0
	_ult_ready = false
	_ult_used = false
	_refresh_ult_buttons()

	_elapsed = 0.0
	_frenzy_active = false
	_frenzy_mult = 1.0
	_chef_max_hp = 95.0 + float(stage_num - 1) * 12.0
	_chef_hp = _chef_max_hp
	_disp_chef_hp = _chef_max_hp
	_ghost_chef_hp = _chef_max_hp
	_chef_shield = 0.0
	_max_stamina = 6.0
	_stamina = 4.5
	_disp_stamina = 4.5
	_stamina_flash = 0.0

	_customer_target = customer_def.target_hunger if customer_def != null else 280.0
	_customer_hunger = 0.0
	_disp_hunger = 0.0
	_ghost_hunger = 0.0
	_customer_shield = 0.0
	_prev_customer_shield = 0.0
	_cust_shield_break_flash = 0.0
	_customer_atk_ratio = 0.0
	_customer_warn_played = false

	for k: String in STATUS_KEYS:
		_status_values[k] = 0
		_status_pops[k] = 0.0

	_combo_count = 0
	_combo_pop = 0.0
	_total_crits = 0
	_banner_timer = 0.0
	_hitstop_timer = 0.0
	_hitstop_cooldown = 0.0
	_cam_zoom_punch = 0.0
	_ult_cutin_timer = 0.0
	_ticker_text = _build_prep_ticker()

	_projectiles.clear()
	_particles.clear()
	_rings.clear()
	_floaters.clear()

	if _cust_sprite != null and customer_def != null:
		_cust_sprite.texture = UiThemeV2.load_texture_cached(customer_def.sprite_path)
		_cust_sprite.modulate = Color.WHITE
	if _cust_shader_mat != null:
		_cust_shader_mat.set_shader_parameter("flash", 0.0)

	_layout_children()
	queue_redraw()
	if _vfx_layer != null:
		_vfx_layer.queue_redraw()


func start_battle_view(sim: BattleSim) -> void:
	battle_active = true
	_prev_customer_shield = 0.0
	_cust_shield_break_flash = 0.0
	_customer_warn_played = false
	_projectiles.clear()
	_particles.clear()
	_rings.clear()
	_floaters.clear()
	_combo_count = 0
	_combo_pop = 0.0
	_total_crits = 0
	_hitstop_timer = 0.0
	_hitstop_cooldown = 0.0
	_cam_zoom_punch = 0.0
	_ult_cutin_timer = 0.0
	_banner_text = "开餐！美食攻势启动！"
	_banner_col = UiThemeV2.COL_CRIT_GOLD
	_banner_timer = 1.25
	if sim != null:
		sync_from_sim(sim)
		_disp_chef_hp = sim.chef_hp
		_disp_hunger = sim.customer_hunger
		_disp_stamina = sim.stamina
	_ticker_text = "厨房开火！实时自走棋对战进行中"
	queue_redraw()


func sync_from_sim(sim: BattleSim) -> void:
	if sim == null:
		return
	_elapsed = sim.elapsed
	_frenzy_active = sim.frenzy_active
	_frenzy_mult = sim.get_frenzy_mult()
	_chef_max_hp = maxf(1.0, sim.chef_max_hp)
	_chef_hp = sim.chef_hp
	_chef_shield = sim.chef_shield
	_max_stamina = maxf(1.0, sim.max_stamina)
	_stamina = sim.stamina
	_customer_target = maxf(1.0, sim.customer_target)
	_customer_hunger = sim.customer_hunger
	if battle_active and _prev_customer_shield > 0.5 and sim.customer_shield <= 0.5:
		_cust_shield_break_flash = 1.0
		var cust_pos: Vector2 = _get_customer_anchor_local()
		_spawn_ring(cust_pos, Color(0.42, 0.85, 1.0, 1.0), 22.0, 96.0, 0.32)
		_spawn_burst(cust_pos, Color(0.55, 0.90, 1.0, 1.0), 14, 210.0)
		_spawn_floater(cust_pos + Vector2(0.0, -56.0), "破盾!", Color(0.45, 0.90, 1.0, 1.0), 30, true)
		_ticker_text = "挑剔盾已击破! 美食伤害直接狂涨饱食度!"
		if audio != null:
			audio.play_shield_break()
	_customer_shield = sim.customer_shield
	_prev_customer_shield = sim.customer_shield
	_customer_atk_ratio = sim.get_customer_atk_ratio()
	if battle_active and _customer_atk_ratio >= 0.78 and not _customer_warn_played:
		_customer_warn_played = true
		if audio != null:
			audio.play_customer_warn()
	elif _customer_atk_ratio < 0.35:
		_customer_warn_played = false
	_total_crits = sim.total_crits

	if sim.combo_count > _combo_count:
		_combo_count = sim.combo_count
		_combo_pop = 1.0

	_update_status_value("heat", sim.heat_stacks)
	_update_status_value("sweet", sim.sweet_stacks)
	_update_status_value("spice", sim.spice_stacks)
	_update_status_value("luck", sim.luck_stacks)
	_update_status_value("chill", sim.chill_stacks)
	_update_status_value("gold", sim.gold_earned)
	_ult_ratio = sim.get_ult_ratio()
	_ult_ready = sim.is_ult_ready()
	_ult_used = sim.ult_used
	_refresh_ult_buttons()
	queue_redraw()


func _update_status_value(key: String, new_val: int) -> void:
	var old_val: int = int(_status_values.get(key, 0))
	if new_val > old_val:
		_status_pops[key] = 1.0
	_status_values[key] = new_val


func handle_battle_events(events: Array[V2Types.BattleEvent], tile_pos_by_uid: Dictionary) -> void:
	var chef_pos: Vector2 = _get_chef_anchor_local()
	var cust_pos: Vector2 = _get_customer_anchor_local()

	for ev: V2Types.BattleEvent in events:
		match ev.kind:
			"dish_trigger":
				var start_local: Vector2 = chef_pos + Vector2(36.0, -8.0)
				if tile_pos_by_uid.has(ev.source_uid):
					var gpos: Vector2 = tile_pos_by_uid[ev.source_uid] as Vector2
					start_local = gpos - global_position
				_chef_lunge = 1.0
				_spawn_food_projectile(start_local, cust_pos, ev.dish_id, ev.damage, ev.is_crit, false, "")
				if ev.shield > 0.5:
					_chef_shield_pulse = 1.0
					_spawn_floater(chef_pos + Vector2(0.0, -48.0), "+%d 护盾" % int(roundf(ev.shield)), UiThemeV2.COL_SHIELD, 19, false)
				if ev.heal > 0.5:
					_spawn_floater(chef_pos + Vector2(-24.0, -64.0), "+%d 口碑" % int(roundf(ev.heal)), UiThemeV2.COL_SUCCESS, 19, false)
				if ev.gold > 0:
					_spawn_floater(chef_pos + Vector2(28.0, -64.0), "+%d 金" % ev.gold, UiThemeV2.COL_STATUS_GOLD, 20, false)
					_spawn_burst(chef_pos + Vector2(20.0, -24.0), UiThemeV2.COL_STATUS_GOLD, 7, 110.0)
					if audio != null:
						audio.play_coin()
			"chef_passive":
				_chef_lunge = 1.0
				_spawn_food_projectile(chef_pos + Vector2(40.0, -18.0), cust_pos, ev.dish_id, ev.damage, true, true, ev.note)
				_ticker_text = "%s 造成 %d 美味冲击!" % [ev.note, int(roundf(ev.damage))]
			"chef_ultimate":
				_chef_lunge = 1.0
				_add_shake(10.0)
				_cam_zoom_punch = 1.0
				_hitstop_timer = 0.045
				_hitstop_cooldown = 0.25
				_ult_cutin_timer = _ult_cutin_duration
				_ult_cutin_chef_id = chef_def.id if chef_def != null else "bobo"
				_ult_cutin_title = (chef_def.ult_name + "！") if (chef_def != null and not chef_def.ult_name.is_empty()) else "主厨必杀！"
				_ult_cutin_col = UiThemeV2.get_chef_color(_ult_cutin_chef_id)
				_banner_text = ev.note
				_banner_col = UiThemeV2.COL_CRIT_GOLD
				_banner_timer = 1.85
				_spawn_ring(chef_pos, UiThemeV2.COL_CRIT_GOLD, 24.0, 110.0, 0.38)
				_spawn_burst(chef_pos, UiThemeV2.COL_CRIT_GOLD, 22, 230.0)
				if ev.shield > 0.5:
					_chef_shield_pulse = 1.0
					_spawn_floater(chef_pos + Vector2(0.0, -52.0), "+%d 圣盾" % int(roundf(ev.shield)), UiThemeV2.COL_SHIELD, 22, true)
				if ev.gold > 0:
					_spawn_floater(chef_pos + Vector2(24.0, -68.0), "+%d 金币雨" % ev.gold, UiThemeV2.COL_STATUS_GOLD, 22, true)
					if audio != null:
						audio.play_coin()
				_ticker_text = ev.note
				if audio != null:
					audio.play_fusion_legend()
			"boss_skill":
				_cust_lunge = 1.0
				_add_shake(8.5)
				_banner_text = ev.note
				_banner_col = UiThemeV2.COL_STATUS_CHILL
				_banner_timer = 1.75
				_spawn_ring(cust_pos, UiThemeV2.COL_STATUS_CHILL, 20.0, 105.0, 0.36)
				_spawn_burst(cust_pos, UiThemeV2.COL_STATUS_CHILL, 16, 195.0)
				_ticker_text = ev.note
				if audio != null:
					audio.play_customer_warn()
			"spice_tick":
				_apply_customer_hit(ev.damage, false, true, "辛香灼烧")
				_ticker_text = "辛香灼烧触发! 食客饱食度 +%d" % int(roundf(ev.damage))
			"synergy_proc":
				if ev.damage > 0.5:
					var syn_start: Vector2 = chef_pos + Vector2(36.0, -14.0)
					if tile_pos_by_uid.has(ev.source_uid):
						syn_start = (tile_pos_by_uid[ev.source_uid] as Vector2) - global_position
					_spawn_food_projectile(syn_start, cust_pos, ev.dish_id, ev.damage, true, true, ev.note)
				else:
					_spawn_floater(chef_pos + Vector2(0.0, -56.0), ev.note, UiThemeV2.COL_CRIT_GOLD, 16, false)
				_ticker_text = ev.note
			"stamina_stall":
				if _stamina_flash <= 0.12 and audio != null:
					audio.play_error()
				_stamina_flash = 1.0
				_ticker_text = "火候暂时不足! 等待自然回能或回火候料理"
			"customer_attack":
				_cust_lunge = 1.0
				_spawn_enemy_projectile(cust_pos + Vector2(-42.0, -10.0), chef_pos, ev.damage, ev.status_delta)
				if ev.shield > 0.5:
					_spawn_floater(cust_pos + Vector2(0.0, -70.0), "+%d 挑剔盾" % int(roundf(ev.shield)), UiThemeV2.COL_SHIELD, 18, false)
				if ev.damage <= 0.5:
					_ticker_text = "食客挑食催单! 护盾完美格挡!"
				else:
					_ticker_text = "食客挑食催单! 扣除 %d 口碑" % int(roundf(ev.damage))
			"frenzy_start":
				_banner_text = "狂热加时! 全场加速加伤!"
				_banner_col = UiThemeV2.COL_CRIT_RED
				_banner_timer = 2.0
				_add_shake(8.5)
				_ticker_text = ev.note
				if audio != null:
					audio.play_fusion_link()
			"victory":
				battle_active = false
				_banner_text = "食客幸福爆表 · 胜利!"
				_banner_col = UiThemeV2.COL_CRIT_GOLD
				_banner_timer = 3.2
				_add_shake(7.0)
				_spawn_burst(cust_pos, UiThemeV2.COL_CRIT_GOLD, 24, 240.0)
				_spawn_burst(cust_pos, UiThemeV2.COL_DESSERT, 14, 190.0)
				_ticker_text = "大胜利! 最高连击 %d · 暴击 %d 次" % [_combo_count, _total_crits]
				if audio != null:
					audio.play_victory()
			"defeat":
				battle_active = false
				_banner_text = "口碑耗尽 · 扣 1 颗红心"
				_banner_col = UiThemeV2.COL_DANGER
				_banner_timer = 3.2
				_add_shake(10.0)
				_ticker_text = "本轮失利，调整便当阵型后再次挑战!"
				if audio != null:
					audio.play_defeat()


func get_speed_multiplier() -> float:
	return speed_multiplier


func set_speed_multiplier(mult: float) -> void:
	speed_index = 1 if mult >= 1.5 else 0
	speed_multiplier = SPEED_OPTIONS[speed_index]
	_refresh_speed_button()


func _on_speed_btn_pressed() -> void:
	speed_index = (speed_index + 1) % SPEED_OPTIONS.size()
	speed_multiplier = SPEED_OPTIONS[speed_index]
	_refresh_speed_button()
	speed_changed.emit(speed_multiplier)


func _on_bgm_btn_pressed() -> void:
	bgm_toggle_requested.emit()


func _on_sfx_btn_pressed() -> void:
	sfx_toggle_requested.emit()


func _on_ult_btn_pressed() -> void:
	if battle_active and _ult_ready and not _ult_used:
		ultimate_requested.emit()
	elif chef_def != null:
		_ticker_text = "【主厨必杀·%s】%s" % [chef_def.ult_name, chef_def.ult_desc]
		queue_redraw()


func _on_auto_ult_btn_pressed() -> void:
	_auto_ult_enabled = not _auto_ult_enabled
	_refresh_ult_buttons()
	auto_ult_toggled.emit(_auto_ult_enabled)


func _refresh_ult_buttons() -> void:
	if _ult_btn != null:
		var u_name: String = chef_def.ult_name if (chef_def != null and not chef_def.ult_name.is_empty()) else "主厨必杀"
		if not battle_active:
			_ult_btn.text = "必杀·%s" % u_name
			_ult_btn.disabled = false
			UiThemeV2.style_action_button(_ult_btn, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)
		elif _ult_used:
			_ult_btn.text = "必杀已释放"
			_ult_btn.disabled = true
			UiThemeV2.style_action_button(_ult_btn, Color(0.84, 0.78, 0.72, 0.90), Color(0.84, 0.78, 0.72, 0.90), UiThemeV2.COCOA_SOFT)
		elif _ult_ready:
			_ult_btn.text = "点放·%s!" % u_name
			_ult_btn.disabled = false
			UiThemeV2.style_action_button(_ult_btn, UiThemeV2.RARITY_LEGEND_BORDER, UiThemeV2.RARITY_LEGEND_GLOW, UiThemeV2.COCOA_DARK)
		else:
			_ult_btn.text = "充能 %d%%" % int(roundf(_ult_ratio * 100.0))
			_ult_btn.disabled = true
			UiThemeV2.style_action_button(_ult_btn, Color(0.92, 0.86, 0.78, 0.95), Color(0.92, 0.86, 0.78, 0.95), UiThemeV2.COCOA_MID)
	if _auto_ult_btn != null:
		_auto_ult_btn.text = "自动释放" if _auto_ult_enabled else "手动释放"
		if _auto_ult_enabled:
			UiThemeV2.style_action_button(_auto_ult_btn, UiThemeV2.COL_SUCCESS, UiThemeV2.COL_SUCCESS.lightened(0.08), UiThemeV2.CREAM_BG)
		else:
			UiThemeV2.style_action_button(_auto_ult_btn, UiThemeV2.CREAM_CARD, UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			for k_v: Variant in _status_rects.keys():
				var k: String = str(k_v)
				var r: Rect2 = _status_rects[k] as Rect2
				if r.has_point(mb.position):
					status_clicked.emit(k)
					accept_event()
					return


func _refresh_audio_buttons() -> void:
	if _bgm_btn != null:
		_bgm_btn.text = ""
		if _bgm_muted:
			UiThemeV2.style_action_button(_bgm_btn, Color(0.90, 0.85, 0.79, 0.96), Color(0.93, 0.89, 0.84, 1.0), UiThemeV2.COCOA_SOFT)
		else:
			UiThemeV2.style_action_button(_bgm_btn, UiThemeV2.CREAM_CARD, Color(1.0, 0.98, 0.94, 1.0), UiThemeV2.COCOA_DARK)
		_bgm_btn.queue_redraw()
	if _sfx_btn != null:
		_sfx_btn.text = ""
		if _sfx_muted:
			UiThemeV2.style_action_button(_sfx_btn, Color(0.90, 0.85, 0.79, 0.96), Color(0.93, 0.89, 0.84, 1.0), UiThemeV2.COCOA_SOFT)
		else:
			UiThemeV2.style_action_button(_sfx_btn, UiThemeV2.CREAM_CARD, Color(1.0, 0.98, 0.94, 1.0), UiThemeV2.COCOA_DARK)
		_sfx_btn.queue_redraw()


func _draw_bgm_btn_content() -> void:
	if _bgm_btn == null:
		return
	var f_bold: Font = UiThemeV2.get_font_bold()
	var sz: Vector2 = _bgm_btn.size
	var icon_col: Color = UiThemeV2.COL_BAKERY if not _bgm_muted else UiThemeV2.COCOA_SOFT
	var txt_col: Color = UiThemeV2.COCOA_DARK if not _bgm_muted else UiThemeV2.COCOA_SOFT
	UiThemeV2.draw_music_icon(_bgm_btn, Vector2(18.0, sz.y * 0.5), 8.2, icon_col, _bgm_muted)
	_bgm_btn.draw_string(
		f_bold,
		Vector2(30.0, sz.y * 0.5 + 5.5),
		"音乐",
		HORIZONTAL_ALIGNMENT_LEFT,
		sz.x - 34.0,
		14,
		txt_col
	)


func _draw_sfx_btn_content() -> void:
	if _sfx_btn == null:
		return
	var f_bold: Font = UiThemeV2.get_font_bold()
	var sz: Vector2 = _sfx_btn.size
	var icon_col: Color = UiThemeV2.COL_SUCCESS if not _sfx_muted else UiThemeV2.COCOA_SOFT
	var txt_col: Color = UiThemeV2.COCOA_DARK if not _sfx_muted else UiThemeV2.COCOA_SOFT
	UiThemeV2.draw_speaker_icon(_sfx_btn, Vector2(18.0, sz.y * 0.5), 8.2, icon_col, _sfx_muted)
	_sfx_btn.draw_string(
		f_bold,
		Vector2(30.0, sz.y * 0.5 + 5.5),
		"音效",
		HORIZONTAL_ALIGNMENT_LEFT,
		sz.x - 34.0,
		14,
		txt_col
	)


func _refresh_speed_button() -> void:
	if _speed_btn == null:
		return
	if speed_multiplier >= 1.5:
		_speed_btn.text = "2×极速"
		UiThemeV2.style_action_button(_speed_btn, UiThemeV2.COL_BAKERY, UiThemeV2.COL_BAKERY.lightened(0.10), UiThemeV2.CREAM_BG)
	else:
		_speed_btn.text = "1×倍速"
		UiThemeV2.style_action_button(_speed_btn, UiThemeV2.CREAM_CARD, Color(1.0, 0.98, 0.94, 1.0), UiThemeV2.COCOA_DARK)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var vis_dt: float = delta * (1.35 if speed_multiplier >= 1.5 else 1.0)
	_anim_time += delta

	# Smoothly catch up displayed bars + slower trailing ghost bars for tactile impact feel
	var bar_lerp: float = minf(1.0, delta * 10.0)
	var ghost_lerp: float = minf(1.0, delta * 3.0)
	_disp_chef_hp = lerpf(_disp_chef_hp, _chef_hp, bar_lerp)
	if _ghost_chef_hp < _chef_hp:
		_ghost_chef_hp = _chef_hp
	else:
		_ghost_chef_hp = lerpf(_ghost_chef_hp, _chef_hp, ghost_lerp)
	_disp_hunger = lerpf(_disp_hunger, _customer_hunger, bar_lerp)
	if _ghost_hunger < _customer_hunger:
		_ghost_hunger = lerpf(_ghost_hunger, _customer_hunger, minf(1.0, delta * 18.0))
	else:
		_ghost_hunger = _customer_hunger
	_disp_stamina = lerpf(_disp_stamina, _stamina, minf(1.0, delta * 12.0))

	# Decay animations
	_stamina_flash = maxf(0.0, _stamina_flash - delta * 2.4)
	_combo_pop = maxf(0.0, _combo_pop - delta * 3.8)
	_chef_lunge = maxf(0.0, _chef_lunge - delta * 4.5)
	_chef_hit_flash = maxf(0.0, _chef_hit_flash - delta * 4.0)
	_chef_squash = maxf(0.0, _chef_squash - delta * 4.5)
	_chef_shield_pulse = maxf(0.0, _chef_shield_pulse - delta * 3.2)

	_cust_hit_flash = maxf(0.0, _cust_hit_flash - delta * 5.0)
	_cust_squash = maxf(0.0, _cust_squash - delta * 4.8)
	_cust_lunge = maxf(0.0, _cust_lunge - delta * 4.2)
	_cust_knockback = maxf(0.0, _cust_knockback - delta * 5.5)
	_cust_shield_break_flash = maxf(0.0, _cust_shield_break_flash - delta * 3.2)

	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - delta)
	if _ult_cutin_timer > 0.0:
		_ult_cutin_timer = maxf(0.0, _ult_cutin_timer - delta)
	if _hitstop_cooldown > 0.0:
		_hitstop_cooldown = maxf(0.0, _hitstop_cooldown - delta)
	if _cam_zoom_punch > 0.0:
		_cam_zoom_punch = maxf(0.0, _cam_zoom_punch - delta * 6.5)

	var vfx_dt: float = vis_dt
	if _hitstop_timer > 0.0:
		_hitstop_timer = maxf(0.0, _hitstop_timer - delta)
		vfx_dt = vis_dt * 0.08

	for k: String in STATUS_KEYS:
		var pv: float = float(_status_pops.get(k, 0.0))
		if pv > 0.0:
			_status_pops[k] = maxf(0.0, pv - delta * 4.2)

	# Damped screen shake
	if _shake_mag > 0.15:
		_shake_mag = maxf(0.0, _shake_mag - delta * 34.0)
		_shake_offset = Vector2(
			sin(_anim_time * 74.0) * _shake_mag,
			cos(_anim_time * 88.0) * _shake_mag * 0.72
		)
	else:
		_shake_mag = 0.0
		_shake_offset = Vector2.ZERO

	_step_vfx(vfx_dt)
	_update_customer_sprite_transform()

	var has_active_vfx: bool = (
		battle_active
		or not _projectiles.is_empty()
		or not _particles.is_empty()
		or not _rings.is_empty()
		or not _floaters.is_empty()
		or _shake_mag > 0.0
		or _banner_timer > 0.0
		or _ult_cutin_timer > 0.0
		or _cam_zoom_punch > 0.0
		or _chef_hit_flash > 0.0
		or _cust_hit_flash > 0.0
	)
	if has_active_vfx:
		queue_redraw()
		if _vfx_layer != null:
			_vfx_layer.queue_redraw()
	else:
		_idle_redraw_accum += delta
		if _idle_redraw_accum >= 0.055:
			_idle_redraw_accum = 0.0
			queue_redraw()


func _update_customer_sprite_transform() -> void:
	if _cust_sprite == null:
		return
	var anchor: Vector2 = _get_customer_anchor_local()
	var sz: Vector2 = _cust_sprite.size
	var breath: float = sin(_anim_time * 3.0) * 3.0
	var warn_jitter: float = 0.0
	if battle_active and _customer_atk_ratio >= 0.75:
		var w_str: float = (_customer_atk_ratio - 0.75) / 0.25
		warn_jitter = sin(_anim_time * 42.0) * 4.0 * w_str
	var lunge_x: float = -sin(_cust_lunge * PI) * 28.0
	var knock_x: float = sin(_cust_knockback * PI) * 14.0

	var pos: Vector2 = anchor - Vector2(sz.x * 0.5, sz.y * 0.56) + Vector2(lunge_x + knock_x + warn_jitter, breath) + _shake_offset
	_cust_sprite.position = pos

	var sq: float = sin(_cust_squash * PI)
	var sx: float = 1.0 + sq * 0.22
	var sy: float = 1.0 - sq * 0.18 + sin(_anim_time * 3.0) * 0.02
	_cust_sprite.scale = Vector2(sx, sy)
	if _cust_shader_mat != null:
		_cust_shader_mat.set_shader_parameter("flash", clampf(_cust_hit_flash, 0.0, 1.0))


func _step_vfx(dt: float) -> void:
	# 1. Projectiles along quadratic Bezier arcs
	var i: int = _projectiles.size() - 1
	while i >= 0:
		var p: Dictionary = _projectiles[i]
		var dur: float = maxf(0.10, float(p["duration"]))
		var t: float = float(p["t"]) + dt / dur
		p["t"] = t
		var cur_pos: Vector2 = _eval_bezier(
			p["start"] as Vector2,
			p["ctrl"] as Vector2,
			p["target"] as Vector2,
			minf(1.0, t)
		)
		var trail: Array = p["trail"] as Array
		trail.append(cur_pos)
		if trail.size() > 9:
			trail.remove_at(0)
		p["trail"] = trail
		p["rot"] = float(p["rot"]) + dt * float(p["spin"])

		if t >= 1.0:
			var is_enemy: bool = bool(p["is_enemy"])
			if is_enemy:
				_apply_chef_hit(float(p["damage"]), int(p["chill"]))
			else:
				_apply_customer_hit(float(p["damage"]), bool(p["is_crit"]), false, str(p["note"]))
			_projectiles.remove_at(i)
		else:
			_projectiles[i] = p
		i -= 1

	# 2. Particles
	i = _particles.size() - 1
	while i >= 0:
		var pt: Dictionary = _particles[i]
		var life: float = float(pt["life"]) - dt
		if life <= 0.0:
			_particles.remove_at(i)
		else:
			var vel: Vector2 = pt["vel"] as Vector2
			vel.y += 420.0 * dt
			pt["pos"] = (pt["pos"] as Vector2) + vel * dt
			pt["vel"] = vel
			pt["life"] = life
			_particles[i] = pt
		i -= 1

	# 3. Impact Shockwave Rings
	i = _rings.size() - 1
	while i >= 0:
		var rg: Dictionary = _rings[i]
		var t: float = float(rg["t"]) + dt / maxf(0.1, float(rg["dur"]))
		if t >= 1.0:
			_rings.remove_at(i)
		else:
			rg["t"] = t
			_rings[i] = rg
		i -= 1

	# 4. Floating Damage / Status Numbers
	i = _floaters.size() - 1
	while i >= 0:
		var fl: Dictionary = _floaters[i]
		var life: float = float(fl["life"]) - dt
		if life <= 0.0:
			_floaters.remove_at(i)
		else:
			var vel: Vector2 = fl["vel"] as Vector2
			vel *= (1.0 - minf(0.9, dt * 2.2))
			fl["pos"] = (fl["pos"] as Vector2) + vel * dt
			fl["vel"] = vel
			fl["life"] = life
			_floaters[i] = fl
		i -= 1


func _spawn_food_projectile(
	start_pos: Vector2,
	target_pos: Vector2,
	dish_id: String,
	damage: float,
	is_crit: bool,
	is_passive: bool,
	note: String
) -> void:
	var def: V2Types.DishDef = catalog.get_dish(dish_id) if catalog != null else null
	var tex: Texture2D = null
	var col: Color = UiThemeV2.COL_BAKERY
	if def != null:
		tex = UiThemeV2.load_texture_cached(def.sprite_path)
		col = UiThemeV2.get_archetype_color(def.archetype)
	if is_crit:
		col = UiThemeV2.COL_CRIT_GOLD

	var jitter := Vector2(randf_range(-18.0, 18.0), randf_range(-14.0, 14.0))
	var end_p: Vector2 = target_pos + jitter
	var mid: Vector2 = (start_pos + end_p) * 0.5
	var arc_lift: float = clampf(start_pos.distance_to(end_p) * 0.34, 70.0, 175.0)
	var ctrl: Vector2 = mid + Vector2(randf_range(-28.0, 28.0), -arc_lift)

	var proj: Dictionary = {
		"start": start_pos,
		"ctrl": ctrl,
		"target": end_p,
		"t": 0.0,
		"duration": 0.28 if is_passive else 0.25,
		"tex": tex,
		"color": col,
		"damage": damage,
		"is_crit": is_crit,
		"is_enemy": false,
		"chill": 0,
		"note": note,
		"rot": 0.0,
		"spin": 9.5 if is_crit else 6.8,
		"radius": 24.0 if is_crit else 19.0,
		"trail": [start_pos],
	}
	_projectiles.append(proj)


func _spawn_enemy_projectile(start_pos: Vector2, target_pos: Vector2, damage: float, chill: int) -> void:
	var mid: Vector2 = (start_pos + target_pos) * 0.5 + Vector2(0.0, -78.0)
	var col: Color = UiThemeV2.COL_STATUS_CHILL if chill > 0 else UiThemeV2.COL_DANGER
	var proj: Dictionary = {
		"start": start_pos,
		"ctrl": mid,
		"target": target_pos,
		"t": 0.0,
		"duration": 0.30,
		"tex": null,
		"color": col,
		"damage": damage,
		"is_crit": false,
		"is_enemy": true,
		"chill": chill,
		"note": "",
		"rot": 0.0,
		"spin": -11.0,
		"radius": 18.0,
		"trail": [start_pos],
	}
	_projectiles.append(proj)


func _apply_customer_hit(damage: float, is_crit: bool, is_spice: bool, note: String) -> void:
	var cust_pos: Vector2 = _get_customer_anchor_local()
	_cust_hit_flash = 1.0 if is_crit else 0.72
	_cust_squash = 1.0 if is_crit else 0.72
	_cust_knockback = 1.0 if is_crit else 0.60

	var dmg_int: int = maxi(1, int(roundf(damage)))
	var offset := Vector2(randf_range(-28.0, 28.0), randf_range(-42.0, -14.0))
	if is_crit:
		if audio != null:
			audio.play_crit_hammer(_combo_count)
		_add_shake(7.8)
		_cam_zoom_punch = maxf(_cam_zoom_punch, 0.72 if dmg_int >= 35 else 0.42)
		if _hitstop_cooldown <= 0.0 and dmg_int >= 24:
			_hitstop_timer = 0.04
			_hitstop_cooldown = 0.22
		_spawn_ring(cust_pos, UiThemeV2.COL_CRIT_GOLD, 18.0, 88.0, 0.30)
		_spawn_ring(cust_pos, UiThemeV2.COL_CRIT_RED, 10.0, 62.0, 0.22)
		_spawn_burst(cust_pos, UiThemeV2.COL_CRIT_GOLD, 14, 210.0)
		_spawn_burst(cust_pos, UiThemeV2.COL_CRIT_RED, 8, 175.0)
		var txt: String = "暴击 %d!" % dmg_int
		if not note.is_empty():
			txt = "%s %d!" % [note, dmg_int]
		_spawn_floater(cust_pos + offset, txt, UiThemeV2.COL_CRIT_GOLD, 32, true)
	elif is_spice:
		if audio != null:
			audio.play_combo_hit(_combo_count)
		_spawn_ring(cust_pos, UiThemeV2.COL_STATUS_SPICE, 12.0, 56.0, 0.24)
		_spawn_burst(cust_pos, UiThemeV2.COL_STATUS_SPICE, 8, 130.0)
		_spawn_floater(cust_pos + offset, "辛香 %d" % dmg_int, UiThemeV2.COL_STATUS_SPICE, 21, false)
	else:
		if audio != null:
			audio.play_combo_hit(_combo_count)
		_add_shake(2.6)
		_spawn_ring(cust_pos, Color(1.0, 0.94, 0.76, 0.9), 10.0, 52.0, 0.20)
		_spawn_burst(cust_pos, UiThemeV2.COL_HUNGER_HI, 7, 135.0)
		_spawn_floater(cust_pos + offset, "+%d" % dmg_int, Color(1.0, 0.97, 0.88, 1.0), 22, false)


func _apply_chef_hit(damage: float, chill: int) -> void:
	var chef_pos: Vector2 = _get_chef_anchor_local()
	_chef_hit_flash = 1.0
	_chef_squash = 1.0
	_add_shake(6.2)

	if damage <= 0.5:
		if audio != null:
			audio.play_shield_block()
		_chef_shield_pulse = 1.0
		_spawn_ring(chef_pos, UiThemeV2.COL_SHIELD, 16.0, 74.0, 0.28)
		_spawn_burst(chef_pos, UiThemeV2.COL_SHIELD, 10, 150.0)
		_spawn_floater(chef_pos + Vector2(0.0, -40.0), "护盾格挡!", UiThemeV2.COL_SHIELD, 23, true)
	else:
		if audio != null:
			audio.play_error()
		_spawn_ring(chef_pos, UiThemeV2.COL_DANGER, 14.0, 68.0, 0.26)
		_spawn_burst(chef_pos, UiThemeV2.COL_DANGER, 10, 160.0)
		_spawn_floater(chef_pos + Vector2(0.0, -40.0), "-%d 口碑" % int(roundf(damage)), UiThemeV2.COL_DANGER, 25, true)
	if chill > 0:
		_spawn_floater(chef_pos + Vector2(18.0, -68.0), "凉掉 +%d" % chill, UiThemeV2.COL_STATUS_CHILL, 18, false)


func _spawn_burst(pos: Vector2, col: Color, count: int, max_speed: float) -> void:
	for _k: int in range(count):
		var ang: float = randf_range(0.0, TAU)
		var spd: float = randf_range(max_speed * 0.35, max_speed)
		_particles.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * spd + Vector2(0.0, -55.0),
			"color": col,
			"size": randf_range(3.5, 7.5),
			"life": randf_range(0.24, 0.48),
			"max_life": 0.48,
			"is_star": (randi() % 3 == 0),
		})


func _spawn_ring(pos: Vector2, col: Color, r_start: float, r_end: float, dur: float) -> void:
	_rings.append({
		"pos": pos,
		"color": col,
		"r0": r_start,
		"r1": r_end,
		"t": 0.0,
		"dur": dur,
	})


func _spawn_floater(pos: Vector2, text: String, col: Color, font_size: int, is_big: bool) -> void:
	# Cap simultaneous floaters and fan out overlapping positions so big crits stay crisp & readable
	if _floaters.size() >= 14:
		_floaters.remove_at(0)
	var placed: Vector2 = pos
	for k: int in range(_floaters.size()):
		var prev: Dictionary = _floaters[k]
		var pp: Vector2 = prev["pos"] as Vector2
		if absf(placed.y - pp.y) < 26.0 and absf(placed.x - pp.x) < 110.0:
			var side: float = 1.0 if (k % 2 == 0) else -1.0
			placed.x = clampf(placed.x + side * 44.0, 96.0, maxf(200.0, size.x - 96.0))
			placed.y += 24.0
	placed.y = clampf(placed.y, 78.0, maxf(140.0, size.y * 0.52))

	_floaters.append({
		"pos": placed,
		"vel": Vector2(randf_range(-24.0, 24.0), -86.0 if is_big else -64.0),
		"text": text,
		"color": col,
		"font_size": font_size,
		"is_big": is_big,
		"life": 0.85 if is_big else 0.65,
		"max_life": 0.85 if is_big else 0.65,
	})


func _add_shake(mag: float) -> void:
	_shake_mag = minf(13.0, maxf(_shake_mag, mag))


static func _eval_bezier(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	var inv: float = 1.0 - t
	return inv * inv * a + 2.0 * inv * t * b + t * t * c


func _get_chef_anchor_local() -> Vector2:
	return Vector2(size.x * 0.268, size.y * 0.395)


func _get_customer_anchor_local() -> Vector2:
	return Vector2(size.x * 0.775, size.y * 0.385)


func _build_prep_ticker() -> String:
	if customer_def == null:
		return "备战就绪 · 点击下方「开餐！」开始实时厨房对战"
	var boss_tag: String = "首领 · " if customer_def.is_boss else ""
	return "%s%s：%s" % [boss_tag, customer_def.display_name, UiThemeV2.strip_emojis(customer_def.boss_skill_desc)]


# --- Stage Rendering ---

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 10.0 or h < 10.0:
		return

	# 1. Warm bakery backdrop + counter shelf
	_draw_bakery_stage_background(w, h)

	# 2. Top HUD Bar (Stage pill, 5 Hearts, Timer / Frenzy)
	_draw_top_hud_bar(w)

	# 3. Shaken Stage Content with Camera Micro-Punch (Chef Fighter, Customer Counter Bars, Center COMBO)
	var zoom_s: float = 1.0 + _cam_zoom_punch * 0.026
	var stage_pivot := Vector2(w * 0.5, h * 0.42)
	draw_set_transform(_shake_offset + stage_pivot * (1.0 - zoom_s), 0.0, Vector2(zoom_s, zoom_s))
	_draw_chef_side(w, h)
	_draw_customer_side(w, h)
	_draw_center_combo(w, h)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 4. Six Status Badges Strip
	_draw_status_strip(w, h)

	# 5. Bottom Ticker Trim
	_draw_bottom_ticker(w, h)


func _draw_bakery_stage_background(w: float, h: float) -> void:
	var stage_rect := Rect2(Vector2.ZERO, Vector2(w, h))
	if _bg_tex != null:
		var tex_sz: Vector2 = _bg_tex.get_size()
		var src_h: float = minf(tex_sz.y, tex_sz.x * (h / maxf(1.0, w)))
		draw_texture_rect_region(_bg_tex, stage_rect, Rect2(Vector2.ZERO, Vector2(tex_sz.x, src_h)))
	else:
		draw_rect(stage_rect, UiThemeV2.CREAM_BG, true)

	# Three-Period Business Atmosphere Lighting (1-3 Morning Market / 4-6 Lunch Rush / 7+ Late-Night Michelin)
	if _frenzy_active:
		var glow_col: Color = Color(1.0, 0.42, 0.25, 0.16 + 0.07 * sin(_anim_time * 7.0))
		draw_circle(Vector2(w * 0.5, h * 0.28), w * 0.44, glow_col)
	elif stage_num <= 3:
		# Morning Market: crisp warm golden slanted sunbeams
		draw_rect(stage_rect, Color(1.0, 0.96, 0.84, 0.14), true)
		for bi: int in range(3):
			var bx: float = w * (0.14 + float(bi) * 0.28) + sin(_anim_time * 0.6 + float(bi)) * 8.0
			var beam := PackedVector2Array([
				Vector2(bx, 0.0),
				Vector2(bx + 76.0, 0.0),
				Vector2(bx - 42.0, h * 0.78),
				Vector2(bx - 118.0, h * 0.78),
			])
			draw_colored_polygon(beam, Color(1.0, 0.95, 0.74, 0.11))
		draw_circle(Vector2(w * 0.5, h * 0.24), w * 0.40, Color(1.0, 0.93, 0.74, 0.20))
	elif stage_num <= 6:
		# Lunch Rush: warm amber bustle + gently rising kitchen steam puffs
		draw_rect(stage_rect, Color(0.98, 0.80, 0.56, 0.11), true)
		draw_circle(Vector2(w * 0.5, h * 0.30), w * 0.45, Color(1.0, 0.85, 0.58, 0.22))
		for si: int in range(5):
			var st: float = fmod(_anim_time * 0.26 + float(si) * 0.21, 1.0)
			var sx: float = w * (0.16 + float(si) * 0.17) + sin(_anim_time * 1.9 + float(si) * 1.4) * 14.0
			var sy: float = lerpf(h * 0.60, h * 0.10, st)
			var sa: float = sin(st * PI) * 0.18
			draw_circle(Vector2(sx, sy), lerpf(9.0, 22.0, st), Color(1.0, 0.97, 0.91, sa))
	else:
		# Late-Night Michelin: rich twilight wash + warm orange pendant spotlight cone + golden motes
		draw_rect(stage_rect, Color(0.18, 0.12, 0.24, 0.24), true)
		var cone := PackedVector2Array([
			Vector2(w * 0.38, 0.0),
			Vector2(w * 0.62, 0.0),
			Vector2(w * 0.88, h * 0.82),
			Vector2(w * 0.12, h * 0.82),
		])
		draw_colored_polygon(cone, Color(1.0, 0.76, 0.42, 0.16 + 0.03 * sin(_anim_time * 2.2)))
		draw_circle(Vector2(w * 0.5, h * 0.28), w * 0.36, Color(1.0, 0.72, 0.36, 0.18))
		for mi: int in range(6):
			var mx: float = w * (0.18 + float(mi) * 0.13) + sin(_anim_time * 1.1 + float(mi) * 1.8) * 12.0
			var my: float = h * (0.18 + fmod(float(mi) * 0.19 + _anim_time * 0.05, 0.45))
			var ma: float = 0.28 + 0.24 * sin(_anim_time * 2.8 + float(mi))
			draw_circle(Vector2(mx, my), 2.8, Color(1.0, 0.88, 0.52, ma))

	UiThemeV2.draw_vignette_overlay(self, stage_rect, 0.48 if stage_num >= 7 else 0.26)

	# Cozy wooden bakery counter ledge behind fighters (soft elevation shadow, lighter inner border)
	var counter_y: float = h * 0.525
	var counter_h: float = h * 0.245
	var counter_rect := Rect2(Vector2(10.0, counter_y), Vector2(w - 20.0, counter_h))
	UiThemeV2.draw_rounded_box(self, Rect2(counter_rect.position + Vector2(0.0, 3.0), counter_rect.size), Color(0.28, 0.16, 0.09, 0.14), Color(0, 0, 0, 0), 18.0, 0.0)
	UiThemeV2.draw_rounded_box(self, counter_rect, Color(0.968, 0.892, 0.778, 0.94), Color(0.68, 0.50, 0.34, 0.72), 18.0, 1.8)
	# Counter wooden tabletop highlight edge
	var top_lip := Rect2(Vector2(16.0, counter_y + 2.5), Vector2(w - 32.0, 8.0))
	UiThemeV2.draw_rounded_box(self, top_lip, Color(1.0, 0.960, 0.890, 0.82), Color(0, 0, 0, 0), 5.0, 0.0)

	# Subtle divider border at bottom of arena
	draw_line(Vector2(0.0, h - 1.5), Vector2(w, h - 1.5), Color(0.68, 0.50, 0.34, 0.55), 2.0)


func _draw_top_hud_bar(w: float) -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()

	# Stage & Customer Name Pill (left)
	var st_rect := Rect2(Vector2(12.0, 10.0), Vector2(210.0, 40.0))
	var is_boss: bool = (customer_def != null and customer_def.is_boss)
	var st_bg: Color = Color(1.0, 0.918, 0.812, 0.96) if is_boss else Color(1.0, 0.973, 0.925, 0.96)
	var st_border: Color = UiThemeV2.COL_CRIT_RED if is_boss else UiThemeV2.COCOA_DARK
	UiThemeV2.draw_rounded_box(self, st_rect, st_bg, st_border, 14.0, 2.2)

	var cust_name: String = customer_def.display_name if customer_def != null else "神秘食客"
	var asc_prefix: String = "%d★" % ascension_level if ascension_level > 0 else ""
	var stage_label: String = "%s第%d关·%s" % [asc_prefix, stage_num, cust_name]
	var text_w: float = st_rect.size.x - (58.0 if is_boss else 16.0)
	var st_font_sz: int = 15
	if is_boss:
		st_font_sz = 12 if stage_label.length() >= 11 else (13 if stage_label.length() >= 9 else 14)
	elif stage_label.length() >= 12:
		st_font_sz = 13
	draw_string(
		f_bold,
		Vector2(st_rect.position.x + 10.0, st_rect.position.y + 25.5),
		stage_label,
		HORIZONTAL_ALIGNMENT_LEFT,
		text_w,
		st_font_sz,
		UiThemeV2.COCOA_DARK
	)
	if is_boss:
		var b_pill := Rect2(Vector2(st_rect.end.x - 46.0, st_rect.position.y + 8.0), Vector2(40.0, 24.0))
		UiThemeV2.draw_rounded_box(self, b_pill, UiThemeV2.COL_CRIT_RED, UiThemeV2.COCOA_DARK, 8.0, 1.5)
		draw_string(f_bold, Vector2(b_pill.position.x, b_pill.position.y + 16.5), "BOSS", HORIZONTAL_ALIGNMENT_CENTER, b_pill.size.x, 11, UiThemeV2.CREAM_BG)

	# 5 Hearts Reputation Pill (centered for 3/4/5 max hearts on all Ascension tiers)
	var hr_rect := Rect2(Vector2(228.0, 10.0), Vector2(138.0, 40.0))
	UiThemeV2.draw_soft_pill(self, hr_rect, Color(1.0, 0.976, 0.935, 0.96), Color(0.66, 0.50, 0.36, 0.55), 14.0, true)
	var heart_step: float = 24.5
	var total_hw: float = float(maxi(0, max_hearts - 1)) * heart_step
	var start_hx: float = hr_rect.get_center().x - total_hw * 0.5
	var hy: float = hr_rect.position.y + 21.0
	for i: int in range(max_hearts):
		var filled: bool = (i < hearts_left)
		var h_col: Color = Color(0.92, 0.25, 0.30, 1.0) if filled else Color(0.82, 0.74, 0.66, 0.6)
		UiThemeV2.draw_heart(self, Vector2(start_hx + float(i) * heart_step, hy), 18.0, h_col, UiThemeV2.COCOA_DARK, filled)

	# Battle Timer / Frenzy Pill (center)
	var tm_w: float = maxf(68.0, w - 632.0)
	var tm_rect := Rect2(Vector2(372.0, 10.0), Vector2(tm_w, 40.0))
	var tm_bg: Color = Color(0.95, 0.28, 0.20, 0.95) if _frenzy_active else Color(1.0, 0.976, 0.935, 0.96)
	var tm_txt_col: Color = UiThemeV2.CREAM_BG if _frenzy_active else UiThemeV2.COCOA_DARK
	if _frenzy_active:
		UiThemeV2.draw_rounded_box(self, tm_rect, tm_bg, UiThemeV2.COCOA_DARK, 14.0, 2.0)
	else:
		UiThemeV2.draw_soft_pill(self, tm_rect, tm_bg, Color(0.66, 0.50, 0.36, 0.55), 14.0, true)
	var tm_str: String = ("狂热×%.1f" % _frenzy_mult) if _frenzy_active else ("%04.1fs" % _elapsed)
	draw_string(
		f_bold,
		Vector2(tm_rect.position.x, tm_rect.position.y + 26.0),
		tm_str,
		HORIZONTAL_ALIGNMENT_CENTER,
		tm_rect.size.x,
		15,
		tm_txt_col
	)


func _draw_chef_side(w: float, h: float) -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	var anchor: Vector2 = _get_chef_anchor_local()
	var lunge_x: float = sin(_chef_lunge * PI) * 18.0
	var bob_y: float = sin(_anim_time * 3.4 + 0.8) * 2.8
	var sq: float = sin(_chef_squash * PI)
	var c_pos: Vector2 = anchor + Vector2(lunge_x, bob_y)

	# Grounded shadow on bakery counter
	var sh_rect := Rect2(Vector2(c_pos.x - 54.0, anchor.y + 52.0), Vector2(108.0, 16.0))
	UiThemeV2.draw_rounded_box(self, sh_rect, Color(0.35, 0.22, 0.14, 0.22), Color(0, 0, 0, 0), 8.0, 0.0)

	# Chef Storybook Medallion + Chef Hat (custom drawn vector illustration)
	var chef_id: String = chef_def.id if chef_def != null else "bobo"
	var chef_col: Color = UiThemeV2.get_chef_color(chef_id)
	var r: float = 48.0

	draw_set_transform(
		c_pos - c_pos * Vector2(1.0 + sq * 0.16, 1.0 - sq * 0.14) + _shake_offset,
		0.0,
		Vector2(1.0 + sq * 0.16, 1.0 - sq * 0.14)
	)
	# Outer medallion glow & frame
	draw_circle(c_pos, r + 6.0, Color(chef_col.r, chef_col.g, chef_col.b, 0.26))
	draw_circle(c_pos, r, UiThemeV2.CREAM_CARD)
	draw_circle(c_pos, r - 5.0, chef_col.lightened(0.55))

	var portrait_tex: Texture2D = UiThemeV2.load_chef_portrait(chef_id)
	if portrait_tex != null:
		var p_sz: float = r * 2.02
		var p_rect := Rect2(c_pos - Vector2(p_sz * 0.5, p_sz * 0.54), Vector2(p_sz, p_sz))
		draw_texture_rect(portrait_tex, p_rect, false, Color.WHITE)
		draw_arc(c_pos, r, 0.0, TAU, 36, UiThemeV2.COCOA_DARK, 3.5, true)
		var emblem_key: String = "heat" if chef_id == "bobo" else ("sweet" if chef_id == "lulu" else "gold")
		var badge_c := c_pos + Vector2(r * 0.72, r * 0.68)
		draw_circle(badge_c, 13.0, UiThemeV2.CREAM_BG)
		draw_arc(badge_c, 13.0, 0.0, TAU, 18, UiThemeV2.COCOA_DARK, 2.2, true)
		UiThemeV2.draw_status_icon(self, emblem_key, badge_c, 7.5)
	else:
		draw_arc(c_pos, r, 0.0, TAU, 36, UiThemeV2.COCOA_DARK, 3.5, true)
		draw_circle(c_pos + Vector2(0.0, 6.0), 27.0, Color(1.0, 0.90, 0.80, 1.0))
		draw_arc(c_pos + Vector2(0.0, 6.0), 27.0, 0.0, TAU, 28, UiThemeV2.COCOA_DARK, 2.5, true)
		draw_circle(c_pos + Vector2(-15.0, 12.0), 5.0, Color(0.98, 0.56, 0.58, 0.65))
		draw_circle(c_pos + Vector2(15.0, 12.0), 5.0, Color(0.98, 0.56, 0.58, 0.65))
		draw_circle(c_pos + Vector2(-10.0, 4.0), 3.6, UiThemeV2.COCOA_DARK)
		draw_circle(c_pos + Vector2(10.0, 4.0), 3.6, UiThemeV2.COCOA_DARK)
		draw_circle(c_pos + Vector2(-11.0, 2.8), 1.3, Color.WHITE)
		draw_circle(c_pos + Vector2(9.0, 2.8), 1.3, Color.WHITE)
		draw_arc(c_pos + Vector2(0.0, 11.0), 6.5, 0.2, PI - 0.2, 12, UiThemeV2.COCOA_DARK, 2.2, true)

		var hat_y: float = c_pos.y - 24.0
		draw_circle(Vector2(c_pos.x - 16.0, hat_y - 12.0), 15.0, Color.WHITE)
		draw_circle(Vector2(c_pos.x, hat_y - 18.0), 18.0, Color.WHITE)
		draw_circle(Vector2(c_pos.x + 16.0, hat_y - 12.0), 15.0, Color.WHITE)
		var hat_band := Rect2(Vector2(c_pos.x - 24.0, hat_y - 6.0), Vector2(48.0, 14.0))
		UiThemeV2.draw_rounded_box(self, hat_band, chef_col, UiThemeV2.COCOA_DARK, 5.0, 2.2)
		draw_arc(Vector2(c_pos.x, hat_y - 18.0), 18.0, PI * 1.05, PI * 1.95, 16, UiThemeV2.COCOA_DARK, 2.2, true)
		draw_arc(Vector2(c_pos.x - 16.0, hat_y - 12.0), 15.0, PI * 0.72, PI * 1.68, 12, UiThemeV2.COCOA_DARK, 2.2, true)
		draw_arc(Vector2(c_pos.x + 16.0, hat_y - 12.0), 15.0, -PI * 0.68, PI * 0.28, 12, UiThemeV2.COCOA_DARK, 2.2, true)

		var emblem_key: String = "heat" if chef_id == "bobo" else ("sweet" if chef_id == "lulu" else "gold")
		UiThemeV2.draw_status_icon(self, emblem_key, Vector2(c_pos.x, hat_y + 1.0), 7.5)

	# Hit flash overlay on Chef
	if _chef_hit_flash > 0.0:
		draw_circle(c_pos, r, Color(1.0, 0.28, 0.24, 0.42 * _chef_hit_flash))

	# Shimmering protective Shield Dome when chef_shield > 0
	if _chef_shield > 0.5:
		var s_pulse: float = 0.22 + 0.14 * sin(_anim_time * 5.0) + _chef_shield_pulse * 0.25
		draw_circle(c_pos, r + 9.0, Color(0.294, 0.659, 0.910, s_pulse * 0.45))
		draw_arc(c_pos, r + 9.0, 0.0, TAU, 36, Color(0.35, 0.78, 1.0, minf(1.0, 0.7 + s_pulse)), 3.2, true)

	# Restore stage shake transform cleanly
	draw_set_transform(_shake_offset, 0.0, Vector2.ONE)

	# Chef Name Pill
	var chef_name: String = (chef_def.display_name + " · " + chef_def.title) if chef_def != null else "主厨波波"
	var name_rect := Rect2(Vector2(24.0, h * 0.542), Vector2(w * 0.39, 24.0))
	UiThemeV2.draw_rounded_box(self, name_rect, Color(0.294, 0.180, 0.125, 0.88), chef_col, 10.0, 1.8)
	draw_string(f_bold, Vector2(name_rect.position.x, name_rect.position.y + 17.5), chef_name, HORIZONTAL_ALIGNMENT_CENTER, name_rect.size.x, 14, UiThemeV2.CREAM_BG)

	# Chef Reputation HP Bar (glossy jelly gauge + trailing white damage ghost bar!)
	var bar_x: float = 24.0
	var bar_w: float = w * 0.39
	var hp_rect := Rect2(Vector2(bar_x, h * 0.605), Vector2(bar_w, 28.0))
	var inner_w: float = hp_rect.size.x - 6.0
	var hp_ratio: float = clampf(_disp_chef_hp / maxf(1.0, _chef_max_hp), 0.0, 1.0)
	var hp_ghost: float = clampf(_ghost_chef_hp / maxf(1.0, _chef_max_hp), 0.0, 1.0)
	UiThemeV2.draw_glossy_bar(self, hp_rect, hp_ratio, hp_ghost, UiThemeV2.COL_HP_BAR, Color(1.0, 0.82, 0.78, 1.0), Color(0.28, 0.16, 0.14, 0.88), UiThemeV2.COCOA_DARK, 11.0, 2.0)

	# Shield overlay stripe & numeric badge
	if _chef_shield > 0.5:
		var sh_ratio: float = clampf(_chef_shield / maxf(1.0, _chef_max_hp), 0.04, 1.0)
		var sh_bar := Rect2(Vector2(hp_rect.position.x + 3.0, hp_rect.end.y - 8.0), Vector2(inner_w * sh_ratio, 5.0))
		draw_rect(sh_bar, Color(0.45, 0.84, 1.0, 0.95), true)

	var hp_txt: String = "口碑 %d/%d" % [int(ceilf(_chef_hp)), int(roundf(_chef_max_hp))]
	if _chef_shield > 0.5:
		hp_txt += "  +%d盾" % int(roundf(_chef_shield))
	UiThemeV2.draw_outlined_text(
		self, f_bold,
		Vector2(hp_rect.position.x, hp_rect.position.y + 20.0),
		hp_txt, HORIZONTAL_ALIGNMENT_CENTER, hp_rect.size.x, 14,
		UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 3
	)

	# Stamina / Fire Heat Energy Bar (glossy caramel gauge)
	var st_rect := Rect2(Vector2(bar_x, h * 0.678), Vector2(bar_w, 24.0))
	var st_border: Color = UiThemeV2.COL_STAMINA_LOW if _stamina_flash > 0.1 else UiThemeV2.COCOA_DARK
	var st_ratio: float = clampf(_disp_stamina / maxf(1.0, _max_stamina), 0.0, 1.0)
	var st_fill_col: Color = UiThemeV2.COL_STAMINA_LOW if _stamina_flash > 0.25 else UiThemeV2.COL_STAMINA
	UiThemeV2.draw_glossy_bar(self, st_rect, st_ratio, st_ratio, st_fill_col, Color(1.0, 0.92, 0.68, 1.0), Color(0.26, 0.16, 0.12, 0.84), st_border, 10.0, 2.0)
	if st_ratio > 0.02:
		var sf_w: float = (st_rect.size.x - 6.0) * st_ratio
		var shimmer_x: float = st_rect.position.x + 3.0 + fmod(_anim_time * 90.0, maxf(12.0, sf_w))
		if shimmer_x < st_rect.position.x + 3.0 + sf_w - 8.0:
			draw_rect(Rect2(Vector2(shimmer_x, st_rect.position.y + 5.0), Vector2(10.0, st_rect.size.y - 10.0)), Color(1.0, 0.94, 0.72, 0.36), true)

	var st_txt: String = "火候 %.1f / %.1f" % [_stamina, _max_stamina]
	if _stamina_flash > 0.25:
		st_txt = "火候不足! %.1f / %.1f" % [_stamina, _max_stamina]
	UiThemeV2.draw_outlined_text(
		self, f_bold,
		Vector2(st_rect.position.x, st_rect.position.y + 17.5),
		st_txt, HORIZONTAL_ALIGNMENT_CENTER, st_rect.size.x, 13,
		UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 3
	)


func _draw_customer_side(w: float, h: float) -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	var anchor: Vector2 = _get_customer_anchor_local()
	var is_boss: bool = (customer_def != null and customer_def.is_boss)

	# Boss golden halo, Picky Shield icy-blue barrier, & Picky Attack warning ring behind Customer Sprite
	if is_boss:
		var boss_pulse: float = 0.25 + 0.14 * sin(_anim_time * 3.8)
		draw_circle(anchor + Vector2(0.0, -6.0), 66.0, Color(1.0, 0.78, 0.24, boss_pulse))
		draw_arc(anchor + Vector2(0.0, -6.0), 68.0, 0.0, TAU, 36, Color(1.0, 0.72, 0.18, 0.7), 2.5, true)

	if _customer_shield > 0.5:
		var cs_pulse: float = 0.28 + 0.16 * sin(_anim_time * 6.0)
		var dome_c: Vector2 = anchor + Vector2(0.0, -6.0)
		draw_circle(dome_c, 70.0, Color(0.28, 0.72, 0.98, 0.22 + cs_pulse * 0.20))
		draw_arc(dome_c, 70.0, 0.0, TAU, 36, Color(0.42, 0.86, 1.0, 0.95), 4.0, true)
		draw_arc(dome_c, 64.0, 0.0, TAU, 36, Color(0.84, 0.97, 1.0, 0.70), 1.8, true)

		# Prominent floating blue Picky Shield pill beside the Customer
		var sh_pill := Rect2(Vector2(anchor.x - 108.0, anchor.y - 68.0), Vector2(88.0, 26.0))
		UiThemeV2.draw_rounded_box(self, sh_pill, Color(0.16, 0.56, 0.88, 0.96), Color(0.76, 0.95, 1.0, 1.0), 10.0, 2.0)
		UiThemeV2.draw_shield(self, Vector2(sh_pill.position.x + 15.0, sh_pill.get_center().y), 16.0, Color(0.74, 0.94, 1.0, 1.0), UiThemeV2.COCOA_DARK)
		draw_string(
			f_bold,
			Vector2(sh_pill.position.x + 24.0, sh_pill.position.y + 18.0),
			"盾 %d" % int(roundf(_customer_shield)),
			HORIZONTAL_ALIGNMENT_CENTER,
			sh_pill.size.x - 28.0,
			13,
			UiThemeV2.CREAM_BG
		)
	elif _cust_shield_break_flash > 0.05:
		var br_r: float = 72.0 + (1.0 - _cust_shield_break_flash) * 26.0
		draw_arc(anchor + Vector2(0.0, -6.0), br_r, 0.0, TAU, 36, Color(0.55, 0.92, 1.0, _cust_shield_break_flash), 4.5, true)

	if battle_active and _customer_atk_ratio >= 0.72:
		var warn_t: float = (_customer_atk_ratio - 0.72) / 0.28
		var warn_pulse: float = 0.45 + 0.55 * absf(sin(_anim_time * 14.0))
		draw_circle(anchor + Vector2(0.0, -6.0), 64.0 + warn_t * 14.0, Color(0.95, 0.18, 0.16, 0.20 * warn_pulse))
		draw_arc(anchor + Vector2(0.0, -6.0), 64.0 + warn_t * 14.0, 0.0, TAU, 36, Color(0.96, 0.20, 0.16, 0.92 * warn_pulse), 3.5, true)

	# Grounded shadow on counter
	var sh_rect := Rect2(Vector2(anchor.x - 58.0, anchor.y + 52.0), Vector2(116.0, 16.0))
	UiThemeV2.draw_rounded_box(self, sh_rect, Color(0.35, 0.22, 0.14, 0.24), Color(0, 0, 0, 0), 8.0, 0.0)

	var bar_w: float = w * 0.39
	var bar_x: float = w - bar_w - 24.0

	# Customer Picky Attack Telegraph Bar (above Hunger bar)
	var atk_rect := Rect2(Vector2(bar_x, h * 0.542), Vector2(bar_w, 24.0))
	var warn_hot: bool = battle_active and _customer_atk_ratio >= 0.72
	var atk_border: Color = UiThemeV2.COL_CRIT_RED if warn_hot else UiThemeV2.COCOA_DARK
	UiThemeV2.draw_rounded_box(self, atk_rect, Color(0.28, 0.16, 0.14, 0.85), atk_border, 10.0, 2.0)

	var atk_ratio: float = clampf(_customer_atk_ratio, 0.0, 1.0)
	if atk_ratio > 0.01:
		var atk_col: Color = UiThemeV2.COL_CRIT_RED if warn_hot else Color(0.93, 0.55, 0.24, 1.0)
		var af := Rect2(atk_rect.position + Vector2(3.0, 3.0), Vector2((atk_rect.size.x - 6.0) * atk_ratio, atk_rect.size.y - 6.0))
		UiThemeV2.draw_rounded_box(self, af, atk_col, Color(0, 0, 0, 0), 7.0, 0.0)

	var atk_dmg: int = int(roundf(customer_def.attack_damage)) if customer_def != null else 15
	var atk_txt: String = "挑食蓄力! 即将扣%d口碑" % atk_dmg if warn_hot else "催单蓄力 · 每%.1fs 扣%d" % [customer_def.attack_cd if customer_def != null else 3.8, atk_dmg]
	UiThemeV2.draw_outlined_text(
		self, f_bold,
		Vector2(atk_rect.position.x, atk_rect.position.y + 17.5),
		atk_txt, HORIZONTAL_ALIGNMENT_CENTER, atk_rect.size.x, 12,
		Color(1.0, 0.96, 0.72, 1.0) if warn_hot else UiThemeV2.CREAM_BG,
		UiThemeV2.COCOA_DARK, 3
	)

	# Customer Target Hunger Bar (glossy honey-gold gauge + trailing impact ghost bar!)
	var hg_rect := Rect2(Vector2(bar_x, h * 0.605), Vector2(bar_w, 28.0))
	var has_cshield: bool = (_customer_shield > 0.5)
	if has_cshield:
		UiThemeV2.draw_rounded_box(self, hg_rect.grow(2.5), Color(0.30, 0.76, 1.0, 0.28), Color(0.45, 0.88, 1.0, 0.95), 13.0, 2.4)
	var hg_rim: Color = Color(0.38, 0.84, 1.0, 1.0) if has_cshield else UiThemeV2.COCOA_DARK
	var hg_ratio: float = clampf(_disp_hunger / maxf(1.0, _customer_target), 0.0, 1.0)
	var hg_ghost: float = clampf(_ghost_hunger / maxf(1.0, _customer_target), 0.0, 1.0)
	var inner_w: float = hg_rect.size.x - 6.0
	UiThemeV2.draw_glossy_bar(self, hg_rect, hg_ratio, hg_ghost, UiThemeV2.COL_HUNGER, Color(1.0, 0.95, 0.70, 1.0), Color(0.26, 0.16, 0.12, 0.88), hg_rim, 11.0, 2.2)

	# Subtle 25%/50%/75% fullness guide ticks & 100% golden goal star on right rim
	for tk: int in range(1, 4):
		var tx: float = hg_rect.position.x + 3.0 + inner_w * (float(tk) * 0.25)
		draw_line(Vector2(tx, hg_rect.position.y + 4.0), Vector2(tx, hg_rect.end.y - 4.0), Color(1.0, 0.95, 0.84, 0.20), 1.2)
	UiThemeV2.draw_star(self, Vector2(hg_rect.end.x - 11.0, hg_rect.get_center().y), 6.2, UiThemeV2.COL_CRIT_GOLD, UiThemeV2.COCOA_DARK, hg_ratio >= 0.99, 1.3)

	if has_cshield:
		var cs_ratio: float = clampf(_customer_shield / maxf(1.0, _customer_target * 0.30), 0.14, 1.0)
		var cs_bar := Rect2(Vector2(hg_rect.position.x + 3.0, hg_rect.end.y - 9.0), Vector2(inner_w * cs_ratio, 6.0))
		UiThemeV2.draw_rounded_box(self, cs_bar, Color(0.32, 0.80, 1.0, 0.98), Color(0.86, 0.98, 1.0, 0.95), 3.0, 1.0)

	var pct: int = clampi(int(roundf((_customer_hunger / maxf(1.0, _customer_target)) * 100.0)), 0, 100)
	var hg_txt: String = "饱食 %d/%d (%d%%)" % [int(roundf(_customer_hunger)), int(roundf(_customer_target)), pct]
	if has_cshield:
		hg_txt = "饱食 %d/%d (%d%%) · 蓝盾%d" % [int(roundf(_customer_hunger)), int(roundf(_customer_target)), pct, int(roundf(_customer_shield))]
	UiThemeV2.draw_outlined_text(
		self, f_bold,
		Vector2(hg_rect.position.x + 2.0, hg_rect.position.y + 20.0),
		hg_txt, HORIZONTAL_ALIGNMENT_CENTER, hg_rect.size.x - 18.0, 13 if has_cshield else 14,
		UiThemeV2.CREAM_BG, UiThemeV2.COCOA_DARK, 3
	)

	# Goal & Shield-Break Guidance Pill directly below Fullness Bar
	var tr_rect := Rect2(Vector2(bar_x, h * 0.678), Vector2(bar_w, 24.0))
	if has_cshield:
		UiThemeV2.draw_rounded_box(self, tr_rect, Color(0.18, 0.58, 0.90, 0.96), Color(0.76, 0.96, 1.0, 1.0), 10.0, 1.8)
		UiThemeV2.draw_shield(self, Vector2(tr_rect.position.x + 15.0, tr_rect.get_center().y), 14.0, Color(0.78, 0.96, 1.0, 1.0), UiThemeV2.COCOA_DARK)
		draw_string(
			f_bold,
			Vector2(tr_rect.position.x + 24.0, tr_rect.position.y + 17.0),
			"挑剔盾 %d · 先破盾再涨饱食!" % int(roundf(_customer_shield)),
			HORIZONTAL_ALIGNMENT_CENTER,
			tr_rect.size.x - 28.0,
			12,
			UiThemeV2.CREAM_BG
		)
	elif battle_active:
		var remain: int = maxi(0, int(ceilf(_customer_target - _customer_hunger)))
		var goal_bg: Color = Color(0.94, 0.99, 0.91, 0.95) if remain == 0 else Color(1.0, 0.962, 0.885, 0.92)
		var goal_rim: Color = UiThemeV2.COL_SUCCESS if remain == 0 else Color(0.84, 0.64, 0.34, 0.55)
		UiThemeV2.draw_soft_pill(self, tr_rect, goal_bg, goal_rim, 10.0, false)
		var goal_txt: String = "喂满 100% · 获胜!" if remain == 0 else ("还差 %d 饱食获胜" % remain)
		draw_string(
			f_bold,
			Vector2(tr_rect.position.x + 4.0, tr_rect.position.y + 17.0),
			goal_txt,
			HORIZONTAL_ALIGNMENT_CENTER,
			tr_rect.size.x - 8.0,
			12,
			UiThemeV2.COL_SUCCESS.darkened(0.15) if remain == 0 else UiThemeV2.COCOA_DARK
		)
	else:
		UiThemeV2.draw_soft_pill(self, tr_rect, Color(1.0, 0.962, 0.885, 0.92), Color(0.84, 0.64, 0.34, 0.55), 10.0, false)
		var extra_parts: Array[String] = []
		if customer_def != null:
			if customer_def.shield_per_attack > 0.0:
				extra_parts.append("蓝盾 +%d" % int(roundf(customer_def.shield_per_attack)))
			if customer_def.chill_per_attack > 0:
				extra_parts.append("凉掉 +%d" % customer_def.chill_per_attack)
		var prep_goal: String = "喂满即胜"
		if not extra_parts.is_empty():
			prep_goal += " · " + " · ".join(extra_parts)
		draw_string(
			f_bold,
			Vector2(tr_rect.position.x + 4.0, tr_rect.position.y + 17.0),
			prep_goal,
			HORIZONTAL_ALIGNMENT_CENTER,
			tr_rect.size.x - 8.0,
			12,
			UiThemeV2.COCOA_MID
		)


func _draw_center_combo(w: float, h: float) -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	var cx: float = w * 0.50
	var cy: float = h * 0.345

	if _combo_count >= 2:
		var pop: float = 1.0 + sin(_combo_pop * PI) * 0.24
		var hot_col: Color = UiThemeV2.COL_CRIT_RED if _combo_count >= 20 else (UiThemeV2.COL_BAKERY if _combo_count >= 10 else UiThemeV2.COL_CRIT_GOLD)

		# Fiery aura circle behind COMBO counter
		draw_circle(Vector2(cx, cy), 46.0 * pop, Color(hot_col.r, hot_col.g, hot_col.b, 0.22))
		draw_arc(Vector2(cx, cy), 46.0 * pop, 0.0, TAU, 32, Color(hot_col.r, hot_col.g, hot_col.b, 0.72), 2.5, true)

		var num_sz: int = clampi(int(roundf(38.0 * pop)), 34, 52)
		UiThemeV2.draw_outlined_text(
			self, UiThemeV2.get_font_display(),
			Vector2(cx - 72.0, cy + 10.0),
			"%d" % _combo_count,
			HORIZONTAL_ALIGNMENT_CENTER, 144.0, num_sz,
			UiThemeV2.COL_CRIT_GOLD, UiThemeV2.COCOA_DARK, 6
		)
		var tag_rect := Rect2(Vector2(cx - 48.0, cy + 18.0), Vector2(96.0, 22.0))
		UiThemeV2.draw_rounded_box(self, tag_rect, hot_col, UiThemeV2.COCOA_DARK, 9.0, 2.0)
		var tier_txt: String = "厨神暴走!" if _combo_count >= 25 else ("超燃连击!" if _combo_count >= 12 else "COMBO!")
		draw_string(f_bold, Vector2(tag_rect.position.x, tag_rect.position.y + 16.0), tier_txt, HORIZONTAL_ALIGNMENT_CENTER, tag_rect.size.x, 13, UiThemeV2.CREAM_BG)
	else:
		# Cozy VS badge in prep or first hit
		draw_circle(Vector2(cx, cy), 28.0, Color(1.0, 0.95, 0.85, 0.94))
		draw_arc(Vector2(cx, cy), 28.0, 0.0, TAU, 28, UiThemeV2.COCOA_DARK, 2.8, true)
		UiThemeV2.draw_outlined_text(
			self, f_bold,
			Vector2(cx - 32.0, cy + 9.0),
			"VS", HORIZONTAL_ALIGNMENT_CENTER, 64.0, 24,
			UiThemeV2.COL_BAKERY, UiThemeV2.COCOA_DARK, 4
		)


func _draw_status_strip(w: float, h: float) -> void:
	var f_bold: Font = UiThemeV2.get_font_bold()
	var count: int = STATUS_KEYS.size()
	var gap: float = 8.0
	var margin_x: float = 14.0
	var pill_w: float = (w - margin_x * 2.0 - gap * float(count - 1)) / float(count)
	var pill_h: float = 42.0
	var y: float = h * 0.798

	_status_rects.clear()
	for i: int in range(count):
		var key: String = STATUS_KEYS[i]
		var val: int = int(_status_values.get(key, 0))
		var pop: float = float(_status_pops.get(key, 0.0))
		var col: Color = UiThemeV2.get_status_color(key)
		var active: bool = val > 0

		var x: float = margin_x + float(i) * (pill_w + gap)
		var rect := Rect2(Vector2(x, y), Vector2(pill_w, pill_h))
		_status_rects[key] = rect
		if pop > 0.01:
			var g: float = sin(pop * PI) * 3.5
			rect = rect.grow(g)

		if active:
			UiThemeV2.draw_rounded_box(self, Rect2(rect.position + Vector2(0.0, 2.0), rect.size), Color(col.r, col.g, col.b, 0.22), Color(0, 0, 0, 0), 12.0, 0.0)
			UiThemeV2.draw_rounded_box(self, rect, Color(1.0, 0.985, 0.950, 0.98), col, 12.0, 2.2)
		else:
			UiThemeV2.draw_soft_pill(self, rect, Color(0.965, 0.922, 0.860, 0.78), Color(0.76, 0.64, 0.52, 0.36), 12.0, false)

		var icon_center := Vector2(rect.position.x + 19.0, rect.position.y + rect.size.y * 0.5)
		UiThemeV2.draw_status_icon(self, key, icon_center, 10.5)

		var short_name: String = UiThemeV2.get_status_short_name(key)
		var name_col: Color = UiThemeV2.COCOA_DARK if active else UiThemeV2.COCOA_SOFT
		draw_string(
			f_bold,
			Vector2(rect.position.x + 33.0, rect.position.y + 17.5),
			short_name,
			HORIZONTAL_ALIGNMENT_LEFT,
			pill_w - 36.0,
			12,
			name_col
		)
		var val_col: Color = col.darkened(0.12) if active else UiThemeV2.COCOA_SOFT
		draw_string(
			f_bold,
			Vector2(rect.position.x + 33.0, rect.position.y + 35.5),
			"%d" % val,
			HORIZONTAL_ALIGNMENT_LEFT,
			pill_w - 36.0,
			16,
			val_col
		)


func _draw_bottom_ticker(w: float, h: float) -> void:
	var f_reg: Font = UiThemeV2.get_font_regular()
	var f_bold: Font = UiThemeV2.get_font_bold()
	var bar_h: float = 30.0
	var bar_rect := Rect2(Vector2(14.0, h - bar_h - 8.0), Vector2(w - 28.0, bar_h))
	if active_bounty != null and not battle_active:
		var rew_lbl: String = "奖调味瓶" if active_bounty.reward_kind == "garnish" else ("奖+%d金" % active_bounty.reward_gold)
		var b_txt: String = "【悬赏·%s】%s（%s）" % [active_bounty.title, active_bounty.desc, rew_lbl]
		UiThemeV2.draw_rounded_box(self, bar_rect, Color(0.38, 0.21, 0.08, 0.92), UiThemeV2.COL_CRIT_GOLD, 10.0, 1.8)
		draw_string(
			f_bold,
			Vector2(bar_rect.position.x + 12.0, bar_rect.position.y + 20.5),
			b_txt,
			HORIZONTAL_ALIGNMENT_CENTER,
			bar_rect.size.x - 24.0,
			13,
			UiThemeV2.COL_CRIT_GOLD
		)
		return
	UiThemeV2.draw_rounded_box(self, bar_rect, Color(0.32, 0.20, 0.14, 0.86), UiThemeV2.WOOD_MID, 10.0, 1.5)
	draw_string(
		f_reg,
		Vector2(bar_rect.position.x + 12.0, bar_rect.position.y + 20.5),
		_ticker_text,
		HORIZONTAL_ALIGNMENT_CENTER,
		bar_rect.size.x - 24.0,
		14,
		UiThemeV2.CREAM_BG
	)


# --- Top Unclipped VFX Layer Rendering ---

func _draw_vfx_overlay() -> void:
	if _vfx_layer == null:
		return
	var f_bold: Font = UiThemeV2.get_font_bold()

	# 1. Shockwave Impact Rings
	for rg: Dictionary in _rings:
		var t: float = clampf(float(rg["t"]), 0.0, 1.0)
		var col: Color = rg["color"] as Color
		var r: float = lerpf(float(rg["r0"]), float(rg["r1"]), 1.0 - pow(1.0 - t, 2.0))
		var alpha: float = (1.0 - t) * 0.90
		_vfx_layer.draw_arc(rg["pos"] as Vector2, r, 0.0, TAU, 28, Color(col.r, col.g, col.b, alpha), maxf(1.5, 5.0 * (1.0 - t)), true)

	# 2. Food & Enemy Parabolic Projectiles with Glowing Comet Trails
	for p: Dictionary in _projectiles:
		var trail: Array = p["trail"] as Array
		var col: Color = p["color"] as Color
		var is_crit: bool = bool(p["is_crit"])
		var is_enemy: bool = bool(p["is_enemy"])

		# Tapered glowing trail segments
		for k: int in range(1, trail.size()):
			var frac: float = float(k) / float(trail.size())
			var p0: Vector2 = trail[k - 1] as Vector2
			var p1: Vector2 = trail[k] as Vector2
			var tw: float = (13.0 if is_crit else 9.0) * frac
			_vfx_layer.draw_line(p0, p1, Color(col.r, col.g, col.b, frac * 0.65), tw, true)
			_vfx_layer.draw_line(p0, p1, Color(1.0, 0.97, 0.86, frac * 0.72), tw * 0.42, true)

		var head: Vector2 = trail[trail.size() - 1] as Vector2 if not trail.is_empty() else (p["start"] as Vector2)
		var rad: float = float(p["radius"])

		if is_enemy:
			_vfx_layer.draw_circle(head, rad + 4.0, Color(col.r, col.g, col.b, 0.35))
			UiThemeV2.draw_star(_vfx_layer, head, rad, col, UiThemeV2.COCOA_DARK, true, 2.0)
		else:
			# Glowing orb backing + rotating mini hand-drawn dish sprite!
			_vfx_layer.draw_circle(head, rad + 5.0, Color(col.r, col.g, col.b, 0.36 if is_crit else 0.24))
			_vfx_layer.draw_circle(head, rad * 0.86, Color(1.0, 0.98, 0.90, 0.92))
			var tex: Texture2D = p["tex"] as Texture2D
			if tex != null:
				var sz: float = rad * 1.95
				_vfx_layer.draw_set_transform(head, float(p["rot"]), Vector2.ONE)
				_vfx_layer.draw_texture_rect(tex, Rect2(Vector2(-sz * 0.5, -sz * 0.5), Vector2(sz, sz)), false, Color.WHITE)
				_vfx_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				_vfx_layer.draw_circle(head, rad * 0.65, col)

	# 3. Impact Particles (confetti / cream droplets / sparkles)
	for pt: Dictionary in _particles:
		var life_ratio: float = clampf(float(pt["life"]) / maxf(0.05, float(pt["max_life"])), 0.0, 1.0)
		var col: Color = pt["color"] as Color
		var draw_col := Color(col.r, col.g, col.b, life_ratio)
		var sz: float = float(pt["size"]) * (0.45 + 0.55 * life_ratio)
		if bool(pt["is_star"]):
			UiThemeV2.draw_sparkle(_vfx_layer, pt["pos"] as Vector2, sz * 1.35, draw_col)
		else:
			_vfx_layer.draw_circle(pt["pos"] as Vector2, sz, draw_col)

	# 4. Floating Damage & Crit Numbers
	for fl: Dictionary in _floaters:
		var life_ratio: float = clampf(float(fl["life"]) / maxf(0.05, float(fl["max_life"])), 0.0, 1.0)
		var alpha: float = clampf(life_ratio * 2.0, 0.0, 1.0)
		var is_big: bool = bool(fl["is_big"])
		var pop: float = 1.0 + maxf(0.0, (life_ratio - 0.72) / 0.28) * (0.35 if is_big else 0.18)
		var col: Color = fl["color"] as Color
		var fill_c := Color(col.r, col.g, col.b, alpha)
		var out_c := Color(UiThemeV2.COL_CRIT_RED.r, UiThemeV2.COL_CRIT_RED.g, UiThemeV2.COL_CRIT_RED.b, alpha) if is_big else Color(UiThemeV2.COCOA_DARK.r, UiThemeV2.COCOA_DARK.g, UiThemeV2.COCOA_DARK.b, alpha)
		var fsize: int = maxi(14, int(roundf(float(int(fl["font_size"])) * pop)))
		var pos: Vector2 = fl["pos"] as Vector2
		var f_num: Font = UiThemeV2.get_font_display() if is_big else f_bold
		UiThemeV2.draw_outlined_text(
			_vfx_layer, f_num,
			Vector2(pos.x - 110.0, pos.y),
			str(fl["text"]),
			HORIZONTAL_ALIGNMENT_CENTER, 220.0, fsize,
			fill_c, out_c, 6 if is_big else 4
		)

	# 4b. Customer 3-Stage Emotion Visual Feedback (0-40% Picky / 40-80% Eager / 80%+ Blissful!)
	_draw_customer_emotion_overlay()

	# 4c. Chef Ultimate Manga Speed-Line Cut-in Banner (0.68s cinematic impact!)
	if _ult_cutin_timer > 0.0:
		_draw_ult_cutin_overlay()

	# 5. Center Event Banner (Battle Start / Frenzy / Victory / Defeat)
	if _banner_timer > 0.0 and not _banner_text.is_empty():
		var alpha: float = clampf(_banner_timer * 2.2, 0.0, 1.0)
		var bw: float = minf(size.x - 64.0, 440.0)
		var bh: float = 52.0
		var b_rect := Rect2(Vector2((size.x - bw) * 0.5, size.y * 0.165), Vector2(bw, bh))
		UiThemeV2.draw_rounded_box(
			_vfx_layer, b_rect,
			Color(0.24, 0.13, 0.09, 0.90 * alpha),
			Color(_banner_col.r, _banner_col.g, _banner_col.b, alpha),
			16.0, 3.0
		)
		UiThemeV2.draw_outlined_text(
			_vfx_layer, f_bold,
			Vector2(b_rect.position.x, b_rect.position.y + 34.0),
			_banner_text, HORIZONTAL_ALIGNMENT_CENTER, b_rect.size.x, 22,
			Color(_banner_col.r, _banner_col.g, _banner_col.b, alpha),
			Color(0.18, 0.09, 0.06, alpha), 4
		)


func _draw_customer_emotion_overlay() -> void:
	if _vfx_layer == null or (not battle_active and _disp_hunger <= 0.5):
		return
	var h_ratio: float = clampf(_disp_hunger / maxf(1.0, _customer_target), 0.0, 1.0)
	var anchor: Vector2 = _get_customer_anchor_local() + _shake_offset
	var f_bold: Font = UiThemeV2.get_font_bold()

	if h_ratio < 0.40:
		# Stage 1 (0-40%): Picky cool sigh puff & "?" mood bubble
		var bob: float = sin(_anim_time * 3.8) * 3.5
		var bp: Vector2 = anchor + Vector2(46.0, -56.0 + bob)
		var br := Rect2(bp - Vector2(14.0, 14.0), Vector2(28.0, 26.0))
		UiThemeV2.draw_rounded_box(_vfx_layer, br, Color(0.88, 0.96, 1.0, 0.90), UiThemeV2.COL_STATUS_CHILL, 11.0, 1.8)
		_vfx_layer.draw_string(f_bold, Vector2(br.position.x, br.position.y + 19.0), "?", HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 16, UiThemeV2.COL_STATUS_CHILL.darkened(0.25))
	elif h_ratio < 0.80:
		# Stage 2 (40-80%): Delighted cheek blush + sparkling anticipation stars
		_vfx_layer.draw_circle(anchor + Vector2(-24.0, -2.0), 11.0, Color(1.0, 0.58, 0.66, 0.28))
		_vfx_layer.draw_circle(anchor + Vector2(24.0, -2.0), 11.0, Color(1.0, 0.58, 0.66, 0.28))
		for k: int in range(2):
			var ph: float = fmod(_anim_time * 1.4 + float(k) * 0.5, 1.0)
			var sp: Vector2 = anchor + Vector2(42.0 - float(k) * 86.0, -34.0 - ph * 26.0)
			var sa: float = sin(ph * PI)
			UiThemeV2.draw_sparkle(_vfx_layer, sp, 7.5 + sa * 3.0, Color(1.0, 0.86, 0.24, 0.90 * sa))
	else:
		# Stage 3 (80%+): Blissful melt glow + floating pink hearts!
		var glow_p: float = 0.65 + 0.35 * sin(_anim_time * 6.0)
		_vfx_layer.draw_circle(anchor + Vector2(0.0, -6.0), 68.0, Color(1.0, 0.66, 0.78, 0.16 * glow_p))
		_vfx_layer.draw_circle(anchor + Vector2(-24.0, -2.0), 13.0, Color(1.0, 0.48, 0.60, 0.38))
		_vfx_layer.draw_circle(anchor + Vector2(24.0, -2.0), 13.0, Color(1.0, 0.48, 0.60, 0.38))
		for k: int in range(3):
			var ph: float = fmod(_anim_time * 1.25 + float(k) * 0.33, 1.0)
			var hx: float = anchor.x + (float(k - 1) * 34.0) + sin(_anim_time * 4.0 + float(k) * 2.1) * 8.0
			var hy: float = anchor.y - 34.0 - ph * 44.0
			var ha: float = sin(ph * PI)
			UiThemeV2.draw_heart(_vfx_layer, Vector2(hx, hy), 13.0 + ha * 4.0, Color(0.98, 0.36, 0.54, ha), Color(0.294, 0.180, 0.125, ha * 0.85), true)


func _draw_ult_cutin_overlay() -> void:
	if _vfx_layer == null:
		return
	var w: float = maxf(360.0, size.x)
	var h: float = maxf(240.0, size.y)
	var progress: float = 1.0 - clampf(_ult_cutin_timer / maxf(0.05, _ult_cutin_duration), 0.0, 1.0)
	var alpha: float = 1.0
	if progress < 0.16:
		alpha = progress / 0.16
	elif progress > 0.76:
		alpha = (1.0 - progress) / 0.24
	alpha = clampf(alpha, 0.0, 1.0)

	# Full-width dramatic manga ribbon across center of arena
	var band_h: float = 96.0 * (0.75 + 0.25 * minf(1.0, progress * 5.0))
	var cy: float = h * 0.40
	var skew: float = 16.0
	var ribbon := PackedVector2Array([
		Vector2(0.0, cy - band_h * 0.5 + skew),
		Vector2(w, cy - band_h * 0.5 - skew),
		Vector2(w, cy + band_h * 0.5 - skew),
		Vector2(0.0, cy + band_h * 0.5 + skew),
	])
	var dark_bg := Color(0.20, 0.10, 0.07, 0.90 * alpha)
	var accent: Color = _ult_cutin_col
	_vfx_layer.draw_colored_polygon(ribbon, dark_bg)
	_vfx_layer.draw_line(ribbon[0], ribbon[1], Color(accent.r, accent.g, accent.b, alpha), 4.0, true)
	_vfx_layer.draw_line(ribbon[3], ribbon[2], Color(1.0, 0.88, 0.36, alpha), 4.0, true)

	# Animated manga speed lines streaking horizontally
	for li: int in range(10):
		var frac: float = (float(li) + 0.5) / 10.0
		var ly: float = (cy - band_h * 0.44) + frac * band_h * 0.88
		var spd_x: float = fmod(progress * 960.0 + float(li) * 137.0, w + 260.0) - 180.0
		var seg_len: float = 90.0 + float(li % 3) * 55.0
		var lc := Color(1.0, 0.92, 0.65, (0.22 + 0.18 * float(li % 2)) * alpha)
		_vfx_layer.draw_line(Vector2(spd_x, ly + 4.0), Vector2(spd_x + seg_len, ly - 4.0), lc, 2.2, true)

	# Chef portrait rushing in from left with crisp ease-out
	var slide_t: float = 1.0 - pow(1.0 - minf(1.0, progress * 3.4), 3.0)
	var p_cx: float = lerpf(-70.0, w * 0.24, slide_t)
	var p_cy: float = cy + 2.0
	var p_tex: Texture2D = UiThemeV2.load_chef_portrait(_ult_cutin_chef_id)
	if p_tex != null:
		_vfx_layer.draw_circle(Vector2(p_cx, p_cy), 54.0, Color(accent.r, accent.g, accent.b, 0.34 * alpha))
		var psz: float = 112.0
		_vfx_layer.draw_texture_rect(p_tex, Rect2(Vector2(p_cx - psz * 0.5, p_cy - psz * 0.54), Vector2(psz, psz)), false, Color(1.0, 1.0, 1.0, alpha))

	# Bold Display Font Ultimate Name sweeping in from right
	var txt_x: float = lerpf(w * 0.60, w * 0.33, slide_t)
	var f_disp: Font = UiThemeV2.get_font_display()
	var f_bold: Font = UiThemeV2.get_font_bold()
	_vfx_layer.draw_string(f_bold, Vector2(txt_x + 4.0, cy - 20.0), "主厨必杀技 · CHEF ULTIMATE", HORIZONTAL_ALIGNMENT_LEFT, w * 0.62, 13, Color(1.0, 0.88, 0.45, alpha))
	UiThemeV2.draw_outlined_text(
		_vfx_layer, f_disp,
		Vector2(txt_x, cy + 24.0),
		_ult_cutin_title,
		HORIZONTAL_ALIGNMENT_LEFT, w * 0.64, 42,
		Color(1.0, 0.94, 0.72, alpha),
		Color(accent.r * 0.45, accent.g * 0.20, accent.b * 0.15, alpha),
		7
	)
