# 0.20.8 新增机制

对应 #243 至 #246、#248 至 #261。使用这些机制的卡需要游戏 0.20.8 或更新版本。

## 山地光环（#245 #251 #257）

`while_active` 的 `grant_keyword` 可以授予 `core.alpine`：

```json
{"trigger":"while_active","effects":[{"op":"grant_keyword","target":"all_friendly_units","unit_filter":{"unit_classes":["infantry"]},"keyword_id":"core.alpine","keyword_version":1,"duration":"battle"}]}
```

- 之后入场的步兵入场时就带着山地，会结算自己的山地加成。来源自身也有山地时，计入其他友方山地单位的数量。
- 已经在场的单位获得山地后，不补发入场加成。
- 来源离场或被抑制后，山地随之消失，已经得到的加成保留。
- 手牌里的步兵不显示山地，但从手牌打出时效果与自带山地相同。

## 部署效果失效（#256）

`{"op":"suppress_deploy","player":"both"}`，只能写在 `while_active` 里。`player` 为 `owner`（己方）、`opponent`（敌方）或 `both`。

- 该方单位从手牌或牌库部署时，`on_play` 能力不生效，也不要求选择目标。
- 词条、被召唤时（`on_summon`）、部署时绑定的阵亡目标和其他能力照常生效，指令不受影响。
- 来源入场后立即生效，所以来源自己的部署效果也会失效。来源被抑制或离场后解除。

## 按攻击力与防御力之和筛选（#254）

所有单位筛选和目标选择都可以写 `"stat_total":{"cmp":"lte","value":10}`，比较单位当前攻击力与当前防御力之和，`value` 为 0 到 200。不能用在光环的筛选里。

`transform` 转换所选单位后，同组后面的 `chosen` 指转换后的新单位。“转换为溃军并撤退”可以写成 `transform` 加 `retreat`。

## 逐个选择目标（#255）

```json
[{"op":"destroy","target":"all_units","unit_filter":{"stat_total":{"cmp":"lte","value":8}}},
 {"op":"repeat_target","times":{"stat":"destroyed_count"},"selector":{"side":"enemy","row":"any","include_hq":true},
  "effects":[{"op":"damage","target":"chosen","amount":3}]}]
```

- `times` 为 2 到 16，或 `{"stat":"destroyed_count"}`（本组 `destroy` 实际消灭的单位数，最多 16 次）。被庇护等效果救下的单位不算。
- 每次先选目标再结算，然后选下一个。同一个目标可以重复选；已经阵亡的不能再选；没有目标时停止。
- `effects` 为 1 到 4 个，用 `chosen` 指本次所选目标。

## 附加能力的前提和数值（#253）

`grant_ability` 的 `ability` 和 `modify_cards` 的 `grant_abilities` 可以写 `premise`。其中 `damage`、`heal`、`draw`、`gain_hq_defense` 的 `amount` 可以写 `unit_stat`，在触发时读取当前数值。

## 单位是否最高或最低（#252）

前提 `{"test":"unit_rank","target":"chosen","stat":"attack","rank":"highest","unique":true}`：

- `target` 为 `self`、`chosen`、`trigger_unit`、`attack_target`；`stat` 为 `attack` 或 `health`（当前防御力）；`rank` 为 `highest` 或 `lowest`。
- `side` 为 `ally`、`enemy` 或 `any`，默认 `any`（双方场上）。单位不属于该方时不成立。
- `unique:true` 排除并列。不写时并列也成立。
- `max_unit_stat` 的 `side` 也可以写 `any`。
- `attack_rank` 筛选只用于一组单位，不能再配 `target:"chosen"`。

## 伤害上限（#250）

`{"op":"cap_unit_damage","player":"opponent","max":"source_base_attack"}`，只能写在 `while_active` 里。

- 该方单位每一次造成的伤害不超过它卡面上的攻击力，包括攻击、反击和能力伤害，对单位和总部都生效。
- 在减伤、增伤、重甲之后计算。分多次造成的伤害每次单独计算。
- 指令、反制和场地没有卡面攻击力，不受限制。

## 指令的本局持续效果（#249）

指令的 `on_play` 可以写 `grant_hq_ability`，给己方增加 1 到 4 组持续到本局结束的能力：

```json
{"op":"grant_hq_ability","abilities":[
 {"trigger":"while_active","effects":[{"op":"modify_play_cost","cost_delta":-1,"filter":{"kind":"unit"}}]},
 {"trigger":"while_active","effects":[{"op":"modify_operation_cost","target":"all_friendly_units","cost_delta":-1,"duration":"battle"}]}]}
```

- 能用的时机和效果与总部能力相同，但不能选择目标，也不能再写 `grant_hq_ability`。
- 之后抽到的牌、之后入场的单位都受影响。打出多张可以叠加，每名玩家最多 16 份。
- 这张指令自己不触发它给出的“打出指令后”能力。
- 双方都能在战场左侧看到“本局效果”。

## 手牌监听总部受伤（#248）

`zone:"hand"` 可以配 `own_hq_damaged` 和 `enemy_hq_damaged`。效果仍只能是修改本卡手牌费用。每次实际受到伤害触发一次。

## 攻击力变化的来源（#246）

`unit_attack_changed` 的 `event_filter` 可以写 `"source":"external"`：

- 本单位自己的能力造成的变化不算，其他“攻击力变化后”能力造成的变化也不算，所以不会循环，同一回合可以多次触发。
- 可以配 `"event_scope":"self"` 只监听自己，或 `"other"` 只监听其他单位。

## 两个所选单位交战（#244）

```json
{"kind":"order","play_target":{"side":"ally","row":"any"},
 "abilities":[{"trigger":"on_play","target":{"side":"enemy","row":"any","timing":"trigger"},
  "effects":[{"op":"fight","source":"play_target","target":"chosen"}]}]}
```

先选友方单位，再选敌方单位。双方缺少可选单位时不能打出。

## 成为目标（#243）

单位和总部可以监听：

| 时机 | 含义 |
| --- | --- |
| `own_unit_targeted` | 友方单位被敌方效果手动选中 |
| `enemy_unit_targeted` | 敌方单位被己方效果手动选中 |

- 指令、单位能力、反制等效果中手动选择的单位都算，在效果结算前触发。选中几个单位就触发几次，逐个选择时每次都触发。
- 群体效果、随机目标、攻击，以及选中己方单位都不触发。反制直接作用于触发它的单位也不算选中。
- `trigger_unit` 是被选中的单位，`event_card` 是来源牌，可用 `event_card` 前提筛选牌种。`event_scope:"self"` 只监听自己。
- 响应使目标离场后，原效果失去目标，不会改选其他单位。
- 响应里再选择目标时，不会再触发这两个时机。

## 衍生卡数量和共用卡池（#258 至 #261）

- 每张卡最多 24 个 `tokens`，`develop` 的 `token_ids` 最多 24 个。一张卡可以同时带“一号文件”和 12 张厂令。
- 被生成的卡可以使用来源卡的全部 `tokens`，所以“一号文件”打出后可以开发厂令。衍生卡里不写自己的 `tokens`。
- 共享衍生卡库（`docs/cards/shared_tokens.json`）的条目可以写 `"requires":[{"id":"...","version":1}]`，列出它用到的其他共享衍生卡。卡牌只引用“一号文件”，编译时就会带上整个卡池，`token_id` 与共享卡的 `id` 相同。这样卡池只需要定义一次。
- 共享库随游戏发布，新的共享卡需要先收录进库，再发布新版本。
