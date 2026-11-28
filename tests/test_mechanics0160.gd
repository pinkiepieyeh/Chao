extends "res://tests/test_mechanics0150.gd"
## Run: godot --headless --path . --script tests/test_mechanics0160.gd
## Covers issues handled in 0.16.0: #175 #184.

func _initialize() -> void:
	_extrinsic_compile()
	_extrinsic_lifetimes()
	_extrinsic_keeps_the_rest()
	_extrinsic_capacity()
	_extrinsic_stacks()
	_extrinsic_match_layers()
	_higher_cost_compile()
	_higher_cost_draw()
	print("MECHANICS 0160: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _clear(g: RefCounted, seat: int, unit: Dictionary, extra := {}) -> void:
	var effect := {"op": "remove_extrinsic_stats", "target": "chosen"}
	effect.merge(extra, true)
	_run_effect(g, effect, g._context(seat, -1, _compile(_base("净化")), int(unit.uid)))

func _buff(g: RefCounted, seat: int, unit: Dictionary, attack: int, health: int, duration: String) -> void:
	_run_effect(g, {"op": "modify_stats", "target": "chosen", "attack_delta": attack, "health_delta": health, "duration": duration}, g._context(seat, -1, _compile(_base("强化")), int(unit.uid)))

func _extrinsic_compile() -> void:
	var spec := _order_with("剥离", [{"op": "remove_extrinsic_stats", "target": "chosen", "durations": ["battle", "end_of_turn"]}], {"side": "enemy", "row": "any"})
	var text := Runtime.rules_text(_compile_with(spec))
	_check(text.contains("失去在场期间、限时的属性增益（防御上限不变）"), "rules text names the lifetimes (#184): " + text)
	var reset := _order_with("还原", [{"op": "remove_extrinsic_stats", "target": "chosen", "keep_capacity": false, "clear_stacks": true}], {"side": "any", "row": "any"})
	text = Runtime.rules_text(_compile_with(reset))
	_check(text.contains("攻击力和防御力回到卡面值") and text.contains("并清除获得的层数"), "and the full reset: " + text)
	var mixed := _order_with("混合", [{"op": "remove_extrinsic_stats", "target": "chosen", "durations": ["all", "match"]}], {"side": "enemy", "row": "any"})
	_compile_with(mixed, false)
	var aura := _base("光环剥离")
	aura.abilities = [{"trigger": "while_active", "effects": [{"op": "remove_extrinsic_stats", "target": "all_enemy_units"}]}]
	_compile_with(aura, false)

func _extrinsic_lifetimes() -> void:
	var g := _game()
	var seat := _rich(g)
	var unit: Dictionary = g._new_unit(1 - seat, _unit_with("目标", "infantry", 2, 3))
	_buff(g, seat, unit, 2, 0, "battle")
	_buff(g, seat, unit, 1, 0, "end_of_turn")
	_buff(g, seat, unit, 3, 0, "match")
	_check(int(unit.attack) == 8, "three buffs stack to 8 attack")
	_clear(g, seat, unit, {"durations": ["battle"]})
	_check(int(unit.attack) == 6, "only the battle-long buff goes")
	_clear(g, seat, unit, {"durations": ["end_of_turn"]})
	_check(int(unit.attack) == 5, "then the timed one")
	_clear(g, seat, unit, {"durations": ["match"]})
	_check(int(unit.attack) == 2, "then the match-long one")
	_check(not unit.card.get("match_layers", []).any(func(entry): return entry.bucket == "modifiers"), "and its copy on the card is gone, so it does not come back")

func _extrinsic_keeps_the_rest() -> void:
	var g := _game()
	var seat := _rich(g)
	var unit: Dictionary = g._new_unit(1 - seat, _unit_with("守卫", "infantry", 2, 3, [_kw("core.guard", 2)]))
	_buff(g, seat, unit, 2, 2, "battle")
	_run_effect(g, {"op": "grant_keyword", "target": "chosen", "keyword_id": "core.ambush", "keyword_version": 1, "duration": "battle"}, g._context(seat, -1, _compile(_base("赋予")), int(unit.uid)))
	_clear(g, seat, unit)
	_check(int(unit.attack) == 2, "gained attack goes")
	_check(g._has_keyword(unit, "core.guard") and g._has_keyword(unit, "core.ambush"), "printed and granted keywords stay")
	# Auras are recomputed, not cleared.
	var g2 := _game()
	var seat2 := _rich(g2)
	var leader_spec := _base("指挥")
	leader_spec.abilities = [{"trigger": "while_active", "effects": [{"op": "modify_stats", "target": "all_other_friendly_units", "attack_delta": 1, "health_delta": 0, "duration": "battle"}]}]
	g2._new_unit(1 - seat2, _compile_with(leader_spec))
	var soldier: Dictionary = g2._new_unit(1 - seat2, _unit_with("士兵", "infantry", 2, 3))
	g2._recompute(soldier)
	_buff(g2, seat2, soldier, 2, 0, "battle")
	_clear(g2, seat2, soldier)
	_check(int(soldier.attack) == 3, "an aura still counts after clearing")

func _extrinsic_capacity() -> void:
	var g := _game()
	var seat := _rich(g)
	var unit: Dictionary = g._new_unit(1 - seat, _unit_with("厚甲", "infantry", 2, 3))
	_buff(g, seat, unit, 0, 4, "battle")
	_check(int(unit.max_hp) == 7 and int(unit.hp) == 7, "buffed to 7/7 defence")
	_clear(g, seat, unit)
	_check(int(unit.max_hp) == 7 and int(unit.hp) == 3, "keep_capacity: the maximum stays at 7, current defence returns to 3")
	_run_effect(g, {"op": "repair", "target": "chosen"}, g._context(1 - seat, -1, _compile(_base("修复")), int(unit.uid)))
	_check(int(unit.hp) == 7, "and repairs can fill the kept capacity")
	var g2 := _game()
	var seat2 := _rich(g2)
	var hurt: Dictionary = g2._new_unit(1 - seat2, _unit_with("负伤", "infantry", 2, 3))
	_buff(g2, seat2, hurt, 0, 4, "battle")
	_run_effect(g2, {"op": "damage", "target": "chosen", "amount": 5}, g2._context(seat2, -1, _compile(_base("炮击")), int(hurt.uid)))
	_check(int(hurt.hp) == 2, "7 defence less 5 damage is 2")
	_clear(g2, seat2, hurt, {"keep_capacity": false})
	_check(not g2._unit(int(hurt.uid)).is_empty() and int(hurt.max_hp) == 3 and int(hurt.hp) == 2, "a full reset keeps the lower current defence and does not kill")

func _extrinsic_stacks() -> void:
	var g := _game()
	var seat := _rich(g)
	var unit: Dictionary = g._new_unit(1 - seat, _unit_with("重装", "tank", 2, 3))
	# What _initialize_innate_rules applies from the printed card (heavy armor templates) carries the innate mark.
	var printed: Dictionary = g._context(1 - seat, int(unit.uid), unit.card)
	printed["innate"] = true
	_run_effect(g, {"op": "modify_stacks", "target": "self", "stack": "heavy_armor", "amount": 2, "duration": "battle"}, printed)
	_run_effect(g, {"op": "modify_stacks", "target": "chosen", "stack": "heavy_armor", "amount": 3, "duration": "battle"}, g._context(1 - seat, -1, _compile(_base("加装")), int(unit.uid)))
	_check(g.stack_count(unit, "heavy_armor") == 5, "2 printed and 3 gained heavy armor")
	_clear(g, seat, unit)
	_check(g.stack_count(unit, "heavy_armor") == 5, "stacks stay unless asked")
	_clear(g, seat, unit, {"clear_stacks": true})
	_check(g.stack_count(unit, "heavy_armor") == 2, "clear_stacks removes the gained ones, not the printed ones")

func _extrinsic_match_layers() -> void:
	# A match-long buff made before the unit came into play (cross-zone enhancement) is cleared too.
	var g := _game()
	var seat := _rich(g)
	var card := _unit_with("老兵", "infantry", 2, 3)
	card["match_layers"] = [{"bucket": "modifiers", "layer": {"modifier_id": 999, "source_card_id": "x", "source_uid": -1, "source_name": "强化", "expires_turn": -1, "attack_delta": 2, "health_delta": 0}}]
	var unit: Dictionary = g._new_unit(1 - seat, card)
	_check(int(unit.attack) == 4, "the saved layer applies on entry")
	_clear(g, seat, unit, {"durations": ["battle"]})
	_check(int(unit.attack) == 4, "it is match-long, so a battle clear leaves it")
	_clear(g, seat, unit, {"durations": ["match"]})
	_check(int(unit.attack) == 2 and unit.card.get("match_layers", []).is_empty(), "a match clear removes it from the unit and the card")

func _higher_cost_compile() -> void:
	var good := _order_with("好高骛远", [{"op": "choose_effect", "options": [
		{"label": "复制", "effects": [{"op": "transfer_card", "from": "opponent", "source": "hand", "destination": "hand", "mode": "copy", "selection": "chosen", "amount": 1, "hand_cost_delta": -1}]},
		{"label": "换牌", "effects": [{"op": "discard", "player": "owner", "amount": 1, "selection": "chosen"}, {"op": "transfer_card", "source": "deck", "destination": "hand", "mode": "move", "selection": "random", "amount": 1, "filter": {"cost_above_discarded": true}}]}]}])
	var text := Runtime.rules_text(_compile_with(good))
	_check(text.contains("费用高于所弃卡"), "rules text for the filter (#175): " + text)
	var loose := _order_with("无弃牌", [{"op": "transfer_card", "source": "deck", "destination": "hand", "mode": "move", "selection": "random", "amount": 1, "filter": {"cost_above_discarded": true}}])
	_compile_with(loose, false)
	var late := _order_with("后弃牌", [{"op": "transfer_card", "source": "deck", "destination": "hand", "mode": "move", "selection": "random", "amount": 1, "filter": {"cost_above_discarded": true}}, {"op": "discard", "player": "owner", "amount": 1}])
	_compile_with(late, false)

func _deck_card(name: String, cost: int) -> Dictionary:
	var spec := _base(name)
	spec.cost = cost
	return _compile_with(spec)

func _higher_cost_draw() -> void:
	var spec := _order_with("好高骛远", [{"op": "choose_effect", "options": [
		{"label": "换牌", "effects": [{"op": "discard", "player": "owner", "amount": 1}, {"op": "transfer_card", "source": "deck", "destination": "hand", "mode": "move", "selection": "random", "amount": 1, "filter": {"cost_above_discarded": true}}]},
		{"label": "加固", "effects": [{"op": "gain_hq_defense", "player": "owner", "amount": 1}]}]}])
	spec.cost = 1
	for attempt in 6:
		var g := _game(100 + attempt)
		var seat := _rich(g)
		g.state.players[seat].hand = [{"instance_id": "keep", "card": _deck_card("三费", 3)}]
		g.state.players[seat].deck = [_deck_card("一费", 1), _deck_card("三费同", 3), _deck_card("四费", 4), _deck_card("五费", 5)]
		_check(_play_spec(g, seat, spec).is_empty(), "play 好高骛远")
		var hand: Array = g.state.players[seat].hand
		_check(hand.size() == 1 and int(hand[0].card.definition.cost) > 3, "the card drawn costs more than the 3 discarded (seed %d)" % attempt)
	var g := _game()
	var seat := _rich(g)
	g.state.players[seat].hand = [{"instance_id": "keep", "card": _deck_card("五费", 5)}]
	g.state.players[seat].deck = [_deck_card("一费", 1), _deck_card("三费", 3)]
	_check(_play_spec(g, seat, spec).is_empty(), "play 好高骛远 again")
	_check(g.state.players[seat].hand.is_empty() and g.state.players[seat].deck.size() == 2, "nothing costs more: no card is drawn")
