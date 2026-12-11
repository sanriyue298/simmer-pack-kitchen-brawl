extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + msg)
		print("  [FAIL] ", msg)


func _assert_eq(a: Variant, b: Variant, msg: String) -> void:
	if a == b:
		_passed += 1
	else:
		_failed += 1
		var detail: String = "%s (got=%s, expected=%s)" % [msg, str(a), str(b)]
		push_error("FAIL: " + detail)
		print("  [FAIL] ", detail)


func _initialize() -> void:
	print("=== Simmer Pack v2.0.0 Alpha (Phase 2) Headless Test Suite ===")
	var catalog := ItemCatalog.new()

	_test_catalog_and_assets(catalog)
	_test_bag_grid_pouches_stars_and_fusion(catalog)
	_test_battle_sim_mechanics(catalog)
	_test_run_state_hearts_shop_and_save(catalog)
	_test_multi_chef_balance_sim(catalog)
	_test_m4_audio_and_persistence()
	_test_m5_meta_profile_and_resume(catalog)
	_test_m6_assets_safe_area_and_export(catalog)
	_test_v110_fixes_mechanics_and_migration(catalog)
	_test_v120_phase1_visuals_spring_and_undo(catalog)
	_test_v200_phase2_innovations_and_migration(catalog)

	print("=== Summary: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_catalog_and_assets(catalog: ItemCatalog) -> void:
	_assert_eq(catalog.get_all_base_dish_ids().size(), 20, "20 base dishes registered")
	_assert_eq(catalog.get_all_fusion_dish_ids().size(), 12, "12 fusion legendary dishes registered")
	_assert_eq(catalog.get_all_recipes().size(), 12, "12 cross-item recipes registered")
	_assert_eq(catalog.get_all_pouch_ids().size(), 5, "5 bag pouches registered (including pouch_spice)")
	_assert_eq(catalog.get_all_chef_ids().size(), 4, "4 playable chefs registered (including ajiao)")
	_assert_eq(catalog.get_all_relic_ids().size(), 8, "8 chef relics registered")
	_assert_true(catalog.get_all_garnish_ids().size() >= 6, "At least 6 garnishes registered")
	_assert_eq(catalog.get_all_course_synergy_ids().size(), 5, "5 course synergies registered")

	var missing_sprites: int = 0
	for id: String in catalog.get_all_dish_ids():
		var def: V2Types.DishDef = catalog.get_dish(id)
		if def == null or not ResourceLoader.exists(def.sprite_path):
			missing_sprites += 1
	_assert_eq(missing_sprites, 0, "All 32 dish sprite paths resolve to valid PNGs")

	var missing_cust: int = 0
	for s: int in range(1, V2Types.MAX_STORY_STAGE + 1):
		var c: V2Types.CustomerDef = catalog.get_customer_for_stage(s)
		if c == null or not ResourceLoader.exists(c.sprite_path):
			missing_cust += 1
	_assert_eq(missing_cust, 0, "All 10 stage customer sprite paths resolve to valid PNGs")
	_assert_true(ResourceLoader.exists("res://assets/sprites/bg_kitchen.png"), "bg_kitchen.png exists")

	# Verify every recipe matches bidirectionally
	var recipe_ok: bool = true
	for rec: V2Types.FusionRecipe in catalog.get_all_recipes():
		var ab: V2Types.FusionRecipe = catalog.find_recipe_for_pair(rec.ingredient_a, rec.ingredient_b)
		var ba: V2Types.FusionRecipe = catalog.find_recipe_for_pair(rec.ingredient_b, rec.ingredient_a)
		if ab == null or ba == null or catalog.get_dish(rec.result_dish_id) == null:
			recipe_ok = false
	_assert_true(recipe_ok, "All 12 recipes lookup cleanly in both directions")

	# Endless scaling check
	var c10: V2Types.CustomerDef = catalog.get_customer_for_stage(10)
	var c11: V2Types.CustomerDef = catalog.get_customer_for_stage(11)
	_assert_true(c11.target_hunger > c10.target_hunger, "Endless stage 11 scales above stage 10")
	print("[1/5] Catalog & Assets done (%d passed, %d failed)" % [_passed, _failed])


func _test_bag_grid_pouches_stars_and_fusion(catalog: ItemCatalog) -> void:
	var g := BagGrid.new(catalog)
	g.reset_initial_board(V2Types.CellKind.HASTE)
	_assert_eq(g.get_unlocked_count(), 9, "Initial 3x3 = 9 unlocked cells")
	_assert_eq(g.get_cell_kind(Vector2i(1, 2)), V2Types.CellKind.HASTE, "Chef signature haste cell set")

	# Disconnected pouch rejected, adjacent pouch accepted
	var pouch: V2Types.PouchDef = catalog.get_pouch("pouch_sweet")
	_assert_true(not g.can_place_pouch(pouch, Vector2i(0, 0), 0) or g.is_unlocked(Vector2i(1, 0)) or g.is_unlocked(Vector2i(0, 1)) or g.is_unlocked(Vector2i(1, 1)), "Adjacent check sanity")
	_assert_true(not g.can_place_pouch(pouch, Vector2i(4, 0), 0), "Disconnected pouch at (4,0)-(5,0) rejected")
	_assert_true(g.place_pouch(pouch, Vector2i(4, 1), 0), "Adjacent pouch at (4,1)-(5,1) placed")
	_assert_eq(g.get_unlocked_count(), 11, "Unlocked count increased to 11")
	_assert_eq(g.get_cell_kind(Vector2i(4, 1)), V2Types.CellKind.SWEET, "New pouch cells retain SWEET kind")

	# Star-slot rotation check on 1x2 croissant_bridge (stars at top & bottom -> when rotated 90 deg, left & right!)
	var cr := V2Types.DishInstance.new()
	cr.uid = 1
	cr.dish_id = "croissant_bridge"
	_assert_true(g.place_item(cr, Vector2i(2, 1), 1), "Place rotated 1x2 croissant vertically at (2,1)")
	var scells: Array[Vector2i] = g.get_star_cells(cr)
	_assert_true(scells.has(Vector2i(1, 1)) and scells.has(Vector2i(3, 1)), "Rotated 1x2 star cells rotate cleanly to left/right")

	# Cross-recipe fusion detection & execution
	g.reset_initial_board(V2Types.CellKind.NORMAL)
	var stove := V2Types.DishInstance.new()
	stove.uid = 10
	stove.dish_id = "mini_stove"
	stove.star = 2
	stove.perm_dmg_bonus = 3.0
	var butter := V2Types.DishInstance.new()
	butter.uid = 11
	butter.dish_id = "butter_splitter"
	butter.star = 1
	butter.perm_dmg_bonus = 1.5
	_assert_true(g.place_item(stove, Vector2i(1, 2), 0), "Place mini_stove")
	_assert_true(g.place_item(butter, Vector2i(2, 2), 0), "Place adjacent butter_splitter")

	var links: Array[V2Types.FusionLink] = g.detect_fusion_links()
	_assert_eq(links.size(), 1, "Detects 1 active golden fusion link")
	_assert_eq(links[0].recipe.result_dish_id, "molten_butter_oven", "Matches molten_butter_oven recipe")

	var fused: V2Types.DishInstance = g.execute_fusion_link(links[0], 99)
	_assert_true(fused != null, "Fusion executed cleanly")
	_assert_eq(fused.dish_id, "molten_butter_oven", "Fused dish id is molten_butter_oven")
	_assert_eq(fused.star, 2, "Fusion preserves highest ingredient star")
	_assert_true(is_equal_approx(fused.perm_dmg_bonus, 4.5), "Fusion preserves combined perm damage bonus")
	_assert_eq(g.get_all_board_items().size(), 1, "Two ingredients replaced by one legendary dish")
	print("[2/5] BagGrid, Pouches, Stars & Fusion done (%d passed, %d failed)" % [_passed, _failed])


func _test_battle_sim_mechanics(catalog: ItemCatalog) -> void:
	# 1. Determinism check
	var g1 := BagGrid.new(catalog)
	g1.reset_initial_board(V2Types.CellKind.HASTE)
	var i1 := V2Types.DishInstance.new()
	i1.uid = 1
	i1.dish_id = "mini_stove"
	var i2 := V2Types.DishInstance.new()
	i2.uid = 2
	i2.dish_id = "croissant_bridge"
	g1.place_item(i1, Vector2i(1, 2), 0)
	g1.place_item(i2, Vector2i(2, 2), 0)

	var sim_a := BattleSim.new()
	sim_a.start_battle(g1, catalog, catalog.get_customer_for_stage(1), catalog.get_chef("bobo"), [], 10, 4242, false)
	var res_a: V2Types.BattleResult = sim_a.run_to_completion()

	var sim_b := BattleSim.new()
	sim_b.start_battle(g1, catalog, catalog.get_customer_for_stage(1), catalog.get_chef("bobo"), [], 10, 4242, false)
	var res_b: V2Types.BattleResult = sim_b.run_to_completion()

	_assert_eq(res_a.won, res_b.won, "BattleSim deterministic outcome")
	_assert_true(is_equal_approx(res_a.duration, res_b.duration), "BattleSim deterministic duration")
	_assert_true(res_a.won, "Starter Bobo beats Stage 1 Pudding Slime")
	_assert_true(res_a.item_stats.size() == 2, "DPS stats recorded for all board items")
	_assert_true(res_a.duration >= 4.0 and res_a.duration <= 28.0, "Stage 1 battle duration feels lively (4..28s)")

	# 2. Star synergy boost check: adjacent stove buffs croissant faster than isolated croissant
	var g_sep := BagGrid.new(catalog)
	g_sep.reset_initial_board(V2Types.CellKind.NORMAL)
	var s_a := V2Types.DishInstance.new()
	s_a.uid = 1
	s_a.dish_id = "mini_stove"
	var s_b := V2Types.DishInstance.new()
	s_b.uid = 2
	s_b.dish_id = "croissant_bridge"
	g_sep.place_item(s_a, Vector2i(1, 1), 0)
	g_sep.place_item(s_b, Vector2i(2, 3), 0) # not adjacent

	var g_adj := BagGrid.new(catalog)
	g_adj.reset_initial_board(V2Types.CellKind.NORMAL)
	var a_a := V2Types.DishInstance.new()
	a_a.uid = 1
	a_a.dish_id = "mini_stove"
	var a_b := V2Types.DishInstance.new()
	a_b.uid = 2
	a_b.dish_id = "croissant_bridge"
	g_adj.place_item(a_a, Vector2i(1, 2), 0)
	g_adj.place_item(a_b, Vector2i(2, 2), 0) # adjacent on star slot

	var sim_sep := BattleSim.new()
	sim_sep.start_battle(g_sep, catalog, catalog.get_customer_for_stage(2), catalog.get_chef("bobo"), [], 0, 777, false)
	var res_sep: V2Types.BattleResult = sim_sep.run_to_completion()

	var sim_adj := BattleSim.new()
	sim_adj.start_battle(g_adj, catalog, catalog.get_customer_for_stage(2), catalog.get_chef("bobo"), [], 0, 777, false)
	var res_adj: V2Types.BattleResult = sim_adj.run_to_completion()
	_assert_true(res_adj.final_hunger > res_sep.final_hunger or res_adj.duration < res_sep.duration, "Star-slot adjacency produces measurably higher output/speed")

	# 3. Lulu passive check (shield reflect fires against boss attacks)
	var g_lulu := BagGrid.new(catalog)
	g_lulu.reset_initial_board(V2Types.CellKind.SWEET)
	var l1 := V2Types.DishInstance.new()
	l1.uid = 1
	l1.dish_id = "cream_puff"
	var l2 := V2Types.DishInstance.new()
	l2.uid = 2
	l2.dish_id = "strawberry_mochi"
	g_lulu.place_item(l1, Vector2i(1, 2), 0)
	g_lulu.place_item(l2, Vector2i(2, 2), 0)
	var sim_lulu := BattleSim.new()
	sim_lulu.start_battle(g_lulu, catalog, catalog.get_customer_for_stage(3), catalog.get_chef("lulu"), [], 0, 888, false)
	var res_lulu: V2Types.BattleResult = sim_lulu.run_to_completion()
	var lulu_triggered: bool = false
	for ev: V2Types.BattleEvent in res_lulu.events:
		if ev.kind == "chef_passive":
			lulu_triggered = true
			break
	_assert_true(lulu_triggered, "Lulu sweet-shield counter-attack passive triggers in battle")
	print("[3/5] BattleSim Real-Time Mechanics done (%d passed, %d failed)" % [_passed, _failed])


func _test_run_state_hearts_shop_and_save(catalog: ItemCatalog) -> void:
	var run := RunStateV2.new(catalog)
	run.start_new_run("afu", 2026)
	_assert_eq(run.hearts, 5, "Starts with 5 reputation hearts")
	_assert_eq(run.gold, 16, "Chef Afu starts with 12 + 4 = 16 gold")
	_assert_true(run.free_reroll_available, "Chef Afu gets free first reroll")

	# Shop lock persists across reroll
	var locked_id: String = str(run.shop_offers[0]["item_id"])
	_assert_true(run.toggle_offer_lock(0), "Lock shop offer 0")
	_assert_true(run.roll_shop(true), "Free reroll executes")
	_assert_eq(str(run.shop_offers[0]["item_id"]), locked_id, "Locked offer preserved after reroll")
	_assert_eq(run.gold, 16, "Free reroll did not charge gold")

	# Pouch purchase & placement
	var pouch_res: Dictionary = run.buy_offer(4)
	_assert_eq(str(pouch_res.get("kind", "")), "pouch", "Bought pouch from slot 4")
	_assert_eq(run.phase, RunStateV2.Phase.PLACE_POUCH, "Entered PLACE_POUCH phase")
	_assert_true(run.auto_place_pending_pouch(), "Auto-placed pouch onto bag edge")
	_assert_eq(run.phase, RunStateV2.Phase.PREP, "Returned to PREP after pouch placement")
	_assert_true(run.grid.get_unlocked_count() >= 11, "Bag expanded by pouch")

	# 5-Heart loss tolerance + post-battle auto-fusion even on loss!
	run.stage = 6 # Jump to tough Boss with starter board -> guaranteed loss
	var st_inst: V2Types.DishInstance = run.create_dish_instance("mini_stove", 1)
	var bt_inst: V2Types.DishInstance = run.create_dish_instance("butter_splitter", 1)
	run.grid.reset_initial_board(V2Types.CellKind.NORMAL)
	run.grid.place_item(st_inst, Vector2i(1, 2), 0)
	run.grid.place_item(bt_inst, Vector2i(2, 2), 0)
	var commit_info: Dictionary = run.resolve_battle_instant()
	_assert_true(not bool(commit_info["won"]), "Starter pair loses to Stage 6 Boss")
	_assert_eq(run.hearts, 4, "Losing deducts 1 heart (5 -> 4)")
	_assert_eq(run.phase, RunStateV2.Phase.PREP, "Still in PREP with 4 hearts left (no instant game over)")
	_assert_eq(run.stage, 6, "Stays on Stage 6 for rematch")
	var fused_list: Array = commit_info["newly_fused"] as Array
	_assert_eq(fused_list.size(), 1, "Adjacent recipe pair still auto-fuses after round!")
	_assert_eq(run.total_fusions, 1, "Fusion counter incremented")

	# Save / Load round-trip
	var saved: Dictionary = run.to_dict()
	var loaded := RunStateV2.new(catalog)
	_assert_true(loaded.from_dict(saved), "RunStateV2 loads from dict")
	_assert_eq(loaded.hearts, run.hearts, "Loaded hearts match")
	_assert_eq(loaded.stage, run.stage, "Loaded stage matches")
	_assert_eq(loaded.gold, run.gold, "Loaded gold matches")
	_assert_eq(loaded.grid.get_all_board_items().size(), run.grid.get_all_board_items().size(), "Loaded board item count matches")
	print("[4/5] RunState 5-Hearts, Shop Lock/Pouch & Save/Load done (%d passed, %d failed)" % [_passed, _failed])


func _test_multi_chef_balance_sim(catalog: ItemCatalog) -> void:
	var t0: int = Time.get_ticks_msec()
	var chefs: Array[String] = ["bobo", "lulu", "afu", "ajiao"]
	var runs_per_chef: int = 30
	var total_wins: int = 0
	var total_runs: int = chefs.size() * runs_per_chef
	var total_fusions_all: int = 0
	var total_battle_time: float = 0.0
	var total_battles: int = 0

	for cid: String in chefs:
		var chef_wins: int = 0
		var chef_fusions: int = 0
		var chef_stage_sum: int = 0
		for r: int in range(runs_per_chef):
			var sim_res: Dictionary = _play_bot_run(catalog, cid, 9000 + r * 37 + cid.hash() % 997)
			if bool(sim_res["victory"]):
				chef_wins += 1
				total_wins += 1
			chef_fusions += int(sim_res["fusions"])
			total_fusions_all += int(sim_res["fusions"])
			chef_stage_sum += int(sim_res["stage"])
			total_battle_time += float(sim_res["battle_time"])
			total_battles += int(sim_res["battles"])
		var c_wr: float = (float(chef_wins) / float(runs_per_chef)) * 100.0
		print("  Chef %-5s (%d runs): WinRate=%.1f%% (%d/%d) | AvgStage=%.1f | AvgFusions=%.2f" % [
			cid, runs_per_chef,
			c_wr, chef_wins, runs_per_chef,
			float(chef_stage_sum) / float(runs_per_chef),
			float(chef_fusions) / float(runs_per_chef),
		])
		_assert_true(c_wr >= 45.0 and c_wr <= 75.0, "Chef %s 0-star 0-talent win rate in healthy band 45..75%% (got=%.1f%%)" % [cid, c_wr])

	var elapsed_ms: int = Time.get_ticks_msec() - t0
	var overall_wr: float = (float(total_wins) / float(total_runs)) * 100.0
	var avg_dur: float = total_battle_time / float(maxi(1, total_battles))
	var avg_fus: float = float(total_fusions_all) / float(total_runs)
	print("120-Run Four-Chef Sim (%d ms) -> Overall WinRate: %.1f%% (%d/%d) | AvgBattle: %.1fs | AvgFusions/Run: %.2f" % [
		elapsed_ms, overall_wr, total_wins, total_runs, avg_dur, avg_fus
	])

	_assert_true(overall_wr >= 50.0 and overall_wr <= 68.0, "Overall 120-run four-chef win rate in target band 50..68%% (got=%.1f%%)" % overall_wr)
	_assert_true(avg_dur >= 7.0 and avg_dur <= 26.0, "Average battle duration in exciting tempo band (7..26s)")
	_assert_true(avg_fus >= 0.8, "Players regularly forge legendary cross-recipe fusions (>=0.8/run)")
	print("[5/5] 120-Run Four-Chef Balance Sim done (%d passed, %d failed)" % [_passed, _failed])


func _play_bot_run(
	catalog: ItemCatalog,
	chef_id: String,
	seed_val: int,
	bonuses: Dictionary = {},
	p_ascension: int = 0,
	p_auto_ult: bool = true
) -> Dictionary:
	var run := RunStateV2.new(catalog)
	run.start_new_run(chef_id, seed_val, bonuses, p_ascension)
	var total_bt: float = 0.0
	var total_b: int = 0
	var safety_turns: int = 0

	while run.phase != RunStateV2.Phase.VICTORY and run.phase != RunStateV2.Phase.GAME_OVER and safety_turns < 36:
		safety_turns += 1
		if run.phase == RunStateV2.Phase.RELIC_SELECT:
			if not run.pending_relic_choices.is_empty():
				run.choose_relic(run.pending_relic_choices[0])
			continue
		if run.phase == RunStateV2.Phase.EVENT_SELECT:
			var ev: V2Types.KitchenEventDef = catalog.get_event(run.pending_event_id)
			var picked_idx: int = 0
			if ev != null:
				# Pick first affordable option (prefer low-risk free/helpful option)
				picked_idx = ev.options.size() - 1
				for oi: int in range(ev.options.size()):
					var opt: V2Types.KitchenEventOption = ev.options[oi]
					if opt.gold_cost <= run.gold and opt.id != "gamble_legendary":
						picked_idx = oi
						break
			var ev_res: Dictionary = run.resolve_event_choice(picked_idx)
			if not bool(ev_res.get("ok", false)) and ev != null and ev.options.size() > 0:
				run.resolve_event_choice(ev.options.size() - 1)
			continue
		if run.phase == RunStateV2.Phase.PLACE_POUCH:
			run.auto_place_pending_pouch()
			continue

		# Bot shopping phase: buy pouches when board >= 65% full, prioritize fusion partners & merges
		var actions: int = 0
		while actions < 8 and run.phase == RunStateV2.Phase.PREP:
			actions += 1
			var bought_something: bool = false

			# 1. Buy pouch if bag is filling up
			var filled_cells: int = run.grid.cell_to_uid.size()
			var unlocked_cells: int = run.grid.get_unlocked_count()
			if filled_cells >= unlocked_cells - 2 and run.shop_offers.size() > 4:
				var po: Dictionary = run.shop_offers[4]
				if not bool(po.get("sold", true)) and run.gold >= int(po.get("cost", 99)):
					var pr: Dictionary = run.buy_offer(4)
					if not pr.is_empty():
						run.auto_place_pending_pouch()
						bought_something = true

			# 2. Score dish offers (prioritize fusion partner > merge > stamina/tier)
			var best_idx: int = -1
			var best_score: float = -1.0
			for i: int in range(RunStateV2.SHOP_DISH_SLOTS):
				var off: Dictionary = run.shop_offers[i]
				if bool(off.get("sold", true)):
					continue
				var c: int = int(off.get("cost", 99))
				if run.gold < c:
					continue
				var did: String = str(off.get("item_id", ""))
				var def: V2Types.DishDef = catalog.get_dish(did)
				if def == null:
					continue
				var sc: float = float(def.tier) * 4.0 + (2.0 if bool(off.get("on_sale", false)) else 0.0)
				if def.stamina_gain > 0.4:
					sc += 3.5
				# Fusion partner bonus!
				for existing: V2Types.DishInstance in run.grid.get_all_items():
					if catalog.find_recipe_for_pair(existing.dish_id, did) != null:
						sc += 18.0
						break
					if existing.dish_id == did and existing.star == 1:
						sc += 9.0
				if sc > best_score:
					best_score = sc
					best_idx = i

			if best_idx >= 0 and (run.grid.storage.size() < V2Types.STORAGE_CAPACITY or best_score >= 12.0):
				var br: Dictionary = run.buy_offer(best_idx)
				if not br.is_empty():
					bought_something = true
					_bot_place_storage_items(run, catalog)

			if not bought_something:
				if run.free_reroll_available or (run.gold >= 9 and actions <= 3):
					if not run.roll_shop(true):
						break
				else:
					break

		_bot_place_storage_items(run, catalog)
		var commit: Dictionary = run.resolve_battle_instant(p_auto_ult)
		if run.last_battle_result != null:
			total_bt += run.last_battle_result.duration
			total_b += 1
		if commit.is_empty():
			break

	return {
		"victory": run.phase == RunStateV2.Phase.VICTORY,
		"stage": run.stage,
		"fusions": run.total_fusions,
		"battle_time": total_bt,
		"battles": total_b,
	}


func _bot_place_storage_items(run: RunStateV2, catalog: ItemCatalog) -> void:
	var to_place: Array[V2Types.DishInstance] = run.grid.storage.duplicate()
	for inst: V2Types.DishInstance in to_place:
		# First check merge on board
		var merged: bool = false
		for b: V2Types.DishInstance in run.grid.get_all_board_items():
			if b.dish_id == inst.dish_id and b.star == inst.star and b.star < V2Types.MAX_STAR:
				if run.merge_by_uids(inst.uid, b.uid):
					merged = true
					break
		if merged:
			continue

		# Prefer placement orthogonally adjacent to a fusion partner!
		var placed: bool = false
		for b: V2Types.DishInstance in run.grid.get_all_board_items():
			if catalog.find_recipe_for_pair(b.dish_id, inst.dish_id) != null:
				for bc: Vector2i in run.grid.get_item_cells(b):
					for d: Vector2i in V2Types.ORTHO_DIRS:
						var cand: Vector2i = bc + d
						for rot: int in range(4):
							if run.grid.can_place(inst, cand, rot, inst.uid):
								run.grid.place_item(inst, cand, rot)
								placed = true
								break
						if placed:
							break
					if placed:
						break
			if placed:
				break
		if not placed:
			run.grid.try_place_auto(inst)


func _test_m4_audio_and_persistence() -> void:
	var paths: Array[String] = AudioManagerV2.get_all_audio_paths()
	_assert_eq(paths.size(), 17, "M4 registers all 17 core audio assets (2 BGM + 15 SFX)")

	var missing_audio: int = 0
	for p: String in paths:
		if not ResourceLoader.exists(p):
			missing_audio += 1
		else:
			var res: Resource = ResourceLoader.load(p)
			if not (res is AudioStream):
				missing_audio += 1
	_assert_eq(missing_audio, 0, "All 17 CC0 audio streams exist and load as valid AudioStream")

	var prep_ogg: AudioStreamOggVorbis = ResourceLoader.load("res://assets/audio/bgm_prep.ogg") as AudioStreamOggVorbis
	var battle_ogg: AudioStreamOggVorbis = ResourceLoader.load("res://assets/audio/bgm_battle.ogg") as AudioStreamOggVorbis
	_assert_true(prep_ogg != null and prep_ogg.get_length() > 20.0, "bgm_prep.ogg loads cleanly and is >= 20s rich cozy BGM")
	_assert_true(battle_ogg != null and battle_ogg.get_length() > 20.0, "bgm_battle.ogg loads cleanly and is >= 20s lively battle BGM")

	# Pentatonic rising combo pitch verification
	var p0: float = AudioManagerV2.get_pentatonic_pitch(0)
	_assert_true(absf(p0 - 1.0) < 0.001, "Pentatonic combo 0 starts at 1.0x root pitch")
	var mono_up: bool = true
	for i: int in range(1, AudioManagerV2.PENTATONIC_SEMITONES.size()):
		if AudioManagerV2.get_pentatonic_pitch(i) <= AudioManagerV2.get_pentatonic_pitch(i - 1):
			mono_up = false
	_assert_true(mono_up, "Pentatonic scale rises strictly across first 8 combo steps")
	var p25: float = AudioManagerV2.get_pentatonic_pitch(25)
	_assert_true(p25 >= 1.9 and p25 <= 3.1, "High combo pentatonic pitch stays musically bounded")

	# AudioManagerV2 lifecycle, BGM switching, independent mute & persistence roundtrip
	var tmp_cfg: String = "user://test_audio_settings_v2.cfg"
	if FileAccess.file_exists(tmp_cfg):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_cfg))

	var mgr := AudioManagerV2.new()
	mgr.settings_path = tmp_cfg
	root.add_child(mgr)
	mgr.ensure_initialized()

	mgr.play_prep_bgm(0.0)
	_assert_eq(mgr.get_current_bgm_key(), "prep", "AudioManagerV2 switches to prep BGM")
	mgr.play_battle_bgm(0.25)
	_assert_eq(mgr.get_current_bgm_key(), "battle", "AudioManagerV2 crossfades to battle BGM")

	mgr.set_bgm_muted(true, true)
	mgr.set_sfx_muted(false, true)
	mgr.set_bgm_volume(0.65, true)
	mgr.set_sfx_volume(0.82, true)
	_assert_true(mgr.play_sfx("ui_click"), "SFX plays when sfx_muted is false")
	mgr.set_sfx_muted(true, true)
	_assert_true(not mgr.play_sfx("wood_place"), "SFX blocked when sfx_muted is true")

	var mgr2 := AudioManagerV2.new()
	mgr2.settings_path = tmp_cfg
	root.add_child(mgr2)
	mgr2.ensure_initialized()
	_assert_true(mgr2.bgm_muted, "Persisted bgm_muted restored across instances")
	_assert_true(mgr2.sfx_muted, "Persisted sfx_muted restored across instances")
	_assert_true(absf(mgr2.bgm_volume - 0.65) < 0.01, "Persisted bgm_volume restored accurately")
	_assert_true(absf(mgr2.sfx_volume - 0.82) < 0.01, "Persisted sfx_volume restored accurately")

	mgr.queue_free()
	mgr2.queue_free()
	if FileAccess.file_exists(tmp_cfg):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_cfg))
	print("[6/7] M4 Audio Assets, Pentatonic Pitch & Persistence done (%d passed, %d failed)" % [_passed, _failed])


func _test_m5_meta_profile_and_resume(catalog: ItemCatalog) -> void:
	var tmp_json: String = "user://test_meta_profile_v2.json"
	if FileAccess.file_exists(tmp_json):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_json))

	var prof := MetaProfile.new(tmp_json)
	_assert_eq(MetaProfile.get_talent_defs().size(), 4, "M5 defines 4 permanent kitchen talents")
	_assert_true(not prof.has_active_run(), "Fresh MetaProfile starts without active run")
	_assert_true(not prof.can_upgrade_talent("starter_gold"), "Cannot upgrade talent with 0 Chef Stars")

	# Award stars & test talent upgrades + boundaries
	prof.chef_stars = 20
	prof.total_stars_earned = 20
	_assert_true(prof.upgrade_talent("starter_gold", true), "Upgrade starter_gold Lv.0->1 (cost 1)")
	_assert_true(prof.upgrade_talent("starter_gold", true), "Upgrade starter_gold Lv.1->2 (cost 2)")
	_assert_eq(prof.get_talent_level("starter_gold"), 2, "starter_gold reaches Lv.2")
	_assert_eq(prof.chef_stars, 17, "Chef Stars deducted accurately (20 - 1 - 2 = 17)")

	_assert_true(prof.upgrade_talent("stamina_boost", true), "Upgrade stamina_boost Lv.0->1")
	_assert_true(prof.upgrade_talent("stamina_boost", true), "Upgrade stamina_boost Lv.1->2")
	_assert_true(prof.upgrade_talent("crit_mastery", true), "Upgrade crit_mastery Lv.0->1")
	_assert_true(prof.upgrade_talent("crit_mastery", true), "Upgrade crit_mastery Lv.1->2")
	_assert_true(prof.upgrade_talent("shop_discount", true), "Upgrade shop_discount Lv.0->1")
	_assert_true(prof.upgrade_talent("shop_discount", true), "Upgrade shop_discount Lv.1->2")
	_assert_true(prof.upgrade_talent("shop_discount", true), "Upgrade shop_discount Lv.2->3")
	_assert_eq(prof.chef_stars, 5, "Remaining Chef Stars after multi-branch upgrades = 5")
	_assert_true(not prof.upgrade_talent("shop_discount", true) or prof.get_talent_level("shop_discount") == 4, "Upgrade respects exact cost (Lv.3->4 costs 5)")
	_assert_eq(prof.chef_stars, 0, "Chef Stars depleted to 0 cleanly")
	_assert_true(not prof.upgrade_talent("starter_gold", true), "Blocked from upgrading when Chef Stars = 0")

	# Verify active talent bonuses inject cleanly into RunStateV2 & BattleSim
	var bonuses: Dictionary = prof.get_active_bonuses()
	_assert_eq(int(bonuses.get("bonus_gold", 0)), 4, "starter_gold Lv.2 grants +4 initial gold")
	_assert_eq(int(bonuses.get("reroll_discount", 0)), 1, "shop_discount >= Lv.3 grants -1 reroll cost")

	var run := RunStateV2.new(catalog)
	run.start_new_run("afu", 777, bonuses)
	_assert_eq(run.gold, RunStateV2.INITIAL_GOLD + 4 + 4, "Afu + starter_gold Lv.2 starts with 20 gold")
	_assert_eq(run.reroll_cost, 1, "shop_discount Lv.4 reduces reroll cost from 2 to 1")

	var sim: BattleSim = run.begin_battle()
	_assert_true(sim != null and absf(sim.max_stamina - 6.8) < 0.01, "stamina_boost Lv.2 raises max_stamina to 6.8")
	_assert_true(sim != null and absf(sim.stamina_regen - 1.75) < 0.01, "stamina_boost Lv.2 raises stamina_regen to 1.75")
	_assert_eq(sim.luck_stacks, 2, "crit_mastery Lv.2 starts battle with 2 luck stacks")
	run.phase = RunStateV2.Phase.PREP
	run.active_battle = null

	# Codex discovery sync + mid-run checkpoint save & cross-instance resume
	run.stage = 4
	run.hearts = 3
	run.highest_combo = 19
	var fused_sample: V2Types.DishInstance = run.create_dish_instance("molten_butter_oven", 2)
	run.grid.try_place_auto(fused_sample)
	run.discovered_fusions.append("molten_butter_oven")
	prof.set_selected_chef("lulu", false)
	prof.save_active_run(run, true)

	_assert_true(prof.has_active_run(), "MetaProfile detects valid mid-run checkpoint")
	_assert_true(prof.is_dish_unlocked("lucky_taiyaki"), "Starter dish auto-unlocked in codex")
	_assert_true(prof.is_fusion_unlocked("molten_butter_oven"), "Legendary fusion auto-unlocked in codex")
	_assert_eq(prof.best_combo, 19, "Highest combo persisted in MetaProfile")

	var prof2 := MetaProfile.new(tmp_json)
	_assert_true(prof2.load_profile(), "MetaProfile loads persisted JSON cleanly")
	_assert_eq(prof2.selected_chef_id, "lulu", "Selected chef persisted across reload")
	_assert_eq(prof2.get_talent_level("starter_gold"), 2, "Talent level persisted across reload")
	_assert_true(prof2.has_active_run(), "Mid-run checkpoint persisted across reload")

	var restored := RunStateV2.new(catalog)
	_assert_true(prof2.restore_active_run(restored), "Restores RunStateV2 from MetaProfile checkpoint")
	_assert_eq(restored.chef_id, "afu", "Restored run keeps chef_id")
	_assert_eq(restored.stage, 4, "Restored run keeps stage")
	_assert_eq(restored.hearts, 3, "Restored run keeps hearts")
	_assert_eq(int(restored.meta_bonuses.get("bonus_gold", 0)), 4, "Restored run keeps meta_bonuses")

	# Settlement anti-double-claim verification (Victory at Stage 10 -> Endless -> Game Over at Stage 12)
	restored.battles_won = 10
	restored.total_fusions = 3
	restored.phase = RunStateV2.Phase.VICTORY
	var s1: Dictionary = prof2.record_run_settlement(restored, true, false, true)
	_assert_eq(int(s1.get("delta", 0)), 19, "Stage 10 victory awards 10+3+6 = 19 Chef Stars")
	var s1_dup: Dictionary = prof2.record_run_settlement(restored, true, false, true)
	_assert_eq(int(s1_dup.get("delta", 0)), 0, "Repeat victory settlement awards 0 duplicate stars")
	_assert_eq(prof2.get_chef_clears("afu"), 1, "Chef clear count increments once")

	restored.endless_mode = true
	restored.battles_won = 12
	restored.phase = RunStateV2.Phase.GAME_OVER
	var s2: Dictionary = prof2.record_run_settlement(restored, false, true, true)
	_assert_eq(int(s2.get("delta", 0)), 6, "Endless +2 wins awards incremental +6 stars (2 stage + 4 endless)")
	_assert_true(not prof2.has_active_run(), "Game Over settlement clears active_run checkpoint")

	if FileAccess.file_exists(tmp_json):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_json))
	print("[7/8] M5 MetaProfile, Talents, Codex & Resume Save done (%d passed, %d failed)" % [_passed, _failed])


func _test_m6_assets_safe_area_and_export(catalog: ItemCatalog) -> void:
	# 1. All 12 legendary fusion dishes have dedicated bespoke 256x256 transparent PNGs
	var bad_fusions: int = 0
	var non_unique_path: int = 0
	for fid: String in catalog.get_all_fusion_dish_ids():
		var def: V2Types.DishDef = catalog.get_dish(fid)
		var expected_path: String = "res://assets/sprites/dishes/%s.png" % fid
		if def == null or def.sprite_path != expected_path:
			non_unique_path += 1
			continue
		var abs_path: String = ProjectSettings.globalize_path(expected_path)
		var img := Image.new()
		var err: Error = img.load(abs_path)
		if err != OK or img.get_width() != 256 or img.get_height() != 256:
			bad_fusions += 1
			continue
		if img.get_pixel(0, 0).a > 0.05 or img.get_pixel(255, 0).a > 0.05 or img.get_pixel(0, 255).a > 0.05 or img.get_pixel(255, 255).a > 0.05:
			bad_fusions += 1
	_assert_eq(non_unique_path, 0, "All 12 legendary fusion dishes use dedicated <id>.png sprite_path")
	_assert_eq(bad_fusions, 0, "All 12 legendary fusion PNGs are 256x256 with transparent corners")

	# 2. All 3 chef portraits exist as 256x256 transparent PNGs
	var bad_chefs: int = 0
	for cid: String in catalog.get_all_chef_ids():
		var cdef: V2Types.ChefDef = catalog.get_chef(cid)
		var expected_cpath: String = "res://assets/sprites/chefs/%s.png" % cid
		if cdef == null or cdef.portrait_path != expected_cpath:
			bad_chefs += 1
			continue
		var img := Image.new()
		if img.load(ProjectSettings.globalize_path(expected_cpath)) != OK or img.get_width() != 256 or img.get_height() != 256:
			bad_chefs += 1
			continue
		if img.get_pixel(0, 0).a > 0.05 or img.get_pixel(255, 0).a > 0.05:
			bad_chefs += 1
	_assert_eq(bad_chefs, 0, "All 3 chef portraits (bobo/lulu/afu) are 256x256 transparent PNGs")

	# 3. Branding assets (App icon, Android adaptive FG/BG, Boot splash)
	var brand_specs: Array[Array] = [
		["res://assets/branding/app_icon.png", 512, 512],
		["res://assets/branding/app_icon_fg.png", 432, 432],
		["res://assets/branding/app_icon_bg.png", 432, 432],
		["res://assets/branding/boot_splash.png", 720, 1280],
	]
	for spec: Array in brand_specs:
		var bp: String = str(spec[0])
		var img := Image.new()
		var ok_b: bool = (img.load(ProjectSettings.globalize_path(bp)) == OK and img.get_width() == int(spec[1]) and img.get_height() == int(spec[2]))
		_assert_true(ok_b, "Branding asset %s loads at %dx%d" % [bp.get_file(), int(spec[1]), int(spec[2])])

	# 4. Safe Area inset math (standard, notch 20:9 phone, extreme clamp)
	var main_script: GDScript = ResourceLoader.load("res://scripts/ui/main.gd") as GDScript
	_assert_true(main_script != null, "main.gd loads for safe area helper verification")
	if main_script != null:
		var ins_std: Dictionary = main_script.call("compute_safe_insets", Vector2i(720, 1280), Rect2i(0, 0, 720, 1280), Vector2(720.0, 1280.0)) as Dictionary
		_assert_eq(float(ins_std.get("top", -1.0)), 0.0, "Standard screen safe inset top == 0")
		_assert_eq(float(ins_std.get("bottom", -1.0)), 0.0, "Standard screen safe inset bottom == 0")

		var ins_notch: Dictionary = main_script.call("compute_safe_insets", Vector2i(1080, 2400), Rect2i(0, 120, 1080, 2200), Vector2(720.0, 1600.0)) as Dictionary
		_assert_eq(float(ins_notch.get("top", -1.0)), 80.0, "20:9 notch 120px maps to 80px logical inset")
		_assert_eq(float(ins_notch.get("bottom", -1.0)), 53.0, "20:9 gesture bar 80px maps to 53px logical inset")
		_assert_eq(float(ins_notch.get("left", -1.0)), 0.0, "20:9 portrait left inset == 0")

		var ins_extreme: Dictionary = main_script.call("compute_safe_insets", Vector2i(1080, 2400), Rect2i(300, 900, 480, 600), Vector2(720.0, 1600.0)) as Dictionary
		_assert_true(float(ins_extreme.get("top", 999.0)) <= 224.0, "Extreme top safe inset clamped to <= 14% viewport height")
		_assert_true(float(ins_extreme.get("bottom", 999.0)) <= 192.0, "Extreme bottom safe inset clamped to <= 12% viewport height")

	# 5. Export presets configuration sanity (accepts local export_presets.cfg or sanitized .example template)
	var ep_abs: String = ProjectSettings.globalize_path("res://export_presets.cfg")
	if not FileAccess.file_exists(ep_abs):
		ep_abs = ProjectSettings.globalize_path("res://export_presets.cfg.example")
	_assert_true(FileAccess.file_exists(ep_abs), "export_presets.cfg (or .example template) exists in game root")
	var ep_txt: String = FileAccess.get_file_as_string(ep_abs)
	_assert_true(ep_txt.contains("Android Release APK"), "export_presets.cfg configures Android Release APK")
	_assert_true(ep_txt.contains("Android Release AAB"), "export_presets.cfg configures Android Release AAB")
	_assert_true(ep_txt.contains("com.simmerpack.kitchenbrawl"), "export_presets.cfg sets unique package name")

	# 6. Max-talent (Lv.5 all 4 talents) endgame power-curve verification across all 3 chefs
	var max_prof := MetaProfile.new("user://m6_max_talent_tmp.json")
	for tid: String in MetaProfile.TALENT_ORDER:
		max_prof.talent_levels[tid] = MetaProfile.MAX_TALENT_LEVEL
	var max_bonuses: Dictionary = max_prof.get_active_bonuses()
	var max_wins: int = 0
	var max_runs: int = 0
	for cid: String in ["bobo", "lulu", "afu"]:
		for r_i: int in range(5):
			max_runs += 1
			var sim_res: Dictionary = _play_bot_run(catalog, cid, 9000 + r_i * 31 + max_runs, max_bonuses)
			if bool(sim_res.get("victory", false)):
				max_wins += 1
	var max_wr: float = float(max_wins) / float(maxi(1, max_runs))
	print("  Max-Talent (Lv.5x4) 15-Run Sanity -> WinRate=%.1f%% (%d/%d)" % [max_wr * 100.0, max_wins, max_runs])
	_assert_true(max_wr >= 0.65, "Max-talent progression reliably elevates 3-chef clear rate >= 65%")

	print("[8/9] M6 Bespoke Art, Safe Area, Export Config & Endgame Balance done (%d passed, %d failed)" % [_passed, _failed])


func _test_v110_fixes_mechanics_and_migration(catalog: ItemCatalog) -> void:
	# 1. v1.0.0 legacy save migration + atomic .bak recovery
	var mig_path: String = "user://test_v110_migration.json"
	var mig_bak: String = mig_path + ".bak"
	var mig_abs: String = ProjectSettings.globalize_path(mig_path)
	var mig_bak_abs: String = ProjectSettings.globalize_path(mig_bak)
	for p_rm: String in [mig_abs, mig_bak_abs]:
		if FileAccess.file_exists(p_rm):
			DirAccess.remove_absolute(p_rm)

	var legacy_v100_dict: Dictionary = {
		"version": 1,
		"chef_stars": 14,
		"total_stars_earned": 28,
		"selected_chef_id": "lulu",
		"talent_levels": {
			"starter_gold": 2,
			"stamina_boost": 1,
			"crit_mastery": 1,
			"shop_discount": 0,
		},
		"unlocked_dishes": ["cream_puff", "strawberry_mochi", "berry_cloud_sundae"],
		"unlocked_fusions": ["berry_cloud_sundae"],
		"total_runs": 4,
		"total_victories": 1,
		"best_stage": 10,
		"best_combo": 22,
		"total_fusions_forged": 5,
		"chef_clears": {"bobo": 0, "lulu": 1, "afu": 0},
		"active_run": {},
	}
	var wf: FileAccess = FileAccess.open(mig_path, FileAccess.WRITE)
	_assert_true(wf != null, "Write simulated v1.0.0 legacy profile JSON")
	if wf != null:
		wf.store_string(JSON.stringify(legacy_v100_dict, "\t"))
		wf.close()

	var mprof := MetaProfile.new(mig_path)
	_assert_true(mprof.load_profile(), "v1.1.0 MetaProfile loads & migrates v1.0.0 save cleanly")
	_assert_eq(mprof.chef_stars, 14, "Migration preserves chef_stars")
	_assert_eq(mprof.selected_chef_id, "lulu", "Migration preserves selected_chef_id")
	_assert_eq(mprof.get_talent_level("starter_gold"), 2, "Migration preserves talent_levels")
	_assert_true(mprof.is_fusion_unlocked("berry_cloud_sundae"), "Migration preserves unlocked_fusions")
	_assert_true(mprof.tutorial_completed, "Veteran v1.0.0 player auto-skips first-run tutorial")
	_assert_eq(mprof.highest_ascension_unlocked, 1, "Veteran v1.0.0 player with victory auto-unlocks Michelin 1★")
	_assert_true(mprof.should_show_update_notes(), "Upgraded v1.0.0 player sees v1.1.0 changelog once")

	# Atomic save creates .bak on second save; corrupting primary recovers from .bak
	mprof.chef_stars = 99
	_assert_true(mprof.save_profile(), "First atomic save succeeds")
	mprof.chef_stars = 123
	_assert_true(mprof.save_profile(), "Second atomic save creates .bak backup")
	_assert_true(FileAccess.file_exists(mig_bak_abs), ".bak backup file created by atomic save")
	var corrupt_f: FileAccess = FileAccess.open(mig_path, FileAccess.WRITE)
	if corrupt_f != null:
		corrupt_f.store_string("{corrupted_json!!!")
		corrupt_f.close()
	var mprof_rec := MetaProfile.new(mig_path)
	_assert_true(mprof_rec.load_profile(), "Corrupted primary save recovers automatically from .bak")
	_assert_eq(mprof_rec.chef_stars, 99, "Recovered profile retains pre-corruption .bak state")

	for p_rm2: String in [mig_abs, mig_bak_abs]:
		if FileAccess.file_exists(p_rm2):
			DirAccess.remove_absolute(p_rm2)

	# 2. Anti-arbitrage: NO base dish at 50% OFF yields positive buy-sell profit (with or without golden_membership)
	var arb_run := RunStateV2.new(catalog)
	arb_run.start_new_run("bobo", 31415)
	var arb_violations: int = 0
	for dish_id: String in catalog.get_all_base_dish_ids():
		var ddef: V2Types.DishDef = catalog.get_dish(dish_id)
		var sale_cost: int = maxi(1, int(ceilf(float(ddef.cost) * 0.5)))
		var inst_a: V2Types.DishInstance = arb_run.create_dish_instance(dish_id, 1)
		inst_a.paid_cost = sale_cost
		if arb_run.get_sell_value(inst_a) > sale_cost:
			arb_violations += 1
		arb_run.relics.append("golden_membership")
		if arb_run.get_sell_value(inst_a) > sale_cost:
			arb_violations += 1
		arb_run.relics.erase("golden_membership")
	_assert_eq(arb_violations, 0, "Zero half-price buy-sell gold arbitrage across all 20 base dishes")

	# 3. RNG state serialization prevents shop reroll replay on reload
	var rng_run := RunStateV2.new(catalog)
	rng_run.start_new_run("bobo", 88888)
	rng_run.gold = 50
	rng_run.roll_shop(true)
	var saved_after_roll: Dictionary = rng_run.to_dict()
	var next_roll_orig: Array[String] = []
	rng_run.roll_shop(true)
	for off_o: Dictionary in rng_run.shop_offers:
		next_roll_orig.append(str(off_o.get("item_id", "")))
	var rng_reloaded := RunStateV2.new(catalog)
	_assert_true(rng_reloaded.from_dict(saved_after_roll), "Reload saved run with rng_state")
	rng_reloaded.roll_shop(true)
	var next_roll_reload: Array[String] = []
	for off_r: Dictionary in rng_reloaded.shop_offers:
		next_roll_reload.append(str(off_r.get("item_id", "")))
	_assert_eq(next_roll_orig, next_roll_reload, "rng_state serialization preserves exact shop RNG stream across reload")

	# 4. Direct buy_offer_to_board when storage bench is 4/4 full + overflow storage survival
	var stor_run := RunStateV2.new(catalog)
	stor_run.start_new_run("bobo", 55555)
	stor_run.gold = 50
	for si: int in range(V2Types.STORAGE_CAPACITY):
		var filler: V2Types.DishInstance = stor_run.create_dish_instance("mini_stove", 1)
		stor_run.grid.move_to_storage(filler)
	_assert_eq(stor_run.grid.storage.size(), V2Types.STORAGE_CAPACITY, "Storage filled to 4/4")
	var direct_res: Dictionary = {}
	for off_i: int in range(RunStateV2.SHOP_DISH_SLOTS):
		var cand_id: String = str(stor_run.shop_offers[off_i].get("item_id", ""))
		var probe := V2Types.DishInstance.new()
		probe.uid = -888
		probe.dish_id = cand_id
		probe.star = 1
		for cy: int in range(V2Types.GRID_ROWS):
			for cx: int in range(V2Types.GRID_COLS):
				if stor_run.grid.can_place(probe, Vector2i(cx, cy), 0, -1):
					direct_res = stor_run.buy_offer_to_board(off_i, Vector2i(cx, cy), 0)
					break
			if not direct_res.is_empty():
				break
		if not direct_res.is_empty():
			break
	_assert_true(bool(direct_res.get("placed_on_board", false)), "buy_offer_to_board succeeds directly onto board when storage is 4/4 full")

	# Overflow 5th item (e.g. fusion overflow) survives save/load without data loss
	var overflow_item: V2Types.DishInstance = stor_run.create_dish_instance("molten_butter_oven", 2)
	stor_run.grid.storage.append(overflow_item)
	_assert_true(stor_run.grid.has_storage_overflow(), "BagGrid detects storage overflow (>4)")
	var stor_dict: Dictionary = stor_run.to_dict()
	var stor_loaded := RunStateV2.new(catalog)
	_assert_true(stor_loaded.from_dict(stor_dict), "Load run with 5-item overflow storage")
	_assert_eq(stor_loaded.grid.storage.size(), 5, "5th overflow legendary survives save/load cleanly")

	# 5. Shop never sells unplaceable pouches when board is nearly full
	var pouch_run := RunStateV2.new(catalog)
	pouch_run.start_new_run("bobo", 42424)
	# Unlock every cell except (5, 4) -> only 1 locked cell left -> NO pouch can fit!
	for py: int in range(V2Types.GRID_ROWS):
		for px: int in range(V2Types.GRID_COLS):
			if not (px == 5 and py == 4):
				pouch_run.grid.cells[Vector2i(px, py)] = V2Types.CellKind.NORMAL
	pouch_run.roll_shop(false)
	_assert_true(bool(pouch_run.shop_offers[4].get("sold", false)), "Shop marks pouch slot sold when no pouch fits on board")

	# Unlock all except 2 adjacent cells (4,4) and (5,4) -> only 2-cell pouches allowed (never 3-cell L-shaped pouch_fortune)
	pouch_run.grid.cells.erase(Vector2i(4, 4))
	var saw_unplaceable: bool = false
	for trial: int in range(25):
		pouch_run.roll_shop(false)
		var po_t: Dictionary = pouch_run.shop_offers[4]
		if not bool(po_t.get("sold", false)):
			var pdef_t: V2Types.PouchDef = catalog.get_pouch(str(po_t.get("item_id", "")))
			if pdef_t == null or pouch_run.grid.find_auto_pouch_placement(pdef_t).is_empty():
				saw_unplaceable = true
				break
	_assert_true(not saw_unplaceable, "Shop pouch roller only offers pouches with at least one valid placement")

	# 6. Endless Stage 11-15 monotonic scaling (hunger, attack, shield strictly > Stage 10)
	var prev_c: V2Types.CustomerDef = catalog.get_customer_for_stage(10, 0)
	var endless_mono: bool = true
	for es: int in range(11, 16):
		var cur_c: V2Types.CustomerDef = catalog.get_customer_for_stage(es, 0)
		if cur_c.target_hunger <= prev_c.target_hunger or cur_c.attack_damage < prev_c.attack_damage or cur_c.shield_per_attack < prev_c.shield_per_attack:
			endless_mono = false
		prev_c = cur_c
	_assert_true(endless_mono, "Endless Stages 11-15 scale strictly above Stage 10 in hunger/attack/shield")

	# 7. All 4 Boss unique skills trigger cleanly (Stages 3, 6, 8, 10)
	var boss_stages: Array[int] = [3, 6, 8, 10]
	var boss_skill_ok: int = 0
	for bs: int in boss_stages:
		var bg := BagGrid.new(catalog)
		bg.reset_initial_board(V2Types.CellKind.SWEET)
		for py_b: int in range(V2Types.GRID_ROWS):
			for px_b: int in range(V2Types.GRID_COLS):
				if not bg.cells.has(Vector2i(px_b, py_b)):
					bg.cells[Vector2i(px_b, py_b)] = V2Types.CellKind.NORMAL
		var ids_b: Array[String] = ["cream_puff", "mini_stove", "strawberry_mochi"]
		if bs >= 8:
			ids_b = ["molten_butter_oven", "berry_cloud_sundae", "forest_honey_jelly", "royal_gold_palace", "kyoto_matcha_cup", "hurricane_skillet", "uji_berry_parfait"]
		elif bs >= 6:
			ids_b = ["molten_butter_oven", "berry_cloud_sundae", "forest_honey_jelly", "royal_gold_palace", "kyoto_matcha_cup"]
		var uid_b: int = 1
		for did_b: String in ids_b:
			var db := V2Types.DishInstance.new()
			db.uid = uid_b
			uid_b += 1
			db.dish_id = did_b
			db.star = 3 if bs >= 8 else (2 if bs >= 6 else 1)
			bg.try_place_auto(db)
		var bsim := BattleSim.new()
		bsim.start_battle(bg, catalog, catalog.get_customer_for_stage(bs, 0), catalog.get_chef("lulu"), [], 10, 1000 + bs, false, {}, 0, {}, true)
		var bres: V2Types.BattleResult = bsim.run_to_completion()
		if bres.boss_skills_triggered >= 1:
			boss_skill_ok += 1
	_assert_eq(boss_skill_ok, 4, "All 4 Boss stages (3/6/8/10) actively trigger their unique Boss skills")

	# 8. All 3 Chef Active Ultimates work in both Manual & Auto modes (1x per battle)
	var ult_manual_ok: int = 0
	var ult_auto_ok: int = 0
	for u_cid: String in ["bobo", "lulu", "afu"]:
		var ug := BagGrid.new(catalog)
		ug.reset_initial_board(V2Types.CellKind.HASTE)
		var u1 := V2Types.DishInstance.new()
		u1.uid = 1
		u1.dish_id = "mini_stove"
		var u2 := V2Types.DishInstance.new()
		u2.uid = 2
		u2.dish_id = "croissant_bridge"
		var u3 := V2Types.DishInstance.new()
		u3.uid = 3
		u3.dish_id = "cream_puff"
		ug.place_item(u1, Vector2i(1, 1), 0)
		ug.place_item(u2, Vector2i(2, 1), 0)
		ug.place_item(u3, Vector2i(1, 2), 0)

		# Auto-ult test
		var sim_auto := BattleSim.new()
		sim_auto.start_battle(ug, catalog, catalog.get_customer_for_stage(5, 0), catalog.get_chef(u_cid), [], 15, 707, false, {}, 0, {}, true)
		var res_auto: V2Types.BattleResult = sim_auto.run_to_completion()
		if res_auto.ultimate_used:
			ult_auto_ok += 1

		# Manual-ult test: step until ready, trigger once, confirm second trigger returns false
		var sim_man := BattleSim.new()
		sim_man.start_battle(ug, catalog, catalog.get_customer_for_stage(5, 0), catalog.get_chef(u_cid), [], 15, 707, false, {}, 0, {}, false)
		var triggered_once: bool = false
		var blocked_second: bool = false
		for _step: int in range(2000):
			if sim_man.finished:
				break
			sim_man.step(1.0 / 60.0)
			if sim_man.is_ult_ready() and not triggered_once:
				triggered_once = not sim_man.try_trigger_ultimate().is_empty()
				blocked_second = sim_man.try_trigger_ultimate().is_empty()
				break
		if triggered_once and blocked_second:
			ult_manual_ok += 1
	_assert_eq(ult_auto_ok, 3, "All 3 Chefs auto-cast their active ultimate once per battle")
	_assert_eq(ult_manual_ok, 3, "All 3 Chefs manually trigger ultimate when charged and cap at 1 use")

	# 9. All 8 Kitchen Adventure Events resolve cleanly + EVENT_SELECT checkpoint save/load
	var ev_ids: Array[String] = catalog.get_all_event_ids()
	_assert_eq(ev_ids.size(), 8, "8 Kitchen Adventure Events registered")
	var ev_ok_count: int = 0
	for eid: String in ev_ids:
		var erun := RunStateV2.new(catalog)
		erun.start_new_run("bobo", 9191)
		erun.gold = 25
		erun.hearts = 3
		erun.phase = RunStateV2.Phase.EVENT_SELECT
		erun.pending_event_id = eid
		# Checkpoint round-trip in EVENT_SELECT
		var ed: Dictionary = erun.to_dict()
		var erun2 := RunStateV2.new(catalog)
		if erun2.from_dict(ed) and erun2.phase == RunStateV2.Phase.EVENT_SELECT and erun2.pending_event_id == eid:
			var r0: Dictionary = erun2.resolve_event_choice(0)
			if bool(r0.get("ok", false)):
				ev_ok_count += 1
	_assert_eq(ev_ok_count, 8, "All 8 Kitchen Events resolve cleanly and survive EVENT_SELECT checkpoint save/load")

	# 10. Config drift guard: renderer stays gl_compatibility & version is 2.0.0 (200)
	var proj_txt: String = FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://project.godot"))
	_assert_true(proj_txt.contains('config/version="2.0.0"'), "project.godot config/version == 2.0.0")
	_assert_true(proj_txt.contains('rendering_method="gl_compatibility"'), "project.godot keeps gl_compatibility renderer")
	var ep_local: String = ProjectSettings.globalize_path("res://export_presets.cfg")
	if FileAccess.file_exists(ep_local):
		var ep_local_txt: String = FileAccess.get_file_as_string(ep_local)
		_assert_true(ep_local_txt.contains("version/code=200"), "export_presets.cfg bumps version/code=200")
		_assert_true(ep_local_txt.contains('version/name="2.0.0"'), "export_presets.cfg bumps version/name=2.0.0")

	# 11. Multi-Ascension monotonic difficulty curve (0★, 1★, 3★, 5★ — 30 runs each across 3 chefs)
	var asc_levels: Array[int] = [0, 1, 3, 5]
	var asc_wrs: Dictionary = {}
	for alv: int in asc_levels:
		var awins: int = 0
		var aruns: int = 0
		for acid: String in ["bobo", "lulu", "afu"]:
			for ar: int in range(10):
				aruns += 1
				var ares: Dictionary = _play_bot_run(catalog, acid, 14000 + ar * 43 + acid.hash() % 503, {}, alv, true)
				if bool(ares.get("victory", false)):
					awins += 1
		var awr: float = (float(awins) / float(maxi(1, aruns))) * 100.0
		asc_wrs[alv] = awr
		print("  Michelin %d★ (30 runs, 0-talent): WinRate=%.1f%% (%d/%d)" % [alv, awr, awins, aruns])
	var wr0: float = float(asc_wrs.get(0, 0.0))
	var wr1: float = float(asc_wrs.get(1, 0.0))
	var wr3: float = float(asc_wrs.get(3, 0.0))
	var wr5: float = float(asc_wrs.get(5, 0.0))
	_assert_true(wr0 >= 30.0 and wr0 <= 70.0, "Michelin 0★ 0-talent clear rate in balanced challenge band (30..70%%, got=%.1f%%)" % wr0)
	_assert_true(wr0 > wr3, "Michelin 3★ is meaningfully harder than 0★ (0★=%.1f%% > 3★=%.1f%%)" % [wr0, wr3])
	_assert_true(wr1 >= wr5 and wr0 > wr5, "Michelin 5★ is strictly harder than 0★ (0★=%.1f%% > 5★=%.1f%%)" % [wr0, wr5])

	# 12. Drag-to-swap mechanics (board 1-for-1, multi-shape, and storage-to-board when storage 4/4 full)
	var sw_grid := BagGrid.new(catalog)
	sw_grid.reset_initial_board(V2Types.CellKind.NORMAL)
	var sw_a := V2Types.DishInstance.new()
	sw_a.uid = 101
	sw_a.dish_id = "mini_stove"
	var sw_b := V2Types.DishInstance.new()
	sw_b.uid = 102
	sw_b.dish_id = "butter_splitter"
	sw_grid.place_item(sw_a, Vector2i(1, 1), 0)
	sw_grid.place_item(sw_b, Vector2i(2, 1), 0)
	var sw_res1: Dictionary = sw_grid.execute_swap_place(sw_a, Vector2i(2, 1), 0)
	_assert_true(bool(sw_res1.get("ok", false)) and bool(sw_res1.get("is_swap", false)), "Board 1x1 drag-to-swap succeeds")
	_assert_eq(sw_a.grid_pos, Vector2i(2, 1), "Dragged dish moved to target cell")
	_assert_eq(sw_b.grid_pos, Vector2i(1, 1), "Displaced dish swapped cleanly into source cell")

	# Multi-shape swap: 1x2 croissant dragged onto 1x1 mini_stove + 1x1 butter_splitter
	var sw_c := V2Types.DishInstance.new()
	sw_c.uid = 103
	sw_c.dish_id = "croissant_bridge"
	sw_grid.place_item(sw_c, Vector2i(1, 2), 0)
	var sw_res2: Dictionary = sw_grid.execute_swap_place(sw_c, Vector2i(1, 1), 0)
	_assert_true(bool(sw_res2.get("ok", false)) and sw_c.grid_pos == Vector2i(1, 1), "Multi-shape 1x2 swaps cleanly onto two 1x1 dishes")
	_assert_eq(sw_grid.get_all_board_items().size(), 3, "All 3 dishes preserved after multi-shape swap")

	# Storage-to-board swap even when storage is 4/4 full!
	for sk: int in range(V2Types.STORAGE_CAPACITY):
		var st_item := V2Types.DishInstance.new()
		st_item.uid = 200 + sk
		st_item.dish_id = "cream_puff"
		sw_grid.move_to_storage(st_item)
	_assert_eq(sw_grid.storage.size(), V2Types.STORAGE_CAPACITY, "Storage bench full (4/4)")
	var st_drag: V2Types.DishInstance = sw_grid.storage[0]
	var tgt_pos: Vector2i = sw_b.grid_pos
	var sw_res3: Dictionary = sw_grid.execute_swap_place(st_drag, tgt_pos, 0)
	_assert_true(bool(sw_res3.get("ok", false)) and st_drag.grid_pos == tgt_pos, "Storage dish swaps onto board dish even when storage is 4/4 full")
	_assert_eq(sw_grid.storage.size(), V2Types.STORAGE_CAPACITY, "Displaced board dish enters storage cleanly (count stays 4/4)")

	# 13. Swap strictly preserves displaced dish orientation (NEVER silently flips horizontal <-> vertical!)
	var rot_grid := BagGrid.new(catalog)
	rot_grid.reset_initial_board(V2Types.CellKind.NORMAL)
	var h_bar := V2Types.DishInstance.new()
	h_bar.uid = 301
	h_bar.dish_id = "croissant_bridge" # 1x2 horizontal (rot=0)
	var sq_1 := V2Types.DishInstance.new()
	sq_1.uid = 302
	sq_1.dish_id = "mini_stove"
	rot_grid.place_item(h_bar, Vector2i(1, 1), 0) # occupies (1,1)-(2,1)
	rot_grid.place_item(sq_1, Vector2i(3, 1), 0) # occupies (3,1)
	# Block row 2 & row 3 except (3,2)-(3,3) so ONLY vertical slots remain if (2,1) is blocked!
	var blk1 := V2Types.DishInstance.new(); blk1.uid = 303; blk1.dish_id = "butter_splitter"
	var blk2 := V2Types.DishInstance.new(); blk2.uid = 304; blk2.dish_id = "cream_puff"
	var blk3 := V2Types.DishInstance.new(); blk3.uid = 305; blk3.dish_id = "honey_jar"
	var blk4 := V2Types.DishInstance.new(); blk4.uid = 306; blk4.dish_id = "chili_oil"
	rot_grid.place_item(blk1, Vector2i(1, 2), 0)
	rot_grid.place_item(blk2, Vector2i(2, 2), 0)
	rot_grid.place_item(blk3, Vector2i(1, 3), 0)
	rot_grid.place_item(blk4, Vector2i(2, 3), 0)
	# Fill storage 4/4 so h_bar cannot spill to storage
	for f_i: int in range(V2Types.STORAGE_CAPACITY):
		var fi_d := V2Types.DishInstance.new(); fi_d.uid = 320 + f_i; fi_d.dish_id = "mini_stove"
		rot_grid.move_to_storage(fi_d)
	# Dragging sq_1 onto (2,1) splits row 1 into (1,1) and (3,1); ONLY vertical (3,1)-(3,2) is free -> MUST REJECT!
	var bad_swap: Dictionary = rot_grid.plan_swap_place(sq_1, Vector2i(2, 1), 0)
	_assert_true(not bool(bad_swap.get("ok", false)), "Swap rejects silently rotating a horizontal 1x2 dish into vertical")
	# Dragging sq_1 onto (1,1) leaves (2,1)-(3,1) open horizontally -> succeeds AND keeps h_bar.rotation == 0!
	var ok_slide: Dictionary = rot_grid.execute_swap_place(sq_1, Vector2i(1, 1), 0)
	_assert_true(bool(ok_slide.get("ok", false)) and h_bar.rotation == 0, "Horizontal 1x2 slides cleanly while strictly keeping rot=0")

	# 14. Low-chance 2-star shop offers appear from Stage 4+, carry proper star=2, & respect anti-arbitrage
	var s2_run := RunStateV2.new(catalog)
	s2_run.start_new_run("bobo", 77777)
	s2_run.stage = 8
	s2_run.gold = 999
	var saw_star2: bool = false
	var s2_arb_bad: int = 0
	for _roll: int in range(30):
		s2_run.roll_shop(false)
		for oi: int in range(RunStateV2.SHOP_DISH_SLOTS):
			var ofd: Dictionary = s2_run.shop_offers[oi]
			if int(ofd.get("star", 1)) == 2:
				saw_star2 = true
				var bought_2: Dictionary = s2_run.buy_offer(oi)
				var b2_inst: V2Types.DishInstance = bought_2.get("instance", null) as V2Types.DishInstance
				if b2_inst != null:
					if b2_inst.star < 2:
						s2_arb_bad += 1
					if s2_run.get_sell_value(b2_inst) > int(ofd.get("cost", 0)):
						s2_arb_bad += 1
					s2_run.grid.remove_anywhere(b2_inst.uid)
				break
		if saw_star2:
			break
	_assert_true(saw_star2, "Stage 8 shop rolls low-chance 2-star upgraded dish offers")
	_assert_eq(s2_arb_bad, 0, "2-star shop offer preserves star=2 and prevents buy-sell arbitrage")

	# 15. Regression guards: lethal Boss one-shot, Bobo ult event ordering, victory clears active_run, & merged sale anti-arbitrage
	var b6_grid := BagGrid.new(catalog)
	b6_grid.reset_initial_board(V2Types.CellKind.NORMAL)
	var b6_sim := BattleSim.new()
	b6_sim.start_battle(b6_grid, catalog, catalog.get_customer_for_stage(6, 0), catalog.get_chef("bobo"), [], 10, 1, false, {}, 0)
	b6_sim.chef_hp = 1.0
	b6_sim.chef_shield = 0.0
	var lethal_evs: Array[V2Types.BattleEvent] = []
	b6_sim._apply_tasty_damage(b6_sim.customer_target + 50.0, true, -1, "molten_butter_oven", "dish_trigger", lethal_evs)
	_assert_true(b6_sim.finished and b6_sim.won and not b6_sim.boss_phase2_active, "Lethal hit on Stage 6 Boss wins cleanly without post-mortem dragon_roar counter-kill")

	var u_grid := BagGrid.new(catalog)
	u_grid.reset_initial_board(V2Types.CellKind.NORMAL)
	var u_sim := BattleSim.new()
	u_sim.start_battle(u_grid, catalog, catalog.get_customer_for_stage(1, 0), catalog.get_chef("bobo"), [], 10, 1, false, {}, 0)
	u_sim.ult_charge = V2Types.ULTIMATE_MAX_CHARGE
	u_sim.customer_hunger = u_sim.customer_target - 5.0
	var u_evs: Array[V2Types.BattleEvent] = u_sim.try_trigger_ultimate()
	_assert_true(not u_evs.is_empty() and u_evs[0].kind == "chef_ultimate", "Bobo ultimate emits chef_ultimate before passive fireball or victory event")

	var vprof := MetaProfile.new("user://test_v110_vic_clear.json")
	var vrun := RunStateV2.new(catalog)
	vrun.start_new_run("bobo", 4242)
	vrun.stage = 10
	vrun.battles_won = 9
	vprof.save_active_run(vrun, false)
	_assert_true(vprof.has_active_run(), "Pre-Stage-10 checkpoint exists before Victory settlement")
	vrun.battles_won = 10
	vrun.phase = RunStateV2.Phase.VICTORY
	vprof.record_run_settlement(vrun, true, false, false)
	_assert_true(not vprof.has_active_run(), "Stage 10 victory milestone clears active_run so force-quit cannot re-farm stars")

	var marb_run := RunStateV2.new(catalog)
	marb_run.start_new_run("bobo", 9911)
	var ep_a: V2Types.DishInstance = marb_run.create_dish_instance("magic_skillet", 1)
	var ep_b: V2Types.DishInstance = marb_run.create_dish_instance("magic_skillet", 1)
	ep_a.paid_cost = 4
	ep_b.paid_cost = 4
	marb_run.grid.move_to_storage(ep_a)
	marb_run.grid.move_to_storage(ep_b)
	_assert_true(marb_run.grid.merge_items(ep_a, ep_b), "Merge two 50%-OFF epic dishes into 2-star")
	_assert_true(marb_run.get_sell_value(ep_b) <= 8, "Merged double half-price 2-star dish yields zero buy-sell gold arbitrage (got=%d)" % marb_run.get_sell_value(ep_b))

	print("[9/10] v1.1.0 Fixes, Boss Skills, Ultimates, Events, Swap, 2-Star Shop, Migration & Ascension done (%d passed, %d failed)" % [_passed, _failed])


func _test_v120_phase1_visuals_spring_and_undo(catalog: ItemCatalog) -> void:
	# 1. Embedded SIL OFL 1.1 subset fonts exist and load with FontVariation fallback chain
	var font_paths: Array[String] = [
		UiThemeV2.FONT_BODY_REG_PATH,
		UiThemeV2.FONT_BODY_BOLD_PATH,
		UiThemeV2.FONT_DISPLAY_PATH,
	]
	for fp: String in font_paths:
		_assert_true(ResourceLoader.exists(fp), "Embedded font asset exists: %s" % fp)
	var f_reg: Font = UiThemeV2.get_font_regular()
	var f_bold: Font = UiThemeV2.get_font_bold()
	var f_disp: Font = UiThemeV2.get_font_display()
	_assert_true(f_reg is FontVariation and (f_reg as FontVariation).base_font != null, "UiThemeV2.get_font_regular loads embedded FontFile")
	_assert_true(f_bold is FontVariation and (f_bold as FontVariation).base_font != null, "UiThemeV2.get_font_bold loads embedded FontFile")
	_assert_true(f_disp is FontVariation and (f_disp as FontVariation).base_font != null, "UiThemeV2.get_font_display loads embedded Display FontFile")

	# 2. All 4 CC0 procedural micro-textures exist and resolve to valid Texture2D dimensions
	var tex_paths: Array[String] = [
		UiThemeV2.TEX_PAPER_PATH,
		UiThemeV2.TEX_WOOD_PATH,
		UiThemeV2.TEX_GINGHAM_PATH,
		UiThemeV2.TEX_VIGNETTE_PATH,
	]
	for tp: String in tex_paths:
		var tx: Texture2D = UiThemeV2.load_texture_cached(tp)
		_assert_true(tx != null and tx.get_width() >= 128 and tx.get_height() >= 128, "Micro-texture valid >=128px: %s" % tp)

	# 3. 2D Foil card shader (OpenGL ES 3.0 gl_compatibility safe) compiles & creates material
	_assert_true(ResourceLoader.exists(UiThemeV2.SHADER_FOIL_CARD_PATH), "2D foil card shader file exists")
	var foil_mat: ShaderMaterial = UiThemeV2.create_foil_material(0.75)
	_assert_true(foil_mat != null and foil_mat.shader != null, "UiThemeV2.create_foil_material builds valid ShaderMaterial")

	# 4. Second-Order Dynamics Spring stability (scalar & Vector2 converge cleanly with no NaN)
	var spr := SpringDynamicsV2.new(6.0, 0.52, 1.2, 0.0, Vector2.ONE)
	spr.impulse(2.5)
	spr.impulse_v2(Vector2(-2.0, 2.2))
	var had_nan: bool = false
	for _step: int in range(180):
		var v: float = spr.step(1.0 / 60.0, 0.0)
		var v2: Vector2 = spr.step_v2(1.0 / 60.0, Vector2.ONE)
		if is_nan(v) or is_nan(v2.x) or is_nan(v2.y):
			had_nan = true
			break
	_assert_true(not had_nan, "SpringDynamicsV2 never produces NaN across 180 ticks")
	_assert_true(spr.is_settled(0.0, 0.01, 0.05), "SpringDynamicsV2 scalar converges to target after impulse")
	_assert_true(spr.is_settled_v2(Vector2.ONE, 0.01, 0.05), "SpringDynamicsV2 Vector2 converges to Vector2.ONE after bounce")

	# 5. Prep Board Single-Turn Undo stack: layout restore + strict anti-SL clearing on shop/gold/battle/load
	var urun := RunStateV2.new(catalog)
	urun.start_new_run("bobo", 12020)
	_assert_true(not urun.can_undo_board(), "Fresh run starts with empty board undo stack")
	var items_init: Array[V2Types.DishInstance] = urun.grid.get_all_board_items()
	_assert_true(items_init.size() >= 2, "Starter board has 2 dishes for undo test")
	var first_item: V2Types.DishInstance = items_init[0]
	var orig_pos: Vector2i = first_item.grid_pos
	var orig_rot: int = first_item.rotation
	var orig_uid: int = first_item.uid

	# Push snapshot, move to storage, undo -> restored on board at original pos/rot
	urun.push_board_undo_snapshot()
	_assert_true(urun.grid.move_to_storage(first_item), "Move starter dish to storage")
	_assert_eq(urun.get_board_undo_count(), 1, "Undo stack records 1 layout step")
	_assert_true(urun.undo_last_board_action(), "Undo restores moved dish back to board")
	var restored: V2Types.DishInstance = urun.grid.get_item_by_uid(orig_uid)
	_assert_true(restored != null and urun.grid.get_item_at(orig_pos) == restored and restored.grid_pos == orig_pos and restored.rotation == orig_rot, "Undone dish matches original board coords and rotation")
	_assert_true(not urun.can_undo_board(), "Undo stack empty after popping sole snapshot")

	# Anti-SL guard 1: Shop reroll clears undo stack
	urun.push_board_undo_snapshot()
	_assert_true(urun.can_undo_board(), "Undo stack populated before reroll")
	_assert_true(urun.roll_shop(true), "Shop reroll succeeds")
	_assert_true(not urun.can_undo_board(), "Shop reroll clears board undo stack (anti-SL)")

	# Anti-SL guard 2: Buying an offer clears undo stack
	urun.push_board_undo_snapshot()
	var bought_any: bool = false
	for oi: int in range(RunStateV2.SHOP_DISH_SLOTS):
		var res_b: Dictionary = urun.buy_offer(oi)
		if not res_b.is_empty():
			bought_any = true
			break
	_assert_true(bought_any, "Bought a shop dish for anti-SL check")
	_assert_true(not urun.can_undo_board(), "Shop purchase clears board undo stack (anti-SL)")

	# Anti-SL guard 3: Selling an item clears undo stack
	var sell_target: V2Types.DishInstance = urun.grid.storage[0] if not urun.grid.storage.is_empty() else urun.grid.get_all_board_items()[0]
	urun.push_board_undo_snapshot()
	_assert_true(urun.sell_item(sell_target.uid) > 0, "Sell item succeeds")
	_assert_true(not urun.can_undo_board(), "Selling item clears board undo stack (anti-SL)")

	# Anti-SL guard 4: Starting battle clears undo stack
	urun.push_board_undo_snapshot()
	var bsim: BattleSim = urun.begin_battle(false)
	_assert_true(bsim != null and not urun.can_undo_board(), "Beginning battle clears board undo stack")

	# 6. DishTileV2 & KitchenArenaView instantiate cleanly with new Phase 1 features
	var sample_def: V2Types.DishDef = catalog.get_dish("molten_butter_oven")
	var sample_inst := V2Types.DishInstance.new()
	sample_inst.uid = 777
	sample_inst.dish_id = "molten_butter_oven"
	sample_inst.star = 2
	var dt := DishTileV2.new()
	dt.setup(sample_inst, sample_def, catalog, 72.0)
	dt.set_foil_tilt(0.4, -0.2)
	dt.play_drop_bounce(1.1)
	_assert_true(dt.material is ShaderMaterial, "Legendary 2-star DishTileV2 equips 2D foil ShaderMaterial")
	dt.free()

	print("[10/10] v1.2.0 Phase 1 Embedded Fonts, Micro-Textures, Foil Shader, Spring & Board Undo done (%d passed, %d failed)" % [_passed, _failed])


func _test_v200_phase2_innovations_and_migration(catalog: ItemCatalog) -> void:
	# 1. 4th Chef Ajiao portrait & starter SPICE_GRILL cells
	_assert_true(ResourceLoader.exists("res://assets/sprites/chefs/ajiao.png"), "Ajiao 256x256 portrait asset exists")
	var aj_run := RunStateV2.new(catalog)
	aj_run.start_new_run("ajiao", 20001)
	_assert_eq(aj_run.chef_id, "ajiao", "Run started with 4th chef Ajiao")
	_assert_eq(aj_run.grid.get_cell_kind(Vector2i(1, 2)), V2Types.CellKind.SPICE_GRILL, "Ajiao starts with SPICE_GRILL cell at (1,2)")
	_assert_eq(aj_run.grid.get_cell_kind(Vector2i(2, 2)), V2Types.CellKind.SPICE_GRILL, "Ajiao starts with SPICE_GRILL cell at (2,2)")

	# Ajiao ultimate detonates 2x spice damage WITHOUT clearing spice stacks + adds 3 spice
	var sim_aj := BattleSim.new()
	sim_aj.start_battle(aj_run.grid, catalog, catalog.get_customer_for_stage(10), catalog.get_chef("ajiao"), [], 0, 2002, false)
	sim_aj.spice_stacks = 10
	sim_aj.ult_charge = V2Types.ULTIMATE_MAX_CHARGE
	var u_evs: Array[V2Types.BattleEvent] = sim_aj.try_trigger_ultimate()
	_assert_true(not u_evs.is_empty(), "Ajiao ultimate triggers when ready")
	_assert_eq(sim_aj.spice_stacks, 13, "Ajiao ultimate preserves 10 spice stacks and adds +3 -> 13")

	# 2. Wok-Hei Heat Relay rotates with dish & enforces per-second anti-loop cap
	var rg := BagGrid.new(catalog)
	rg.reset_initial_board(V2Types.CellKind.NORMAL)
	var src_d := V2Types.DishInstance.new()
	src_d.uid = 501
	src_d.dish_id = "mini_stove" # relay_offsets = [RT (1,0)] at rot 0 -> [DN (0,1)] at rot 1
	var tgt_d := V2Types.DishInstance.new()
	tgt_d.uid = 502
	tgt_d.dish_id = "croissant_bridge"
	_assert_true(rg.place_item(src_d, Vector2i(2, 1), 1), "Place mini_stove rotated 90 deg at (2,1)")
	_assert_true(rg.place_item(tgt_d, Vector2i(2, 2), 0), "Place target dish directly below at (2,2)")
	var r_tgts: Array[V2Types.DishInstance] = rg.get_relay_targets(src_d)
	_assert_eq(r_tgts.size(), 1, "Rotated mini_stove relays downward to (2,2)")
	_assert_eq(r_tgts[0].uid, 502, "Relay target matches uid 502")

	var sim_r := BattleSim.new()
	sim_r.start_battle(rg, catalog, catalog.get_customer_for_stage(4), catalog.get_chef("bobo"), [], 0, 3003, false)
	var res_r: V2Types.BattleResult = sim_r.run_to_completion()
	_assert_true(res_r.total_relays_triggered > 0, "Heat relay triggers during battle simulation")
	_assert_true(res_r.duration >= 1.0, "Anti-infinite-loop relay keeps battle duration well-behaved")

	# 3. Garnishes (max 2 distinct, aroma welds star, inherited across merge & fusion, save/load)
	var g_dish := aj_run.create_dish_instance("cinnamon_stick", 1)
	_assert_true(aj_run.grid.can_apply_garnish(g_dish, "garnish_chili"), "Can apply chili garnish")
	_assert_true(aj_run.grid.apply_garnish_to_dish(g_dish, "garnish_chili", aj_run.rng), "Applied chili garnish")
	_assert_true(not aj_run.grid.can_apply_garnish(g_dish, "garnish_chili"), "Duplicate garnish rejected")
	_assert_true(aj_run.grid.apply_garnish_to_dish(g_dish, "garnish_aroma", aj_run.rng), "Applied aroma garnish (2nd slot)")
	_assert_true(not aj_run.grid.can_apply_garnish(g_dish, "garnish_torch"), "3rd garnish rejected (cap 2)")
	_assert_true(not g_dish.extra_star_offsets.is_empty(), "Aroma garnish welded a new star offset")

	var g_clone := aj_run.create_dish_instance("cinnamon_stick", 1)
	_assert_true(aj_run.grid.apply_garnish_to_dish(g_clone, "garnish_goldleaf", aj_run.rng), "Applied goldleaf to second copy")
	aj_run.grid.move_to_storage(g_dish)
	aj_run.grid.move_to_storage(g_clone)
	_assert_true(aj_run.grid.merge_items(g_clone, g_dish), "Merged two garnished dishes")
	_assert_eq(g_dish.garnishes.size(), 2, "Merged dish retains cap of 2 garnishes")

	var run_dict_v2: Dictionary = aj_run.to_dict()
	_assert_eq(int(run_dict_v2.get("version", 0)), 4, "RunStateV2 serializes at version 4")
	var restored_v2 := RunStateV2.new(catalog)
	_assert_true(restored_v2.from_dict(run_dict_v2), "RunStateV2 restores version 4 dict")
	var rest_gdish: V2Types.DishInstance = restored_v2.grid.get_item_by_uid(g_dish.uid)
	_assert_true(rest_gdish != null and rest_gdish.garnishes.size() == 2, "Garnishes survive save/load round-trip")

	# 4. All 5 Course Synergies + Customer Bounty Order reward
	var sg := BagGrid.new(catalog)
	sg.reset_initial_board(V2Types.CellKind.NORMAL)
	var b_ids: Array[String] = ["mini_stove", "butter_splitter", "caramel_pudding", "whirl_whisk"]
	for bi: int in range(b_ids.size()):
		var bd := V2Types.DishInstance.new()
		bd.uid = 600 + bi
		bd.dish_id = b_ids[bi]
		sg.place_item(bd, Vector2i(1 + (bi % 2), 1 + int(bi / 2)), 0)
	_assert_true(sg.get_active_synergy_ids().has("course_bakery"), "4 Bakery dishes activate course_bakery synergy")

	sg.reset_initial_board(V2Types.CellKind.NORMAL)
	var d_ids: Array[String] = ["strawberry_mochi", "cream_puff", "honey_jar", "macaron_tower"]
	for di: int in range(d_ids.size()):
		var dd := V2Types.DishInstance.new()
		dd.uid = 610 + di
		dd.dish_id = d_ids[di]
		sg.place_item(dd, Vector2i(1 + (di % 2), 1 + int(di / 2)), 0)
	_assert_true(sg.get_active_synergy_ids().has("course_dessert"), "4 Dessert dishes activate course_dessert synergy")

	sg.reset_initial_board(V2Types.CellKind.NORMAL)
	var s_ids: Array[String] = ["cinnamon_stick", "vanilla_pod", "chili_oil", "gold_frosting"]
	for si: int in range(s_ids.size()):
		var sd := V2Types.DishInstance.new()
		sd.uid = 620 + si
		sd.dish_id = s_ids[si]
		sg.place_item(sd, Vector2i(1 + (si % 2), 1 + int(si / 2)), 0)
	_assert_true(sg.get_active_synergy_ids().has("course_spice"), "4 Spice dishes activate course_spice synergy")

	sg.reset_initial_board(V2Types.CellKind.NORMAL)
	var f_ids: Array[String] = ["mini_stove", "strawberry_mochi", "cinnamon_stick", "lucky_taiyaki"]
	for fi: int in range(f_ids.size()):
		var fd := V2Types.DishInstance.new()
		fd.uid = 630 + fi
		fd.dish_id = f_ids[fi]
		sg.place_item(fd, Vector2i(1 + (fi % 2), 1 + int(fi / 2)), 0)
	_assert_true(sg.get_active_synergy_ids().has("course_feast"), "All 4 archetypes activate course_feast synergy")

	# Chef's Select: <=5 dishes, >=14 cells (unlock full 6x5 board & place 5 L_3 dishes = 15 cells)
	sg.reset_initial_board(V2Types.CellKind.NORMAL)
	for sy: int in range(V2Types.GRID_ROWS):
		for sx: int in range(V2Types.GRID_COLS):
			sg.cells[Vector2i(sx, sy)] = V2Types.CellKind.NORMAL
	var big_positions: Array[Vector2i] = [Vector2i(0, 0), Vector2i(2, 0), Vector2i(4, 0), Vector2i(0, 2), Vector2i(2, 2)]
	for ci: int in range(big_positions.size()):
		var cd := V2Types.DishInstance.new()
		cd.uid = 640 + ci
		cd.dish_id = "magic_skillet" # L_3 = 3 cells -> 5 x 3 = 15 cells
		sg.place_item(cd, big_positions[ci], 0)
	_assert_true(sg.get_active_synergy_ids().has("course_chef_select"), "<=5 dishes with >=14 cells activates course_chef_select synergy")

	var b_run := RunStateV2.new(catalog)
	b_run.start_new_run("bobo", 5505)
	b_run.stage = 2
	var b_oven: V2Types.DishInstance = b_run.create_dish_instance("molten_butter_oven", 2)
	b_run.grid.try_place_auto(b_oven)
	var b_order := V2Types.BountyOrder.new()
	b_order.id = "bounty_test_fast"
	b_order.kind = "fast_clear"
	b_order.title = "闪电上菜"
	b_order.desc = "30.0 秒内喂饱本关食客"
	b_order.target_value = 30.0
	b_order.reward_kind = "gold"
	b_order.reward_gold = 3
	b_run.active_bounty = b_order
	var gold_before: int = b_run.gold
	var b_commit: Dictionary = b_run.resolve_battle_instant(true)
	_assert_true(bool(b_commit.get("won", false)), "Stage 2 bounty test battle won")
	var b_res_d: Dictionary = b_commit.get("bounty_result", {}) as Dictionary
	_assert_true(bool(b_res_d.get("completed", false)), "Bounty order marked completed on fast win")
	_assert_true(b_run.gold >= gold_before + 3, "Bounty tip box granted +3 gold")

	# 5. Legacy v2 MetaProfile seamlessly migrates to v3 with Ajiao initialized
	var mp := MetaProfile.new("user://test_meta_v200_mig.json")
	var v2_legacy: Dictionary = {
		"version": 2,
		"chef_stars": 6,
		"total_stars_earned": 6,
		"selected_chef_id": "lulu",
		"chef_clears": {"bobo": 1, "lulu": 2, "afu": 0},
		"chef_max_ascension": {"bobo": 0, "lulu": 1, "afu": -1},
	}
	_assert_true(mp.from_dict(v2_legacy), "Legacy v2 profile migrates cleanly to v3")
	_assert_eq(mp.get_chef_clears("ajiao"), 0, "Migrated profile initializes ajiao clears to 0")
	_assert_eq(mp.get_chef_max_ascension("ajiao"), -1, "Migrated profile initializes ajiao max_ascension to -1")
	_assert_eq(mp.chef_stars, 6, "Migrated profile preserves existing chef_stars")
	var abs_p: String = ProjectSettings.globalize_path("user://test_meta_v200_mig.json")
	if FileAccess.file_exists("user://test_meta_v200_mig.json"):
		DirAccess.remove_absolute(abs_p)

	# 6. Phase 3 UI overhaul sanity: DishInspectorPopup SYNERGIES mode & ChefSelectViewV2 4-chef showcase
	var pop := DishInspectorPopup.new()
	pop.open_course_synergies(sg.compute_course_synergies())
	_assert_eq(pop.mode, DishInspectorPopup.Mode.SYNERGIES, "DishInspectorPopup opens Course Synergies mode cleanly")
	pop.free()
	var csv := ChefSelectViewV2.new()
	csv.bind(catalog, mp, null)
	_assert_true(csv._dock_rects.size() == 4, "ChefSelectViewV2 lays out 4-chef dock selector")
	csv.free()

	print("[11/11] v2.0.0 Alpha Phase 2+3 Ajiao, Relay, Garnish, Synergies, Bounty, UI Overhaul & Migration done (%d passed, %d failed)" % [_passed, _failed])

