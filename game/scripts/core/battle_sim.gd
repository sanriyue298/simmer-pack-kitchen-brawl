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
var held_gold: int = 0
var commit_growth: bool = false

var rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Live battle state
var elapsed: float = 0.0
var finished: bool = false
var won: bool = false
var frenzy_active: bool = false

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

# Chef passive accumulators
var _bobo_heat_accum: int = 0
var _lulu_shield_absorbed: float = 0.0
var _spice_timer: float = 0.0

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
	p_meta_bonuses: Dictionary = {}
) -> void:
	grid = p_grid
	catalog = p_catalog
	customer = p_customer
	chef = p_chef
	relics = p_relics.duplicate()
	meta_bonuses = p_meta_bonuses.duplicate(true)
	held_gold = maxi(0, p_held_gold)
	commit_growth = p_commit_growth
	rng.seed = maxi(1, p_seed)

	elapsed = 0.0
	finished = false
	won = false
	frenzy_active = false

	var stage_num: int = customer.stage if customer != null else 1
	chef_max_hp = 95.0 + float(stage_num - 1) * 12.0
	chef_hp = chef_max_hp
	chef_shield = 0.0

	var stam_max_bonus: float = maxf(0.0, float(meta_bonuses.get("stamina_max_bonus", 0.0)))
	var stam_regen_bonus: float = maxf(0.0, float(meta_bonuses.get("stamina_regen_bonus", 0.0)))
	var start_luck_bonus: int = maxi(0, int(meta_bonuses.get("start_luck_bonus", 0)))

	max_stamina = (8.0 if relics.has("stamina_spring") else 6.0) + stam_max_bonus
	stamina = max_stamina * 0.75
	stamina_regen = (2.20 if relics.has("stamina_spring") else 1.55) + stam_regen_bonus

	customer_hunger = 0.0
	customer_target = customer.target_hunger if customer != null else 95.0
	customer_shield = 0.0
	customer_atk_timer = 0.0
	customer_atk_cd = customer.attack_cd if customer != null else 4.2

	heat_stacks = 0
	sweet_stacks = 0
	spice_stacks = 0
	luck_stacks = (4 if relics.has("crit_feast") else 0) + start_luck_bonus
	chill_stacks = 0

	combo_count = 0
	max_combo = 0
	total_crits = 0
	gold_earned = 0

	_bobo_heat_accum = 0
	_lulu_shield_absorbed = 0.0
	_spice_timer = 0.0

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
		fortune_cells_occupied += fort_cells

		if sweet_cells > 0:
			var sh_gain: float = float(sweet_cells) * 6.0
			if relics.has("sweet_fortress"):
				sh_gain *= 1.25
			chef_shield += sh_gain

		var base_haste: float = 0.0
		base_haste += minf(0.30, float(haste_cells) * 0.15)
		base_haste += float(incoming_haste.get(inst.uid, 0.0))
		base_haste += float(filled_stars) * def.star_self_haste_per_filled
		if relics.has("turbo_oven"):
			base_haste += 0.14

		var flat_dmg: float = inst.perm_dmg_bonus
		flat_dmg += float(incoming_dmg.get(inst.uid, 0.0))
		flat_dmg += float(filled_stars) * def.star_self_dmg_per_filled * inst.star_scale()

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
			"extra_spice": int(incoming_spice.get(inst.uid, 0)),
			"star_targets": targets,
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


func get_customer_atk_ratio() -> float:
	return clampf(customer_atk_timer / maxf(0.2, customer_atk_cd), 0.0, 1.0)


func get_frenzy_mult() -> float:
	if elapsed <= V2Types.FRENZY_START_SEC:
		return 1.0
	return 1.0 + (elapsed - V2Types.FRENZY_START_SEC) * 0.12


func step(dt: float) -> Array[V2Types.BattleEvent]:
	var frame_events: Array[V2Types.BattleEvent] = []
	if finished or dt <= 0.0:
		return frame_events

	elapsed += dt

	# 1. Check overtime frenzy onset
	if not frenzy_active and elapsed >= V2Types.FRENZY_START_SEC:
		frenzy_active = true
		var fev := _make_event("frenzy_start", -1, "", 0.0, false, "大快朵颐狂热期！全场加速加伤！")
		frame_events.append(fev)

	# 2. Regenerate stamina
	stamina = minf(max_stamina, stamina + stamina_regen * dt)

	# 3. Advance global spice DoT tick
	if spice_stacks > 0:
		_spice_timer += dt
		while _spice_timer >= SPICE_TICK_INTERVAL and not finished:
			_spice_timer -= SPICE_TICK_INTERVAL
			var mult: float = 1.55 if relics.has("spice_overload") else 1.0
			var dot_dmg: float = float(spice_stacks) * 2.5 * mult * get_frenzy_mult()
			_apply_tasty_damage(dot_dmg, false, -1, "", "spice_tick", frame_events)
			spice_stacks = maxi(0, spice_stacks - 1)
			if finished:
				return frame_events

	# 4. Compute dynamic global haste modifier from Heat & Chill
	var heat_haste: float = minf(1.50, float(heat_stacks) * 0.03)
	var chill_slow: float = minf(0.45, float(chill_stacks) * 0.04)
	var frenzy_haste: float = 1.0 + (0.04 * maxf(0.0, elapsed - V2Types.FRENZY_START_SEC))

	# 5. Advance each dish cooldown & fire when ready
	for i: int in range(_entries.size()):
		if finished:
			return frame_events
		var e: Dictionary = _entries[i]
		var def: V2Types.DishDef = e["def"] as V2Types.DishDef
		var static_haste: float = float(e["static_haste"])
		var speed_mult: float = maxf(0.35, (1.0 + static_haste + heat_haste - chill_slow) * frenzy_haste)
		var base_cd: float = float(e["base_cd"])
		var cd_timer: float = float(e["cd_timer"]) + dt * speed_mult
		var stall_cd: float = maxf(0.0, float(e["stall_cd"]) - dt)

		if cd_timer >= base_cd:
			if stamina >= def.stamina_cost:
				stamina -= def.stamina_cost
				cd_timer -= base_cd
				_fire_dish(e, frame_events)
			else:
				cd_timer = base_cd
				if stall_cd <= 0.0:
					stall_cd = 0.65
					var stat: V2Types.ItemBattleStat = _stat_by_uid[int(e["uid"])] as V2Types.ItemBattleStat
					stat.stamina_stalls += 1
					var sev := _make_event("stamina_stall", int(e["uid"]), def.id, 0.0, false, "火候不足")
					frame_events.append(sev)

		e["cd_timer"] = cd_timer
		e["stall_cd"] = stall_cd
		_entries[i] = e

	if finished:
		return frame_events

	# 6. Customer counter-attack timer
	customer_atk_timer += dt * (1.0 + 0.05 * maxf(0.0, elapsed - V2Types.FRENZY_START_SEC))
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
	res.gold_earned = gold_earned
	res.max_combo = max_combo
	res.total_crits = total_crits
	res.frenzy_reached = frenzy_active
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

	# Stamina gain & overflow bonus
	var overflow_bonus: float = 0.0
	if def.stamina_gain > 0.0:
		var next_stam: float = stamina + def.stamina_gain
		if next_stam > max_stamina and def.stamina_overflow_dmg > 0.0:
			overflow_bonus = def.stamina_overflow_dmg * scale
		stamina = minf(max_stamina, next_stam)

	# Cleanse chill
	if def.cleanse_chill > 0 and chill_stacks > 0:
		chill_stacks = maxi(0, chill_stacks - def.cleanse_chill)

	# Status gains
	if def.heat_gain > 0:
		_add_heat(def.heat_gain, out_events)
	if def.sweet_gain > 0:
		sweet_stacks += def.sweet_gain
	if def.luck_gain > 0:
		luck_stacks += def.luck_gain

	# Shield & Heal
	var shield_delta: float = def.shield_gain * scale * fusion_mult
	if shield_delta > 0.0:
		if relics.has("sweet_fortress"):
			shield_delta *= 1.25
		chef_shield += shield_delta
		stat.total_shield += shield_delta
	var heal_delta: float = def.heal_hp * scale
	if heal_delta > 0.0:
		chef_hp = minf(chef_max_hp, chef_hp + heal_delta)

	# Spice infliction (own + neighbor star enchant)
	var spice_add: int = def.spice_inflict + int(e["extra_spice"])
	if spice_add > 0:
		spice_stacks += spice_add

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

	raw_dmg *= fusion_mult * chef_dmg_mult * get_frenzy_mult()

	# Crit calculation
	var crit_chance: float = 0.08 + float(luck_stacks) * 0.05
	if def.crit_bonus_per_gold > 0.0:
		crit_chance += float(held_gold + gold_earned) * def.crit_bonus_per_gold
	crit_chance = clampf(crit_chance, 0.0, 0.90)
	var crit_mult: float = 2.10 if relics.has("crit_feast") else 1.75

	var hits: int = maxi(1, def.hit_count)
	var per_hit_base: float = raw_dmg / float(hits)
	for _h: int in range(hits):
		if finished:
			break
		var is_crit: bool = rng.randf() < crit_chance
		var hit_dmg: float = per_hit_base * (crit_mult if is_crit else 1.0)
		if is_crit:
			total_crits += 1
			stat.crits += 1
		combo_count += 1
		max_combo = maxi(max_combo, combo_count)
		stat.total_damage += hit_dmg

		var ev: V2Types.BattleEvent = _apply_tasty_damage(hit_dmg, is_crit, inst.uid, def.id, "dish_trigger", out_events)
		if _h == 0:
			ev.shield = shield_delta
			ev.heal = heal_delta
			ev.gold = gold_delta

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


func _fire_customer_attack(out_events: Array[V2Types.BattleEvent]) -> void:
	if customer == null or finished:
		return
	var frenzy_atk_mult: float = 1.0 if elapsed <= V2Types.FRENZY_START_SEC else (1.0 + (elapsed - V2Types.FRENZY_START_SEC) * 0.20)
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

	# Chef Lulu passive: every 22 shield absorbed reflects 22 tasty damage + 1 Luck (max 2 triggers per attack)
	if absorbed > 0.0 and chef != null and chef.id == "lulu" and chef_hp > 0.0:
		_lulu_shield_absorbed += absorbed
		var procs: int = 0
		while _lulu_shield_absorbed >= 22.0 and procs < 2 and not finished:
			_lulu_shield_absorbed -= 22.0
			procs += 1
			luck_stacks += 1
			_apply_tasty_damage(22.0 * get_frenzy_mult(), false, -1, "cream_puff", "chef_passive", out_events, "露露甜蜜反击!")
		_lulu_shield_absorbed = minf(_lulu_shield_absorbed, 21.0)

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
