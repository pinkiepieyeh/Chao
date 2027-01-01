extends "res://tests/test_mechanics0207.gd"
## Run: godot --headless --path . --script tests/test_mechanics0208.gd
## Covers issues handled in 0.20.8: #243 - #261 (docs/cards/MECHANICS_0208.md).

const FOE := {"side": "enemy", "row": "any"}
const ALLY := {"side": "ally", "row": "any"}
const HQ_LOSS := {"op": "damage", "target": "enemy_hq", "amount": 1}

func _initialize() -> void:
	_alpine_aura()
	_silenced_deploys()
	_stat_total()
	_transform_then_retreat()
	_repeat_target()
	_granted_premise()
	_unit_rank()
	_damage_cap()
	_match_rules()
	_hand_hears_headquarters()
	_external_attack_change()
	_two_target_fight()
	_targeted()
	_token_pools()
	_rules_text_0208()
	_rejections_0208()
	print("MECHANICS 0208: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _start(g: RefCounted, seat: int, spec: Dictionary, target := -1) -> String:
	var error: String = g.apply_action(seat, {"type": "play", "hand_id": _hand_compiled(g, seat, _compile_kw(spec)), "target_uid": target})
	_sync()
	return error

func _pick(g: RefCounted, uid: int) -> bool:
	if not g.state.has("pending_choice"): return false
	var choice: Dictionary = g.state.pending_choice
	var error: String = g.apply_action(int(choice.owner), {"type": "choose_target", "choice_id": choice.choice_id, "target_uid": uid})
	_sync()
	return error.is_empty()

func _hurt(target: String, amount: Variant) -> Dictionary:
	return {"op": "damage", "target": target, "amount": amount}

func _grown(g: RefCounted, name: String) -> Array:
	var unit: Dictionary = _units_named(g, name)[0]
	return [int(unit.attack), int(unit.hp)]

# --- #245 #251 #257 ----------------------------------------------------------

func _shaper() -> Dictionary:
	var spec := _soldier("地形重塑者", 2, 4, [{"id": "core.alpine", "version": 1, "params": {}}], [_on("while_active", [{"op": "grant_keyword", "target": "all_friendly_units", "unit_filter": {"unit_classes": ["infantry"]}, "keyword_id": "core.alpine", "keyword_version": 1, "duration": "battle"}])])
	spec.unit_class = "infantry"
	return spec

func _foot(name: String, attack := 1, health := 1) -> Dictionary:
	var spec := _soldier(name, attack, health)
	spec.unit_class = "infantry"
	return spec

func _alpine_aura() -> void:
	var g := _game()
	var seat := _rich(g)
	var before := _place(g, seat, _foot("先到"))
	_check(_play_spec_kw(g, seat, _shaper()).is_empty(), "the shaper is deployed (#245)")
	_sync()
	var shaper: Dictionary = _units_named(g, "地形重塑者")[0]
	_check([int(before.attack), int(before.hp)] == [1, 1], "units already on the field gain no retroactive bonus")
	_check(g._has_keyword(before, "core.alpine"), "but they are alpine now")
	_play_spec_kw(g, seat, _foot("后到"))
	_check(_grown(g, "后到") == [3, 3], "a later infantry counts both other alpine units: %s" % [_grown(g, "后到")])
	_play_spec_kw(g, seat, _soldier("战车", 1, 1))
	_check(_grown(g, "战车") == [1, 1] and not g._has_keyword(_units_named(g, "战车")[0], "core.alpine"), "a tank is left alone")
	g._effect({"op": "destroy", "target": "chosen"}, g._context(seat, -1, shaper.card, int(shaper.uid)))
	g._checkpoint()
	_check(not g._has_keyword(_units_named(g, "后到")[0], "core.alpine"), "the keyword ends with its source")
	_play_spec_kw(g, seat, _foot("末到"))
	_check(_grown(g, "末到") == [1, 1], "and new units enter without it")

# --- #256 --------------------------------------------------------------------

func _hush(player := "both") -> Dictionary:
	return _soldier("噤声的轰雷", 2, 4, [], [_on("while_active", [{"op": "suppress_deploy", "player": player}])])

func _silenced_deploys() -> void:
	for player in ["both", "owner", "opponent"]:
		for mine in [true, false]:
			var g := _game()
			var me := _rich(g)
			_place(g, me if mine else 1 - me, _hush(player))
			var silent: bool = player == "both" or (player == "owner") == mine
			var tag := "%s, mine %s" % [player, mine]
			var victim := _place(g, 1 - me, _soldier("靶", 1, 9))
			var shooter := _soldier("炮手", 1, 1, [], [_on("on_play", [_hurt("chosen", 2)]), _on("own_turn_end", [HQ_LOSS])])
			shooter.play_target = FOE
			var hand := _hand_compiled(g, me, _compile_kw(shooter))
			_check((g.legal_targets(me, {"type": "play", "hand_id": hand}) == [-1]) == silent, "no target is asked for a silenced deploy: " + tag)
			_check(g.apply_action(me, {"type": "play", "hand_id": hand, "target_uid": -1 if silent else int(victim.uid)}).is_empty(), "the unit still enters: " + tag)
			_sync()
			_check(int(victim.hp) == (9 if silent else 7), "its deploy effect: " + tag)
			var hp := int(g.state.players[1 - me].hp)
			_play_spec_kw(g, me, _order_with("火力", [HQ_LOSS]))
			_check(int(g.state.players[1 - me].hp) == hp - 1, "orders are untouched: " + tag)
			g.apply_action(me, {"type": "end_turn"})
			_check(int(g.state.players[1 - me].hp) == hp - 2, "other abilities are untouched: " + tag)
	var h := _game()
	var seat := _rich(h)
	var hush := _place(h, seat, _hush())
	hush["suppressed"] = true
	var hp := int(h.state.players[1 - seat].hp)
	_play_spec_kw(h, seat, _soldier("步哨", 1, 1, [], [_on("on_play", [HQ_LOSS])]))
	_check(int(h.state.players[1 - seat].hp) == hp - 1, "a suppressed source silences nobody")

# --- #254 --------------------------------------------------------------------

func _stat_total() -> void:
	var g := _game()
	var seat := _rich(g)
	var small := _place(g, 1 - seat, _soldier("小", 4, 4))
	var big := _place(g, 1 - seat, _soldier("大", 4, 5))
	var mine := _place(g, seat, _soldier("己", 1, 7))
	var at_most := {"stat_total": {"cmp": "lte", "value": 8}}
	var hand := _hand_compiled(g, seat, _compile_kw(_order_with("筛选", [_hurt("chosen", 1)], FOE.merged(at_most))))
	_check(g.legal_targets(seat, {"type": "play", "hand_id": hand}) == [int(small.uid)], "attack plus defence picks the target (#254)")
	big.hp = 4
	_check(g.legal_targets(seat, {"type": "play", "hand_id": hand}).size() == 2, "the current defence counts")
	big.hp = 5
	_play_spec_kw(g, seat, _order_with("清算", [{"op": "destroy", "target": "all_units", "unit_filter": at_most}]))
	_check(int(small.hp) == 0 and int(mine.hp) == 0 and int(big.hp) == 5, "the same filter works for an area")

func _transform_then_retreat() -> void:
	var g := _game()
	var seat := _rich(g)
	var foe := _place(g, 1 - seat, _soldier("强敌", 4, 6))
	var spec := _soldier("破胆的英灵", 6, 6, [], [_on("on_play", [{"op": "transform", "target": "chosen", "token_id": "rout", "inherit": "none"}, {"op": "retreat", "target": "chosen"}])])
	spec.play_target = FOE.merged({"stat_total": {"cmp": "lte", "value": 10}})
	spec.tokens = [{"token_id": "rout", "name": "溃军", "unit_class": "infantry", "attack": 1, "health": 1, "keywords": []}]
	g.state.players[1 - seat].hand = []
	_check(_play_spec_kw(g, seat, spec, int(foe.uid)).is_empty(), "transform and retreat (#254)")
	_check(_units_named(g, "强敌").is_empty() and _units_named(g, "溃军").is_empty(), "the new form is the one that retreats")
	_check(_hand_names(g, 1 - seat) == ["溃军"], "to its controller's hand: %s" % [_hand_names(g, 1 - seat)])

# --- #255 --------------------------------------------------------------------

func _reckoning(times: Variant = {"stat": "destroyed_count"}) -> Dictionary:
	return _order_with("终末清算", [{"op": "destroy", "target": "all_units", "unit_filter": {"stat_total": {"cmp": "lte", "value": 8}}}, {"op": "repeat_target", "times": times, "selector": FOE.merged({"include_hq": true}), "effects": [_hurt("chosen", 3)]}])

func _repeat_target() -> void:
	var g := _game()
	var seat := _rich(g)
	_place(g, 1 - seat, _soldier("甲", 2, 2))
	_place(g, seat, _soldier("乙", 2, 2))
	_place(g, seat, _soldier("丙", 2, 2))
	var wall := _place(g, 1 - seat, _soldier("墙", 4, 6))
	var hp := int(g.state.players[1 - seat].hp)
	_check(_start(g, seat, _reckoning()).is_empty(), "the reckoning starts (#255)")
	_check(g.state.has("pending_choice") and g.state.pending_choice.get("pass") == [1, 3], "three picks for three deaths: %s" % [g.state.get("pending_choice", {}).get("pass")])
	_check(_pick(g, int(wall.uid)) and int(wall.hp) == 3, "the first pick is hit at once")
	_check(_pick(g, int(wall.uid)) and int(wall.hp) == 0, "the second may pick it again")
	_check(g.state.has("pending_choice") and not int(wall.uid) in g.state.pending_choice.targets, "a unit that fell is no longer offered")
	_check(_pick(g, -101 - (1 - seat)) and not g.state.has("pending_choice"), "the headquarters may be picked last")
	_check(int(g.state.players[1 - seat].hp) == hp - 3, "and is hit once")
	var h := _game()
	var me := _rich(h)
	_place(h, 1 - me, _soldier("墙", 9, 9))
	_check(_start(h, me, _reckoning()).is_empty() and not h.state.has("pending_choice"), "nothing destroyed, nothing to pick")
	_check(_start(h, me, _order_with("连点", [{"op": "repeat_target", "times": 2, "selector": FOE, "effects": [_hurt("chosen", 1)]}])).is_empty() and h.state.has("pending_choice"), "a fixed number of passes")

# --- #253 --------------------------------------------------------------------

func _granted_premise() -> void:
	var ability := {"trigger": "after_move", "premise": {"test": "unit_state", "target": "self", "state": "in_front"}, "effects": [_hurt("enemy_hq", {"unit_stat": {"target": "self", "stat": "attack"}})]}
	var g := _game()
	var seat := _rich(g)
	var unit := _place(g, seat, _soldier("行者", 3, 4))
	_play_spec_kw(g, seat, _order_with("推上前线", [{"op": "grant_ability", "target": "chosen", "duration": "match", "ability": ability}], ALLY), int(unit.uid))
	unit = g._unit(int(unit.uid))
	g._effect({"op": "modify_stats", "target": "self", "attack_delta": 2, "health_delta": 0, "duration": "battle"}, g._context(seat, int(unit.uid), unit.card))
	var hp := int(g.state.players[1 - seat].hp)
	_check(g.apply_action(seat, {"type": "move", "uid": unit.uid}).is_empty(), "the unit advances (#253)")
	_check(int(g.state.players[1 - seat].hp) == hp - 5, "the granted ability reads the current attack: %d" % [hp - int(g.state.players[1 - seat].hp)])
	var h := _game()
	var me := _rich(h)
	h.state.players[me].hand = []
	_hand_compiled(h, me, _compile_kw(_soldier("新兵", 4, 4)))
	_play_spec_kw(h, me, _order_with("训练", [{"op": "modify_cards", "player": "owner", "zones": ["hand"], "filter": {"kind": "unit"}, "duration": "match", "grant_abilities": [{"trigger": "on_play", "premise": {"test": "compare", "left": {"stat": "friendly_unit_count"}, "cmp": "gte", "right": 2}, "effects": [HQ_LOSS]}]}]))
	hp = int(h.state.players[1 - me].hp)
	var hand: String = h.state.players[me].hand[0].instance_id
	h.apply_action(me, {"type": "play", "hand_id": hand, "target_uid": -1})
	_check(int(h.state.players[1 - me].hp) == hp, "a premise on an ability given to cards holds it back")

# --- #252 --------------------------------------------------------------------

func _unit_rank() -> void:
	var g := _game()
	var seat := _rich(g)
	var strong := _place(g, 1 - seat, _soldier("强", 5, 2))
	var weak := _place(g, 1 - seat, _soldier("弱", 1, 9))
	var ours := _place(g, seat, _soldier("己强", 5, 3))
	var met := func(unit: Dictionary, extra: Dictionary) -> bool:
		return g._premise_met({"test": "unit_rank", "target": "chosen", "stat": "attack", "rank": "highest"}.merged(extra, true), g._context(seat, -1, strong.card, int(unit.uid)), false)
	_check(met.call(strong, {}) and met.call(ours, {}) and not met.call(weak, {}), "a shared first place counts (#252)")
	_check(not met.call(strong, {"unique": true}), "unique excludes a tie")
	_check(met.call(strong, {"unique": true, "side": "enemy"}), "on its own side it stands alone")
	_check(not met.call(strong, {"side": "ally"}), "a unit of the other side never qualifies")
	_check(met.call(weak, {"rank": "lowest", "unique": true}) and met.call(weak, {"stat": "health"}) and met.call(strong, {"stat": "health", "rank": "lowest"}), "lowest and defence")
	var thrust := _order_with("单刀直入", [{"op": "pin", "target": "chosen", "turns": 1}], FOE)
	thrust.abilities.append(_on("on_play", [{"op": "destroy", "target": "chosen"}], {"premise": {"test": "unit_rank", "target": "chosen", "stat": "attack", "rank": "highest", "unique": true}}))
	_play_spec_kw(g, seat, thrust, int(strong.uid))
	_check(int(strong.hp) == 2, "tied: only pinned")
	ours.attack = 1
	g._effect({"op": "destroy", "target": "chosen"}, g._context(seat, -1, ours.card, int(ours.uid)))
	g._checkpoint()
	_play_spec_kw(g, seat, thrust, int(strong.uid))
	_check(int(strong.hp) == 0, "alone at the top: destroyed")
	_check(g._effect_value({"max_unit_stat": {"side": "any", "stat": "health"}}, g._context(seat, -1, weak.card)) == 9, "max_unit_stat reads the whole field")

# --- #250 --------------------------------------------------------------------

func _capper() -> Dictionary:
	return _soldier("限伤", 2, 20, [{"id": "core.guard", "version": 2, "params": {}}], [_on("while_active", [{"op": "cap_unit_damage", "player": "opponent", "max": "source_base_attack"}])])

func _damage_cap() -> void:
	var g := _game()
	var seat := _rich(g)
	var guard := _place(g, 1 - seat, _capper())
	var raider := _place(g, seat, _soldier("袭击者", 3, 20), "front")
	raider.born_turn = -5
	g._effect(_stat_self(4), g._context(seat, int(raider.uid), raider.card))
	_check(g.apply_action(seat, {"type": "attack", "uid": raider.uid, "target_uid": guard.uid}).is_empty(), "the raised unit attacks (#250)")
	_sync()
	_check(int(guard.hp) == 17, "combat damage stops at the printed attack: %d" % int(guard.hp))
	_check(int(raider.hp) == 18, "the cap's own side is free")
	var gunner := _soldier("炮手", 2, 2, [], [_on("on_play", [_hurt("chosen", 6)])])
	gunner.play_target = FOE
	_play_spec_kw(g, seat, gunner, int(guard.uid))
	_check(int(guard.hp) == 15, "an ability is capped too: %d" % int(guard.hp))
	_play_spec_kw(g, seat, _order_with("炮击", [_hurt("chosen", 6)], FOE), int(guard.uid))
	_check(int(guard.hp) == 9, "an order has no printed attack and is not: %d" % int(guard.hp))
	var hp := int(g.state.players[1 - seat].hp)
	_play_spec_kw(g, seat, _soldier("轰炸", 1, 1, [], [_on("on_play", [_hurt("enemy_hq", 5)])]))
	_check(int(g.state.players[1 - seat].hp) == hp - 1, "the headquarters is protected as well")
	_play_spec_kw(g, seat, _soldier("自爆", 2, 1, [], [_on("on_death", [_hurt("enemy_hq", 5)])]))
	var bomb: Dictionary = _units_named(g, "自爆")[0]
	_play_spec_kw(g, seat, _order_with("引爆", [{"op": "destroy", "target": "chosen"}], ALLY), int(bomb.uid))
	_check(int(g.state.players[1 - seat].hp) == hp - 3, "a fallen unit answers for its last words: %d" % [hp - int(g.state.players[1 - seat].hp)])

# --- #249 --------------------------------------------------------------------

func _interest() -> Dictionary:
	return _order_with("未来的利息", [{"op": "grant_hq_ability", "abilities": [_on("while_active", [{"op": "modify_play_cost", "cost_delta": -1, "filter": {"kind": "unit"}}]), _on("while_active", [{"op": "modify_operation_cost", "target": "all_friendly_units", "cost_delta": -1, "duration": "battle"}])]}])

func _match_rules() -> void:
	var g := _game()
	var seat := _rich(g)
	var pricey := _soldier("重装", 3, 3)
	pricey.cost = 5
	pricey.operation_cost = 3
	var old := _place(g, seat, pricey)
	var foe := _place(g, 1 - seat, pricey)
	_check(_play_spec_kw(g, seat, _interest()).is_empty(), "the order resolves (#249)")
	_check(g._operation_cost(g._unit(int(old.uid))) == 2 and g._operation_cost(g._unit(int(foe.uid))) == 3, "units on the field act for less, the enemy's do not")
	var later := _compile_kw(pricey)
	var price: int = g.play_cost(seat, later)
	_check(price == 4, "a unit drawn later costs less: %d" % price)
	_check(g._operation_cost(_place(g, seat, pricey)) == 2, "and a unit entering later acts for less")
	_check(g.play_cost(seat, _compile_kw(_order_with("令", [DRAW]))) == 1, "orders keep their price")
	_play_spec_kw(g, seat, _interest())
	_check(g.play_cost(seat, later) == 3 and g.state.players[seat].match_rules.size() == 2, "a second copy stacks")
	_check(g.view_for(1 - seat).players[seat].match_rules.size() == 2, "both players can see it")
	var saved: Variant = JSON.parse_string(JSON.stringify(g.state))
	_check(saved is Dictionary and saved.players[seat].match_rules.size() == 2, "it survives a saved match")
	var h := _game()
	var me := _rich(h)
	_play_spec_kw(h, me, _order_with("长线", [{"op": "grant_hq_ability", "abilities": [_on("own_order_played", [HQ_LOSS], {"limit": 1, "limit_scope": "turn"})]}]))
	var hp := int(h.state.players[1 - me].hp)
	_play_spec_kw(h, me, _order_with("一", [GAIN]))
	_play_spec_kw(h, me, _order_with("二", [GAIN]))
	_check(int(h.state.players[1 - me].hp) == hp - 1, "a listener with its own limit: %d" % [hp - int(h.state.players[1 - me].hp)])

# --- #248 --------------------------------------------------------------------

func _hand_hears_headquarters() -> void:
	var g := _game()
	var seat := _rich(g)
	var spec := _soldier("未来的残影", 6, 6, [], [_on("own_hq_damaged", [{"op": "modify_hand_cost", "selection": "self", "cost_delta": -2, "duration": "hand"}], {"zone": "hand"})])
	spec.cost = 7
	g.state.players[seat].hand = []
	_hand_compiled(g, seat, _compile_kw(spec))
	_hand_compiled(g, 1 - seat, _compile_kw(spec))
	var entry: Dictionary = g.state.players[seat].hand[0]
	_play_spec_kw(g, seat, _order_with("自损", [_hurt("own_hq", 1), _hurt("own_hq", 1)]))
	entry = g.state.players[seat].hand[0]
	_check(g.play_cost(seat, entry.card) == 3, "each wound of its own headquarters makes it cheaper (#248): %d" % g.play_cost(seat, entry.card))
	_check(g.play_cost(1 - seat, g.state.players[1 - seat].hand.back().card) == 7, "the other player's copy does not listen to it")
	_play_spec_kw(g, seat, _order_with("攻击", [HQ_LOSS]))
	_check(g.play_cost(seat, g.state.players[seat].hand[0].card) == 3, "nor does this one to the enemy headquarters")

# --- #246 --------------------------------------------------------------------

func _tank(source := "external") -> Dictionary:
	return _soldier("嗜血的战车", 1, 3, [], [_on("unit_attack_changed", [{"op": "modify_stats", "target": "self", "attack_delta": 2, "health_delta": 0, "duration": "end_of_turn"}], {"event_filter": {"side": "own", "row": "any", "direction": "up", "source": source}, "event_scope": "self"})])

func _external_attack_change() -> void:
	var g := _game()
	var seat := _rich(g)
	var tank := _place(g, seat, _tank())
	var twin := _place(g, seat, _tank())
	g._checkpoint()
	var boost := _order_with("鼓舞", [{"op": "modify_stats", "target": "chosen", "attack_delta": 1, "health_delta": 0, "duration": "battle"}], ALLY)
	_play_spec_kw(g, seat, boost, int(tank.uid))
	_check(int(tank.attack) == 4, "one outside boost, one answer (#246): %d" % int(tank.attack))
	_check(int(twin.attack) == 1, "only for the unit that changed: %d" % int(twin.attack))
	_play_spec_kw(g, seat, boost, int(tank.uid))
	_check(int(tank.attack) == 7, "again in the same turn: %d" % int(tank.attack))
	g._effect({"op": "modify_stats", "target": "self", "attack_delta": 1, "health_delta": 0, "duration": "battle"}, g._context(seat, int(twin.uid), twin.card))
	g._checkpoint()
	g._drain_deaths()
	_sync()
	_check(int(twin.attack) == 4, "a change outside any ability counts as external: %d" % int(twin.attack))
	g.apply_action(seat, {"type": "end_turn"})
	_sync()
	_check(int(tank.attack) == 3, "its own bonus lasts one turn: %d" % int(tank.attack))

# --- #244 --------------------------------------------------------------------

func _brawl() -> Dictionary:
	var spec := _order_with("战斗爽", [{"op": "fight", "source": "play_target", "target": "chosen"}], ALLY)
	spec.abilities[0]["target"] = FOE.merged({"timing": "trigger"})
	return spec

func _two_target_fight() -> void:
	var g := _game()
	var seat := _rich(g)
	var hand := _hand_compiled(g, seat, _compile_kw(_brawl()))
	var mine := _place(g, seat, _soldier("我方", 3, 5))
	_check(g.legal_targets(seat, {"type": "play", "hand_id": hand}).is_empty(), "without an enemy unit it cannot be played (#244)")
	_check(not g.apply_action(seat, {"type": "play", "hand_id": hand, "target_uid": mine.uid}).is_empty(), "and is refused")
	var near := _place(g, 1 - seat, _soldier("敌甲", 2, 4))
	var far := _place(g, 1 - seat, _soldier("敌乙", 1, 4))
	_check(g.legal_targets(seat, {"type": "play", "hand_id": hand}) == [int(mine.uid)], "the first pick is a friendly unit")
	_check(g.apply_action(seat, {"type": "play", "hand_id": hand, "target_uid": mine.uid}).is_empty(), "play it")
	_check(g.state.has("pending_choice") and g.state.pending_choice.targets.size() == 2, "the second pick is an enemy unit")
	_check(_pick(g, int(far.uid)), "pick the far one")
	_check([int(mine.hp), int(near.hp), int(far.hp)] == [4, 4, 1], "the two fight: %s" % [[mine.hp, near.hp, far.hp]])
	var h := _game()
	var me := _rich(h)
	_place(h, 1 - me, _soldier("敌", 1, 1))
	_check(h.legal_targets(me, {"type": "play", "hand_id": _hand_compiled(h, me, _compile_kw(_brawl()))}).is_empty(), "without a friendly unit neither")

# --- #243 --------------------------------------------------------------------

func _targeted() -> void:
	var g := _game()
	var seat := _rich(g)
	var foe := 1 - seat
	var victim := _place(g, foe, _soldier("靶", 1, 20))
	var guard := _place(g, foe, _soldier("守望", 1, 9, [], [_on("own_unit_targeted", [{"op": "modify_stats", "target": "trigger_unit", "attack_delta": 1, "health_delta": 0, "duration": "battle"}])]))
	var clerk := _place(g, foe, _soldier("书记", 1, 9, [], [_on("own_unit_targeted", [_stat_self(1)], {"premise": {"test": "event_card", "filter": {"kind": "order"}}})]))
	var hunter := _place(g, seat, _soldier("猎手", 1, 9, [], [_on("enemy_unit_targeted", [_stat_self(1)])]))
	var shot := _order_with("点射", [_hurt("chosen", {"unit_stat": {"target": "chosen", "stat": "attack"}})], FOE)
	_play_spec_kw(g, seat, shot, int(victim.uid))
	_check(int(victim.hp) == 18, "the answer comes before the effect (#243): %d" % int(victim.hp))
	_check([int(clerk.attack), int(hunter.attack)] == [2, 2], "both sides hear it once, with the source card: %s" % [[clerk.attack, hunter.attack]])
	_play_spec_kw(g, seat, _order_with("齐射", [_hurt("all_enemy_units", 1), _hurt("random_enemy_unit", 1)]))
	_check(int(hunter.attack) == 2, "areas and random picks choose nobody")
	_play_spec_kw(g, seat, _order_with("激励", [{"op": "modify_stats", "target": "chosen", "attack_delta": 0, "health_delta": 1, "duration": "battle"}], ALLY), int(hunter.uid))
	_check(int(hunter.attack) == 2 and int(clerk.attack) == 2, "nor does a side's own effect")
	var gunner := _soldier("炮手", 1, 1, [], [_on("on_play", [_hurt("chosen", 1)])])
	gunner.play_target = FOE
	_play_spec_kw(g, seat, gunner, int(victim.uid))
	_check(int(hunter.attack) == 3 and int(clerk.attack) == 2, "a unit's ability targets too, but it is no order")
	var volley := _order_with("多选", [{"op": "select_units", "side": "enemy", "min": 2, "max": 2}, _hurt("selected_units", 1)])
	_play_spec_kw(g, seat, volley)
	_check(int(hunter.attack) == 5, "one event for every unit picked: %d" % int(hunter.attack))
	_start(g, seat, _order_with("连点", [{"op": "repeat_target", "times": 2, "selector": FOE, "effects": [_hurt("chosen", 1)]}]))
	while _pick(g, int(victim.uid)): pass
	_check(int(hunter.attack) == 7, "and for every pass: %d" % int(hunter.attack))
	g.apply_action(seat, {"type": "attack", "uid": hunter.uid, "target_uid": victim.uid})
	_check(int(hunter.attack) == 7, "an attack is no target event")

	# An answer may take the unit away: the effect then has nothing to hit, and the order is still spent.
	var h := _game()
	var me := _rich(h)
	var ghost := _place(h, 1 - me, _soldier("幽灵", 1, 5, [], [_on("own_unit_targeted", [{"op": "return_to_hand", "target": "self"}], {"event_scope": "self"})]))
	_place(h, 1 - me, _soldier("旁人", 1, 5))
	_check(_play_spec_kw(h, me, _order_with("点射", [_hurt("chosen", 2), HQ_LOSS], FOE), int(ghost.uid)).is_empty(), "the order resolves")
	_check(h._unit(int(ghost.uid)).is_empty() and _hand_names(h, 1 - me).has("幽灵"), "the unit escaped before the hit")
	_check(int(_units_named(h, "旁人")[0].hp) == 5, "and nobody takes its place")
	# A headquarters or field listens as well, and two listeners cannot feed each other.
	var k := _game()
	var us := _rich(k)
	var ring := _soldier("互指", 1, 9, [], [_on("own_unit_targeted", [_hurt("chosen", 1)], {"target": FOE.merged({"timing": "trigger"})})])
	_place(k, us, ring)
	var other := _place(k, 1 - us, ring)
	_play_spec_kw(k, us, _order_with("点射", [_hurt("chosen", 1)], FOE), int(other.uid))
	_check(k._fault.is_empty() and k.state.winner == -1, "answers raise no further target events")
	_check(int(other.hp) == 8 and int(_units_named(k, "互指").filter(func(u): return u.owner == us)[0].hp) == 8, "one shot, one answer")

# --- #258 #259 #260 #261 -----------------------------------------------------

func _edict(index: int) -> Dictionary:
	return {"name": "厂令%d" % index, "kind": "order", "unit_class": null, "cost": 0, "operation_cost": 0, "attack": 0, "health": 0, "keywords": [], "play_target": null, "abilities": [_on("on_play", [GAIN])]}

func _pool_card(ids: Array) -> Dictionary:
	return {"name": "一号文件", "kind": "order", "unit_class": null, "cost": 0, "operation_cost": 0, "attack": 0, "health": 0, "keywords": [], "play_target": null, "abilities": [_on("on_play", [{"op": "develop", "source": "tokens", "token_ids": ids}])]}

func _token_pools() -> void:
	var ids: Array = range(12).map(func(i): return "edict%d" % i)
	var source := _soldier("办公室", 1, 1, [], [_on("on_play", [{"op": "create_card", "token_id": "file_one", "amount": 1, "player": "owner"}])])
	source.tokens = [_pool_card(ids).merged({"token_id": "file_one"})] + range(12).map(func(i): return _edict(i).merged({"token_id": "edict%d" % i}))
	_develops_from(source, "thirteen tokens on one card (#261)")
	# The pool is written once, in the shared library; a card names only the card it generates.
	var saved: Array = Runtime.shared_tokens().duplicate()
	var library: Array = Runtime.shared_tokens()
	for i in 12: library.append({"id": "edict%d" % i, "version": 1, "token": _edict(i)})
	library.append({"id": "file_one", "version": 1, "requires": ids.map(func(id): return {"id": id, "version": 1}), "token": _pool_card(ids)})
	source.tokens = [{"token_id": "file_one", "shared": {"id": "file_one", "version": 1}}]
	_develops_from(source, "one shared reference brings its pool (#258 #259 #260)")
	_check(source.tokens.size() == 1, "the author's card is not rewritten")
	library.assign(saved)
	_compile_kw(source, false)

func _develops_from(source: Dictionary, tag: String) -> void:
	var g := _game()
	var seat := _rich(g)
	g.state.players[seat].hand = []
	_check(_play_spec_kw(g, seat, source).is_empty() and _hand_names(g, seat) == ["一号文件"], tag + ": the card is generated")
	_check(g.apply_action(seat, {"type": "play", "hand_id": g.state.players[seat].hand[0].instance_id, "target_uid": -1}).is_empty(), tag + ": and played")
	_check(g.state.has("pending_choice") and g.state.pending_choice.options.size() == 3, tag + ": three of the pool are offered")
	if g.state.has("pending_choice"): g.apply_action(seat, {"type": "choose_card", "choice_id": g.state.pending_choice.choice_id, "option_index": 0})
	_check(_hand_names(g, seat).size() == 1 and _hand_names(g, seat)[0].begins_with("厂令"), tag + ": one is taken: %s" % [_hand_names(g, seat)])

# --- text and refusals -------------------------------------------------------

func _rules_text_0208() -> void:
	for pair in [
		[_hush(), "双方单位的部署效果不生效"], [_capper(), "敌方单位每次造成的伤害不超过其卡面攻击力"],
		[_interest(), "本局对局中，己方获得："], [_reckoning(), "每消灭一个单位，选择1个敌方单位或总部："],
		[_reckoning(), "攻击力与防御力之和不多于8的"], [_brawl(), "所选友方单位与所选敌方单位交战"], [_tank(), "（不计自身效果造成的变化）"],
		[_soldier("守望", 1, 1, [], [_on("own_unit_targeted", [DRAW])]), "友方单位被敌方效果指定为目标时"],
		[_order_with("令", [DRAW]).merged({"play_target": FOE, "abilities": [_on("on_play", [_hurt("chosen", 1)], {"premise": {"test": "unit_rank", "target": "chosen", "stat": "attack", "rank": "highest", "unique": true}})]}, true), "所选单位是场上唯一攻击力最高的单位"],
	]:
		var text: String = Runtime.rules_text(_compile_kw(pair[0]))
		_check(text.contains(pair[1]), "rule text says %s: %s" % [pair[1], text])

func _rejections_0208() -> void:
	var no := func(spec: Dictionary, extra := {}) -> void: _compile_kw(spec.merged(extra, true), false)
	no.call(_order_with("令", [{"op": "suppress_deploy", "player": "both"}]))
	no.call(_soldier("限", 1, 1, [], [_on("own_turn_start", [{"op": "cap_unit_damage", "player": "opponent", "max": "source_base_attack"}])]))
	no.call(_soldier("赋", 1, 1, [], [_on("on_play", _interest().abilities[0].effects)]))
	no.call(_order_with("套", [{"op": "grant_hq_ability", "abilities": [_on("own_turn_start", _interest().abilities[0].effects)]}]))
	no.call(_order_with("选", [{"op": "grant_hq_ability", "abilities": [_on("own_turn_start", [_hurt("chosen", 1)], {"target": FOE.merged({"timing": "trigger"})})]}]))
	no.call(_order_with("死", [{"op": "grant_hq_ability", "abilities": [_on("on_death", [GAIN])]}]))
	no.call(_order_with("空", [{"op": "repeat_target", "times": {"stat": "destroyed_count"}, "selector": FOE, "effects": [_hurt("chosen", 1)]}]))
	no.call(_order_with("无", [{"op": "repeat_target", "times": 2, "selector": FOE, "effects": [GAIN]}]))
	no.call(_brawl(), {"play_target": FOE})
	no.call(_brawl(), {"play_target": null})
	no.call(_order_with("单", [{"op": "fight", "source": "play_target", "target": "chosen"}], FOE))
	no.call(_order_with("排", [{"op": "destroy", "target": "chosen", "unit_filter": {"attack_rank": "highest"}}], FOE))
	no.call(_soldier("环", 1, 1, [], [_on("while_active", [{"op": "modify_stats", "target": "all_friendly_units", "attack_delta": 1, "health_delta": 0, "duration": "battle", "unit_filter": {"stat_total": {"cmp": "lte", "value": 3}}}])]))
	no.call(_soldier("手", 1, 1, [], [_on("own_hq_damaged", [GAIN], {"zone": "hand"})]))
