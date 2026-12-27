extends "res://tests/test_mechanics0206.gd"
## Run: godot --headless --path . --script tests/test_mechanics0207.gd
## Covers issues handled in 0.20.7: #209 #216 #222 #224 #225 (docs/cards/MECHANICS_0207.md).

const DeckRulesClass = preload("res://scripts/core/deck_rules.gd")
const CASTLE := "逆卡巴拉"
const TREE := {"token_id": "tree", "name": "树灵", "unit_class": "infantry", "attack": 1, "health": 1, "keywords": []}

func _initialize() -> void:
	_developed()
	_goal_setup()
	_goal_counts_and_rewards()
	_goal_premise_and_aura()
	_counter_queue()
	_evolve()
	_evolve_targets()
	_shared_tokens()
	_abnormality_deck()
	_unit_to_unit()
	_unit_contained()
	_breach_cancelled()
	_field_forms()
	_order_and_counter_forms()
	_forms_leave()
	_control_acts_at_once()
	_rules_text_0207()
	_rejections_0207()
	print("MECHANICS 0207: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## #237: a unit taken over can be used in the turn it changes sides, once more even if it already acted.
func _control_acts_at_once() -> void:
	for duration in ["end_of_turn", "battle"]:
		for acted in [false, true]:
			var tag := "%s, acted %s" % [duration, acted]
			var g := _game()
			var seat := _rich(g)
			var target: Dictionary = g._new_unit(1 - seat, _compile_kw(_soldier("被控者", 1, 1)))
			target.born_turn = int(g.state.turn)
			if acted:
				target.attacks_used = 1
				target.moved = true
				target.attack_locked = true
			var front: Dictionary = g._new_unit(1 - seat, _compile_kw(_soldier("前线靶", 1, 1)))
			front.row = "front"
			var uid := int(target.uid)
			_check(_play_spec_kw(g, seat, {"schema_version": "1.0.0", "ruleset_version": "frontline-1", "name": "控制", "flavor_text": "", "kind": "order", "unit_class": null, "cost": 1, "operation_cost": 0, "attack": 0, "health": 0, "keywords": [], "play_target": {"side": "enemy", "row": "support"}, "tokens": [], "abilities": [{"trigger": "on_play", "effects": [{"op": "take_control", "target": "chosen", "duration": duration}]}], "appearance": {"emblem": "order"}}, uid).is_empty(), "control resolves: " + tag)
			_check(g._unit(uid).owner == seat and g._unit(uid).row == "support", "the unit changes sides: " + tag)
			_check(int(front.uid) in g.legal_targets(seat, {"type": "attack", "uid": uid}), "it may attack at once: " + tag)
			_check(g.apply_action(seat, {"type": "attack", "uid": uid, "target_uid": front.uid}).is_empty(), "the attack is accepted: " + tag)
			if not g._unit(uid).is_empty(): _check(g.legal_targets(seat, {"type": "attack", "uid": uid}).is_empty(), "only the normal number of attacks: " + tag)
	var h := _game()
	var me := _rich(h)
	var walker: Dictionary = h._new_unit(1 - me, _compile_kw(_soldier("行者", 1, 1)))
	walker.moved = true
	h._effect({"op": "take_control", "target": "chosen", "duration": "end_of_turn"}, h._context(me, -1, walker.card, walker.uid))
	_check(h.can_move(walker.uid), "it may advance at once")
	walker["pinned_until"] = int(h.state.turn)
	_check(not h.can_move(walker.uid), "a pinned unit still cannot act")
	walker.erase("pinned_until")
	h.apply_action(me, {"type": "move", "uid": walker.uid})
	_check(h._unit(walker.uid).row == "front" and not h.can_move(walker.uid), "it moves once")
	h.apply_action(me, {"type": "end_turn"})
	_check(h._unit(walker.uid).owner == 1 - me and h._ready(h._unit(walker.uid)), "it returns and is ready for its owner")

func _registry() -> Array:
	return super() + [JSON.parse_string(FileAccess.get_file_as_string("res://docs/cards/registered/standard_evolve.json"))]

func _developing(count := 1) -> Array:
	var result := []
	for i in count: result.append({"op": "develop", "source": "tokens", "token_ids": ["tree"]})
	return result

func _develop(g: RefCounted, seat: int) -> String:
	var spec := _order_with("开发", _developing())
	spec.cost = 0
	spec.tokens = [TREE]
	return _play_spec_kw(g, seat, spec)

func _play_spec_kw(g: RefCounted, seat: int, spec: Dictionary, target := -1) -> String:
	var error: String = g.apply_action(seat, {"type": "play", "hand_id": _hand_compiled(g, seat, _compile_kw(spec)), "target_uid": target})
	var guard := 0
	while g.state.has("pending_choice") and guard < 12:
		var choice: Dictionary = g.state.pending_choice
		if choice.get("kind", "unit") != "unit": g.apply_action(int(choice.owner), {"type": "choose_card", "choice_id": choice.choice_id, "option_index": 0})
		else: g.apply_action(int(choice.owner), {"type": "choose_target", "choice_id": choice.choice_id, "target_uid": choice.targets[0]})
		guard += 1
	_sync()
	return error

# --- #216 目标卡 -------------------------------------------------------------

func _developed() -> void:
	var g := _game()
	var seat := _rich(g)
	g.state.players[seat].hand = []
	var own := _place(g, seat, _soldier("己开", 1, 9, [], [_on("own_card_developed", [_stat_self(1)])]))
	var other := _place(g, 1 - seat, _soldier("敌开", 1, 9, [], [_on("enemy_card_developed", [_stat_self(1)])]))
	var any := _place(g, 1 - seat, _soldier("任开", 1, 9, [], [_on("any_card_developed", [_stat_self(1)], {"premise": {"test": "event_card", "filter": {"kind": "unit"}}})]))
	_check(_develop(g, seat).is_empty(), "develop a card (#216)")
	_check([own.attack, other.attack, any.attack] == [2, 2, 2], "developing is heard by every side: %s" % [[own.attack, other.attack, any.attack]])
	_check(_hand_names(g, seat) == ["树灵"], "and the card is in hand")
	var research := _order_with("研究", [{"op": "research", "token_ids": ["tree", "tree2"]}])
	research.tokens = [TREE, TREE.merged({"token_id": "tree2", "name": "树灵二"}, true)]
	_check(_play_spec_kw(g, seat, research).is_empty(), "research a card")
	_check(own.attack == 2, "research is not development")
	var chain := _soldier("连锁", 1, 9, [], [_on("own_card_developed", _developing())])
	chain.tokens = [TREE]
	_place(g, seat, chain)
	_check(_develop(g, seat).is_empty() and own.attack == 3, "developing in answer to a development raises no further event: %d" % own.attack)

func _goal(extra := {}, count := 2, trigger := "own_card_developed") -> Dictionary:
	var spec := _order_with("你好世界", [])
	spec.abilities = []
	spec.cost = 1
	spec["rarity"] = "elite"
	spec["goal"] = {"trigger": trigger, "count": count, "reward": [_on("own_card_developed", [DRAW])]}.merged(extra, true)
	return spec

func _goal_setup() -> void:
	var goal := _compile_kw(_goal())
	var deck := _deck()
	deck[23] = goal
	for i in 6:
		var g := EngineClass.new()
		_check(g.setup(deck, _deck(), 100 + i, [], true).is_empty(), "a deck with one goal card is valid")
		_check(_hand_names(g, 0).count("你好世界") == 1, "the goal card is in the opening hand every time (#216)")
		_check(g.state.players[0].hand.size() + g.state.players[1].hand.size() == 9 and g.state.players[0].deck.size() + g.state.players[0].hand.size() == 40, "it takes the place of one card")
		var id := ""
		for entry in g.state.players[0].hand:
			if entry.card.definition.name == "你好世界": id = str(entry.instance_id)
		_check(not g.apply_action(0, {"type": "mulligan", "hand_ids": [id]}).is_empty(), "and cannot be sent back")
		_check(id not in g.ai_action(0).hand_ids and g.apply_action(0, g.ai_action(0)).is_empty(), "the computer keeps it as well")
	deck[5] = _compile_kw(_goal().merged({"name": "另一个目标"}, true))
	_check(DeckRulesClass.check_copies(deck).contains("目标卡"), "a second goal card is rejected even under another name")

func _goal_counts_and_rewards() -> void:
	var g := _game()
	var seat := _rich(g)
	g.state.players[seat].hand = []
	_check(_develop(g, seat).is_empty(), "develop before the goal")
	_check(_play_spec_kw(g, seat, _goal()).is_empty(), "play the goal card (#216)")
	var goal: Dictionary = g.state.players[seat].goals[0]
	_check(int(goal.progress) == 0 and not goal.done, "it starts at zero")
	_check(_discard_names(g, seat).has("你好世界"), "the card itself goes to the discard pile")
	_develop(g, seat)
	goal = g.state.players[seat].goals[0]
	_check(int(goal.progress) == 1 and not goal.done, "one development counted")
	_check(g.view_for(1 - seat).players[seat].goals[0].progress == 1, "the opponent sees the progress")
	var before: int = g.state.players[seat].hand.size()
	_develop(g, seat)
	goal = g.state.players[seat].goals[0]
	_check(goal.done and g.state.players[seat].hand.size() == before + 1, "the finishing event completes it without paying the reward yet")
	var client := EngineClass.new()
	client.state = g.view_for(seat)
	_check(client.play_cost(seat, _compile_kw(_soldier("客户端", 1, 1))) == 1, "a client can price cards from the view")
	before = g.state.players[seat].hand.size()
	_develop(g, seat)
	_check(g.state.players[seat].hand.size() == before + 2, "from the next one on, every development draws a card")
	_pass(g)
	_pass(g)
	before = g.state.players[seat].hand.size()
	_develop(g, seat)
	_check(g.state.players[seat].hand.size() == before + 2, "and it lasts for the match")
	# The goal card's own play does not count towards it.
	var self_goal := _goal({}, 3, "own_card_played")
	_check(_play_spec_kw(g, seat, self_goal).is_empty(), "a goal that counts cards played")
	_check(int(g.state.players[seat].goals[1].progress) == 0, "does not count itself")

func _goal_premise_and_aura() -> void:
	var g := _game()
	var seat := _rich(g)
	g.state.players[seat].hand = []
	var reward := [_on("while_active", [{"op": "modify_play_cost", "cost_delta": -1, "filter": {"kind": "order"}}, ]), _on("own_order_played", [{"op": "gain_hq_defense", "player": "owner", "amount": 1}], {"limit": 1, "limit_scope": "turn"})]
	var spec := _goal({"premise": {"test": "event_card", "filter": {"kind": "order"}}, "reward": reward}, 1, "own_card_played")
	_check(_play_spec_kw(g, seat, spec).is_empty(), "a goal with a premise")
	_check(_play_spec_kw(g, seat, _soldier("路人", 1, 1)).is_empty() and not g.state.players[seat].goals[0].done, "a unit does not match it")
	var hp := _hq(g, seat)
	_check(_cast(g, seat, [GAIN]).is_empty() and g.state.players[seat].goals[0].done, "an order does")
	_check(_hq(g, seat) == hp + 1, "the finishing order does not pay the reward")
	var dear := _compile_kw(_order_with("三费", [GAIN]).merged({"cost": 3}, true))
	_check(g.play_cost(seat, dear) == 2, "a lasting reward works like a headquarters aura")
	_cast(g, seat, [GAIN])
	_cast(g, seat, [GAIN])
	_check(_hq(g, seat) == hp + 4, "a per-turn limit is kept: %d" % (_hq(g, seat) - hp))

# --- #225 持续反制队列 ---------------------------------------------------------

func _counter_queue() -> void:
	var g := _game()
	var seat := _rich(g)
	var foe := 1 - seat
	g.state.players[seat].deck = g.state.players[seat].deck.slice(0, 20)
	for i in 3: g.state.players[seat].deck.push_front(_compile_kw(_reactive("队列%d" % i, "enemy_unit_deployed", null, [GAIN]).merged({"cost": 6}, true)))
	var deck_before: int = g.state.players[seat].deck.size()
	_check(_cast(g, seat, [{"op": "queue_counters", "amount": 2}]).is_empty(), "queue two counters (#225)")
	_check(g.state.players[seat].counter_queue.size() == 2 and g.state.players[seat].deck.size() == deck_before - 2, "they leave the deck for the queue")
	var foe_view: Dictionary = g.view_for(foe).players[seat]
	_check(foe_view.counter_queue.is_empty() and int(foe_view.counter_queue_count) == 2, "the opponent sees only how many")
	_check(g.view_for(seat).players[seat].counter_queue.size() == 2, "the owner sees them")
	_check(g.state.players[seat].get("counters", []).is_empty(), "they take no counter slot")
	_pass(g)
	g.state.players[seat].credits = 0
	var hp := _hq(g, seat)
	_check(_play_spec_kw(g, foe, _soldier("来敌", 1, 1)).is_empty(), "the enemy deploys")
	_check(_hq(g, seat) == hp + 2 and g.state.players[seat].counter_queue.is_empty(), "both trigger for nothing: %d" % (_hq(g, seat) - hp))
	_check(_discard_names(g, seat).filter(func(n): return str(n).begins_with("队列")).size() == 2, "and go to the discard pile")
	_pass(g)
	_check(_cast(g, seat, [{"op": "queue_counters", "amount": 5}]).is_empty() and g.state.players[seat].counter_queue.size() == 1, "as many as the deck holds")
	_pass(g)
	_pass(g)
	_check(g.state.players[seat].counter_queue.size() == 1 and not _hand_names(g, seat).any(func(n): return str(n).begins_with("队列")), "one that did not trigger stays in the queue")
	_pass(g)
	hp = _hq(g, seat)
	_play_spec_kw(g, foe, _soldier("再来", 1, 1))
	_check(_hq(g, seat) == hp + 1 and g.state.players[seat].counter_queue.is_empty(), "and is armed again the next turn")

# --- #222 进化 -----------------------------------------------------------------

func _product(id: String, cost: int, extra := {}) -> Dictionary:
	return {"token_id": id, "name": "产物" + id, "unit_class": "tank", "attack": 5, "health": 6, "cost": cost, "keywords": []}.merged(extra, true)

func _evolver(tokens: Array, n := 2) -> Dictionary:
	var spec := _order_with("进化术", [])
	spec.abilities = []
	spec.cost = 0
	spec.keywords = [_word("standard.evolve", {"n": n})]
	spec.play_target = {"side": "ally", "row": "any"}
	spec.tokens = tokens
	return spec

func _evolve() -> void:
	var g := _game()
	var seat := _rich(g)
	var deaths := _place(g, seat, _soldier("听亡", 1, 9, [], [_on("own_unit_died", [_stat_self(1)])]))
	var spec := _soldier("幼体", 1, 3)
	spec.cost = 2
	var small := _place(g, seat, spec)
	var index: int = g.line_order(seat, "support").find(int(small.uid))
	_check(_play_spec_kw(g, seat, _evolver([_product("a", 4), _product("b", 5)]), int(small.uid)).is_empty(), "evolve a two-cost unit by two (#222)")
	_check(_units_named(g, "幼体").is_empty() and _units_named(g, "产物a").size() == 1, "it becomes the token that costs four")
	_check(g.line_order(seat, "support").find(int(_units_named(g, "产物a")[0].uid)) == index, "in the same place")
	_check(deaths.attack == 1, "evolving is not a death")
	var seen := {}
	for i in 12:
		var other := _game(200 + i)
		var owner := _rich(other)
		var unit := _place(other, owner, spec)
		_play_spec_kw(other, owner, _evolver([_product("a", 4), _product("c", 4), _product("b", 5)]), int(unit.uid))
		for u in other.state.units: seen[other._unit_definition(u).name] = true
	_check(seen.size() == 2 and seen.has("产物a") and seen.has("产物c"), "a random one of the matching products: %s" % [seen.keys()])

func _evolve_targets() -> void:
	var g := _game()
	var seat := _rich(g)
	var spec := _soldier("二费", 1, 3)
	spec.cost = 2
	var two := _place(g, seat, spec)
	var one := _place(g, seat, _soldier("一费", 1, 3))
	var card := _compile_kw(_evolver([_product("a", 4)]))
	var id := _hand_compiled(g, seat, card)
	_check(g.legal_targets(seat, {"type": "play", "hand_id": id}) == [int(two.uid)], "only a unit with a product can be chosen")
	_check(not g.apply_action(seat, {"type": "play", "hand_id": id, "target_uid": int(one.uid)}).is_empty(), "another one is refused")
	var none := _hand_compiled(g, seat, _compile_kw(_evolver([_product("a", 9)])))
	_check(g.legal_targets(seat, {"type": "play", "hand_id": none}).is_empty(), "an order without any product cannot be played")
	var unit := _soldier("进化师", 1, 1)
	unit.keywords = [_word("standard.evolve", {"n": 7})]
	unit.play_target = {"side": "ally", "row": "any"}
	unit.tokens = [_product("a", 9)]
	_check(g.legal_targets(seat, {"type": "play", "hand_id": _hand_compiled(g, seat, _compile_kw(unit))}) == [int(two.uid)], "a unit points at the one it can evolve")
	unit.tokens = [_product("a", 10)]
	_check(g.legal_targets(seat, {"type": "play", "hand_id": _hand_compiled(g, seat, _compile_kw(unit))}) == [-1], "and is deployed without a target when there is none")

# --- #224 共享衍生卡 -----------------------------------------------------------

func _shared_tokens() -> void:
	var spec := _order_with("召集", [{"op": "summon", "row": "support", "token_id": "g", "amount": 1}, {"op": "create_card", "player": "owner", "token_id": "p", "amount": 1}])
	spec.cost = 0
	spec.tokens = [{"token_id": "g", "shared": {"id": "guerrilla", "version": 1}}, {"token_id": "p", "shared": {"id": "plan", "version": 1}}]
	var card := _compile_kw(spec)
	_check(card.definition.tokens[0].name == "游击队员" and card.source.tokens[1].name == "计划", "a shared token is filled in from the library (#224)")
	_check(Runtime.compile_card(card.source, _registry()).definition_hash == card.definition_hash, "the full copy compiles to the same card")
	var g := _game()
	var seat := _rich(g)
	_check(_play_compiled(g, seat, card).is_empty() and _units_named(g, "游击队员").size() == 1 and _hand_names(g, seat).has("计划"), "and works like any token")
	var changed: Dictionary = card.source.duplicate(true)
	changed.tokens[0].attack = 9
	_compile_kw(changed, false)
	spec.tokens[0].shared.version = 99
	_compile_kw(spec, false)
	for entry in Runtime.shared_tokens():
		var holder := _order_with("引用" + str(entry.id), [{"op": "create_card", "player": "owner", "token_id": "x", "amount": 1}])
		holder.tokens = [{"token_id": "x", "shared": {"id": entry.id, "version": entry.version}}]
		_compile_kw(holder)

# --- #209 异想体 ---------------------------------------------------------------

func _abnormality_deck() -> void:
	var spec := _soldier("异想", 1, 1)
	spec["rarity"] = "abnormality"
	spec["sin"] = "wrath"
	var card := _compile_kw(spec)
	var deck := _deck()
	deck[0] = card
	_check(DeckRulesClass.check_copies(deck).is_empty(), "one copy is allowed (#209)")
	deck[1] = card
	_check(not DeckRulesClass.check_copies(deck).is_empty(), "two are not")
	_check(DeckRulesClass.LIMITS.abnormality == 1 and DeckRulesClass.NAMES.abnormality == "异想体", "the rarity has a name and a limit")

const BEAST := {"token_id": "beast", "name": "出逃兽", "unit_class": "tank", "attack": 4, "health": 8, "keywords": [], "prefixes": ["异想体"], "rampage": {"action": "halve_health"}}

func _abn(kind := "unit", abilities: Array = [], token: Dictionary = BEAST, rest := "discard") -> Dictionary:
	var spec := _soldier("收容兽", 1, 6) if kind == "unit" else _base("收容" + kind, kind)
	if kind != "unit": spec.appearance.emblem = kind
	spec.cost = 0
	spec["rarity"] = "abnormality"
	spec["abnormality"] = {"breach_token": token.token_id, "return_on_leave": rest}
	spec.abilities = abilities
	spec.tokens = [token]
	return spec

func _count_down(to := "breach", start := 1) -> Dictionary:
	return {"op": "modify_player_counter", "player": "owner", "counter": "收容", "amount": -1, "initial": start, "at_zero": [{"effects": [{"op": "switch_form", "to": to}]}]}

func _unit_to_unit() -> void:
	var g := _game()
	var seat := _rich(g)
	var spec := _abn("unit", [_on("own_order_played", [_count_down("breach", 2)]), _on("on_leave", [GAIN]), _on("on_death", [GAIN])])
	var held := _place(g, seat, spec)
	var bystander := _place(g, seat, _soldier("旁观", 1, 3))
	var hp := _hq(g, seat)
	_check(_cast(g, seat, [GAIN]).is_empty() and not _units_named(g, "收容兽").is_empty(), "the counter goes down (#209)")
	_check(int(g.state.players[seat].named_counters["收容"].value) == 1, "to one")
	_cast(g, seat, [GAIN])
	var beasts := _units_named(g, "出逃兽")
	_check(beasts.size() == 1 and _units_named(g, "收容兽").is_empty(), "at zero the card changes shape")
	var beast: Dictionary = beasts[0]
	_check(beast.row == "front" and g.is_rampant(beast) and int(beast.owner) == seat, "it breaks out onto the front line, rampant")
	_check(bystander.hp == 3 and _hq(g, seat) == hp + 2, "the row it came from is left alone, and the old form neither leaves nor dies")
	_check(not _discard_names(g, seat).has("收容兽"), "nothing is discarded while it is out")
	_check(str(beast.card.definition.get("rarity", "")) == "abnormality", "the other form keeps the rarity")
	_check(g.view_for(1 - seat).units.size() == 2, "both players see it")
	_run_effect(g, _hit("all_units", 30), g._context(1 - seat, -1, _compile_kw(_order_with("清", [GAIN]))))
	_check(_discard_names(g, seat).count("收容兽") == 1 and not _discard_names(g, seat).has("出逃兽"), "once it dies the card rests as its contained form: %s" % [_discard_names(g, seat)])
	_check(int(g.state.players[seat].named_counters["收容"].value) == 2, "and the counter is restored")

func _unit_contained() -> void:
	var g := _game()
	var seat := _rich(g)
	var token := BEAST.merged({"abilities": [_on("after_attacked", [GAIN]), _on("own_order_played", [{"op": "switch_form", "to": "contain"}])]}, true)
	var held := _place(g, seat, _abn("unit", [_on("on_damaged", [{"op": "switch_form", "to": "breach", "keep_state": true}])], token, "contain"))
	_run_effect(g, _hit("all_friendly_units", 2), g._context(seat, -1, _compile_kw(_order_with("伤", [GAIN]))))
	var beast: Dictionary = _units_named(g, "出逃兽")[0]
	_check(int(beast.hp) == 6 and beast.row == "front", "keep_state carries the damage over: %d" % beast.hp)
	_cast(g, seat, [GAIN])
	var back := _units_named(g, "收容兽")
	_check(back.size() == 1 and back[0].row == "front" and not g.is_rampant(back[0]) and int(back[0].hp) == 6, "it is contained again where it stood, unharmed")
	_check(g.state.get("accidents", []).all(func(a): return not a.open), "the accident is closed")
	_check(not back[0].card.has("form_base"), "as the original card")
	_run_effect(g, _hit("all_friendly_units", 2), g._context(seat, -1, _compile_kw(_order_with("伤", [GAIN]))))
	_check(_units_named(g, "出逃兽").size() == 1, "and can break out again")
	g.state.players[seat].hand = []
	_run_effect(g, _hit("all_units", 30), g._context(1 - seat, -1, _compile_kw(_order_with("杀", [GAIN]))))
	_check(_hand_names(g, seat) == ["收容兽"] and not _discard_names(g, seat).has("收容兽"), "return_on_leave contain brings the card back to hand: %s" % [_hand_names(g, seat)])

func _breach_cancelled() -> void:
	var g := _game()
	var seat := _rich(g)
	var foe := 1 - seat
	var held := _place(g, seat, _abn("unit", [_on("own_order_played", [_count_down()])]))
	_place(g, foe, _soldier("异前", 1, 9).merged({"prefixes": ["异想体"]}, true), "front")
	for i in 3: _place(g, seat, _soldier("异后%d" % i, 1, 9).merged({"prefixes": ["异想体"]}, true))
	_cast(g, seat, [GAIN])
	var beast := _units_named(g, "出逃兽")
	_check(beast.size() == 1 and beast[0].row == "support" and g._count_row(seat, "support") == 4, "the place it leaves counts as room for itself")
	var h := _game()
	seat = _rich(h)
	foe = 1 - seat
	var front := _place(h, seat, _abn("unit", [_on("own_order_played", [_count_down()])]), "front")
	for i in 4: _place(h, seat, _soldier("异后%d" % i, 1, 9).merged({"prefixes": ["异想体"]}, true))
	for i in 4: _place(h, seat, _soldier("异前%d" % i, 1, 9).merged({"prefixes": ["异想体"]}, true), "front")
	_cast(h, seat, [GAIN])
	_check(_units_named(h, "出逃兽").size() == 1 and h._count_row(seat, "front") == 5, "even on a full board")
	var k := _game()
	seat = _rich(k)
	_place(k, 1 - seat, _soldier("异前", 1, 9).merged({"prefixes": ["异想体"]}, true), "front")
	for i in 4: _place(k, seat, _soldier("异后%d" % i, 1, 9).merged({"prefixes": ["异想体"]}, true))
	var field := _abn("field", [_on("own_turn_end", [_count_down()])])
	_check(_play_spec_kw(k, seat, field).is_empty(), "an abnormality field")
	k.apply_action(seat, {"type": "end_turn"})
	_check(k.state.field.card.definition.name == "收容field" and _units_named(k, "出逃兽").is_empty(), "without room it stays contained")
	_check(int(k.state.players[seat].named_counters["收容"].value) == 1, "and the counter starts over")

func _field_forms() -> void:
	var g := _game()
	var seat := _rich(g)
	_check(_play_spec_kw(g, seat, _abn("field", [_on("own_turn_end", [_count_down()])])).is_empty(), "an abnormality field is played")
	_pass(g)
	_check(g.state.field.is_empty() and _units_named(g, "出逃兽").size() == 1, "the field turns into a unit and is gone")
	_run_effect(g, {"op": "destroy", "target": "all_units"}, g._context(1 - seat, -1, _compile_kw(_order_with("清", [GAIN]))))
	_check(_discard_names(g, seat).has("收容field"), "and rests as the field card")
	# Unit into field, and back when it is replaced.
	var h := _game()
	seat = _rich(h)
	var token := {"token_id": "fog", "name": "雾境", "kind": "field", "unit_class": null, "cost": 0, "operation_cost": 0, "attack": 0, "health": 0, "keywords": [], "play_target": null, "abilities": [_on("on_play", [GAIN]), _on("own_card_drawn", [{"op": "switch_form", "to": "contain"}])]}
	var spec := _abn("unit", [_on("on_damaged", [{"op": "switch_form", "to": "breach"}])], token)
	_set_field(h, seat, [_on("own_turn_end", [GAIN])])
	_place(h, seat, spec)
	var hp := _hq(h, seat)
	_run_effect(h, _hit("all_units", 1), h._context(1 - seat, -1, _compile_kw(_order_with("伤", [GAIN]))))
	_check(h.state.field.card.definition.name == "雾境" and _units_named(h, "收容兽").is_empty(), "a unit becomes the field")
	_check(_discard_names(h, seat).has("测试场地") and _hq(h, seat) == hp + 1, "the old field is replaced and the new one takes effect")
	_cast(h, seat, [DRAW])
	_check(h.state.field.is_empty() and _units_named(h, "收容兽").size() == 1 and _units_named(h, "收容兽")[0].row == "support", "contained again, it returns to the support line")
	_run_effect(h, _hit("all_units", 1), h._context(1 - seat, -1, _compile_kw(_order_with("伤", [GAIN]))))
	_set_field(h, seat, [_on("own_turn_end", [GAIN])])
	_check(_discard_names(h, seat).count("收容兽") == 1 and not _discard_names(h, seat).has("雾境"), "a replaced breach field rests as the original card")

func _order_and_counter_forms() -> void:
	var g := _game()
	var seat := _rich(g)
	var foe := 1 - seat
	var victim := _place(g, foe, _soldier("受害", 1, 9))
	var alarm := {"token_id": "alarm", "name": "警报", "kind": "order", "unit_class": null, "cost": 0, "operation_cost": 0, "attack": 0, "health": 0, "keywords": [], "play_target": {"side": "enemy", "row": "any"}, "abilities": [_on("on_play", [_hit("chosen", 4)])]}
	g.state.players[seat].hand = []
	_check(_play_spec_kw(g, seat, _abn("order", [_on("on_play", [{"op": "switch_form", "to": "breach"}])], alarm, "contain")).is_empty(), "an order that turns into another")
	_check(int(victim.hp) == 5, "it resolves at once, at a chosen target: %d" % victim.hp)
	_check(_hand_names(g, seat) == ["收容order"] and _discard_names(g, seat).is_empty(), "and comes back contained: %s %s" % [_hand_names(g, seat), _discard_names(g, seat)])
	_run_effect(g, {"op": "destroy", "target": "all_units"}, g._context(seat, -1, _compile_kw(_order_with("清", [GAIN]))))
	g.state.players[seat].hand = []
	var kept: int = g.state.discard.size()
	_check(_play_spec_kw(g, seat, _abn("order", [_on("on_play", [{"op": "switch_form", "to": "breach"}])], alarm, "contain")).is_empty(), "played with no target for the other form")
	_check(_discard_names(g, seat).has("收容order") and g.state.discard.size() == kept + 1, "it just stays an order")
	# A unit that turns into a counter, waits one enemy turn and goes home.
	var trap := {"token_id": "trap", "name": "陷阱", "kind": "counter", "unit_class": null, "attack": 0, "health": 0, "cost": 0, "operation_cost": 0, "play_target": null, "keywords": [], "counter_trigger": "enemy_unit_deployed", "abilities": [_on("on_reveal", [_hit("trigger_unit", 3)])]}
	var spec := _abn("unit", [_on("own_order_played", [{"op": "switch_form", "to": "breach"}])], trap)
	_place(g, seat, spec)
	_cast(g, seat, [GAIN])
	_check(_armed(g, seat, "陷阱") and _units_named(g, "收容兽").is_empty(), "a unit arms itself as a counter")
	_check(g.view_for(foe).players[seat].counters.is_empty(), "hidden from the opponent")
	_pass(g)
	_pass(g)
	_check(_hand_names(g, seat).has("收容兽") and not _hand_names(g, seat).has("陷阱"), "unused, it returns to hand contained")
	_place(g, seat, spec)
	_cast(g, seat, [GAIN])
	_pass(g)
	_play_spec_kw(g, foe, _soldier("踩中", 1, 5))
	_check(int(_units_named(g, "踩中")[0].hp) == 2 and not _armed(g, seat, "陷阱"), "it triggers like any counter")
	_check(_discard_names(g, seat).count("收容兽") == 1 and not _discard_names(g, seat).has("陷阱"), "and rests as the original card")
	# A counter that breaks out when it is revealed.
	var h := _game()
	seat = _rich(h)
	var reveal := _abn("counter", [_on("on_reveal", [{"op": "switch_form", "to": "breach"}])])
	reveal["counter_trigger"] = "enemy_order_played"
	_check(_play_spec_kw(h, seat, reveal).is_empty(), "arm an abnormality counter")
	_pass(h)
	_cast(h, 1 - seat, [GAIN])
	_check(_units_named(h, "出逃兽").size() == 1 and int(_units_named(h, "出逃兽")[0].owner) == seat and _discard_names(h, seat).is_empty(), "a revealed counter breaks out as a unit")

func _forms_leave() -> void:
	var g := _game()
	var seat := _rich(g)
	var held := _place(g, seat, _abn("unit", [_on("on_damaged", [{"op": "switch_form", "to": "breach"}])]))
	g.state.players[seat].hand = []
	held.card["match_layers"] = []
	_run_effect(g, {"op": "modify_stats", "target": "all_friendly_units", "attack_delta": 2, "health_delta": 2, "duration": "match"}, g._context(seat, -1, _compile_kw(_order_with("强", [GAIN]))))
	_run_effect(g, _hit("all_units", 1), g._context(1 - seat, -1, _compile_kw(_order_with("伤", [GAIN]))))
	var beast: Dictionary = _units_named(g, "出逃兽")[0]
	_check(beast.attack == 6 and beast.max_hp == 10, "permanent growth goes with the card: %d/%d" % [beast.attack, beast.max_hp])
	_run_effect(g, {"op": "return_to_hand", "target": "all_units"}, g._context(1 - seat, -1, _compile_kw(_order_with("撤", [GAIN]))))
	_check(_hand_names(g, seat) == ["收容兽"] and g.state.players[seat].hand[0].card.get("match_layers", []).size() == 1, "returned to hand it is the contained card again")
	# A lethal hit kills the contained form before it can change.
	var h := _game()
	seat = _rich(h)
	_place(h, seat, _abn("unit", [_on("on_damaged", [{"op": "switch_form", "to": "breach"}])]))
	_run_effect(h, _hit("all_units", 30), h._context(1 - seat, -1, _compile_kw(_order_with("伤", [GAIN]))))
	_check(h.state.units.is_empty() and _discard_names(h, seat) == ["收容兽"], "a unit that died does not break out")

# --- 文字与校验 ----------------------------------------------------------------

func _rules_text_0207() -> void:
	var says := func(spec: Dictionary, parts: Array) -> void:
		var text := Runtime.rules_text(_compile_kw(spec))
		for part in parts: _check(text.contains(part), "rules text says %s: %s" % [part, text])
	says.call(_goal({}, 6), ["目标：己方开发后", "累计6次", "完成奖励（本局永久）", "抽1张牌"])
	says.call(_evolver([_product("a", 4)], 2), ["进化", "费用高2"])
	says.call(_order_with("队列", [{"op": "queue_counters", "amount": 3}]), ["至多3张反制", "持续反制队列"])
	says.call(_abn("unit", [_on("on_damaged", [{"op": "switch_form", "to": "breach"}])]), ["双形态", "出逃兽", "进入弃牌区", "切换为出逃形态"])
	says.call(_abn("unit", [], BEAST, "contain"), ["回到手牌"])

func _rejections_0207() -> void:
	var no := func(spec: Dictionary, extra := {}) -> void: _compile_kw(spec.merged(extra, true), false)
	no.call(_goal(), {"cost": 2})
	no.call(_goal(), {"rarity": "standard"})
	no.call(_goal({}, 100))
	no.call(_goal({"trigger": "on_play"}))
	no.call(_goal({"reward": []}))
	no.call(_goal({"reward": [_on("on_death", [GAIN])]}))
	no.call(_goal({"premise": {"test": "unit_state", "target": "chosen", "state": "damaged"}}))
	no.call(_evolver([]))
	no.call(_evolver([TREE]))
	no.call(_evolver([_product("a", 4)]), {"play_target": {"side": "enemy", "row": "any"}})
	no.call(_order_with("队列", [{"op": "queue_counters", "amount": 0}]))
	no.call(_soldier("普通", 1, 1, [], [_on("on_damaged", [{"op": "switch_form", "to": "breach"}])]))
	no.call(_abn(), {"rarity": "elite"})
	no.call(_abn(), {"abnormality": {"breach_token": "nobody"}})
	no.call(_abn("unit", [_on("on_death", [{"op": "switch_form", "to": "breach"}])]))
	no.call(_abn("unit", [_on("on_damaged", [{"op": "switch_form", "to": "contain"}])]))
	no.call(_abn("order", [_on("next_own_turn_start", [{"op": "switch_form", "to": "breach"}])]))
