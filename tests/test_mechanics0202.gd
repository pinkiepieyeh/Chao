extends "res://tests/test_mechanics0180.gd"
## Run: godot --headless --path . --script tests/test_mechanics0202.gd
## Covers issues handled in 0.20.2: #185 #186 #187 #188 #189 #193 (docs/cards/MECHANICS_0202.md).

# The issue cards as their authors wrote them, completed with the new fields.
const TACTICAL := '{"schema_version":"1.0.0","ruleset_version":"frontline-1","name":"战术机动","flavor_text":"","kind":"order","unit_class":null,"cost":1,"operation_cost":0,"attack":0,"health":0,"keywords":[],"play_target":null,"abilities":[{"trigger":"on_play","effects":[{"op":"select_units","side":"any","min":2,"max":2,"same_controller":true},{"op":"swap_position","target":"selected_units","with":"each_other"}]}],"tokens":[],"appearance":{"emblem":"order"},"rarity":"limited","sin":"wrath"}'
const CART := '{"abilities":[{"effects":[{"destination":"original_position","op":"temporarily_remove","return_when":"immediate","target":"chosen"},{"duration":"battle","keyword_id":"core.blitz","keyword_version":2,"op":"grant_keyword","target":"chosen"},{"op":"grant_keyword","target":"chosen","keyword_id":"core.shock","keyword_version":1,"duration":"battle"},{"amount":{"keyword_param":{"keyword_id":"standard.charge","param":"n","target":"chosen"}},"duration":"battle","op":"set_stacks","stack":"充能","target":"chosen"}],"trigger":"on_play"},{"trigger":"on_play","effects":[{"op":"grant_ability","target":"chosen","duration":"battle","ability":{"trigger":"own_turn_end","effects":[{"op":"return_to_hand","target":"self"}]}}]}],"appearance":{"emblem":"order"},"attack":0,"cost":3,"display_text":"选一个友方单位：移除后立刻回原位，获得闪击和冲击，充能变为该单位的充能上限。友方回合结束时，它返回手牌。","flavor_text":"","health":0,"keywords":[],"kind":"order","name":"W小推车（W列车的一部分）","operation_cost":0,"play_target":{"row":"any","side":"ally"},"rarity":"limited","ruleset_version":"frontline-1","schema_version":"1.0.0","sin":"envy","tokens":[],"unit_class":null}'
const FIRST_STRIKE := '{"schema_version":"1.0.0","ruleset_version":"frontline-1","id":"custom.kw_ab3b1c9d84cf4551a485","version":1,"name":"先攻","aliases":[],"description":"主动攻击时先结算战斗伤害。","parameters":{},"implementation":{"kind":"template","abilities":[{"trigger":"on_play","effects":[{"op":"set_combat_priority","target":"self","applies_to":"attack","duration":"battle"}]}]}}'
const SPIRITS := [["infantry", "wolf", "狼灵"], ["tank", "bear", "熊灵"], ["fighter", "sparrow", "雀灵"], ["bomber", "eagle", "鹰灵"], ["artillery", "snake", "蛇灵"]]

func _initialize() -> void:
	_swap_compile()
	_swap_two_units()
	_return_compile()
	_return_at_turn_end()
	_grant_summoned_compile()
	_grant_summoned_runtime()
	_keyword_grant_compile()
	_keyword_grant_runtime()
	_death_queries_compile()
	_death_summons_in_place()
	_death_value_reads()
	_counter_events_compile()
	_counter_unit_died()
	_counter_order_played()
	_counter_attacks()
	_counter_cards_and_hands()
	_counter_moves_and_abilities()
	_counter_no_chain()
	print("MECHANICS 0202: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

# --- fixtures -----------------------------------------------------------------

func _json(text: String) -> Dictionary:
	return JSON.parse_string(text)

func _registry() -> Array:
	var shelter: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/cards/registered/standard_shelter.json"))
	var charge: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/cards/registered/standard_charge.json"))
	return Runtime.builtin_keywords() + [shelter, charge, _json(FIRST_STRIKE)]

func _compile_kw(card: Dictionary, expect_ok := true) -> Dictionary:
	var result := Runtime.compile_card(card, _registry())
	_check(result.ok == expect_ok, ("fixture compiles: " if expect_ok else "fixture is rejected: ") + str(card.get("name", "")) + " " + result.get("error", ""))
	return result

func _hand_compiled(g: RefCounted, owner: int, card: Dictionary) -> String:
	var id: String = "h" + str(g.state.next_hand_id)
	g.state.next_hand_id += 1
	g.state.players[owner].hand.append({"instance_id": id, "card": card})
	return id

## Plays a compiled card and answers every unit choice with the first target on offer.
func _play_compiled(g: RefCounted, seat: int, card: Dictionary, target := -1) -> String:
	var error: String = g.apply_action(seat, {"type": "play", "hand_id": _hand_compiled(g, seat, card), "target_uid": target})
	var guard := 0
	while g.state.has("pending_choice") and guard < 8:
		var choice: Dictionary = g.state.pending_choice
		g.apply_action(int(choice.owner), {"type": "choose_target", "choice_id": choice.choice_id, "target_uid": choice.targets[0]})
		guard += 1
	return error

func _order_spec(name: String, effects: Array, tokens: Array = []) -> Dictionary:
	var spec := _order_with(name, effects)
	spec.tokens = tokens
	return spec

func _slot(g: RefCounted, unit: Dictionary) -> Array:
	return [str(unit.row), g.line_order(int(unit.owner), str(unit.row)).find(int(unit.uid))]

# --- #188 两个单位交换位置 -------------------------------------------------------

func _swap_compile() -> void:
	var text := Runtime.rules_text(_compile_with(_json(TACTICAL)))
	_check(text.contains("同一方") and text.contains("使所选的两个单位交换位置"), "rules text for the order swap (#188): " + text)
	var ally := _order_with("友军换位", [{"op": "select_units", "side": "ally", "min": 2, "max": 2}, {"op": "swap_position", "target": "selected_units", "with": "each_other"}])
	_compile_with(ally)
	for wrong in [
		[{"op": "select_units", "side": "any", "min": 2, "max": 2}, {"op": "swap_position", "target": "selected_units", "with": "each_other"}],
		[{"op": "select_units", "side": "ally", "min": 1, "max": 2}, {"op": "swap_position", "target": "selected_units", "with": "each_other"}],
		[{"op": "swap_position", "target": "selected_units", "with": "each_other"}],
		[{"op": "select_units", "side": "ally", "min": 2, "max": 2}, {"op": "swap_position", "target": "selected_units", "with": "self"}],
		[{"op": "swap_position", "target": "chosen", "with": "self"}],
	]:
		_compile_with(_order_with("错误换位", wrong, {"side": "ally", "row": "any"} if wrong.back().target == "chosen" else null), false)
	var odd := _order_with("错误换位", [{"op": "swap_position", "target": "chosen", "with": "each_other"}], {"side": "ally", "row": "any"})
	_compile_with(odd, false)

func _swap_two_units() -> void:
	var g := _game()
	var seat := _rich(g)
	var front := _put(g, seat, _base("前线单位"), "front")
	var back := _put(g, seat, _base("后援单位"))
	var enemy := _put(g, 1 - seat, _base("敌方单位"))
	var card := _compile_with(_json(TACTICAL))
	_check(g.apply_action(seat, {"type": "play", "hand_id": _hand_compiled(g, seat, card), "target_uid": -1}).is_empty(), "play 战术机动 with no unit of its own (#188)")
	var first: Dictionary = g.state.get("pending_choice", {})
	_check(first.get("multi", false) and int(enemy.uid) in first.targets and int(front.uid) in first.targets, "the first pick offers units of both sides")
	g.apply_action(seat, {"type": "choose_target", "choice_id": first.choice_id, "target_uid": int(front.uid)})
	var second: Dictionary = g.state.get("pending_choice", {})
	_check(not second.is_empty() and not int(enemy.uid) in second.targets and int(back.uid) in second.targets, "after a friendly pick only friendly units remain on offer")
	g.apply_action(seat, {"type": "choose_target", "choice_id": second.choice_id, "target_uid": int(back.uid)})
	_check(not g.state.has("pending_choice"), "two picks finish the selection")
	_check(g._unit(int(front.uid)).row == "support" and g._unit(int(back.uid)).row == "front", "the two units trade places")
	# Two enemy units can trade places too.
	var g2 := _game()
	var seat2 := _rich(g2)
	var e1 := _put(g2, 1 - seat2, _base("敌一"), "front")
	var e2 := _put(g2, 1 - seat2, _base("敌二"))
	g2.apply_action(seat2, {"type": "play", "hand_id": _hand_compiled(g2, seat2, card), "target_uid": -1})
	for uid in [int(e1.uid), int(e2.uid)]:
		g2.apply_action(seat2, {"type": "choose_target", "choice_id": g2.state.pending_choice.choice_id, "target_uid": uid})
	_check(g2._unit(int(e1.uid)).row == "support" and g2._unit(int(e2.uid)).row == "front", "two enemy units trade places")
	# A unit and the swap partner on the same line trade slots.
	var g3 := _game()
	var seat3 := _rich(g3)
	var left := _put(g3, seat3, _base("左"))
	var right := _put(g3, seat3, _base("右"))
	var before := [_slot(g3, left), _slot(g3, right)]
	_run_effect(g3, {"op": "swap_position", "target": "selected_units", "with": "each_other"}, g3._context(seat3, -1, card).merged({"selected_units": [int(left.uid), int(right.uid)]}, true))
	_check(_slot(g3, left) == before[1] and _slot(g3, right) == before[0], "two units on one line trade slots")
	var g4 := _game()
	var seat4 := _rich(g4)
	var mine := _put(g4, seat4, _base("己方"), "front")
	var theirs := _put(g4, 1 - seat4, _base("敌方"))
	_run_effect(g4, {"op": "swap_position", "target": "selected_units", "with": "each_other"}, g4._context(seat4, -1, card).merged({"selected_units": [int(mine.uid), int(theirs.uid)]}, true))
	_check(g4._unit(int(mine.uid)).row == "front", "units of different players never trade places")

# --- #189 授予的能力可以返回手牌 ------------------------------------------------

func _return_compile() -> void:
	var cart := _compile_kw(_json(CART))
	var text := Runtime.rules_text(cart)
	_check(text.contains("己方回合结束：将自身返回其控制者手牌"), "rules text for the granted return (#189): " + text)
	var chosen := _order_with("错误回手", [{"op": "grant_ability", "target": "chosen", "duration": "battle", "ability": {"trigger": "own_turn_end", "effects": [{"op": "return_to_hand", "target": "chosen"}]}}], {"side": "ally", "row": "any"})
	_compile_with(chosen, false)
	var priced := _order_with("错误回手", [{"op": "grant_ability", "target": "chosen", "duration": "battle", "ability": {"trigger": "own_turn_end", "effects": [{"op": "return_to_hand", "target": "self", "cost_delta": -1, "duration": "hand"}]}}], {"side": "ally", "row": "any"})
	_compile_with(priced, false)
	var on_death := _order_with("错误回手", [{"op": "grant_ability", "target": "chosen", "duration": "battle", "ability": {"trigger": "on_death", "effects": [{"op": "return_to_hand", "target": "self"}]}}], {"side": "ally", "row": "any"})
	_compile_with(on_death, false)

func _return_at_turn_end() -> void:
	var g := _game()
	var seat := _rich(g)
	var unit := _put(g, seat, _base("小推车乘客"))
	var hand_before: int = g.state.players[seat].hand.size()
	_check(_play_compiled(g, seat, _compile_kw(_json(CART)), int(unit.uid)).is_empty(), "play W小推车 on a friendly unit")
	var riding: Array = g.state.units.filter(func(u): return u.card.definition.name == "小推车乘客")
	_check(riding.size() == 1 and g._has_keyword(riding[0], "core.blitz") and g._has_keyword(riding[0], "core.shock"), "the unit is back with 闪击 and 冲击")
	_check(riding.size() == 1 and riding[0].ability_layers.any(func(a): return a.trigger == "own_turn_end"), "and carries the granted turn-end return")
	_turn(g)
	_check(g.state.units.filter(func(u): return u.card.definition.name == "小推车乘客").is_empty(), "at the end of its owner's turn the unit leaves the field (#189)")
	_check(g.state.players[seat].hand.any(func(entry): return entry.card.definition.name == "小推车乘客"), "and is back in its owner's hand")
	_check(g.state.players[seat].hand.size() == hand_before + 1, "exactly that card was added")

# --- #185 给刚召唤的单位授予能力 ------------------------------------------------

func _grant_summoned_spec() -> Dictionary:
	return _order_spec("召唤守卫", [
		{"op": "summon", "token_id": "guard", "amount": 1, "row": "support"},
		{"op": "grant_ability", "target": "summoned", "duration": "battle", "ability": {"trigger": "after_attacked", "effects": [{"op": "modify_stats", "target": "self", "attack_delta": 2, "health_delta": 0, "duration": "battle"}]}},
		{"op": "grant_ability", "target": "summoned", "duration": "battle", "ability": {"trigger": "own_unit_died", "effects": [{"op": "modify_stats", "target": "self", "attack_delta": 0, "health_delta": 2, "duration": "battle"}]}},
		{"op": "grant_ability", "target": "summoned", "duration": "battle", "ability": {"trigger": "enemy_unit_died", "effects": [{"op": "modify_stats", "target": "self", "attack_delta": 1, "health_delta": 0, "duration": "battle"}]}},
	], [_token("guard", "守卫", 1, 3)])

func _grant_summoned_compile() -> void:
	var text := Runtime.rules_text(_compile_with(_grant_summoned_spec()))
	_check(text.contains("刚召唤的单位获得“受到攻击后") and text.contains("友方单位阵亡时") and text.contains("敌方单位阵亡时"), "rules text for abilities granted to the summoned unit (#185): " + text)
	var unsummoned := _order_spec("未召唤", [{"op": "grant_ability", "target": "summoned", "duration": "battle", "ability": {"trigger": "after_attacked", "effects": [{"op": "modify_stats", "target": "self", "attack_delta": 2, "health_delta": 0, "duration": "battle"}]}}])
	_compile_with(unsummoned, false)

func _grant_summoned_runtime() -> void:
	var g := _game()
	var seat := _rich(g)
	var friend := _put(g, seat, _base("友军"))
	var foe := _put(g, 1 - seat, _unit_spec("敌军", "infantry", 1, 3))
	_check(_play_compiled(g, seat, _compile_with(_grant_summoned_spec())).is_empty(), "play 召唤守卫")
	var guards: Array = g.state.units.filter(func(u): return u.card.definition.name == "守卫")
	_check(guards.size() == 1 and guards[0].ability_layers.size() == 3, "the token is summoned with three granted abilities")
	if guards.is_empty(): return
	var guard: Dictionary = guards[0]
	g._attack(int(foe.uid), int(guard.uid), true)
	g._drain_deaths()
	_check(int(guard.attack) == 3, "attacked: the summoned unit gains +2 attack (after_attacked)")
	var health_before := int(guard.max_hp)
	_run_effect(g, {"op": "destroy", "target": "chosen"}, g._context(seat, -1, _compile(_base("处决")), int(friend.uid)))
	_check(int(guard.max_hp) == health_before + 2, "a friendly unit dies: +2 defence (own_unit_died)")
	var attack_before := int(guard.attack)
	_run_effect(g, {"op": "destroy", "target": "chosen"}, g._context(seat, -1, _compile(_base("处决")), int(foe.uid)))
	_check(int(guard.attack) == attack_before + 1, "an enemy unit dies: +1 attack (enemy_unit_died)")

# --- #186 授予已登记的非 core 词条 ----------------------------------------------

func _keyword_grant_spec(extra := {}) -> Dictionary:
	var shelter := {"op": "grant_keyword", "target": "summoned", "keyword_id": "standard.shelter", "keyword_version": 1, "params": {"n": 2}, "duration": "battle"}
	shelter.merge(extra, true)
	return _order_spec("庇护召唤", [
		{"op": "summon", "token_id": "guard", "amount": 1, "row": "support"},
		shelter,
		{"op": "grant_keyword", "target": "summoned", "keyword_id": "custom.kw_ab3b1c9d84cf4551a485", "keyword_version": 1, "duration": "battle"},
	], [_token("guard", "守卫", 1, 3)])

func _keyword_grant_compile() -> void:
	var compiled := _compile_kw(_keyword_grant_spec())
	var effects: Array = compiled.definition.abilities[0].effects
	_check(effects.size() == 3 and effects[1].op == "modify_stacks" and effects[1].target == "summoned" and effects[1].stack == "庇护" and int(effects[1].amount) == 2, "庇护 2 expands to 2 shelter stacks on the summoned unit (#186)")
	_check(effects[2].op == "set_combat_priority" and effects[2].target == "summoned", "先攻 expands to combat priority on the summoned unit")
	_check(compiled.keyword_bindings.any(func(b): return b.id == "standard.shelter") and compiled.keyword_bindings.any(func(b): return b.id == "custom.kw_ab3b1c9d84cf4551a485"), "both granted keywords are bound in the program")
	var text := Runtime.rules_text(compiled)
	_check(text.contains("庇护层数+2") and text.contains("交战先手"), "rules text shows what the keywords do: " + text)
	_compile_kw(_keyword_grant_spec({"duration": "end_of_turn"}))
	for wrong in [{"params": {"n": 11}}, {"params": {}}, {"params": {"n": 2, "x": 1}}, {"keyword_version": 2}, {"keyword_id": "standard.nope"}, {"keyword_id": "standard.charge", "params": {"n": 3}}, {"unit_filter": {"unit_classes": ["tank"]}, "target": "all_friendly_units"}]:
		var spec := _keyword_grant_spec(wrong)
		if wrong.get("target") == "all_friendly_units": spec = _order_spec("全体庇护", [spec.abilities[0].effects[1]])
		_compile_kw(spec, wrong.get("target") == "all_friendly_units")
	_compile_kw(_order_spec("内置带参数", [{"op": "grant_keyword", "target": "all_friendly_units", "keyword_id": "core.guard", "keyword_version": 2, "params": {"n": 1}, "duration": "battle"}]), false)
	_compile_kw(_order_spec("未登记", [{"op": "grant_keyword", "target": "all_friendly_units", "keyword_id": "custom.kw_missing", "keyword_version": 1, "duration": "battle"}]), false)
	# Option B on its own: stacks straight onto the summoned unit.
	_compile_with(_order_spec("加层", [{"op": "summon", "token_id": "guard", "amount": 1, "row": "support"}, {"op": "modify_stacks", "target": "summoned", "stack": "庇护", "amount": 2, "duration": "battle"}], [_token("guard", "守卫")]))

func _keyword_grant_runtime() -> void:
	var g := _game()
	var seat := _rich(g)
	_check(_play_compiled(g, seat, _compile_kw(_keyword_grant_spec())).is_empty(), "play 庇护召唤")
	var guards: Array = g.state.units.filter(func(u): return u.card.definition.name == "守卫")
	_check(guards.size() == 1, "the guard is summoned")
	if guards.is_empty(): return
	var guard: Dictionary = guards[0]
	_check(g.stack_count(guard, "庇护") == 2, "it has 2 shelter stacks")
	_check(g._strikes_first(guard, "attack"), "and strikes first when it attacks")
	_run_effect(g, {"op": "destroy", "target": "chosen"}, g._context(1 - seat, -1, _compile(_base("处决")), int(guard.uid)))
	_check(not g._unit(int(guard.uid)).is_empty() and g.stack_count(guard, "庇护") == 1, "shelter stops a destroy and spends one stack")

# --- #187 阵亡单位：查询与原位召唤 ----------------------------------------------

func _spirits_spec() -> Dictionary:
	var spec := _base("万灵归位")
	spec.unit_class = "infantry"
	spec.appearance.emblem = "infantry"
	spec.abilities = []
	spec.tokens = []
	for entry in SPIRITS:
		spec.abilities.append({"trigger": "own_unit_died", "event_scope": "other", "premise": {"test": "unit_matches", "target": "trigger_unit", "filter": {"unit_classes": [entry[0]]}}, "effects": [{"op": "summon", "token_id": entry[1], "amount": 1, "row": "trigger_unit"}]})
		spec.tokens.append({"token_id": entry[1], "name": entry[2], "unit_class": entry[0], "attack": 2, "health": 2, "keywords": []})
	return spec

func _death_queries_compile() -> void:
	var text := Runtime.rules_text(_compile_with(_spirits_spec()))
	_check(text.contains("坦克") and text.contains("阵亡单位原来的位置"), "rules text for the spirit card (#187): " + text)
	var reads := _base("阵亡读取")
	reads.abilities = [{"trigger": "enemy_unit_died", "premise": {"test": "compare", "left": {"unit_stat": {"target": "trigger_unit", "stat": "attack"}}, "cmp": "gte", "right": 3}, "effects": [{"op": "modify_stats", "target": "self", "attack_delta": {"unit_stat": {"target": "trigger_unit", "stat": "base_attack"}}, "health_delta": 0, "duration": "battle"}]}]
	_compile_with(reads)
	var side := _base("阵亡阵营")
	side.abilities = [{"trigger": "own_unit_died", "premise": {"test": "unit_side", "target": "trigger_unit", "side": "ally"}, "effects": [{"op": "draw", "player": "owner", "amount": 1}]}]
	_compile_with(side)
	var hq_field := _base("阵亡场地", "field")
	hq_field.appearance.emblem = "field"
	hq_field.abilities = [{"trigger": "own_unit_died", "premise": {"test": "unit_matches", "target": "trigger_unit", "filter": {"unit_classes": ["tank"]}}, "effects": [{"op": "draw", "player": "owner", "amount": 1}]}]
	_compile_with(hq_field)
	for wrong in [
		{"trigger": "on_play", "effects": [{"op": "summon", "token_id": "wolf", "amount": 1, "row": "trigger_unit"}]},
		{"trigger": "after_attacked", "effects": [{"op": "summon", "token_id": "wolf", "amount": 1, "row": "trigger_unit"}]},
		{"trigger": "own_unit_died", "effects": [{"op": "summon", "token_id": "wolf", "amount": 1, "row": "trigger_unit", "position": "beside_hq"}]},
		{"trigger": "own_unit_died", "effects": [{"op": "damage", "target": "trigger_unit", "amount": 1}]},
		{"trigger": "on_death", "premise": {"test": "unit_matches", "target": "trigger_unit", "filter": {"unit_classes": ["tank"]}}, "effects": [{"op": "draw", "player": "owner", "amount": 1}]},
	]:
		var spec := _base("错误阵亡")
		spec.tokens = [_token("wolf", "狼灵")]
		spec.abilities = [wrong]
		_compile_with(spec, false)

func _death_summons_in_place() -> void:
	var g := _game()
	var seat := _rich(g)
	_put(g, seat, _spirits_spec())
	var left := _put(g, seat, _unit_spec("左翼", "infantry"))
	var tank := _put(g, seat, _unit_spec("坦克", "tank"))
	var right := _put(g, seat, _unit_spec("右翼", "infantry"))
	var place := _slot(g, tank)
	_run_effect(g, {"op": "destroy", "target": "chosen"}, g._context(1 - seat, -1, _compile(_base("处决")), int(tank.uid)))
	var bears: Array = g.state.units.filter(func(u): return u.card.definition.name == "熊灵")
	_check(bears.size() == 1 and g.state.units.filter(func(u): return u.card.definition.name in ["狼灵","雀灵","鹰灵","蛇灵"]).is_empty(), "a dead tank brings exactly a 熊灵 (#187)")
	if not bears.is_empty(): _check(_slot(g, bears[0]) == place, "in the tank's own slot: %s vs %s" % [str(_slot(g, bears[0])), str(place)])
	_check(not g._unit(int(left.uid)).is_empty() and not g._unit(int(right.uid)).is_empty(), "its neighbours are untouched")
	# On the front line the token takes the front-line place.
	var scout := _put(g, seat, _unit_spec("前哨", "fighter"), "front")
	var front_place := _slot(g, scout)
	_run_effect(g, {"op": "destroy", "target": "chosen"}, g._context(1 - seat, -1, _compile(_base("处决")), int(scout.uid)))
	var sparrows: Array = g.state.units.filter(func(u): return u.card.definition.name == "雀灵")
	_check(sparrows.size() == 1 and _slot(g, sparrows[0]) == front_place, "a dead fighter on the front brings a 雀灵 to the front")
	# The listener's own death is not an "other" death, and enemy deaths do not count for own_unit_died.
	var foe := _put(g, 1 - seat, _unit_spec("敌步兵", "infantry"))
	var wolves_before: int = g.state.units.filter(func(u): return u.card.definition.name == "狼灵").size()
	_run_effect(g, {"op": "destroy", "target": "chosen"}, g._context(seat, -1, _compile(_base("处决")), int(foe.uid)))
	_check(g.state.units.filter(func(u): return u.card.definition.name == "狼灵").size() == wolves_before, "an enemy death does not summon")
	# When the front is taken by the other side, the token falls back to the support line.
	var g2 := _game()
	var seat2 := _rich(g2)
	var listener := _base("敌阵召唤")
	listener.tokens = [_token("wolf", "狼灵")]
	listener.abilities = [{"trigger": "enemy_unit_died", "effects": [{"op": "summon", "token_id": "wolf", "amount": 1, "row": "trigger_unit"}]}]
	_put(g2, seat2, listener)
	var held := _put(g2, 1 - seat2, _unit_spec("敌前线甲", "infantry"), "front")
	var other := _put(g2, 1 - seat2, _unit_spec("敌前线乙", "infantry"), "front")
	_run_effect(g2, {"op": "destroy", "target": "chosen"}, g2._context(seat2, -1, _compile(_base("处决")), int(held.uid)))
	var placed: Array = g2.state.units.filter(func(u): return u.card.definition.name == "狼灵")
	_check(placed.size() == 1 and placed[0].row == "support" and int(placed[0].owner) == seat2, "the enemy still holds the front: the token goes to the own support line")
	_run_effect(g2, {"op": "destroy", "target": "chosen"}, g2._context(seat2, -1, _compile(_base("处决")), int(other.uid)))
	placed = g2.state.units.filter(func(u): return u.card.definition.name == "狼灵" and u.row == "front")
	_check(placed.size() == 1 and int(placed[0].owner) == seat2, "the front is free once its last enemy dies: the token takes the place")

func _unit_spec(name: String, unit_class: String, attack := 2, health := 3) -> Dictionary:
	var spec := _base(name)
	spec.unit_class = unit_class
	spec.appearance.emblem = unit_class
	spec.attack = attack
	spec.health = health
	return spec

func _death_value_reads() -> void:
	var g := _game()
	var seat := _rich(g)
	var reader := _base("阵亡读取")
	reader.abilities = [{"trigger": "enemy_unit_died", "premise": {"test": "compare", "left": {"unit_stat": {"target": "trigger_unit", "stat": "base_attack"}}, "cmp": "gte", "right": 3}, "effects": [{"op": "modify_stats", "target": "self", "attack_delta": {"unit_stat": {"target": "trigger_unit", "stat": "base_attack"}}, "health_delta": 0, "duration": "battle"}]}]
	var unit := _put(g, seat, reader)
	var weak := _put(g, 1 - seat, _unit_spec("弱敌", "infantry", 2, 3))
	var strong := _put(g, 1 - seat, _unit_spec("强敌", "tank", 4, 3))
	var base_attack := int(unit.attack)
	_run_effect(g, {"op": "destroy", "target": "chosen"}, g._context(seat, -1, _compile(_base("处决")), int(weak.uid)))
	_check(int(unit.attack) == base_attack, "a 2-attack death fails the premise")
	_run_effect(g, {"op": "destroy", "target": "chosen"}, g._context(seat, -1, _compile(_base("处决")), int(strong.uid)))
	_check(int(unit.attack) == base_attack + 4, "a 4-attack death passes and its attack is read after it left: %d" % int(unit.attack))
	# Headquarters and fields see the unit that died as well.
	var g2 := _game()
	var seat2 := _rich(g2)
	var field := _base("战场记录", "field")
	field.appearance.emblem = "field"
	field.abilities = [{"trigger": "own_unit_died", "premise": {"test": "unit_matches", "target": "trigger_unit", "filter": {"unit_classes": ["tank"]}}, "effects": [{"op": "gain_hq_defense", "player": "owner", "amount": 3}]}]
	g2.state["field"] = {"owner": seat2, "card": _compile_with(field)}
	var hp_before := int(g2.state.players[seat2].hp)
	var infantry := _put(g2, seat2, _unit_spec("步兵", "infantry"))
	_run_effect(g2, {"op": "destroy", "target": "chosen"}, g2._context(1 - seat2, -1, _compile(_base("处决")), int(infantry.uid)))
	_check(int(g2.state.players[seat2].hp) == hp_before, "the field ignores an infantry death")
	var tank := _put(g2, seat2, _unit_spec("坦克", "tank"))
	_run_effect(g2, {"op": "destroy", "target": "chosen"}, g2._context(1 - seat2, -1, _compile(_base("处决")), int(tank.uid)))
	_check(int(g2.state.players[seat2].hp) == hp_before + 3, "and reacts to a tank death")

# --- #193 反制时机矩阵 -----------------------------------------------------------

func _reactive(name: String, trigger: Variant, filter: Variant, effects: Array, extra := {}) -> Dictionary:
	var counter := _base(name, "counter")
	counter.appearance.emblem = "counter"
	counter["counter_trigger"] = trigger
	if filter != null: counter["counter_filter"] = filter
	var ability := {"trigger": "on_reveal", "effects": effects}
	ability.merge(extra, true)
	counter.abilities = [ability]
	return counter

func _armed(g: RefCounted, owner: int, name: String) -> bool:
	return g.state.players[owner].get("counters", []).any(func(entry): return entry.card.definition.name == name)

func _counter_events_compile() -> void:
	var died := _reactive("伏击反打", "unit_died", {"side": "own"}, [{"op": "damage", "target": "random_enemy_unit", "amount": 2}])
	_check(Runtime.rules_text(_compile_with(died)).contains("己方单位阵亡后"), "rules text names the side of a side-free event (#193)")
	var front := _reactive("前线警戒", "unit_attacks", {"side": "enemy", "row": "front"}, [{"op": "damage", "target": "trigger_unit", "amount": 2}])
	_check(Runtime.rules_text(_compile_with(front)).contains("对方前线单位发起攻击时"), "and its row")
	_compile_with(_reactive("截断", "order_played", {"side": "enemy"}, [{"op": "cancel_action"}]))
	_compile_with(_reactive("护卫", "unit_attacked", {"side": "own"}, [{"op": "damage", "target": "attack_target", "amount": 1}]))
	_compile_with(_reactive("混合", ["enemy_unit_deployed", "unit_died"], {"side": "enemy"}, [{"op": "draw", "player": "owner", "amount": 1}]))
	_compile_with(_reactive("坦克阵亡", "unit_died", {"row": "front"}, [{"op": "draw", "player": "owner", "amount": 1}], {"premise": {"test": "unit_matches", "target": "trigger_unit", "filter": {"unit_classes": ["tank"]}}}))
	_compile_with(_reactive("场地克制", ["field_played", "field_ability_triggered"], {"side": "enemy"}, [{"op": "gain_hq_defense", "player": "owner", "amount": 2}]))
	_compile_with(_reactive("旧时机不变", "enemy_unit_deployed", null, [{"op": "damage", "target": "trigger_unit", "amount": 1}]))
	for wrong in [
		_reactive("方向", "unit_died", {"direction": "up"}, [{"op": "draw", "player": "owner", "amount": 1}]),
		_reactive("指令阵线", "order_played", {"row": "front"}, [{"op": "draw", "player": "owner", "amount": 1}]),
		_reactive("无触发单位", "counter_placed", null, [{"op": "damage", "target": "trigger_unit", "amount": 1}]),
		_reactive("手牌无单位", "unit_entered_hand", null, [{"op": "damage", "target": "trigger_unit", "amount": 1}]),
		_reactive("阵亡不能取消", "unit_died", null, [{"op": "cancel_action"}]),
		_reactive("旧时机加筛选", "enemy_unit_deployed", {"side": "own"}, [{"op": "draw", "player": "owner", "amount": 1}]),
		_reactive("未知时机", "unit_exploded", null, [{"op": "draw", "player": "owner", "amount": 1}]),
	]: _compile_with(wrong, false)

func _counter_unit_died() -> void:
	var g := _game()
	var seat := _rich(g)
	var mine := _put(g, 1 - seat, _unit_spec("己方炮灰", "infantry"))
	var attacker := _put(g, seat, _unit_spec("敌方单位", "infantry", 2, 5))
	_arm(g, 1 - seat, _reactive("伏击反打", "unit_died", {"side": "own"}, [{"op": "damage", "target": "random_enemy_unit", "amount": 2}]))
	_arm(g, 1 - seat, _reactive("敌亡", "unit_died", {"side": "enemy"}, [{"op": "draw", "player": "owner", "amount": 1}]))
	_run_effect(g, {"op": "destroy", "target": "chosen"}, g._context(seat, -1, _compile(_base("处决")), int(mine.uid)))
	_check(not _armed(g, 1 - seat, "伏击反打") and int(attacker.hp) == 3, "an own unit dies on the opponent's turn: the counter strikes back (#193)")
	_check(_armed(g, 1 - seat, "敌亡"), "a counter for enemy deaths stays armed")
	# The row is where the unit died; the dead unit can be queried.
	var g2 := _game()
	var seat2 := _rich(g2)
	_arm(g2, 1 - seat2, _reactive("坦克阵亡", "unit_died", {"row": "front"}, [{"op": "gain_hq_defense", "player": "owner", "amount": 3}], {"premise": {"test": "unit_matches", "target": "trigger_unit", "filter": {"unit_classes": ["tank"]}}}))
	var hp := int(g2.state.players[1 - seat2].hp)
	var back_tank := _put(g2, 1 - seat2, _unit_spec("后援坦克", "tank"))
	_run_effect(g2, {"op": "destroy", "target": "chosen"}, g2._context(seat2, -1, _compile(_base("处决")), int(back_tank.uid)))
	_check(_armed(g2, 1 - seat2, "坦克阵亡"), "a support-line death does not match row front")
	var infantry := _put(g2, seat2, _unit_spec("前线步兵", "infantry"), "front")
	_run_effect(g2, {"op": "destroy", "target": "chosen"}, g2._context(seat2, -1, _compile(_base("处决")), int(infantry.uid)))
	_check(_armed(g2, 1 - seat2, "坦克阵亡"), "a front-line infantry death fails the tank premise")
	var tank := _put(g2, seat2, _unit_spec("前线坦克", "tank"), "front")
	_run_effect(g2, {"op": "destroy", "target": "chosen"}, g2._context(seat2, -1, _compile(_base("处决")), int(tank.uid)))
	_check(not _armed(g2, 1 - seat2, "坦克阵亡") and int(g2.state.players[1 - seat2].hp) == hp + 3, "a front-line tank death triggers it")

func _counter_order_played() -> void:
	var g := _game()
	var seat := _rich(g)
	_arm(g, 1 - seat, _reactive("截断", "order_played", {"side": "enemy"}, [{"op": "cancel_action"}]))
	var hp := int(g.state.players[seat].hp)
	_check(_play_spec(g, seat, _order("加固")).is_empty(), "the opponent plays an order")
	_check(not _armed(g, 1 - seat, "截断") and int(g.state.players[seat].hp) == hp, "order_played cancels it before it resolves")
	var g2 := _game()
	var seat2 := _rich(g2)
	_arm(g2, 1 - seat2, _reactive("只看己方", "order_played", {"side": "own"}, [{"op": "cancel_action"}]))
	var hp2 := int(g2.state.players[seat2].hp)
	_play_spec(g2, seat2, _order("加固"))
	_check(_armed(g2, 1 - seat2, "只看己方") and int(g2.state.players[seat2].hp) == hp2 + 1, "side own ignores the opponent's order")

func _counter_attacks() -> void:
	var g := _game()
	var seat := _rich(g)
	var front := _put(g, seat, _unit_spec("前线突击", "infantry", 1, 5), "front")
	var back := _put(g, seat, _unit_spec("后援炮手", "artillery", 1, 5))
	var target := _put(g, 1 - seat, _unit_spec("守军", "infantry", 1, 9))
	_arm(g, 1 - seat, _reactive("前线警戒", "unit_attacks", {"side": "enemy", "row": "front"}, [{"op": "damage", "target": "trigger_unit", "amount": 2}]))
	g._attack(int(back.uid), int(target.uid), true)
	g._drain_deaths()
	_check(_armed(g, 1 - seat, "前线警戒"), "an attack from the support line does not match row front")
	var front_hp := int(front.hp)
	g._attack(int(front.uid), int(target.uid), true)
	g._drain_deaths()
	_check(not _armed(g, 1 - seat, "前线警戒") and int(front.hp) == front_hp - 3, "a front-line attacker is struck as it attacks (2) and then takes the retaliation (1)")
	var g2 := _game()
	var seat2 := _rich(g2)
	var raider := _put(g2, seat2, _unit_spec("突袭者", "infantry", 1, 5))
	var guarded := _put(g2, 1 - seat2, _unit_spec("被袭者", "infantry", 1, 5))
	_arm(g2, 1 - seat2, _reactive("护卫", "unit_attacked", {"side": "own"}, [{"op": "modify_stats", "target": "attack_target", "attack_delta": 0, "health_delta": 3, "duration": "battle"}]))
	g2._attack(int(raider.uid), int(guarded.uid), true)
	g2._drain_deaths()
	_check(not _armed(g2, 1 - seat2, "护卫") and int(guarded.max_hp) == 8, "unit_attacked reaches the attacked unit before combat")
	var g3 := _game()
	var seat3 := _rich(g3)
	var a := _put(g3, seat3, _unit_spec("进攻者", "infantry", 1, 5))
	var d := _put(g3, 1 - seat3, _unit_spec("目标", "infantry", 1, 5))
	_arm(g3, 1 - seat3, _reactive("拦截", "unit_attacks", {"side": "enemy"}, [{"op": "cancel_action"}]))
	g3._attack(int(a.uid), int(d.uid), true)
	g3._drain_deaths()
	_check(int(d.hp) == 5 and int(a.hp) == 5, "cancel_action on unit_attacks stops the attack")

func _counter_cards_and_hands() -> void:
	var g := _game()
	var seat := _rich(g)
	_arm(g, 1 - seat, _reactive("反制链", "counter_placed", {"side": "enemy"}, [{"op": "gain_hq_defense", "player": "owner", "amount": 1}]))
	var hp := int(g.state.players[1 - seat].hp)
	var trap := _reactive("陷阱", "enemy_unit_deployed", null, [{"op": "draw", "player": "owner", "amount": 1}])
	_check(g.apply_action(seat, {"type": "play", "hand_id": _hand_card(g, seat, trap), "target_uid": -1}).is_empty(), "the opponent sets a counter")
	_check(not _armed(g, 1 - seat, "反制链") and int(g.state.players[1 - seat].hp) == hp + 1, "counter_placed answers it")
	var g2 := _game()
	var seat2 := _rich(g2)
	_arm(g2, 1 - seat2, _reactive("场地克制", ["field_played", "field_ability_triggered"], {"side": "enemy"}, [{"op": "gain_hq_defense", "player": "owner", "amount": 2}]))
	var hp2 := int(g2.state.players[1 - seat2].hp)
	var field := _base("战地", "field")
	field.appearance.emblem = "field"
	field.abilities = [{"trigger": "while_active", "effects": [{"op": "modify_stats", "target": "all_friendly_units", "attack_delta": 1, "health_delta": 0, "duration": "battle"}]}]
	_check(_play_spec(g2, seat2, field).is_empty(), "the opponent places a field")
	_check(not _armed(g2, 1 - seat2, "场地克制") and int(g2.state.players[1 - seat2].hp) == hp2 + 2, "field_played answers it")
	var g3 := _game()
	var seat3 := _rich(g3)
	_arm(g3, 1 - seat3, _reactive("情报截获", "unit_entered_hand", {"side": "enemy"}, [{"op": "gain_hq_defense", "player": "owner", "amount": 1}]))
	_arm(g3, 1 - seat3, _reactive("指令截获", "order_entered_hand", {"side": "enemy"}, [{"op": "gain_hq_defense", "player": "owner", "amount": 1}]))
	_run_effect(g3, {"op": "draw", "player": "owner", "amount": 1}, g3._context(seat3, -1, _compile(_order("抽牌"))))
	_check(not _armed(g3, 1 - seat3, "情报截获") and _armed(g3, 1 - seat3, "指令截获"), "drawing a unit card answers unit_entered_hand only")

func _counter_moves_and_abilities() -> void:
	var g := _game()
	var seat := _rich(g)
	var runner := _put(g, seat, _unit_spec("推进者", "infantry", 1, 5))
	_arm(g, 1 - seat, _reactive("阵地反击", "unit_moved", {"side": "enemy", "row": "front"}, [{"op": "damage", "target": "trigger_unit", "amount": 1}]))
	g._perform_move(runner, -1, true)
	_check(not _armed(g, 1 - seat, "阵地反击") and int(runner.hp) == 4, "a move to the front answers unit_moved")
	var g2 := _game()
	var seat2 := _rich(g2)
	_arm(g2, 1 - seat2, _reactive("压制", "unit_ability_triggered", {"side": "enemy"}, [{"op": "damage", "target": "trigger_unit", "amount": 1}]))
	var caster := _base("施法者")
	caster.abilities = [{"trigger": "on_play", "effects": [{"op": "gain_hq_defense", "player": "owner", "amount": 1}]}]
	_check(_play_spec(g2, seat2, caster).is_empty(), "deploy a unit whose ability resolves")
	_check(not _armed(g2, 1 - seat2, "压制"), "its ability answers unit_ability_triggered")
	var g3 := _game()
	var seat3 := _rich(g3)
	var foot := _put(g3, 1 - seat3, _unit_spec("撤退者", "infantry"), "front")
	_arm(g3, 1 - seat3, _reactive("撤退掩护", "unit_retreated", {"side": "own", "row": "front"}, [{"op": "gain_hq_defense", "player": "owner", "amount": 1}]))
	_run_effect(g3, {"op": "retreat", "target": "chosen"}, g3._context(seat3, -1, _compile(_base("驱逐")), int(foot.uid)))
	_check(not _armed(g3, 1 - seat3, "撤退掩护"), "a retreat from the front answers unit_retreated (row before it left)")

func _counter_no_chain() -> void:
	var g := _game()
	var seat := _rich(g)
	var striker := _put(g, seat, _unit_spec("先锋", "infantry", 1, 2))
	var target := _put(g, 1 - seat, _unit_spec("守军", "infantry", 1, 9))
	_arm(g, 1 - seat, _reactive("斩首", "unit_attacks", {"side": "enemy"}, [{"op": "destroy", "target": "trigger_unit"}]))
	_arm(g, 1 - seat, _reactive("连锁", "unit_died", null, [{"op": "draw", "player": "owner", "amount": 1}]))
	g._attack(int(striker.uid), int(target.uid), true)
	g._drain_deaths()
	_check(not _armed(g, 1 - seat, "斩首") and g._unit(int(striker.uid)).is_empty(), "the first counter destroys the attacker")
	_check(_armed(g, 1 - seat, "连锁"), "a death caused by a counter does not trigger another counter")
