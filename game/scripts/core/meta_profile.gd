class_name MetaProfile
extends RefCounted

const DEFAULT_SAVE_PATH: String = "user://meta_profile_v2.json"
const PROFILE_VERSION: int = 3
const CURRENT_APP_VERSION: String = "2.0.0"
const MAX_TALENT_LEVEL: int = 5

const TALENT_COSTS: Array[int] = [1, 2, 3, 5, 8]
const TALENT_ORDER: Array[String] = [
	"starter_gold",
	"stamina_boost",
	"crit_mastery",
	"shop_discount",
]

var save_path: String = DEFAULT_SAVE_PATH

var chef_stars: int = 0
var total_stars_earned: int = 0
var selected_chef_id: String = "bobo"
var highest_ascension_unlocked: int = 0
var selected_ascension: int = 0
var tutorial_completed: bool = false
var last_seen_version: String = ""
var auto_ult_enabled: bool = false

var talent_levels: Dictionary = {
	"starter_gold": 0,
	"stamina_boost": 0,
	"crit_mastery": 0,
	"shop_discount": 0,
}

var unlocked_dishes: Array[String] = []
var unlocked_fusions: Array[String] = []

var best_stage: int = 0
var best_combo: int = 0
var total_runs: int = 0
var total_victories: int = 0
var total_fusions_forged: int = 0
var chef_clears: Dictionary = {
	"bobo": 0,
	"lulu": 0,
	"afu": 0,
	"ajiao": 0,
}
var chef_max_ascension: Dictionary = {
	"bobo": -1,
	"lulu": -1,
	"afu": -1,
	"ajiao": -1,
}

var active_run: Dictionary = {}


func _init(p_save_path: String = DEFAULT_SAVE_PATH) -> void:
	save_path = p_save_path
	_ensure_defaults()


func _ensure_defaults() -> void:
	for tid: String in TALENT_ORDER:
		var lv: int = clampi(int(talent_levels.get(tid, 0)), 0, MAX_TALENT_LEVEL)
		talent_levels[tid] = lv
	for cid: String in ["bobo", "lulu", "afu", "ajiao"]:
		chef_clears[cid] = maxi(0, int(chef_clears.get(cid, 0)))
		if not chef_max_ascension.has(cid):
			chef_max_ascension[cid] = 0 if int(chef_clears[cid]) > 0 else -1
	if selected_chef_id.is_empty():
		selected_chef_id = "bobo"
	highest_ascension_unlocked = clampi(highest_ascension_unlocked, 0, V2Types.MAX_ASCENSION)
	selected_ascension = clampi(selected_ascension, 0, highest_ascension_unlocked)


# --- Talent Catalog & Upgrades ---

static func get_talent_defs() -> Array[Dictionary]:
	return [
		{
			"id": "starter_gold",
			"name": "备用零钱罐",
			"subtitle": "初始金币强化",
			"accent": "fortune",
			"max_level": MAX_TALENT_LEVEL,
			"costs": TALENT_COSTS.duplicate(),
			"desc": "每级使每局开局初始金币 +2，更快买下核心料理与格子袋。",
		},
		{
			"id": "stamina_boost",
			"name": "旺火灶台",
			"subtitle": "火候上限与回复",
			"accent": "bakery",
			"max_level": MAX_TALENT_LEVEL,
			"costs": TALENT_COSTS.duplicate(),
			"desc": "每级火候上限 +0.4 且火候回复 +0.10/秒，高频连射更顺手。",
		},
		{
			"id": "crit_mastery",
			"name": "星厨刀工",
			"subtitle": "开战幸运暴击",
			"accent": "spice",
			"max_level": MAX_TALENT_LEVEL,
			"costs": TALENT_COSTS.duplicate(),
			"desc": "每级开战自带 +1 层幸运（+5% 暴击率），轻松炸出暴击大字。",
		},
		{
			"id": "shop_discount",
			"name": "熟客折扣券",
			"subtitle": "半价特惠与刷新减费",
			"accent": "dessert",
			"max_level": MAX_TALENT_LEVEL,
			"costs": TALENT_COSTS.duplicate(),
			"desc": "每级商店半价特惠出现率 +6%；达到 3 级起刷新费用永久 -1 金！",
		},
	]


static func get_talent_def(talent_id: String) -> Dictionary:
	for d: Dictionary in get_talent_defs():
		if str(d.get("id", "")) == talent_id:
			return d
	return {}


static func format_talent_effect(talent_id: String, level: int) -> String:
	var lv: int = clampi(level, 0, MAX_TALENT_LEVEL)
	match talent_id:
		"starter_gold":
			return "开局金币 +%d" % (lv * 2)
		"stamina_boost":
			return "火候上限 +%.1f · 回复 +%.2f/秒" % [float(lv) * 0.4, float(lv) * 0.10]
		"crit_mastery":
			return "开战自带 +%d 幸运 (+%d%% 暴击)" % [lv, lv * 5]
		"shop_discount":
			var sale_pct: int = lv * 6
			var reroll_txt: String = " · 刷新 -1 金" if lv >= 3 else ""
			return "半价率 +%d%%%s" % [sale_pct, reroll_txt]
		_:
			return ""


func get_talent_level(talent_id: String) -> int:
	return clampi(int(talent_levels.get(talent_id, 0)), 0, MAX_TALENT_LEVEL)


func get_talent_upgrade_cost(talent_id: String) -> int:
	var lv: int = get_talent_level(talent_id)
	if lv >= MAX_TALENT_LEVEL or lv >= TALENT_COSTS.size():
		return -1
	return TALENT_COSTS[lv]


func can_upgrade_talent(talent_id: String) -> bool:
	if not TALENT_ORDER.has(talent_id):
		return false
	var cost: int = get_talent_upgrade_cost(talent_id)
	return cost > 0 and chef_stars >= cost


func upgrade_talent(talent_id: String, persist: bool = true) -> bool:
	if not can_upgrade_talent(talent_id):
		return false
	var cost: int = get_talent_upgrade_cost(talent_id)
	chef_stars -= cost
	talent_levels[talent_id] = get_talent_level(talent_id) + 1
	if persist:
		save_profile()
	return true


func get_total_talent_levels() -> int:
	var sum: int = 0
	for tid: String in TALENT_ORDER:
		sum += get_talent_level(tid)
	return sum


func get_max_total_talent_levels() -> int:
	return TALENT_ORDER.size() * MAX_TALENT_LEVEL


func get_active_bonuses() -> Dictionary:
	var gold_lv: int = get_talent_level("starter_gold")
	var stam_lv: int = get_talent_level("stamina_boost")
	var crit_lv: int = get_talent_level("crit_mastery")
	var disc_lv: int = get_talent_level("shop_discount")
	return {
		"bonus_gold": gold_lv * 2,
		"stamina_max_bonus": float(stam_lv) * 0.4,
		"stamina_regen_bonus": float(stam_lv) * 0.10,
		"start_luck_bonus": crit_lv,
		"sale_chance_bonus": float(disc_lv) * 0.06,
		"reroll_discount": 1 if disc_lv >= 3 else 0,
	}


func get_active_bonus_summary() -> String:
	var b: Dictionary = get_active_bonuses()
	var parts: Array[String] = []
	var bg: int = int(b.get("bonus_gold", 0))
	var sm: float = float(b.get("stamina_max_bonus", 0.0))
	var lk: int = int(b.get("start_luck_bonus", 0))
	var sc: float = float(b.get("sale_chance_bonus", 0.0))
	var rd: int = int(b.get("reroll_discount", 0))
	if bg > 0:
		parts.append("金币+%d" % bg)
	if sm > 0.01:
		parts.append("火候+%.1f" % sm)
	if lk > 0:
		parts.append("暴击+%d%%" % (lk * 5))
	if sc > 0.001:
		parts.append("半价+%d%%" % int(roundf(sc * 100.0)))
	if rd > 0:
		parts.append("刷新-%d金" % rd)
	if parts.is_empty():
		return "尚未点亮天赋（参与营业即可获得厨神星！）"
	return "当前全局加成：" + " · ".join(parts)


# --- Chef Selection & Codex Unlock Tracking ---

func set_selected_chef(chef_id: String, persist: bool = true) -> void:
	if chef_id.is_empty():
		return
	selected_chef_id = chef_id
	if not chef_clears.has(chef_id):
		chef_clears[chef_id] = 0
	if not chef_max_ascension.has(chef_id):
		chef_max_ascension[chef_id] = -1
	if persist:
		save_profile()


func set_selected_ascension(level: int, persist: bool = true) -> void:
	selected_ascension = clampi(level, 0, highest_ascension_unlocked)
	if persist:
		save_profile()


func set_auto_ult_enabled(enabled: bool, persist: bool = true) -> void:
	auto_ult_enabled = enabled
	if persist:
		save_profile()


func mark_tutorial_completed(persist: bool = true) -> void:
	tutorial_completed = true
	if persist:
		save_profile()


func mark_version_seen(ver: String = CURRENT_APP_VERSION, persist: bool = true) -> void:
	last_seen_version = ver
	if persist:
		save_profile()


func should_show_tutorial() -> bool:
	return (not tutorial_completed) and total_runs == 0 and not has_active_run()


func should_show_update_notes() -> bool:
	return last_seen_version != CURRENT_APP_VERSION


func get_chef_clears(chef_id: String) -> int:
	return maxi(0, int(chef_clears.get(chef_id, 0)))


func get_chef_max_ascension(chef_id: String) -> int:
	return int(chef_max_ascension.get(chef_id, -1))


func unlock_dish(dish_id: String) -> bool:
	if dish_id.is_empty():
		return false
	if unlocked_dishes.has(dish_id):
		return false
	unlocked_dishes.append(dish_id)
	return true


func unlock_fusion(result_dish_id: String) -> bool:
	if result_dish_id.is_empty():
		return false
	var changed: bool = false
	if not unlocked_fusions.has(result_dish_id):
		unlocked_fusions.append(result_dish_id)
		changed = true
	if unlock_dish(result_dish_id):
		changed = true
	return changed


func is_dish_unlocked(dish_id: String) -> bool:
	return unlocked_dishes.has(dish_id)


func is_fusion_unlocked(result_dish_id: String) -> bool:
	return unlocked_fusions.has(result_dish_id)


func sync_discoveries_from_run(run_state: RunStateV2) -> bool:
	if run_state == null:
		return false
	var changed: bool = false
	if run_state.grid != null:
		for inst: V2Types.DishInstance in run_state.grid.get_all_items():
			if unlock_dish(inst.dish_id):
				changed = true
			if run_state.catalog != null:
				var def: V2Types.DishDef = run_state.catalog.get_dish(inst.dish_id)
				if def != null and def.is_fusion:
					if unlock_fusion(def.id):
						changed = true
	for df: String in run_state.discovered_fusions:
		if unlock_fusion(df):
			changed = true
	if run_state.highest_combo > best_combo:
		best_combo = run_state.highest_combo
		changed = true
	var cleared_best: int = run_state.highest_cleared_stage
	if cleared_best > best_stage:
		best_stage = cleared_best
		changed = true
	return changed


# --- Chef Star Settlement (Anti-Double-Claim) ---

func calculate_run_stars(run_state: RunStateV2) -> Dictionary:
	if run_state == null:
		return {
			"total": 0,
			"delta": 0,
			"stage_stars": 0,
			"fusion_stars": 0,
			"clear_stars": 0,
			"endless_stars": 0,
			"ascension_bonus": 0,
		}
	var stage_stars: int = maxi(1, run_state.battles_won)
	var fusion_stars: int = mini(8, run_state.total_fusions)
	var cleared_story: bool = (run_state.phase == RunStateV2.Phase.VICTORY) or run_state.endless_mode
	var clear_stars: int = 6 if cleared_story else 0
	var endless_wins: int = maxi(0, run_state.battles_won - V2Types.MAX_STORY_STAGE)
	var endless_stars: int = endless_wins * 2
	var base_total: int = stage_stars + fusion_stars + clear_stars + endless_stars
	var asc_def: Dictionary = ItemCatalog.get_ascension_def(run_state.ascension_level)
	var star_mult: float = maxf(1.0, float(asc_def.get("star_mult", 1.0)))
	var total: int = int(roundf(float(base_total) * star_mult))
	var asc_bonus: int = maxi(0, total - base_total)
	var already_claimed: int = maxi(0, run_state.stars_settled_total)
	var delta: int = maxi(0, total - already_claimed)
	return {
		"total": total,
		"delta": delta,
		"stage_stars": stage_stars,
		"fusion_stars": fusion_stars,
		"clear_stars": clear_stars,
		"endless_stars": endless_stars,
		"ascension_bonus": asc_bonus,
	}


func record_run_settlement(run_state: RunStateV2, is_victory_milestone: bool, is_final_end: bool, persist: bool = true) -> Dictionary:
	if run_state == null:
		return calculate_run_stars(null)
	sync_discoveries_from_run(run_state)
	var breakdown: Dictionary = calculate_run_stars(run_state)
	var delta: int = int(breakdown.get("delta", 0))
	if delta > 0:
		chef_stars += delta
		total_stars_earned += delta
		run_state.stars_settled_total += delta

	# Incremental fusion counter so Endless Mode fusions are never lost!
	var new_fusions: int = maxi(0, run_state.total_fusions - run_state.fusions_recorded_count)
	if new_fusions > 0:
		total_fusions_forged += new_fusions
		run_state.fusions_recorded_count += new_fusions

	var unlocked_next_asc: int = -1
	if is_victory_milestone and not run_state.victory_recorded:
		run_state.victory_recorded = true
		total_victories += 1
		chef_clears[run_state.chef_id] = get_chef_clears(run_state.chef_id) + 1
		var prev_max_a: int = get_chef_max_ascension(run_state.chef_id)
		chef_max_ascension[run_state.chef_id] = maxi(prev_max_a, run_state.ascension_level)
		if run_state.ascension_level >= highest_ascension_unlocked and highest_ascension_unlocked < V2Types.MAX_ASCENSION:
			highest_ascension_unlocked = mini(V2Types.MAX_ASCENSION, run_state.ascension_level + 1)
			unlocked_next_asc = highest_ascension_unlocked
		best_stage = maxi(best_stage, V2Types.MAX_STORY_STAGE)
	breakdown["unlocked_ascension"] = unlocked_next_asc

	if is_final_end:
		if not run_state.run_recorded:
			run_state.run_recorded = true
			total_runs += 1
		active_run = {}
	elif is_victory_milestone:
		if not run_state.run_recorded:
			run_state.run_recorded = true
			total_runs += 1
		# Clear pre-Stage-10 checkpoint immediately so force-quitting on the Victory modal cannot re-farm Stage 10 stars
		active_run = {}

	if persist:
		save_profile()
	return breakdown


# --- Mid-Run Resume Save ---

func has_active_run() -> bool:
	if active_run.is_empty():
		return false
	var ph: int = int(active_run.get("phase", RunStateV2.Phase.GAME_OVER))
	if ph == RunStateV2.Phase.GAME_OVER or ph == RunStateV2.Phase.VICTORY:
		return false
	var h: int = int(active_run.get("hearts", 0))
	return h > 0


func get_active_run_summary() -> Dictionary:
	if not has_active_run():
		return {}
	return {
		"chef_id": str(active_run.get("chef_id", "bobo")),
		"stage": maxi(1, int(active_run.get("stage", 1))),
		"ascension_level": clampi(int(active_run.get("ascension_level", 0)), 0, V2Types.MAX_ASCENSION),
		"hearts": maxi(0, int(active_run.get("hearts", V2Types.MAX_HEARTS))),
		"max_hearts": maxi(1, int(active_run.get("max_hearts", V2Types.MAX_HEARTS))),
		"gold": maxi(0, int(active_run.get("gold", 0))),
		"endless_mode": bool(active_run.get("endless_mode", false)),
		"phase": int(active_run.get("phase", RunStateV2.Phase.PREP)),
	}


func save_active_run(run_state: RunStateV2, persist: bool = true) -> void:
	if run_state == null:
		return
	sync_discoveries_from_run(run_state)
	if run_state.phase == RunStateV2.Phase.GAME_OVER or run_state.phase == RunStateV2.Phase.VICTORY:
		active_run = {}
	else:
		active_run = run_state.to_dict()
	if persist:
		save_profile()


func clear_active_run(persist: bool = true) -> void:
	active_run = {}
	if persist:
		save_profile()


func restore_active_run(target_run: RunStateV2) -> bool:
	if target_run == null or not has_active_run():
		return false
	return target_run.from_dict(active_run)


# --- JSON File Persistence (Atomic Write + .bak Recovery + Version Migration) ---

func to_dict() -> Dictionary:
	return {
		"version": PROFILE_VERSION,
		"chef_stars": chef_stars,
		"total_stars_earned": total_stars_earned,
		"selected_chef_id": selected_chef_id,
		"highest_ascension_unlocked": highest_ascension_unlocked,
		"selected_ascension": selected_ascension,
		"tutorial_completed": tutorial_completed,
		"last_seen_version": last_seen_version,
		"auto_ult_enabled": auto_ult_enabled,
		"talent_levels": talent_levels.duplicate(true),
		"unlocked_dishes": unlocked_dishes.duplicate(),
		"unlocked_fusions": unlocked_fusions.duplicate(),
		"best_stage": best_stage,
		"best_combo": best_combo,
		"total_runs": total_runs,
		"total_victories": total_victories,
		"total_fusions_forged": total_fusions_forged,
		"chef_clears": chef_clears.duplicate(true),
		"chef_max_ascension": chef_max_ascension.duplicate(true),
		"active_run": active_run.duplicate(true),
	}


func _migrate_profile_dict(d: Dictionary) -> Dictionary:
	var out: Dictionary = d.duplicate(true)
	var ver: int = int(out.get("version", 1))
	if ver < 2:
		# Seamless upgrade from TapTap v1.0.0 save:
		# Existing players skip first-run tutorial & auto-unlock 1★ if already cleared story
		var runs_old: int = int(out.get("total_runs", 0))
		var vics_old: int = int(out.get("total_victories", 0))
		var raw_ar: Variant = out.get("active_run", {})
		var has_ar: bool = (raw_ar is Dictionary and not (raw_ar as Dictionary).is_empty())
		if not out.has("tutorial_completed"):
			out["tutorial_completed"] = (runs_old > 0 or has_ar)
		if not out.has("highest_ascension_unlocked"):
			out["highest_ascension_unlocked"] = 1 if vics_old > 0 else 0
		if not out.has("selected_ascension"):
			out["selected_ascension"] = 0
		if not out.has("auto_ult_enabled"):
			out["auto_ult_enabled"] = false
		if not out.has("last_seen_version"):
			out["last_seen_version"] = "1.0.0"
		out["version"] = 2
	if ver < 3:
		# Seamless upgrade from v1.1.0/v1.2.0 save to v2.0.0: register 4th chef Ajiao cleanly
		var raw_c: Variant = out.get("chef_clears", {})
		var c_dict: Dictionary = (raw_c as Dictionary).duplicate(true) if raw_c is Dictionary else {}
		if not c_dict.has("ajiao"):
			c_dict["ajiao"] = 0
		out["chef_clears"] = c_dict
		var raw_m: Variant = out.get("chef_max_ascension", {})
		var m_dict: Dictionary = (raw_m as Dictionary).duplicate(true) if raw_m is Dictionary else {}
		if not m_dict.has("ajiao"):
			m_dict["ajiao"] = -1
		out["chef_max_ascension"] = m_dict
		out["version"] = 3
	return out


func from_dict(d: Dictionary) -> bool:
	if d.is_empty():
		return false
	var m: Dictionary = _migrate_profile_dict(d)
	chef_stars = maxi(0, int(m.get("chef_stars", 0)))
	total_stars_earned = maxi(chef_stars, int(m.get("total_stars_earned", chef_stars)))
	selected_chef_id = str(m.get("selected_chef_id", "bobo"))
	highest_ascension_unlocked = clampi(int(m.get("highest_ascension_unlocked", 0)), 0, V2Types.MAX_ASCENSION)
	selected_ascension = clampi(int(m.get("selected_ascension", 0)), 0, highest_ascension_unlocked)
	tutorial_completed = bool(m.get("tutorial_completed", false))
	last_seen_version = str(m.get("last_seen_version", ""))
	auto_ult_enabled = bool(m.get("auto_ult_enabled", false))

	talent_levels = {}
	var raw_talents: Variant = m.get("talent_levels", {})
	if raw_talents is Dictionary:
		var td: Dictionary = raw_talents as Dictionary
		for tid: String in TALENT_ORDER:
			talent_levels[tid] = clampi(int(td.get(tid, 0)), 0, MAX_TALENT_LEVEL)

	unlocked_dishes.clear()
	var raw_dishes: Variant = m.get("unlocked_dishes", [])
	if raw_dishes is Array:
		for dv: Variant in (raw_dishes as Array):
			var sid: String = str(dv)
			if not sid.is_empty() and not unlocked_dishes.has(sid):
				unlocked_dishes.append(sid)

	unlocked_fusions.clear()
	var raw_fusions: Variant = m.get("unlocked_fusions", [])
	if raw_fusions is Array:
		for fv: Variant in (raw_fusions as Array):
			var fid: String = str(fv)
			if not fid.is_empty() and not unlocked_fusions.has(fid):
				unlocked_fusions.append(fid)

	best_stage = maxi(0, int(m.get("best_stage", 0)))
	best_combo = maxi(0, int(m.get("best_combo", 0)))
	total_runs = maxi(0, int(m.get("total_runs", 0)))
	total_victories = maxi(0, int(m.get("total_victories", 0)))
	total_fusions_forged = maxi(0, int(m.get("total_fusions_forged", 0)))

	chef_clears = {}
	var raw_clears: Variant = m.get("chef_clears", {})
	if raw_clears is Dictionary:
		var cd: Dictionary = raw_clears as Dictionary
		for ck_v: Variant in cd.keys():
			var ck: String = str(ck_v)
			if not ck.is_empty():
				chef_clears[ck] = maxi(0, int(cd.get(ck, 0)))

	chef_max_ascension = {}
	var raw_cmax: Variant = m.get("chef_max_ascension", {})
	if raw_cmax is Dictionary:
		var md: Dictionary = raw_cmax as Dictionary
		for mk_v: Variant in md.keys():
			var mk: String = str(mk_v)
			if not mk.is_empty():
				chef_max_ascension[mk] = clampi(int(md.get(mk, -1)), -1, V2Types.MAX_ASCENSION)

	var raw_run: Variant = m.get("active_run", {})
	if raw_run is Dictionary:
		active_run = (raw_run as Dictionary).duplicate(true)
	else:
		active_run = {}

	_ensure_defaults()
	return true


func save_profile() -> bool:
	if save_path.is_empty():
		return false
	var json_str: String = JSON.stringify(to_dict(), "\t")
	var tmp_path: String = save_path + ".tmp"
	var bak_path: String = save_path + ".bak"

	var f_tmp: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if f_tmp == null:
		# Fallback to direct write if tmp cannot be created
		var f_dir: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
		if f_dir == null:
			return false
		f_dir.store_string(json_str)
		f_dir.close()
		return true
	f_tmp.store_string(json_str)
	f_tmp.flush()
	f_tmp.close()

	var abs_save: String = ProjectSettings.globalize_path(save_path)
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_bak: String = ProjectSettings.globalize_path(bak_path)
	if FileAccess.file_exists(save_path):
		if FileAccess.file_exists(bak_path):
			DirAccess.remove_absolute(abs_bak)
		DirAccess.rename_absolute(abs_save, abs_bak)
	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_save)
	if rename_err != OK:
		var f_fallback: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
		if f_fallback == null:
			return false
		f_fallback.store_string(json_str)
		f_fallback.close()
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(abs_tmp)
	return true


func _try_load_json_file(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt: String = f.get_as_text()
	f.close()
	if txt.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func load_profile() -> bool:
	if save_path.is_empty():
		_ensure_defaults()
		return false
	var primary: Dictionary = _try_load_json_file(save_path)
	if not primary.is_empty():
		return from_dict(primary)
	# Automatic .bak disaster recovery if main save was truncated mid-write
	var backup: Dictionary = _try_load_json_file(save_path + ".bak")
	if not backup.is_empty():
		var ok: bool = from_dict(backup)
		if ok:
			save_profile()
		return ok
	_ensure_defaults()
	return false


func reset_all_progress(persist: bool = true) -> void:
	chef_stars = 0
	total_stars_earned = 0
	selected_chef_id = "bobo"
	highest_ascension_unlocked = 0
	selected_ascension = 0
	tutorial_completed = false
	auto_ult_enabled = false
	talent_levels = {
		"starter_gold": 0,
		"stamina_boost": 0,
		"crit_mastery": 0,
		"shop_discount": 0,
	}
	unlocked_dishes.clear()
	unlocked_fusions.clear()
	best_stage = 0
	best_combo = 0
	total_runs = 0
	total_victories = 0
	total_fusions_forged = 0
	chef_clears = {
		"bobo": 0,
		"lulu": 0,
		"afu": 0,
		"ajiao": 0,
	}
	chef_max_ascension = {
		"bobo": -1,
		"lulu": -1,
		"afu": -1,
		"ajiao": -1,
	}
	active_run = {}
	if persist:
		save_profile()
