extends "res://tests/test_mechanics0160.gd"
## Run: godot --headless --path . --script tests/test_mechanics0180.gd
## Covers 0.18.0: prefixes, levels, player counters, breach (收容失效), rampant units and accidents.

const COUNTER := "逆卡巴拉"

func _initialize() -> void:
	_identity_compile()
	_counter_compile()
	_breach_compile()
	_prefix_filters()
	_counter_runtime()
	_breach_front()
	_breach_support_and_cancel()
	_breach_pool()
	_rampant_control()
	_rampage_actions()
	_accident_results()
	_abnormality_flow()
	_small_extensions()
	_light_seed()
	_foil_collection()
	print("MECHANICS 0180: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

# --- fixtures -----------------------------------------------------------------

func _employee(name: String, level := 3, attack := 2, health := 3) -> Dictionary:
	var spec := _base(name)
	spec.unit_class = "infantry"
	spec.attack = attack
	spec.health = health
	spec["prefixes"] = ["员工"]
	spec["level"] = level
	return spec

func _abnormality(name: String, extra := {}, attack := 3, health := 4) -> Dictionary:
	var spec := _base(name)
	spec.attack = attack
	spec.health = health
	spec["prefixes"] = ["异想体"]
	spec["level"] = 3
	spec["level_style"] = "risk"
	spec.merge(extra, true)
	return spec

func _countdown(at_zero: Array, amount := -1, initial := 3) -> Dictionary:
	var effect := {"op": "modify_player_counter", "player": "owner", "counter": COUNTER, "amount": amount, "initial": initial}
	if not at_zero.is_empty(): effect["at_zero"] = at_zero
	return effect

func _put(g: RefCounted, seat: int, spec: Dictionary, row := "support") -> Dictionary:
	var unit: Dictionary = g._new_unit(seat, _compile(spec))
	unit.born_turn = int(g.state.turn) - 1
	if row == "front":
		g._remove_from_line(unit)
		unit.row = "front"
		g._position_unit(unit)
	g._recompute(unit)
	return unit

func _clear_board(g: RefCounted) -> void:
	g.state.units = []
	for p in g.state.players: p["named_counters"] = {}

func _alive(g: RefCounted, unit: Dictionary) -> bool:
	return not g._unit(int(unit.uid)).is_empty()

func _rampant_units(g: RefCounted) -> Array:
	return g.state.units.filter(func(u): return bool(u.get("rampant", false)))

func _source(g: RefCounted, seat: int, spec: Dictionary) -> Dictionary:
	var body := spec.duplicate(true)
	if body.kind == "order" and body.abilities.is_empty(): body.abilities = [{"trigger": "on_play", "effects": [{"op": "draw", "player": "owner", "amount": 1}]}]
	return g._context(seat, -1, _compile(body))

# --- compile ------------------------------------------------------------------

func _identity_compile() -> void:
	var white := _abnormality("白夜", {"rampage": {"action": "halve_health"}})
	var card := _compile_with(white)
	_check(Runtime.level_label(card.definition) == "HE", "risk level 3 reads HE")
	_check(Runtime.level_label(_compile_with(_employee("员工甲", 5)).definition) == "V", "roman level 5 reads V")
	_check(Runtime.rules_text(card).contains("失控时：使范围内攻击力最高的单位当前防御减半"), "rampage rules text: " + Runtime.rules_text(card))
	var style := _base("只有样式")
	style["level_style"] = "risk"
	_compile_with(style, false)
	var order := _base("指令失控", "order")
	order.abilities = [{"trigger": "on_play", "effects": [{"op": "draw", "player": "owner", "amount": 1}]}]
	order["rampage"] = {"target": "lowest_health"}
	_compile_with(order, false)
	var bird := _abnormality("终末鸟", {"rampage": {"action": "strike_supports"}})
	_compile_with(bird, false)
	bird.rampage["amount"] = 2
	_compile_with(bird)
	var reward := _abnormality("惩戒鸟", {"rampage": {"reward_token": "ego"}})
	_compile_with(reward, false)
	reward.tokens = [{"token_id": "ego", "name": "E.G.O.：正义裁决者", "kind": "order", "cost": 2, "operation_cost": 0, "unit_class": null, "attack": 0, "health": 0, "keywords": [], "play_target": null, "abilities": [{"trigger": "on_play", "effects": [{"op": "draw", "player": "owner", "amount": 1}]}], "prefixes": ["E.G.O."]}]
	var text := Runtime.rules_text(_compile_with(reward))
	_check(text.contains("击杀方获得【E.G.O.：正义裁决者】"), "reward named in rules text: " + text)
	var spaced := _base("空格前缀")
	spaced["prefixes"] = [" 员工"]
	_compile_with(spaced, false)
	var many := _base("前缀过多")
	many["prefixes"] = ["一", "二", "三", "四"]
	_compile_with(many, false)

func _counter_compile() -> void:
	var spec := _abnormality("刑罚鸟", {"abilities": [{"trigger": "after_action", "effects": [_countdown([{"effects": [{"op": "breach", "pool": {"player": "owner", "filter": {"prefix": "异想体"}}}]}])]}]})
	var text := Runtime.rules_text(_compile_with(spec))
	_check(text.contains("己方「逆卡巴拉」计数器-1（初始3）") and text.contains("因此归零时") and text.contains("引发收容失效：从己方起始牌组随机召唤一个带「异想体」前缀的单位"), "counter rules text: " + text)
	var zero := _abnormality("零变化", {"abilities": [{"trigger": "after_action", "effects": [_countdown([], 0)]}]})
	_compile_with(zero, false)
	var nested := _abnormality("嵌套", {"abilities": [{"trigger": "after_action", "effects": [_countdown([{"effects": [_countdown([{"effects": [{"op": "draw", "player": "owner", "amount": 1}]}])]}])]}]})
	_compile_with(nested, false)
	var premise := _abnormality("赐福", {"abilities": [{"trigger": "after_action", "effects": [_countdown([{"premise": {"test": "compare", "left": {"stack_count": {"target": "self", "stack": "赐福"}}, "cmp": "gte", "right": 12}, "effects": [{"op": "draw", "player": "owner", "amount": 1}]}, {"effects": [{"op": "draw", "player": "owner", "amount": 2}]}])]}]})
	text = Runtime.rules_text(_compile_with(premise))
	_check(text.contains("若自身的赐福层数不少于12，") and text.contains("；否则"), "branches in rules text: " + text)
	var read := _base("读取计数")
	read.abilities = [{"trigger": "on_play", "premise": {"test": "compare", "left": {"player_counter": {"player": "owner", "counter": COUNTER}}, "cmp": "lte", "right": 1}, "effects": [{"op": "draw", "player": "owner", "amount": 1}]}]
	text = Runtime.rules_text(_compile_with(read))
	_check(text.contains("己方「逆卡巴拉」计数器不多于1"), "player_counter premise text: " + text)
	var set := _base("设定计数")
	set.abilities = [{"trigger": "on_play", "effects": [{"op": "set_player_counter", "player": "opponent", "counter": COUNTER, "amount": 1}]}]
	_check(Runtime.rules_text(_compile_with(set)).contains("敌方「逆卡巴拉」计数器设为1"), "set counter text")

func _breach_compile() -> void:
	var both := _base("两种", "order")
	both.abilities = [{"trigger": "on_play", "effects": [{"op": "breach", "token_id": "x", "pool": {"player": "owner", "filter": {"prefix": "异想体"}}}]}]
	both.tokens = [_token("x", "某物")]
	_compile_with(both, false)
	var none := _base("都不写", "order")
	none.abilities = [{"trigger": "on_play", "effects": [{"op": "breach"}]}]
	_compile_with(none, false)
	var order_token := _base("召唤指令", "order")
	order_token.tokens = [{"token_id": "o", "name": "某指令", "kind": "order", "cost": 1, "operation_cost": 0, "unit_class": null, "attack": 0, "health": 0, "keywords": [], "play_target": null, "abilities": [{"trigger": "on_play", "effects": [{"op": "draw", "player": "owner", "amount": 1}]}]}]
	order_token.abilities = [{"trigger": "on_play", "effects": [{"op": "breach", "token_id": "o"}]}]
	_compile_with(order_token, false)
	var then := _base("召唤后", "order")
	then.tokens = [_token("apoc", "终末鸟", 6, 8)]
	then.abilities = [{"trigger": "on_play", "effects": [{"op": "breach", "token_id": "apoc"}, {"op": "modify_stats", "target": "summoned", "attack_delta": 1, "health_delta": 0, "duration": "battle"}]}]
	var text := Runtime.rules_text(_compile_with(then))
	_check(text.contains("定向召唤【终末鸟】"), "breach token text: " + text)
	var bad := _base("先改后召", "order")
	bad.tokens = [_token("apoc", "终末鸟", 6, 8)]
	bad.abilities = [{"trigger": "on_play", "effects": [{"op": "modify_stats", "target": "summoned", "attack_delta": 1, "health_delta": 0, "duration": "battle"}, {"op": "breach", "token_id": "apoc"}]}]
	_compile_with(bad, false)
	var floor := _base("脑啡肽", "order")
	floor.abilities = [{"trigger": "on_play", "effects": [{"op": "modify_hand_cost", "selection": "chosen", "filter": {"prefix": "E.G.O."}, "cost_delta": -1, "min_cost": 1, "duration": "hand"}]}]
	text = Runtime.rules_text(_compile_with(floor))
	_check(text.contains("带「E.G.O.」前缀的") and text.contains("最低1"), "hand cost floor text: " + text)
	floor.abilities[0].effects[0].cost_delta = 1
	_compile_with(floor, false)

# --- runtime ------------------------------------------------------------------

func _prefix_filters() -> void:
	var g := _game()
	var seat := _rich(g)
	_clear_board(g)
	var worker := _put(g, 1-seat, _employee("员工乙", 2))
	var senior := _put(g, 1-seat, _employee("员工丙", 4))
	var other := _put(g, 1-seat, _base("路人"))
	_run_effect(g, {"op": "damage", "target": "all_enemy_units", "amount": 1, "unit_filter": {"prefix": "员工", "min_level": 3}}, _source(g, seat, _base("筛选")))
	_check(int(worker.damage_taken) == 0 and int(senior.damage_taken) == 1 and int(other.damage_taken) == 0, "unit_filter prefix + min_level hits only the senior employee")
	_run_effect(g, {"op": "damage", "target": "all_enemy_units", "amount": 1, "unit_filter": {"without_prefix": "员工"}}, _source(g, seat, _base("筛选")))
	_check(int(other.damage_taken) == 1 and int(worker.damage_taken) == 0, "without_prefix")
	var ego := _base("E.G.O.：试作", "order")
	ego["prefixes"] = ["E.G.O."]
	ego.play_target = {"side": "enemy", "row": "any", "prefix": "员工", "min_level": 3}
	ego.abilities = [{"trigger": "on_play", "effects": [{"op": "damage", "target": "chosen", "amount": 1}]}]
	var id := "egotest"
	g.state.players[seat].hand.append({"instance_id": id, "card": _compile_with(ego)})
	var targets: Array = g.legal_targets(seat, {"type": "play", "hand_id": id})
	_check(targets == [int(senior.uid)], "play_target prefix + min_level: %s" % str(targets))
	var count: int = g._premise_value({"count_units": {"side": "enemy", "prefix": "员工"}}, {"owner": seat, "uid": -1, "card": _compile(_base("计数"))})
	_check(count == 2, "count_units prefix counts employees")
	_check(g._unit_value({"unit_stat": {"target": "chosen", "stat": "level"}}, {"owner": seat, "uid": -1, "chosen": int(senior.uid), "card": {}}) == 4, "unit_stat level")
	_check(g._card_filter_matches(_compile(_order_with("E.G.O. 卡", [{"op": "draw", "player": "owner", "amount": 1}])).definition, {"prefix": "E.G.O."}) == false, "card without prefix does not match")
	var prefixed := _order_with("E.G.O. 卡", [{"op": "draw", "player": "owner", "amount": 1}])
	prefixed["prefixes"] = ["E.G.O."]
	_check(g._card_filter_matches(_compile(prefixed).definition, {"prefix": "E.G.O."}), "card filter prefix")

func _counter_runtime() -> void:
	var g := _game()
	var seat := _rich(g)
	_clear_board(g)
	var source := _source(g, seat, _base("计数源"))
	_run_effect(g, _countdown([]), source)
	_check(g.player_counter(seat, COUNTER) == 2, "first change starts at initial 3: %d" % g.player_counter(seat, COUNTER))
	_check(g.player_counter(1-seat, COUNTER) == 0, "the other player's counter is separate")
	_run_effect(g, _countdown([], -9), source)
	_check(g.player_counter(seat, COUNTER) == 0, "clamped at 0")
	_run_effect(g, {"op": "set_player_counter", "player": "owner", "counter": COUNTER, "amount": 1}, source)
	_check(g.player_counter(seat, COUNTER) == 1, "set")
	var hand_before: int = g.state.players[seat].hand.size()
	_run_effect(g, _countdown([{"premise": {"test": "compare", "left": {"stat": "friendly_hand_count"}, "cmp": "gt", "right": 99}, "effects": [{"op": "draw", "player": "owner", "amount": 3}]}, {"effects": [{"op": "draw", "player": "owner", "amount": 1}]}]), source)
	_check(g.state.players[seat].hand.size() == hand_before + 1, "the first branch whose premise holds runs once at zero")
	_run_effect(g, _countdown([{"effects": [{"op": "draw", "player": "owner", "amount": 1}]}]), source)
	_check(g.state.players[seat].hand.size() == hand_before + 1, "already 0: no second zero")
	var view: Dictionary = g.view_for(1-seat)
	_check(int(view.players[seat].named_counters[COUNTER].value) == 0, "counters are public in the opponent's view")
	# at_zero waits for the whole ability: the effect after the counter resolves first.
	_run_effect(g, {"op": "set_player_counter", "player": "owner", "counter": COUNTER, "amount": 1}, source)
	g._reset_budget()
	var entry := {"context": source.duplicate(true), "ability": {"trigger": "on_play", "effects": [_countdown([{"effects": [{"op": "gain_hq_defense", "player": "owner", "amount": 1}]}]), {"op": "gain_hq_defense", "player": "owner", "amount": 5}]}}
	var hp_before: int = int(g.state.players[seat].hp)
	g._run_ability(entry)
	_check(int(g.state.players[seat].hp) == hp_before + 5, "the zero branch has not run inside the ability")
	g._drain_deaths()
	_check(int(g.state.players[seat].hp) == hp_before + 6, "then it runs once the ability has resolved")

func _breach_front() -> void:
	var g := _game()
	var seat := _rich(g)
	_clear_board(g)
	var mine := _put(g, seat, _employee("己方前线员工"), "front")
	var spared := _put(g, seat, _abnormality("己方受控异想体"), "front")
	var back := _put(g, seat, _employee("己方后排员工"))
	var enemy_back := _put(g, 1-seat, _employee("敌方后排员工"))
	var spec := _base("开门", "order")
	spec.tokens = [_token("whitenight", "白夜", 4, 9)]
	spec.tokens[0]["prefixes"] = ["异想体"]
	_run_effect(g, _countdown([], -2), _source(g, seat, spec))
	var context: Dictionary = _source(g, seat, spec)
	_run_effect(g, _countdown([{"effects": [{"op": "breach", "token_id": "whitenight"}]}]), context)
	var rampant := _rampant_units(g)
	_check(rampant.size() == 1 and rampant[0].row == "front" and int(rampant[0].owner) == seat, "white night lands on the front, on the triggering side")
	_check(not _alive(g, mine) and _alive(g, spared) and _alive(g, back) and _alive(g, enemy_back), "front non-abnormalities cleared; abnormalities and support lines untouched")
	_check(g.player_counter(seat, COUNTER) == 0, "the counter stays at 0 during the accident")
	_check(g.state.accidents.size() == 1 and g.state.accidents[0].open, "an accident opens")

func _breach_support_and_cancel() -> void:
	var g := _game()
	var seat := _rich(g)
	_clear_board(g)
	_put(g, 1-seat, _abnormality("敌方异想体"), "front")
	var mine := _put(g, seat, _employee("己方后排员工"))
	var keeper := _put(g, seat, _abnormality("己方后排异想体"))
	var enemy_back := _put(g, 1-seat, _employee("敌方后排员工"))
	var spec := _base("开门", "order")
	spec.tokens = [_token("bird", "大鸟", 3, 6)]
	_run_effect(g, {"op": "breach", "token_id": "bird"}, _source(g, seat, spec))
	var rampant := _rampant_units(g)
	_check(rampant.size() == 1 and rampant[0].row == "support", "an opposing abnormality on the front sends the breach to the own support line")
	_check(not _alive(g, mine) and _alive(g, keeper) and _alive(g, enemy_back), "own support employees are cleared, own abnormality and the enemy support stay")
	# No room anywhere: four own abnormalities in support and an opposing one on the front.
	_clear_board(g)
	g.state.accidents = []
	_put(g, 1-seat, _abnormality("敌方异想体"), "front")
	for i in 4: _put(g, seat, _abnormality("后排异想体%d" % i))
	_run_effect(g, _countdown([], -2), _source(g, seat, spec))
	var hp_before: int = int(g.state.players[seat].hp)
	_run_effect(g, _countdown([{"effects": [{"op": "breach", "token_id": "bird"}, {"op": "gain_hq_defense", "player": "owner", "amount": 3}]}]), _source(g, seat, spec))
	_check(_rampant_units(g).is_empty(), "no landing: the summon is cancelled")
	_check(int(g.state.players[seat].hp) == hp_before, "effects after a cancelled breach do not resolve")
	_check(g.player_counter(seat, COUNTER) == 3, "and the counter returns to its initial value: %d" % g.player_counter(seat, COUNTER))
	# Shelter keeps a unit through the clear; a sheltered enemy left on the front cancels a front landing.
	_clear_board(g)
	var sheltered := _put(g, 1-seat, _base("庇护者"), "front")
	g._custom_stack(sheltered, {"op": "set_stacks", "target": "self", "stack": "庇护", "amount": 1, "duration": "battle"}, g._context(1-seat, sheltered.uid, sheltered.card))
	_run_effect(g, {"op": "breach", "token_id": "bird"}, _source(g, seat, spec))
	_check(_alive(g, sheltered) and _rampant_units(g).is_empty(), "shelter survives the clear and the front landing is cancelled")

func _breach_pool() -> void:
	var g := EngineClass.new()
	var deck: Array = []
	for i in 10:
		var spec := _abnormality("异想体%d" % i) if i < 2 else _base("普通%d" % i)
		if i == 2:
			spec = _order_with("光之种", [{"op": "draw", "player": "owner", "amount": 1}])
			spec["prefixes"] = ["光之种"]
		var card := _compile(spec)
		for j in 4: deck.append(card)
	_check(g.setup(deck, deck, 7).is_empty(), "setup with abnormalities")
	var seat := _rich(g)
	_clear_board(g)
	_run_effect(g, {"op": "breach", "pool": {"player": "owner", "filter": {"prefix": "异想体"}}}, _source(g, seat, _base("随机开门")))
	var rampant := _rampant_units(g)
	_check(rampant.size() == 1 and str(rampant[0].card.definition.name).begins_with("异想体"), "pool breach summons a prefixed unit from the starting deck")
	var none := EngineClass.new()
	var plain := _deck()
	none.setup(plain, plain, 7)
	var s2 := _rich(none)
	_clear_board(none)
	_run_effect(none, {"op": "breach", "pool": {"player": "both", "filter": {"prefix": "异想体"}}}, _source(none, s2, _base("随机开门")))
	_check(_rampant_units(none).is_empty(), "an empty pool summons nothing")

func _rampant_control() -> void:
	var g := _game()
	var seat := _rich(g)
	_clear_board(g)
	var spec := _base("开门", "order")
	spec.tokens = [_token("bird", "大鸟", 3, 6)]
	var artillery_spec := _employee("己方炮手")
	artillery_spec.unit_class = "artillery"
	var artillery := _put(g, seat, artillery_spec)
	_run_effect(g, {"op": "breach", "token_id": "bird"}, _source(g, seat, spec))
	var bird: Dictionary = _rampant_units(g)[0]
	bird.born_turn = int(g.state.turn) - 1
	_check(g.legal_targets(seat, {"type": "attack", "uid": int(bird.uid)}).is_empty(), "the owner cannot attack with a rampant unit")
	_check(not g.can_move(int(bird.uid)), "nor move it")
	_check(int(bird.uid) in g.legal_targets(seat, {"type": "attack", "uid": int(artillery.uid)}), "the owner's artillery may attack its own rampant unit")
	var ai: Dictionary = g.ai_action(seat)
	_check(int(ai.get("uid", -1)) != int(bird.uid), "the AI never orders a rampant unit: %s" % str(ai))
	var guard := _base("守卫")
	guard.keywords = [{"id": "core.guard", "version": 1, "params": {}}]
	_put(g, seat, guard, "front")
	_check(int(bird.uid) in g.legal_targets(seat, {"type": "attack", "uid": int(artillery.uid)}), "own guard does not shield the rampant unit")

func _rampage_actions() -> void:
	# Default: attack the highest attack unit in range; both supports from the front.
	var g := _game()
	var seat := _rich(g)
	_clear_board(g)
	var spec := _base("开门", "order")
	spec.tokens = [_token("bird", "大鸟", 3, 20)]
	_run_effect(g, {"op": "breach", "token_id": "bird"}, _source(g, seat, spec))
	var bird: Dictionary = _rampant_units(g)[0]
	var weak := _put(g, 1-seat, _employee("敌方弱兵", 1, 1, 5))
	var strong := _put(g, seat, _employee("己方强兵", 1, 5, 9))
	g._rampage_phase()
	_check(int(strong.damage_taken) == 3 and int(weak.damage_taken) == 0, "attacks the highest attack unit, even on its own side")
	_check(int(bird.damage_taken) == 5, "and takes retaliation")
	# lowest_health picks the weakest.
	bird.card.definition["rampage"] = {"target": "lowest_health"}
	g._rampage_phase()
	_check(int(weak.damage_taken) == 3, "lowest_health picks the lowest current defense")
	# halve_health: 9 → 5 (ceil), never below 1, no retaliation.
	_clear_board(g)
	spec.tokens = [_token("white", "白夜", 4, 9)]
	spec.tokens[0]["rampage"] = {"action": "halve_health"}
	_run_effect(g, {"op": "breach", "token_id": "white"}, _source(g, seat, spec))
	var white: Dictionary = _rampant_units(g)[0]
	var target := _put(g, 1-seat, _employee("目标", 1, 7, 9))
	g._rampage_phase()
	_check(int(target.hp) == 5 and int(white.damage_taken) == 0, "white night halves 9 to 5 without combat: %d" % int(target.hp))
	g._rampage_phase(); g._rampage_phase(); g._rampage_phase()
	_check(int(target.hp) == 1 and _alive(g, target), "and never below 1")
	# strike_supports from the front: the highest attack unit of each support line.
	_clear_board(g)
	spec.tokens = [_token("apoc", "终末鸟", 6, 20)]
	spec.tokens[0]["rampage"] = {"action": "strike_supports", "amount": 2}
	_run_effect(g, {"op": "breach", "token_id": "apoc"}, _source(g, seat, spec))
	var a1 := _put(g, seat, _employee("己方后排高攻", 1, 4, 5))
	var a2 := _put(g, seat, _employee("己方后排低攻", 1, 1, 5))
	var b1 := _put(g, 1-seat, _employee("敌方后排高攻", 1, 3, 5))
	g._rampage_phase()
	_check(int(a1.damage_taken) == 2 and int(a2.damage_taken) == 0 and int(b1.damage_taken) == 2, "apocalypse bird strikes the top attacker of both support lines")
	# Advance: a rampant unit in support moves to an empty front, then acts.
	_clear_board(g)
	_put(g, 1-seat, _abnormality("敌方前线异想体"), "front")
	spec.tokens = [_token("bird", "大鸟", 3, 20)]
	_run_effect(g, {"op": "breach", "token_id": "bird"}, _source(g, seat, spec))
	var stuck: Dictionary = _rampant_units(g)[0]
	_check(stuck.row == "support", "landed in support")
	g._rampage_phase()
	_check(stuck.row == "support", "cannot advance onto an enemy-held front")
	for u in g.state.units.duplicate():
		if int(u.owner) != seat: g.state.units.erase(u)
	g._rampage_phase()
	_check(stuck.row == "front", "advances once the front is free")
	# Turn end runs the phase for both players' turns.
	_clear_board(g)
	_run_effect(g, {"op": "breach", "token_id": "bird"}, _source(g, seat, spec))
	var victim := _put(g, 1-seat, _employee("敌方", 1, 2, 20))
	_turn(g)
	_check(int(g._unit(int(victim.uid)).damage_taken) == 3, "acts at the end of the turn it appeared")
	_turn(g)
	_check(int(g._unit(int(victim.uid)).damage_taken) == 6, "and again at the end of the opponent's turn")

func _accident_results() -> void:
	var g := _game()
	var seat := _rich(g)
	_clear_board(g)
	var spec := _base("开门", "order")
	spec.tokens = [_token("bird", "惩戒鸟", 1, 2), {"token_id": "ego", "name": "E.G.O.：正义", "kind": "order", "cost": 2, "operation_cost": 0, "unit_class": null, "attack": 0, "health": 0, "keywords": [], "play_target": null, "abilities": [{"trigger": "on_play", "effects": [{"op": "draw", "player": "owner", "amount": 1}]}]}]
	spec.tokens[0]["rampage"] = {"reward_token": "ego"}
	_put(g, seat, _employee("己方员工", 1, 1, 9))
	_run_effect(g, _countdown([], -2), _source(g, seat, spec))
	_run_effect(g, _countdown([{"effects": [{"op": "breach", "token_id": "bird"}]}]), _source(g, seat, spec))
	var bird: Dictionary = _rampant_units(g)[0]
	var hand_before: int = g.state.players[1-seat].hand.size()
	_run_effect(g, {"op": "damage", "target": "chosen", "amount": 5}, g._context(1-seat, -1, _compile(_base("镇压")), int(bird.uid)))
	_check(not _alive(g, bird), "suppressed")
	_check(g.state.players[1-seat].hand.size() == hand_before + 1 and g.state.players[1-seat].hand.back().card.definition.name == "E.G.O.：正义", "the killer (opponent) receives the E.G.O.")
	_check(g.player_counter(seat, "事故成果") == 1, "the triggering side still records the accident result")
	_check(g.player_counter(seat, COUNTER) == 3, "and its counter returns to 3")
	_check(not g.state.accidents[0].open, "the accident closes")
	# Wipe: the accident destroys the triggering side's last unit.
	_clear_board(g)
	g.state.accidents = []
	var last := _put(g, seat, _employee("最后的员工", 1, 1, 1), "front")
	spec.tokens[0].attack = 1
	_run_effect(g, {"op": "breach", "token_id": "bird"}, _source(g, seat, spec))
	_check(not _alive(g, last), "the clear destroyed the last unit")
	_check(g.player_counter(seat, "事故成果") == 1 and g.state.accidents[0].open, "a wipe records the result while the accident stays open")
	var listener := _employee("记录员")
	listener.abilities = [{"trigger": "own_accident_resolved", "effects": [{"op": "gain_hq_defense", "player": "owner", "amount": 2}]}]
	_compile_with(listener)

func _abnormality_flow() -> void:
	# A controlled abnormality spends the counter on its own attacks; the third opens the door.
	var g := _game()
	var seat := _rich(g)
	_clear_board(g)
	var spec := _abnormality("受控异想体", {"abilities": [{"trigger": "after_action", "effects": [_countdown([{"effects": [{"op": "breach", "token_id": "out"}]}])]}]})
	spec.unit_class = "artillery"
	spec.tokens = [_token("out", "失控的它", 2, 5)]
	var unit := _put(g, seat, spec)
	_run_effect(g, {"op": "set_attack_limit", "target": "chosen", "attacks": 4, "duration": "battle"}, g._context(seat, -1, _compile(_base("奋战")), int(unit.uid)))
	var dummy := _put(g, 1-seat, _base("靶子"))
	dummy.card.definition.health = 30
	g._recompute(dummy)
	for i in 3:
		g.state.players[seat].credits = 12
		var error: String = g.apply_action(seat, {"type": "attack", "uid": int(unit.uid), "target_uid": int(dummy.uid)})
		_check(error.is_empty(), "attack %d: %s" % [i, error])
	_check(g.player_counter(seat, COUNTER) == 0 and _rampant_units(g).size() == 1, "three actions empty the counter and the breach summons after the attack resolved")

func _small_extensions() -> void:
	var g := _game()
	var seat := _rich(g)
	_clear_board(g)
	var worker := _put(g, seat, _employee("员工丁", 3, 2, 6))
	worker.damage_taken = 2
	worker.attacks_used = 1
	g._recompute(worker)
	var ego := _base("E.G.O.：变身", "order")
	ego.tokens = [_token("form", "装备 E.G.O. 的员工", 5, 8)]
	ego.play_target = {"side": "ally", "row": "any", "prefix": "员工"}
	ego.abilities = [{"trigger": "on_play", "effects": [{"op": "transform", "target": "chosen", "token_id": "form", "inherit": "none", "keep_state": true}]}]
	var card := _compile_with(ego)
	_check(Runtime.rules_text(card).contains("保留已受伤害和本回合行动"), "keep_state text")
	_run_effect(g, ego.abilities[0].effects[0], g._context(seat, -1, card, int(worker.uid)))
	var formed: Array = g.state.units.filter(func(u): return u.card.definition.name == "装备 E.G.O. 的员工")
	_check(formed.size() == 1 and int(formed[0].damage_taken) == 2 and int(formed[0].attacks_used) == 1 and int(formed[0].hp) == 6, "transform keeps damage and used attacks")
	# healed_units counts only units that actually regained defense.
	_clear_board(g)
	var hurt := _put(g, seat, _base("伤员"))
	hurt.damage_taken = 2
	g._recompute(hurt)
	_put(g, 1-seat, _base("满血"))
	var plague := _base("疫医")
	var context: Dictionary = g._context(seat, -1, _compile(plague))
	g._reset_budget()
	g._effect({"op": "heal", "target": "all_units", "amount": 1}, context)
	_check(int(context.get("healed_units", 0)) == 1, "healed_units counts the one unit healed")
	_check(g._effect_value({"stat": "healed_units"}, context) == 1, "and reads as a value")
	# min_cost: a reduction never takes a card below its floor, and never raises a cheaper card.
	var three := _compile(_order_with("三费", [{"op": "draw", "player": "owner", "amount": 1}]))
	three.definition.cost = 2
	g._add_hand_cost(three, {"cost_delta": -3, "min_cost": 1, "duration": "hand"}, context)
	_check(g.play_cost(seat, three) == 1, "2 - 3 floors at 1")
	var zero := _compile(_order_with("零费", [{"op": "draw", "player": "owner", "amount": 1}]))
	zero.definition.cost = 0
	g._add_hand_cost(zero, {"cost_delta": -1, "min_cost": 1, "duration": "hand"}, context)
	_check(g.play_cost(seat, zero) == 0, "a 0-cost card stays 0")

func _seed_deck(with_seed: bool, with_abnormality: bool) -> Array:
	var deck: Array = []
	for i in 10:
		var spec := _base("普通%d" % i)
		if i == 0 and with_abnormality: spec = _abnormality("异想体甲")
		if i == 1 and with_seed:
			spec = _order_with("光之种", [{"op": "draw", "player": "owner", "amount": 1}])
			spec["prefixes"] = ["光之种"]
		var card := _compile(spec)
		for j in 4: deck.append(card)
	return deck

func _light_seed() -> void:
	var without := _seed_deck(false, true)
	_check(DeckRules.light_seed_error(without).contains("光之种"), "an abnormality needs a 光之种 card")
	_check(DeckRules.check_copies(without).contains("光之种"), "complete decks are checked by check_copies")
	_check(DeckRules.check_copies(without.slice(0, 39)).is_empty(), "partial decks are not blocked while building")
	_check(DeckRules.light_seed_error(_seed_deck(true, true)).is_empty(), "carrying 光之种 allows abnormalities")
	_check(DeckRules.light_seed_error(_seed_deck(false, false)).is_empty(), "decks without abnormalities need nothing")
	var g := EngineClass.new()
	_check(not g.setup(without, without, 3).is_empty(), "the engine refuses a deck with abnormalities and no 光之种")
	var seeded := _seed_deck(true, true)
	var plain := _seed_deck(false, false)
	var h := EngineClass.new()
	_check(h.setup(seeded, plain, 3).is_empty(), "setup with a 光之种 deck")
	_check(h.player_counter(0, COUNTER) == 3 and bool(h.state.players[0].get("light_seed", false)), "carrying 光之种 starts 逆卡巴拉 at 3")
	_check(h.state.players[1].get("named_counters", {}).is_empty(), "the other player has no counter")
	_check(h.view_for(1).players[0].named_counters[COUNTER].value == 3, "and the opponent can see it")

func _foil_collection() -> void:
	FoilCollection.reset_for_tests()
	var elite := _base("精英卡"); elite["rarity"] = "elite"
	var special := _base("特殊卡"); special["rarity"] = "special"
	var limited := _base("限定卡"); limited["rarity"] = "limited"
	var common := _base("普通卡")
	_check(FoilCollection.finish_by_rarity(elite, 0.9) == FoilCollection.PRISMATIC and FoilCollection.finish_by_rarity(special, 0.9) == FoilCollection.HOLO and FoilCollection.finish_by_rarity(limited, 0.9) == FoilCollection.SHIMMER, "finish follows rarity")
	_check(FoilCollection.finish_by_rarity(common, 0.1) == FoilCollection.SHINE and FoilCollection.finish_by_rarity(common, 0.5) == FoilCollection.NONE, "commons shine 15% of the time")
	_check(FoilCollection.record(common, FoilCollection.NONE) == "new", "first copy is new")
	_check(FoilCollection.record(common, FoilCollection.SHINE) == "upgrade", "a better finish upgrades")
	_check(FoilCollection.record(common, FoilCollection.NONE) == "", "a worse one keeps the best")
	_check(FoilCollection.finish_for(common) == FoilCollection.SHINE and FoilCollection.count_for(common) == 3, "best finish and count are kept")
	var hq := _base("总部", "hq")
	var token := _base("衍生"); token["deck_building"] = "generated_only"
	var records: Array = []
	for d in [common, limited, special, elite, hq, token, common]: records.append({"definition": d})
	var groups := FoilCollection.pool(records)
	_check(groups.standard.size() == 1 and groups.limited.size() == 1 and groups.special.size() == 1 and groups.elite.size() == 1, "pool skips HQs, generated-only cards and duplicates")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var counts := {"standard": 0, "limited": 0, "special": 0, "elite": 0}
	for i in 400:
		var pack := FoilCollection.open_pack(groups, rng)
		_check(pack.size() == 5, "a pack has five cards") if i == 0 else null
		if DeckRules.rarity(pack[4].definition) == "standard": counts["last_standard"] = int(counts.get("last_standard", 0)) + 1
		for record in pack: counts[DeckRules.rarity(record.definition)] += 1
	_check(int(counts.get("last_standard", 0)) == 0, "the last slot is never 普通")
	_check(counts.standard > counts.limited and counts.limited > counts.special and counts.special > counts.elite and counts.elite > 0, "rarer cards come less often: %s" % str(counts))
	var face := preload("res://scripts/ui/card_face.gd").new()
	face.spec = common
	_check(face.foil_finish() == FoilCollection.SHINE, "card faces show the collected finish")
	face.enemy = true
	_check(face.foil_finish() == 0, "enemy cards stay plain")
	face.foil_override = FoilCollection.HOLO
	_check(face.foil_finish() == FoilCollection.HOLO, "an override wins (pack reveal)")
	face.free()
	FoilCollection.reset_for_tests()
