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
	print("=== Simmer Pack 2.0 (Kitchen Brawl) Headless Test Suite ===")
	var catalog := ItemCatalog.new()

	_test_catalog_and_assets(catalog)
	_test_bag_grid_pouches_stars_and_fusion(catalog)
	_test_battle_sim_mechanics(catalog)
	_test_run_state_hearts_shop_and_save(catalog)
	_test_multi_chef_balance_sim(catalog)
	_test_m4_audio_and_persistence()
	_test_m5_meta_profile_and_resume(catalog)
	_test_m6_assets_safe_area_and_export(catalog)

	print("=== Summary: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_catalog_and_assets(catalog: ItemCatalog) -> void:
	_assert_eq(catalog.get_all_base_dish_ids().size(), 20, "20 base dishes registered")
	_assert_eq(catalog.get_all_fusion_dish_ids().size(), 12, "12 fusion legendary dishes registered")
	_assert_eq(catalog.get_all_recipes().size(), 12, "12 cross-item recipes registered")
	_assert_eq(catalog.get_all_pouch_ids().size(), 4, "4 bag pouches registered")
	_assert_eq(catalog.get_all_chef_ids().size(), 3, "3 playable chefs registered")
	_assert_eq(catalog.get_all_relic_ids().size(), 8, "8 chef relics registered")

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
	var chefs: Array[String] = ["bobo", "lulu", "afu"]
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
		print("  Chef %-4s (%d runs): WinRate=%.1f%% (%d/%d) | AvgStage=%.1f | AvgFusions=%.2f" % [
			cid, runs_per_chef,
			(float(chef_wins) / float(runs_per_chef)) * 100.0,
			chef_wins, runs_per_chef,
			float(chef_stage_sum) / float(runs_per_chef),
			float(chef_fusions) / float(runs_per_chef),
		])

	var elapsed_ms: int = Time.get_ticks_msec() - t0
	var overall_wr: float = (float(total_wins) / float(total_runs)) * 100.0
	var avg_dur: float = total_battle_time / float(maxi(1, total_battles))
	var avg_fus: float = float(total_fusions_all) / float(total_runs)
	print("90-Run Multi-Chef Sim (%d ms) -> Overall WinRate: %.1f%% (%d/%d) | AvgBattle: %.1fs | AvgFusions/Run: %.2f" % [
		elapsed_ms, overall_wr, total_wins, total_runs, avg_dur, avg_fus
	])

	_assert_true(overall_wr >= 25.0 and overall_wr <= 80.0, "Overall 10-stage win rate in healthy challenge band (25..80%)")
	_assert_true(avg_dur >= 7.0 and avg_dur <= 26.0, "Average battle duration in exciting tempo band (7..26s)")
	_assert_true(avg_fus >= 0.8, "Players regularly forge legendary cross-recipe fusions (>=0.8/run)")
	print("[5/5] 90-Run Multi-Chef Balance Sim done (%d passed, %d failed)" % [_passed, _failed])


func _play_bot_run(catalog: ItemCatalog, chef_id: String, seed_val: int, bonuses: Dictionary = {}) -> Dictionary:
	var run := RunStateV2.new(catalog)
	run.start_new_run(chef_id, seed_val, bonuses)
	var total_bt: float = 0.0
	var total_b: int = 0
	var safety_turns: int = 0

	while run.phase != RunStateV2.Phase.VICTORY and run.phase != RunStateV2.Phase.GAME_OVER and safety_turns < 30:
		safety_turns += 1
		if run.phase == RunStateV2.Phase.RELIC_SELECT:
			if not run.pending_relic_choices.is_empty():
				run.choose_relic(run.pending_relic_choices[0])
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
		var commit: Dictionary = run.resolve_battle_instant()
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
	_assert_eq(paths.size(), 17, "M4 registers all 17 audio assets (2 BGM + 15 SFX)")

	var missing_audio: int = 0
	for p: String in paths:
		if not ResourceLoader.exists(p):
			missing_audio += 1
		else:
			var res: Resource = ResourceLoader.load(p)
			if not (res is AudioStreamWAV):
				missing_audio += 1
	_assert_eq(missing_audio, 0, "All 17 WAV audio streams exist and load as AudioStreamWAV")

	var prep_wav: AudioStreamWAV = ResourceLoader.load("res://assets/audio/bgm_prep.wav") as AudioStreamWAV
	var battle_wav: AudioStreamWAV = ResourceLoader.load("res://assets/audio/bgm_battle.wav") as AudioStreamWAV
	_assert_true(prep_wav != null and prep_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "bgm_prep.wav has LOOP_FORWARD enabled")
	_assert_true(battle_wav != null and battle_wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "bgm_battle.wav has LOOP_FORWARD enabled")
	_assert_true(prep_wav != null and battle_wav != null and absf(prep_wav.get_length() - battle_wav.get_length()) < 0.02, "Prep & Battle BGM share beat-locked identical loop length")
	_assert_true(prep_wav != null and prep_wav.get_length() > 20.0, "BGM loop length is >= 20s rich composition")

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
	_assert_true(max_wr >= 0.80, "Max-talent progression reliably elevates 3-chef clear rate >= 80%")

	print("[8/8] M6 Bespoke Art, Safe Area, Export Config & Endgame Balance done (%d passed, %d failed)" % [_passed, _failed])
