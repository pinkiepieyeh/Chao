# 0.20.2 新增机制

本页对应 GitHub issue #185 #186 #187 #188 #189 #193。旧版本客户端不认识这些写法，使用它们的卡需要 0.20.2 及以上版本。

## 指令交换两个单位的位置（#188）

`select_units` 先选恰好 2 个单位，再用 `swap_position` 的新写法让它们互换位置。指令不需要场上的来源单位。

```json
{"op":"select_units","side":"any","min":2,"max":2,"same_controller":true},
{"op":"swap_position","target":"selected_units","with":"each_other"}
```

- `with: "each_other"` 必须配 `target: "selected_units"`，反过来也一样；`with: "self"`（自身与目标换位）照旧。
- 同一效果组里，前面要有一个 `select_units`，`min` 和 `max` 都是 2。
- 两个单位必须属于同一方：`side` 写 `ally` 或 `enemy`；写 `any` 时必须加 `"same_controller": true`。
- `same_controller`（`select_units` 的新字段，任何多选都能用）：选了第一个单位之后，只能再选同一方的单位。随机选择同样遵守。
- 结算时两个单位仍在场且属于同一方才交换；在同一阵线就交换位置，在不同阵线就连阵线一起交换。

《战术机动》：

```json
{"name":"战术机动","kind":"order","cost":1,"play_target":null,"abilities":[{"trigger":"on_play","effects":[
  {"op":"select_units","side":"any","min":2,"max":2,"same_controller":true},
  {"op":"swap_position","target":"selected_units","with":"each_other"}]}]}
```

## 授予的能力可以把单位返回手牌（#189）

`grant_ability` 授予的能力里可以写 `return_to_hand`：

```json
{"op":"grant_ability","target":"chosen","duration":"battle",
 "ability":{"trigger":"own_turn_end","effects":[{"op":"return_to_hand","target":"self"}]}}
```

- 能力里的 `return_to_hand` 只有 `target`（`self`、`all_friendly_units`、`all_enemy_units`、`random_friendly_unit`、`random_enemy_unit`、`all_units`、`all_other_friendly_units`、`self_and_trigger`）和可选的 `unit_filter`，不带回手费用变化。
- `own_turn_end` 指获得能力的单位的控制者的回合结束。指令打出当回合结束时，单位就返回手牌。
- 指令不新增 `own_turn_end` 这类预留时机：指令本身不在场，把能力挂到单位上更清楚，也会随单位离场一起消失。

《W小推车》在原来的效果组后加一组（一个效果组最多 4 个效果）：

```json
{"trigger":"on_play","effects":[{"op":"grant_ability","target":"chosen","duration":"battle",
  "ability":{"trigger":"own_turn_end","effects":[{"op":"return_to_hand","target":"self"}]}}]}
```

## 给刚召唤的单位授予能力（#185）

- `grant_ability` 的 `target` 可以写 `summoned`，和 `modify_stats`、`grant_keyword`、`grant_unit_class` 一样，需要同一能力里先召唤。
- 授予的能力新增三个时机：`after_attacked`（受到攻击后）、`own_unit_died`（友方单位阵亡时）、`enemy_unit_died`（敌方单位阵亡时）。

```json
{"op":"summon","token_id":"guard","amount":1,"row":"support"},
{"op":"grant_ability","target":"summoned","duration":"battle","ability":{"trigger":"after_attacked","effects":[
  {"op":"modify_stats","target":"self","attack_delta":2,"health_delta":0,"duration":"battle"}]}},
{"op":"grant_ability","target":"summoned","duration":"battle","ability":{"trigger":"own_unit_died","effects":[
  {"op":"modify_stats","target":"self","attack_delta":0,"health_delta":2,"duration":"battle"}]}}
```

## 授予已登记的模板词条（#186）

`grant_keyword` 除了 15 个内置词条，还可以授予已登记的 `standard.*` / `custom.*` 模板词条，带参数的写在 `params`：

```json
{"op":"grant_keyword","target":"summoned","keyword_id":"standard.shelter","keyword_version":1,"params":{"n":2},"duration":"battle"}
{"op":"grant_keyword","target":"summoned","keyword_id":"custom.kw_ab3b1c9d84cf4551a485","keyword_version":1,"duration":"battle"}
```

**怎么生效：** 和卡面写模板词条一样，编译时展开。模板词条的效果原本作用于“自身”，授予时改为作用于 `grant_keyword` 的目标，并带上它的 `unit_filter` 和 `duration`。上面两条分别展开为：

```json
{"op":"modify_stacks","target":"summoned","stack":"庇护","amount":2,"duration":"battle"}
{"op":"set_combat_priority","target":"summoned","applies_to":"attack","duration":"battle"}
```

所以卡牌说明写的是展开后的效果（“刚召唤的单位庇护层数+2”），单位身上也不会显示词条名，和卡面模板词条一致。

**能授予的模板词条：**

- 词条已登记，版本准确；`params` 和登记的参数一一对应、在范围内（没有参数可以省略 `params`）；
- 每个能力都是 `on_play`，没有前提、目标或次数限制；每个效果都作用于 `self`，例如庇护、重甲、先攻、奋战两次攻击；
- 效果没有持续时间的词条只能在场期间（`battle`）授予。

`standard.charge`（充能，己方回合开始时触发）、逐卡配置词条等不能授予。内置词条不写 `params`。

另外，`modify_stacks`、`set_stacks`、`set_combat_priority`、`set_attack_limit` 的 `target` 也可以直接写 `summoned`（issue 的方案 B），例如 `{"op":"modify_stacks","target":"summoned","stack":"庇护","amount":2,"duration":"battle"}`。

## 阵亡事件：查询阵亡单位、在原位置召唤（#187）

在 `own_unit_died` / `enemy_unit_died`（单位、场地、总部都可以）里：

- 前提可以查询 `trigger_unit`，即刚阵亡的单位：`unit_matches`、`unit_side`、`unit_state`、`unit_keyword`，以及 `compare` 里的 `unit_stat`、`stack_count`、`keyword_param`。读到的是它阵亡时的状态。
- 效果的数值也可以读 `{"unit_stat":{"target":"trigger_unit",...}}`。
- 效果仍然不能以 `trigger_unit` 为目标（它已经不在场）。
- `summon` 新增 `"row":"trigger_unit"`：召唤到阵亡单位原来的位置。
  - 它在前线：召唤到前线的同一位置。前线已满或被对方占据时，改为召唤到己方后援线。
  - 它在己方后援线：召唤到同一格。
  - 它在对方后援线：召唤到己方后援线。
  - 只能用于这两个阵亡时机（不能放进延迟效果），不再写 `position`。

万灵归位（5 个能力组，每个兵种一组；`event_scope: "other"` 表示不算自己阵亡）：

```json
{"trigger":"own_unit_died","event_scope":"other",
 "premise":{"test":"unit_matches","target":"trigger_unit","filter":{"unit_classes":["infantry"]}},
 "effects":[{"op":"summon","token_id":"wolf","amount":1,"row":"trigger_unit"}]}
```

坦克换 `bear`（熊灵），战斗机换 `sparrow`（雀灵），轰炸机换 `eagle`（鹰灵），炮兵换 `snake`（蛇灵）。

## 反制时机矩阵（#193）

`counter_trigger` 新增一组**不分敌我**的时机，由 `counter_filter` 选择哪一方、哪条阵线：

```json
{"counter_trigger":"unit_died","counter_filter":{"side":"own","row":"front"}}
```

原来的 8 个时机（`enemy_unit_deployed`、`enemy_order_played`、`enemy_hq_attacked`、`enemy_unit_attacked`、`enemy_unit_acted`、`enemy_unit_moved_to_front`、`enemy_unit_ability_triggered`、`unit_attack_changed`）不变，现有卡的效果完全一样。新旧时机可以写在同一个数组里。

| 时机 | 什么时候 | `row` 按 | 触发单位 `trigger_unit` |
| --- | --- | --- | --- |
| `unit_deployed` | 单位从手牌（或牌库直接部署）进场、部署能力结算后 | 部署后的阵线 | 该单位 |
| `unit_entered_hand` | 单位卡加入手牌后（抽到、回手、生成、检索；开局手牌除外） | — | 无 |
| `unit_moved` | 单位主动移动到前线后 | 移动后的阵线 | 该单位 |
| `unit_attacks` | 单位发起攻击时，伤害之前 | 攻击者所在阵线 | 攻击者；`attack_target` 为被攻击单位 |
| `unit_attacked` | 单位被攻击时，伤害之前 | 被攻击单位所在阵线 | 攻击者；`attack_target` 为被攻击单位 |
| `unit_died` | 单位阵亡后 | 阵亡时的阵线 | 阵亡单位（只能查询和读取） |
| `unit_ability_triggered` | 单位的能力结算后（不含持续光环） | 单位所在阵线 | 该单位 |
| `unit_liberated` | 单位解放后 | 单位所在阵线 | 该单位 |
| `unit_retreated` | 单位撤退后 | 撤退前的阵线 | 该单位（回手后只能查询） |
| `order_played` | 指令打出时，结算之前 | — | 无 |
| `order_entered_hand` | 指令卡加入手牌后 | — | 无 |
| `counter_placed` | 伏置反制后 | — | 无 |
| `counter_entered_hand` | 反制卡加入手牌后 | — | 无 |
| `field_played` | 放置场地后 | — | 无 |
| `field_entered_hand` | 场地卡加入手牌后 | — | 无 |
| `field_ability_triggered` | 场地的效果结算后（不含持续光环） | — | 无 |

**`counter_filter`：**

- `side`：`own`（反制拥有者这一方）、`enemy`、`any`（默认）。
- `row`：`front`、`support`、`any`（默认），只用于场上单位的时机（`unit_entered_hand` 除外）和 `unit_attack_changed`。
- `direction` 只用于 `unit_attack_changed`。
- 只写旧的 `enemy_*` 时机时不能写 `counter_filter`。

**时机与效果：**

- `order_played`、`unit_attacks`、`unit_attacked` 在行动结算**之前**触发，可以用 `cancel_action` 取消这次指令或攻击。其余新时机都在结算**之后**、当前行动全部结算完时触发，不能取消。
- `attack_target` 可用于 `unit_attacked`（和原来的 `enemy_unit_attacked`）。
- 时机里有任何一个没有触发单位（表格最后一列为“无”），反制就不能使用 `trigger_unit`。
- `redirect_attack` 仍只用于 `enemy_hq_attacked`、`enemy_unit_attacked`。

**沿用的规则：**

- 反制仍然只在伏置后的下一个对方回合触发；能触发的总是“当前不在行动的一方”的反制。所以 `side: own` 的时机大多是对方行动造成的（例如对方消灭了我的单位）。
- 反制结算期间引发的事件（包括它自己造成的阵亡）不会再触发反制，反制之间不连锁。
- 每张反制一次事件触发一次后离开伏置区，每方最多伏置 3 张，费用不足或前提不满足时不触发。
- 加入手牌的时机只告诉反制“对方拿到了一张单位卡/指令卡……”，不会公开是哪张牌；但反制触发本身是公开的。

**示例：**

```json
{"name":"伏击反打","kind":"counter","cost":2,"counter_trigger":"unit_died","counter_filter":{"side":"own"},
 "abilities":[{"trigger":"on_reveal","effects":[{"op":"damage","target":"random_enemy_unit","amount":2}]}]}

{"name":"前线警戒","kind":"counter","cost":2,"counter_trigger":"unit_attacks","counter_filter":{"side":"enemy","row":"front"},
 "abilities":[{"trigger":"on_reveal","effects":[{"op":"damage","target":"trigger_unit","amount":2}]}]}

{"name":"场地克制","kind":"counter","cost":1,"counter_trigger":["field_played","field_ability_triggered"],"counter_filter":{"side":"enemy"},
 "abilities":[{"trigger":"on_reveal","effects":[{"op":"gain_hq_defense","player":"owner","amount":2}]}]}

{"name":"截断","kind":"counter","cost":3,"counter_trigger":"order_played","counter_filter":{"side":"enemy"},
 "abilities":[{"trigger":"on_reveal","effects":[{"op":"cancel_action"}]}]}
```
