class_name BattleSim
extends RefCounted

const SIM_FIXED_DT: float = 1.0 / 30.0
const SPICE_TICK_INTERVAL: float = 1.5

var grid: BagGrid
var catalog: ItemCatalog
var customer: V2Types.CustomerDef
var chef: V2Types.ChefDef
var relics: Array[String] = []
var meta_bonuses: Dictionary = {}
var battle_modifiers: Dictionary = {}
var ascension_level: int = 0
var held_gold: int = 0
var commit_growth: bool = false

var rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Live battle state
var elapsed: float = 0.0
var finished: bool = false
var won: bool = false
var frenzy_active: bool = false
var frenzy_start_sec: float = V2Types.FRENZY_START_SEC

var chef_max_hp: float = 100.0
var chef_hp: float = 100.0
var chef_shield: float = 0.0
var max_stamina: float = 6.0
var stamina: float = 4.5
var stamina_regen: float = 1.55

var customer_hunger: float = 0.0
var customer_target: float = 95.0
var customer_shield: float = 0.0
var customer_atk_timer: float = 0.0
var customer_atk_cd: float = 4.2

var heat_stacks: int = 0
var sweet_stacks: int = 0
var spice_stacks: int = 0
var luck_stacks: int = 0
var chill_stacks: int = 0

var combo_count: int = 0
var max_combo: int = 0
var total_crits: int = 0
var gold_earned: int = 0
var max_spice_reached: int = 0
var total_relays_triggered: int = 0
var active_synergies: Array[String] = []

# Chef active ultimate (1 use per battle, manual click OR persistent auto-cast toggle)
var ult_charge: float = 0.0
var ult_used: bool = false
var auto_ult_enabled: bool = false
var _bobo_free_stam_timer: float = 0.0

# Boss unique mechanics state
var boss_skills_triggered: int = 0
var boss_phase2_active: bool = false
var frozen_uids: Dictionary = {} # uid -> remaining_sec
var _boss_atk_count: int = 0
var _boss_shield_hit_counter: int = 0

# Chef passive & synergy accumulators
var _bobo_heat_accum: int = 0
var _lulu_shield_absorbed: float = 0.0
var _spice_timer: float = 0.0
var _bakery_synergy_timer: float = 0.0
var _feast_cycle: int = 0

# Per-item runtime state
var _entries: Array[Dictionary] = []
var _entry_by_uid: Dictionary = {} # uid -> Dictionary
var _stat_by_uid: Dictionary = {} # uid -> V2Types.ItemBattleStat
var _all_events: Array[V2Types.BattleEvent] = []


func start_battle(
	p_grid: BagGrid,
	p_catalog: ItemCatalog,
	p_customer: V2Types.CustomerDef,
	p_chef: V2Types.ChefDef,
	p_relics: Array[String],
	p_held_gold: int,
	p_seed: int = 1,
	p_commit_growth: bool = false,
	p_meta_bonuses: Dictionary = {},
	p_ascension: int = 0,
	p_battle_modifiers: Dictionary = {},
	p_auto_ult: bool = false
) -> void:
	grid = p_grid
	catalog = p_catalog
	customer = p_customer
	chef = p_chef
	relics = p_relics.duplicate()
	meta_bonuses = p_meta_bonuses.duplicate(true)
	battle_modifiers = p_battle_modifiers.duplicate(true)
	ascension_level = clampi(p_ascension, 0, V2Types.MAX_ASCENSION)
	held_gold = maxi(0, p_held_gold)
	commit_growth = p_commit_growth
	auto_ult_enabled = p_auto_ult
	rng.seed = maxi(1, p_seed)

	var asc_def: Dictionary = ItemCatalog.get_ascension_def(ascension_level)
	elapsed = 0.0
	finished = false
	won = false
	frenzy_active = false
	frenzy_start_sec = float(asc_def.get("frenzy_sec", V2Types.FRENZY_START_SEC))

	var stage_num: int = customer.stage if customer != null else 1
	chef_max_hp = 95.0 + float(stage_num - 1) * 12.0
	chef_hp = chef_max_hp
	chef_shield = maxf(0.0, float(battle_modifiers.get("bonus_shield", 0.0)))

	var stam_max_bonus: float = maxf(0.0, float(meta_bonuses.get("stamina_max_bonus", 0.0))) + maxf(0.0, float(battle_modifiers.get("bonus_stam_max", 0.0)))
	var stam_regen_bonus: float = maxf(0.0, float(meta_bonuses.get("stamina_regen_bonus", 0.0))) + maxf(0.0, float(battle_modifiers.get("bonus_stam_regen", 0.0)))
	var start_luck_bonus: int = maxi(0, int(meta_bonuses.get("start_luck_bonus", 0))) + maxi(0, int(battle_modifiers.get("bonus_luck", 0)))

	max_stamina = (8.0 if relics.has("stamina_spring") else 6.0) + stam_max_bonus
	stamina = max_stamina * 0.75
	stamina_regen = (2.20 if relics.has("stamina_spring") else 1.55) + stam_regen_bonus

	customer_hunger = 0.0
	customer_target = customer.target_hunger if customer != null else 95.0
	customer_shield = 0.0
	customer_atk_timer = 0.0
	customer_atk_cd = customer.attack_cd if customer != null else 4.2

	heat_stacks = maxi(0, int(battle_modifiers.get("bonus_heat", 0)))
	sweet_stacks = 0
	spice_stacks = maxi(0, int(battle_modifiers.get("bonus_enemy_spice", 0)))
	luck_stacks = (4 if relics.has("crit_feast") else 0) + start_luck_bonus
	chill_stacks = maxi(0, int(asc_def.get("start_chill", 0)))

	combo_count = 0
	max_combo = 0
	total_crits = 0
	gold_earned = 0
	max_spice_reached = spice_stacks
	total_relays_triggered = 0
	active_synergies.clear()

	ult_charge = 0.0
	ult_used = false
	_bobo_free_stam_timer = 0.0

	boss_skills_triggered = 0
	boss_phase2_active = false
	frozen_uids.clear()
	_boss_atk_count = 0
	_boss_shield_hit_counter = 0

	_bobo_heat_accum = 0
	_lulu_shield_absorbed = 0.0
	_spice_timer = 0.0
	_bakery_synergy_timer = 0.0
	_feast_cycle = 0

	_entries.clear()
	_entry_by_uid.clear()
	_stat_by_uid.clear()
	_all_events.clear()

	if relics.has("sweet_fortress"):
		chef_shield += 22.0

	_prepare_board_entries()


func _prepare_board_entries() -> void:
	if grid == null or catalog == null:
		return
	active_synergies = grid.get_active_synergy_ids()
	if active_synergies.has("course_dessert"):
		var syn_sh: float = 12.0 * (1.25 if relics.has("sweet_fortress") else 1.0)
		chef_shield += syn_sh
	var board_items: Array[V2Types.DishInstance] = grid.get_all_board_items()

	# First pass: accumulate incoming star-slot buffs for every item
	var incoming_haste: Dictionary = {} # uid -> float
	var incoming_dmg: Dictionary = {} # uid -> float
	var incoming_spice: Dictionary = {} # uid -> int
	var star_targets_cache: Dictionary = {} # uid -> Array[V2Types.DishInstance]

	for inst: V2Types.DishInstance in board_items:
		var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
		if def == null:
			continue
		var targets: Array[V2Types.DishInstance] = grid.get_star_targets(inst)
		star_targets_cache[inst.uid] = targets
		var scale: float = inst.star_scale()
		for tgt: V2Types.DishInstance in targets:
			if def.star_haste_to_neighbors > 0.0:
				incoming_haste[tgt.uid] = float(incoming_haste.get(tgt.uid, 0.0)) + def.star_haste_to_neighbors
			if def.star_dmg_to_neighbors > 0.0:
				incoming_dmg[tgt.uid] = float(incoming_dmg.get(tgt.uid, 0.0)) + def.star_dmg_to_neighbors * scale
			if def.star_spice_to_neighbors > 0:
				incoming_spice[tgt.uid] = int(incoming_spice.get(tgt.uid, 0)) + def.star_spice_to_neighbors

	# Second pass: build per-item live entries & apply starting pouch bonuses
	var fortune_cells_occupied: int = 0
	for inst: V2Types.DishInstance in board_items:
		var def: V2Types.DishDef = catalog.get_dish(inst.dish_id)
		if def == null:
			continue
		var targets: Array[V2Types.DishInstance] = star_targets_cache.get(inst.uid, []) as Array[V2Types.DishInstance]
		var filled_stars: int = targets.size()

		var haste_cells: int = grid.count_item_cell_kind(inst, V2Types.CellKind.HASTE)
		var sweet_cells: int = grid.count_item_cell_kind(inst, V2Types.CellKind.SWEET)
		var fort_cells: int = grid.count_item_cell_kind(inst, V2Types.CellKind.FORTUNE)
		var spice_cells: int = grid.count_item_cell_kind(inst, V2Types.CellKind.SPICE_GRILL)
		fortune_cells_occupied += fort_cells

		if sweet_cells > 0:
			var sh_gain: float = float(sweet_cells) * 6.0
			if relics.has("sweet_fortress"):
				sh_gain *= 1.25
			chef_shield += sh_gain

		var garnish_haste: float = 0.0
		var garnish_dmg: float = 0.0
		var garnish_spice: int = 0
		for gid: String in inst.garnishes:
			match gid:
				"garnish_pepper":
					garnish_haste += 0.14
					garnish_dmg += 4.0 * inst.star_scale()
				"garnish_chili":
					garnish_spice += 2
				"garnish_aroma":
					var has_innate_star: bool = (
						def.star_haste_to_neighbors > 0.0
						or def.star_dmg_to_neighbors > 0.0
						or def.star_spice_to_neighbors > 0
						or def.star_self_dmg_per_filled > 0.0
						or def.star_self_haste_per_filled > 0.0
						or def.star_neighbor_perm_growth > 0.0
					)
					if not has_innate_star and filled_stars > 0:
						garnish_haste += float(filled_stars) * 0.10
						garnish_dmg += float(filled_stars) * 3.0 * inst.star_scale()

		var base_haste: float = 0.0
		base_haste += minf(0.30, float(haste_cells) * 0.15)
		base_haste += float(incoming_haste.get(inst.uid, 0.0))
		base_haste += float(filled_stars) * def.star_self_haste_per_filled
		base_haste += garnish_haste
		if relics.has("turbo_oven"):
			base_haste += 0.14

		var flat_dmg: float = inst.perm_dmg_bonus
		flat_dmg += float(incoming_dmg.get(inst.uid, 0.0))
		flat_dmg += float(filled_stars) * def.star_self_dmg_per_filled * inst.star_scale()
		flat_dmg += garnish_dmg

		var relay_uids: Array[int] = []
		if def.relay_cd_boost > 0.0 and not def.relay_offsets.is_empty():
			for rtgt: V2Types.DishInstance in grid.get_relay_targets(inst):
				relay_uids.append(rtgt.uid)

		var stat := V2Types.ItemBattleStat.new()
		stat.uid = inst.uid
		stat.dish_id = inst.dish_id
		stat.star = inst.star
		_stat_by_uid[inst.uid] = stat

		# Slight deterministic stagger (0.0 .. 0.35s) so opening volley feels organic and rhythmic
		var initial_progress: float = clampf(float(inst.uid % 5) * 0.07, 0.0, 0.30) * def.cooldown

		var entry: Dictionary = {
			"uid": inst.uid,
			"inst": inst,
			"def": def,
			"cd_timer": initial_progress,
			"base_cd": maxf(0.65, def.cooldown),
			"static_haste": base_haste,
			"flat_dmg": flat_dmg,
			"extra_spice": int(incoming_spice.get(inst.uid, 0)) + spice_cells + garnish_spice,
			"star_targets": targets,
			"relay_target_uids": relay_uids,
			"relay_window_start": 0.0,
			"relay_recv_count": 0,
			"cell_count": grid.get_item_cells(inst).size(),
			"stall_cd": 0.0,
		}
		_entries.append(entry)
		_entry_by_uid[inst.uid] = entry

	# Store fortune cell count for post-battle bonus
	if fortune_cells_occupied > 0:
		gold_earned += fortune_cells_occupied


func get_item_cd_ratio(uid: int) -> float:
	if not _entry_by_uid.has(uid):
		return 0.0
	var e: Dictionary = _entry_by_uid[uid] as Dictionary
	var base_cd: float = maxf(0.1, float(e["base_cd"]))
	return clampf(float(e["cd_timer"]) / base_cd, 0.0, 1.0)


func get_item_frost_ratio(uid: int) -> float:
	if not frozen_uids.has(uid):
		return 0.0
	return clampf(float(frozen_uids[uid]) / V2Types.BOSS_FROST_DURATION, 0.0, 1.0)


func get_ult_ratio() -> float:
	return clampf(ult_charge / V2Types.ULTIMATE_MAX_CHARGE, 0.0, 1.0)


func is_ult_ready() -> bool:
	return (not finished) and (not ult_used) and ult_charge >= V2Types.ULTIMATE_MAX_CHARGE


func set_auto_ult_enabled(enabled: bool) -> void:
	auto_ult_enabled = enabled


func try_trigger_ultimate() -> Array[V2Types.BattleEvent]:
	var evs: Array[V2Types.BattleEvent] = []
	if not is_ult_ready():
		return evs
	_execute_chef_ultimate(evs)
	return evs


func get_customer_atk_ratio() -> float:
	return clampf(customer_atk_timer / maxf(0.2, customer_atk_cd), 0.0, 1.0)


func get_frenzy_mult() -> float:
	if elapsed <= frenzy_start_sec:
		return 1.0
	return 1.0 + (elapsed - frenzy_start_sec) * 0.12


func step(dt: float) -> Array[V2Types.BattleEvent]:
	var frame_events: Array[V2Types.BattleEvent] = []
	if finished or dt <= 0.0:
		return frame_events

	elapsed += dt
	if _bobo_free_stam_timer > 0.0:
		_bobo_free_stam_timer = maxf(0.0, _bobo_free_stam_timer - dt)

	# Decay Boss frost timers on dishes
	if not frozen_uids.is_empty():
		var expired: Array[int] = []
		for fuid_v: Variant in frozen_uids.keys():
			var fuid: int = int(fuid_v)
			var rem: float = float(frozen_uids[fuid]) - dt
			if rem <= 0.0:
				expired.append(fuid)
			else:
				frozen_uids[fuid] = rem
		for fuid: int in expired:
			frozen_uids.erase(fuid)

	# Passive Chef Ultimate charge (ready in ~6-8s)
	if not ult_used:
		ult_charge = minf(V2Types.ULTIMATE_MAX_CHARGE, ult_charge + dt * 9.0)
		if auto_ult_enabled and is_ult_ready():
			_execute_chef_ultimate(frame_events)
			if finished:
				return frame_events

	# 1. Check overtime frenzy onset
	if not frenzy_active and elapsed >= frenzy_start_sec:
		frenzy_active = true
		var fev := _make_event("frenzy_start", -1, "", 0.0, false, "大快朵颐狂热期！全场加速加伤！")
		frame_events.append(fev)

	# 2. Regenerate stamina (+ Course Synergy: Bakery 4+ every 4.0s)
	stamina = minf(max_stamina, stamina + stamina_regen * dt)
	if active_synergies.has("course_bakery"):
		_bakery_synergy_timer += dt
		while _bakery_synergy_timer >= 4.0 and not finished:
			_bakery_synergy_timer -= 4.0
			stamina = minf(max_stamina, stamina + 1.2)
			_add_heat(1, frame_events)
			var bsev := _make_event("synergy_proc", -1, "mini_stove", 0.0, false, "焦香烘焙坊：火候+1.2 · 炙烤+1")
			bsev.status_id = V2Types.Status.HEAT
			bsev.status_delta = 1
			frame_events.append(bsev)

	# 3. Advance global spice DoT tick (accelerated by Course Synergy: Spice 4+)
	if spice_stacks > 0:
		var spice_interval: float = 1.1 if active_synergies.has("course_spice") else SPICE_TICK_INTERVAL
		_spice_timer += dt
		while _spice_timer >= spice_interval and not finished:
			_spice_timer -= spice_interval
			var mult: float = 1.55 if relics.has("spice_overload") else 1.0
			var dot_dmg: float = float(spice_stacks) * 2.5 * mult * get_frenzy_mult()
			_apply_tasty_damage(dot_dmg, false, -1, "", "spice_tick", frame_events)
			spice_stacks = maxi(0, spice_stacks - 1)
			if finished:
				return frame_events

	# 4. Compute dynamic global haste modifier from Heat, Chill & Dessert Synergy
	var heat_haste: float = minf(1.50, float(heat_stacks) * 0.03)
	var chill_slow: float = minf(0.45, float(chill_stacks) * 0.04)
	var dessert_syn_haste: float = 0.08 if (active_synergies.has("course_dessert") and chef_shield > 0.5) else 0.0
	var frenzy_haste: float = 1.0 + (0.04 * maxf(0.0, elapsed - frenzy_start_sec))

	# 5. Advance each dish cooldown & fire when ready
	for i: int in range(_entries.size()):
		if finished:
			return frame_events
		var e: Dictionary = _entries[i]
		var def: V2Types.DishDef = e["def"] as V2Types.DishDef
		var uid: int = int(e["uid"])
		var static_haste: float = float(e["static_haste"])
		var speed_mult: float = maxf(0.35, (1.0 + static_haste + heat_haste + dessert_syn_haste - chill_slow) * frenzy_haste)
		if frozen_uids.has(uid):
			speed_mult *= 0.45
		var base_cd: float = float(e["base_cd"])
		var cd_timer: float = float(e["cd_timer"]) + dt * speed_mult
		var stall_cd: float = maxf(0.0, float(e["stall_cd"]) - dt)

		var effective_stam_cost: float = 0.0 if _bobo_free_stam_timer > 0.0 else def.stamina_cost
		if cd_timer >= base_cd:
			if stamina >= effective_stam_cost:
				stamina -= effective_stam_cost
				cd_timer -= base_cd
				_fire_dish(e, frame_events)
				if not ult_used and not finished:
					ult_charge = minf(V2Types.ULTIMATE_MAX_CHARGE, ult_charge + 3.5)
					if auto_ult_enabled and is_ult_ready():
						_execute_chef_ultimate(frame_events)
			else:
				cd_timer = base_cd
				if stall_cd <= 0.0:
					stall_cd = 0.65
					var stat: V2Types.ItemBattleStat = _stat_by_uid[uid] as V2Types.ItemBattleStat
					stat.stamina_stalls += 1
					var sev := _make_event("stamina_stall", uid, def.id, 0.0, false, "火候不足")
					frame_events.append(sev)

		e["cd_timer"] = cd_timer
		e["stall_cd"] = stall_cd
		_entries[i] = e

	if finished:
		return frame_events

	# 6. Customer counter-attack timer
	customer_atk_timer += dt * (1.0 + 0.05 * maxf(0.0, elapsed - frenzy_start_sec))
	if customer_atk_timer >= customer_atk_cd:
		customer_atk_timer -= customer_atk_cd
		_fire_customer_attack(frame_events)

	# 7. Safety hard timeout
	if not finished and elapsed >= V2Types.MAX_BATTLE_SEC:
		won = (customer_hunger >= customer_target)
		finished = true
		var end_ev := _make_event("victory" if won else "defeat", -1, "", 0.0, false, "营业时间到")
		frame_events.append(end_ev)

	return frame_events


func run_to_completion() -> V2Types.BattleResult:
	while not finished:
		step(SIM_FIXED_DT)
	return build_result()


func build_result() -> V2Types.BattleResult:
	var res := V2Types.BattleResult.new()
	res.won = won
	res.duration = elapsed
	res.final_hunger = customer_hunger
	res.target_hunger = customer_target
	res.chef_hp_left = maxf(0.0, chef_hp)
	res.chef_max_hp = chef_max_hp
	res.chef_shield_left = maxf(0.0, chef_shield)
	res.gold_earned = gold_earned
	res.max_combo = max_combo
	res.total_crits = total_crits
	res.max_spice_reached = max_spice_reached
	res.total_relays_triggered = total_relays_triggered
	res.frenzy_reached = frenzy_active
	res.ultimate_used = ult_used
	res.boss_skills_triggered = boss_skills_triggered
	res.active_synergy_ids = active_synergies.duplicate()
	res.events = _all_events.duplicate()

	var stats: Array[V2Types.ItemBattleStat] = []
	for key: Variant in _stat_by_uid.keys():
		stats.append(_stat_by_uid[key] as V2Types.ItemBattleStat)
	stats.sort_custom(func(a: V2Types.ItemBattleStat, b: V2Types.ItemBattleStat) -> bool:
		if not is_equal_approx(a.total_damage, b.total_damage):
			return a.total_damage > b.total_damage
		return a.triggers > b.triggers
	)
	res.item_stats = stats
	return res


func _fire_dish(e: Dictionary, out_events: Array[V2Types.BattleEvent]) -> void:
	var inst: V2Types.DishInstance = e["inst"] as V2Types.DishInstance
	var def: V2Types.DishDef = e["def"] as V2Types.DishDef
	var stat: V2Types.ItemBattleStat = _stat_by_uid[inst.uid] as V2Types.ItemBattleStat
	stat.triggers += 1

	var scale: float = inst.star_scale()
	var fusion_mult: float = 1.25 if (def.is_fusion and relics.has("fusion_catalyst")) else 1.0

	# Stamina gain & overflow bonus (+ Double Garnish +0.30 stamina)
	var overflow_bonus: float = 0.0
	var total_stam_gain: float = def.stamina_gain + (0.30 if inst.garnishes.has("garnish_double") else 0.0)
	if total_stam_gain > 0.0:
		var next_stam: float = stamina + total_stam_gain
		if next_stam > max_stamina and def.stamina_overflow_dmg > 0.0:
			overflow_bonus = def.stamina_overflow_dmg * scale
		stamina = minf(max_stamina, next_stam)

	# Cleanse chill (+ Torch Garnish cleanses 1)
	var total_cleanse: int = def.cleanse_chill + (1 if inst.garnishes.has("garnish_torch") else 0)
	if total_cleanse > 0 and chill_stacks > 0:
		chill_stacks = maxi(0, chill_stacks - total_cleanse)

	# Status gains (+ Torch / Honey Garnishes)
	var total_heat_gain: int = def.heat_gain + (1 if inst.garnishes.has("garnish_torch") else 0)
	if total_heat_gain > 0:
		_add_heat(total_heat_gain, out_events)
		# Heat melts Boss frost on board dishes!
		if not frozen_uids.is_empty():
			var melted: Array[int] = []
			for fuid_v: Variant in frozen_uids.keys():
				var fuid: int = int(fuid_v)
				var rem: float = float(frozen_uids[fuid]) - 1.0
				if rem <= 0.0:
					melted.append(fuid)
				else:
					frozen_uids[fuid] = rem
			for fuid: int in melted:
				frozen_uids.erase(fuid)
	var total_sweet_gain: int = def.sweet_gain + (1 if inst.garnishes.has("garnish_honey") else 0)
	if total_sweet_gain > 0:
		sweet_stacks += total_sweet_gain
	if def.luck_gain > 0:
		luck_stacks += def.luck_gain

	# Shield & Heal (+ Honey Garnish +6 shield)
	var shield_delta: float = (def.shield_gain * scale * fusion_mult) + ((6.0 * scale) if inst.garnishes.has("garnish_honey") else 0.0)
	if shield_delta > 0.0:
		if relics.has("sweet_fortress"):
			shield_delta *= 1.25
		chef_shield += shield_delta
		stat.total_shield += shield_delta
	var heal_delta: float = def.heal_hp * scale
	if heal_delta > 0.0:
		chef_hp = minf(chef_max_hp, chef_hp + heal_delta)

	# Spice infliction (own + neighbor star enchant + SPICE_GRILL cell + Chili garnish)
	var spice_add: int = def.spice_inflict + int(e["extra_spice"])
	if spice_add > 0:
		spice_stacks += spice_add
		max_spice_reached = maxi(max_spice_reached, spice_stacks)

	# Gold drop
	var gold_delta: int = def.gold_gain
	if gold_delta > 0 and relics.has("golden_interest"):
		gold_delta += 1
	if gold_delta > 0:
		gold_earned += gold_delta
		stat.total_gold += gold_delta

	# Compute tasty damage
	var raw_dmg: float = (def.base_damage * scale) + float(e["flat_dmg"]) + overflow_bonus
	if def.archetype == V2Types.Archetype.DESSERT and sweet_stacks > 0:
		raw_dmg += float(sweet_stacks) * 1.5
	if def.detonate_heat_cost > 0 and heat_stacks >= def.detonate_heat_cost:
		heat_stacks -= def.detonate_heat_cost
		raw_dmg += def.detonate_heat_bonus * scale
	if def.detonate_spice_mult > 0.0 and spice_stacks > 0:
		raw_dmg += float(spice_stacks) * def.detonate_spice_mult * scale

	# Chef Afu passive: +8% damage per 8 held gold (cap +48%)
	var chef_dmg_mult: float = 1.0
	if chef != null and chef.id == "afu":
		chef_dmg_mult += minf(0.48, float(int(held_gold / 8)) * 0.08)

	# Course Synergy: Chef's Select (<=5 dishes, >=14 cells -> multi-cell dishes +28% dmg & +20% crit)
	var is_chef_select_big: bool = (active_synergies.has("course_chef_select") and int(e.get("cell_count", 1)) >= 2)
	var syn_dmg_mult: float = 1.28 if is_chef_select_big else 1.0

	raw_dmg *= fusion_mult * chef_dmg_mult * syn_dmg_mult * get_frenzy_mult()

	# Crit calculation
	var crit_chance: float = 0.08 + float(luck_stacks) * 0.05
	if def.crit_bonus_per_gold > 0.0:
		crit_chance += float(held_gold + gold_earned) * def.crit_bonus_per_gold
	if inst.garnishes.has("garnish_goldleaf"):
		crit_chance += 0.06
	if active_synergies.has("course_spice"):
		crit_chance += 0.10
	if is_chef_select_big:
		crit_chance += 0.20
	crit_chance = clampf(crit_chance, 0.0, 0.92)
	var crit_mult: float = 2.10 if relics.has("crit_feast") else 1.75
	if chef != null and chef.id == "ajiao" and spice_stacks > 0:
		crit_mult += minf(0.60, float(spice_stacks) * 0.020)
	if boss_phase2_active and customer != null and customer.boss_skill_id == "final_feast":
		crit_mult += 0.25

	var hits: int = maxi(1, def.hit_count)
	var per_hit_base: float = raw_dmg / float(hits)
	var has_goldleaf: bool = inst.garnishes.has("garnish_goldleaf")
	for _h: int in range(hits):
		if finished:
			break
		var is_crit: bool = rng.randf() < crit_chance
		var hit_dmg: float = per_hit_base * (crit_mult if is_crit else 1.0)
		var crit_gold_proc: int = 0
		if is_crit:
			total_crits += 1
			stat.crits += 1
			if has_goldleaf and rng.randf() < 0.35:
				crit_gold_proc = 1
				gold_earned += 1
				stat.total_gold += 1
		combo_count += 1
		max_combo = maxi(max_combo, combo_count)
		stat.total_damage += hit_dmg

		var ev: V2Types.BattleEvent = _apply_tasty_damage(hit_dmg, is_crit, inst.uid, def.id, "dish_trigger", out_events)
		if _h == 0:
			ev.shield = shield_delta
			ev.heal = heal_delta
			ev.gold = gold_delta + crit_gold_proc
		elif crit_gold_proc > 0:
			ev.gold = crit_gold_proc

	# Garnish: Double Portion Sticker (22% chance extra 65% hit)
	if not finished and inst.garnishes.has("garnish_double") and rng.randf() < 0.22:
		var is_crit_d: bool = rng.randf() < crit_chance
		var d_dmg: float = (per_hit_base * 0.65) * (crit_mult if is_crit_d else 1.0)
		var d_gold: int = 0
		if is_crit_d:
			total_crits += 1
			stat.crits += 1
			if has_goldleaf and rng.randf() < 0.35:
				d_gold = 1
				gold_earned += 1
				stat.total_gold += 1
		combo_count += 1
		max_combo = maxi(max_combo, combo_count)
		stat.total_damage += d_dmg
		var dev: V2Types.BattleEvent = _apply_tasty_damage(d_dmg, is_crit_d, inst.uid, def.id, "dish_trigger", out_events, "双倍连击!")
		dev.gold = d_gold

	# Course Synergy: Imperial Feast (4 archetypes >=1 -> legendary fusion fires rainbow orb)
	if not finished and def.is_fusion and active_synergies.has("course_feast"):
		var rainbow_dmg: float = 22.0 * scale * chef_dmg_mult * get_frenzy_mult()
		var cycle_idx: int = posmod(_feast_cycle, 4)
		_feast_cycle += 1
		match cycle_idx:
			0:
				_add_heat(1, out_events)
			1:
				sweet_stacks += 1
			2:
				spice_stacks += 1
				max_spice_reached = maxi(max_spice_reached, spice_stacks)
			_:
				luck_stacks += 1
		combo_count += 1
		max_combo = maxi(max_combo, combo_count)
		stat.total_damage += rainbow_dmg
		_apply_tasty_damage(rainbow_dmg, true, inst.uid, def.id, "synergy_proc", out_events, "满汉全席彩弹!")

	# Wok-Hei Heat Relay (directional CD boost with per-second anti-infinite-loop cap)
	if not finished and def.relay_cd_boost > 0.0:
		var relay_targets: Array = e.get("relay_target_uids", []) as Array
		for tgt_uid_v: Variant in relay_targets:
			var tgt_uid: int = int(tgt_uid_v)
			if not _entry_by_uid.has(tgt_uid):
				continue
			var tgt_e: Dictionary = _entry_by_uid[tgt_uid] as Dictionary
			var win_start: float = float(tgt_e.get("relay_window_start", 0.0))
			if elapsed - win_start >= 1.0:
				tgt_e["relay_window_start"] = elapsed
				tgt_e["relay_recv_count"] = 0
			var recv_cnt: int = int(tgt_e.get("relay_recv_count", 0))
			if recv_cnt >= V2Types.MAX_RELAY_PER_SEC:
				continue
			tgt_e["relay_recv_count"] = recv_cnt + 1
			var tgt_base: float = maxf(0.1, float(tgt_e.get("base_cd", 2.0)))
			var new_cd: float = minf(tgt_base, float(tgt_e.get("cd_timer", 0.0)) + tgt_base * def.relay_cd_boost)
			tgt_e["cd_timer"] = new_cd
			total_relays_triggered += 1
			var rev := _make_event(
				"heat_relay",
				inst.uid,
				def.id,
				def.relay_cd_boost,
				false,
				"锅气传导 +%d%%" % int(roundf(def.relay_cd_boost * 100.0))
			)
			rev.target_uid = tgt_uid
			out_events.append(rev)

	# Permanent cross-stage growth
	if commit_growth:
		if def.perm_dmg_growth > 0.0:
			inst.perm_dmg_bonus += def.perm_dmg_growth * scale
		if def.star_neighbor_perm_growth > 0.0:
			var targets: Array[V2Types.DishInstance] = e["star_targets"] as Array[V2Types.DishInstance]
			for tgt: V2Types.DishInstance in targets:
				tgt.perm_dmg_bonus += def.star_neighbor_perm_growth


func _add_heat(amount: int, out_events: Array[V2Types.BattleEvent]) -> void:
	heat_stacks += amount
	if chef != null and chef.id == "bobo":
		_bobo_heat_accum += amount
		while _bobo_heat_accum >= 5 and not finished:
			_bobo_heat_accum -= 5
			var fireball: float = 20.0 * get_frenzy_mult()
			_apply_tasty_damage(fireball, false, -1, "mini_stove", "chef_passive", out_events, "波波焦糖火球!")


func _apply_tasty_damage(
	amount: float,
	is_crit: bool,
	source_uid: int,
	dish_id: String,
	kind: String,
	out_events: Array[V2Types.BattleEvent],
	note: String = ""
) -> V2Types.BattleEvent:
	var remaining: float = maxf(0.0, amount)
	var hit_shield: bool = (customer_shield > 0.5)
	if customer_shield > 0.0:
		var absorbed: float = minf(customer_shield, remaining)
		customer_shield -= absorbed
		remaining -= absorbed
	customer_hunger = minf(customer_target, customer_hunger + remaining)

	var ev := _make_event(kind, source_uid, dish_id, amount, is_crit, note)
	out_events.append(ev)

	if customer_hunger >= customer_target and not finished:
		won = true
		finished = true
		var win_ev := _make_event("victory", source_uid, dish_id, 0.0, false, "食客幸福爆表！")
		out_events.append(win_ev)
		return ev

	# Boss skill: royal_chill (reflects 1 Chill every 3rd [or 2nd at 3★+] dish hit while shield holds)
	if hit_shield and kind == "dish_trigger" and customer != null and customer.boss_skill_id == "royal_chill" and not finished:
		_boss_shield_hit_counter += 1
		var threshold: int = 2 if ascension_level >= 3 else 3
		if _boss_shield_hit_counter >= threshold:
			_boss_shield_hit_counter = 0
			chill_stacks += 1
			boss_skills_triggered += 1
			var bev := _make_event("boss_skill", -1, customer.id, 0.0, false, "皇家冰盾反震! 凉掉 +1")
			bev.status_id = V2Types.Status.CHILL
			bev.status_delta = 1
			out_events.append(bev)

	# Boss 50% Hunger Phase Skills: dragon_roar & final_feast (only while Boss is still alive)
	if not boss_phase2_active and not finished and customer != null and customer_hunger >= customer_target * 0.50:
		if customer.boss_skill_id == "dragon_roar":
			boss_phase2_active = true
			boss_skills_triggered += 1
			var strip_h: int = 8 if ascension_level >= 3 else 5
			heat_stacks = maxi(0, heat_stacks - strip_h)
			var roar_sh: float = 180.0 if ascension_level >= 3 else 140.0
			customer_shield += roar_sh
			var roar_dmg: float = customer.attack_damage * 0.85
			var blocked: float = minf(chef_shield, roar_dmg)
			chef_shield -= blocked
			var hp_loss: float = roar_dmg - blocked
			chef_hp = maxf(0.0, chef_hp - hp_loss)
			var rev := _make_event("boss_skill", -1, customer.id, hp_loss, false, "【龙息咆哮】清%d炙烤+叠%.0f盾!" % [strip_h, roar_sh])
			rev.shield = roar_sh
			out_events.append(rev)
			if chef_hp <= 0.0 and not finished:
				won = false
				finished = true
				out_events.append(_make_event("defeat", -1, customer.id, 0.0, false, "口碑耗尽，扣 1 颗红心"))
		elif customer.boss_skill_id == "final_feast":
			boss_phase2_active = true
			boss_skills_triggered += 1
			customer_atk_cd = maxf(1.45, customer_atk_cd * 0.82)
			var p2_sh: float = 340.0 if ascension_level >= 3 else 280.0
			customer_shield += p2_sh
			var p2ev := _make_event("boss_skill", -1, customer.id, 0.0, false, "【暴食二阶段】提速+%.0f盾 · 暴击伤+25%%!" % p2_sh)
			p2ev.shield = p2_sh
			out_events.append(p2ev)

	return ev


func _execute_chef_ultimate(out_events: Array[V2Types.BattleEvent]) -> void:
	if ult_used or finished or chef == null:
		return
	ult_used = true
	ult_charge = 0.0
	var stg: int = customer.stage if customer != null else 1
	var f_mult: float = get_frenzy_mult()
	var crit_mult: float = 2.10 if relics.has("crit_feast") else 1.75
	if boss_phase2_active and customer != null and customer.boss_skill_id == "final_feast":
		crit_mult += 0.25

	match chef.id:
		"bobo":
			chill_stacks = 0
			frozen_uids.clear()
			_bobo_free_stam_timer = 3.8
			var uev := _make_event("chef_ultimate", -1, "mini_stove", 0.0, true, "波波必杀 · 炽焰爆炒! 3.8s零耗火候")
			out_events.append(uev)
			_add_heat(6, out_events)
			var per_ball: float = (34.0 + float(stg) * 11.0) * f_mult
			for _k: int in range(3):
				if finished:
					break
				combo_count += 1
				max_combo = maxi(max_combo, combo_count)
				_apply_tasty_damage(per_ball, true, -1, "molten_butter_oven", "chef_passive", out_events, "炽焰火球!")
		"lulu":
			var sh_add: float = (14.0 + float(stg) * 2.5) * (1.25 if relics.has("sweet_fortress") else 1.0)
			chef_shield += sh_add
			chef_hp = minf(chef_max_hp, chef_hp + 10.0)
			luck_stacks += 3
			var burst: float = minf(150.0 + float(stg) * 12.0, chef_shield * 0.36) * f_mult
			var uev2 := _make_event("chef_ultimate", -1, "berry_cloud_sundae", burst, true, "露露必杀 · 圣霜甜盾!")
			uev2.shield = sh_add
			uev2.heal = 10.0
			out_events.append(uev2)
			combo_count += 1
			max_combo = maxi(max_combo, combo_count)
			_apply_tasty_damage(burst, true, -1, "berry_cloud_sundae", "chef_passive", out_events, "圣盾反击!")
		"ajiao":
			# Ajiao: Red Oil Wok Burst -> 2x Spice burst damage WITHOUT clearing stacks + 3 Spice!
			var spice_r_mult: float = 1.55 if relics.has("spice_overload") else 1.0
			var spice_burst_dmg: float = (24.0 + float(stg) * 7.0 + float(spice_stacks) * 5.0 * spice_r_mult) * f_mult
			spice_stacks += 3
			max_spice_reached = maxi(max_spice_reached, spice_stacks)
			var uev_aj := _make_event("chef_ultimate", -1, "inferno_chili_wok", spice_burst_dmg, true, "阿椒必杀 · 红油爆锅! 2×辛香爆发不消层")
			uev_aj.status_id = V2Types.Status.SPICE
			uev_aj.status_delta = 3
			out_events.append(uev_aj)
			total_crits += 1
			combo_count += 1
			max_combo = maxi(max_combo, combo_count)
			_apply_tasty_damage(spice_burst_dmg, true, -1, "inferno_chili_wok", "chef_passive", out_events, "红油爆锅!")
		_:
			# Afu: Gold Rain guaranteed crit + 3 gold!
			gold_earned += 3
			var burst_gold: float = (55.0 + float(held_gold + gold_earned) * 5.5 + float(stg) * 11.0) * crit_mult * f_mult
			var uev3 := _make_event("chef_ultimate", -1, "fortune_treasure_boat", burst_gold, true, "阿福必杀 · 金雨满堂!")
			uev3.gold = 3
			out_events.append(uev3)
			total_crits += 1
			combo_count += 1
			max_combo = maxi(max_combo, combo_count)
			_apply_tasty_damage(burst_gold, true, -1, "fortune_treasure_boat", "chef_passive", out_events, "金雨暴击!")


func _fire_customer_attack(out_events: Array[V2Types.BattleEvent]) -> void:
	if customer == null or finished:
		return
	_boss_atk_count += 1
	var frenzy_atk_mult: float = 1.0 if elapsed <= frenzy_start_sec else (1.0 + (elapsed - frenzy_start_sec) * 0.20)
	var raw_atk: float = customer.attack_damage * frenzy_atk_mult
	var pierce_dmg: float = raw_atk * 0.28 if frenzy_active else 0.0
	var blockable: float = raw_atk - pierce_dmg
	var absorbed: float = 0.0
	if chef_shield > 0.0:
		absorbed = minf(chef_shield, blockable)
		chef_shield -= absorbed
		blockable -= absorbed
	var total_hp_loss: float = blockable + pierce_dmg
	chef_hp = maxf(0.0, chef_hp - total_hp_loss)

	if customer.chill_per_attack > 0:
		chill_stacks += customer.chill_per_attack
	if customer.shield_per_attack > 0.0:
		customer_shield += customer.shield_per_attack

	var ev := _make_event("customer_attack", -1, customer.id, total_hp_loss, false, "食客挑食催单!")
	ev.shield = customer.shield_per_attack
	ev.status_id = V2Types.Status.CHILL
	ev.status_delta = customer.chill_per_attack
	out_events.append(ev)

	# Boss skill: picky_chill (Stage 3) freezes 2 [or 3 at 3★+] random dishes every 2nd attack!
	if customer.boss_skill_id == "picky_chill" and (_boss_atk_count % 2 == 0) and not _entries.is_empty() and not finished:
		var cand: Array[int] = []
		for ent: Dictionary in _entries:
			cand.append(int(ent["uid"]))
		var f_count: int = mini(cand.size(), 3 if ascension_level >= 3 else 2)
		for _f: int in range(f_count):
			var pick_i: int = rng.randi_range(0, cand.size() - 1)
			frozen_uids[cand[pick_i]] = V2Types.BOSS_FROST_DURATION
			cand.remove_at(pick_i)
		boss_skills_triggered += 1
		var fev_boss := _make_event("boss_skill", -1, customer.id, 0.0, false, "【挑食霜冻】冰封 %d 件料理 %.1fs!" % [f_count, V2Types.BOSS_FROST_DURATION])
		out_events.append(fev_boss)

	# Chef Lulu passive: every 28 shield absorbed reflects 16 tasty damage + 1 Luck (max 2 triggers per attack)
	if absorbed > 0.0 and chef != null and chef.id == "lulu" and chef_hp > 0.0:
		_lulu_shield_absorbed += absorbed
		var procs: int = 0
		while _lulu_shield_absorbed >= 28.0 and procs < 2 and not finished:
			_lulu_shield_absorbed -= 28.0
			procs += 1
			luck_stacks += 1
			_apply_tasty_damage(16.0 * get_frenzy_mult(), false, -1, "cream_puff", "chef_passive", out_events, "露露甜蜜反击!")
		_lulu_shield_absorbed = minf(_lulu_shield_absorbed, 27.0)

	if chef_hp <= 0.0 and not finished:
		won = false
		finished = true
		var lose_ev := _make_event("defeat", -1, customer.id, 0.0, false, "口碑耗尽，扣 1 颗红心")
		out_events.append(lose_ev)


func _make_event(
	kind: String,
	source_uid: int,
	dish_id: String,
	damage: float,
	is_crit: bool,
	note: String
) -> V2Types.BattleEvent:
	var ev := V2Types.BattleEvent.new()
	ev.time = elapsed
	ev.kind = kind
	ev.source_uid = source_uid
	ev.dish_id = dish_id
	ev.damage = damage
	ev.is_crit = is_crit
	ev.note = note
	_all_events.append(ev)
	return ev
